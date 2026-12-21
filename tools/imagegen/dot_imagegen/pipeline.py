"""Planning, sending and recording: from a manifest request to a queued image with a sidecar.

Two adapters put images into the review queue (``art/review/``):

- ``openai``: the OpenAI Images API, only with ``send=True`` and an API key. Default is a dry run.
- ``record``: registers files generated elsewhere (ChatGPT, Codex, an MCP connector such as
  Higgsfield or ElevenLabs, or made by hand) with the prompt, model and source of record.
"""

from __future__ import annotations

import logging
from collections.abc import Callable, Iterable, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from . import SIDECAR_SUFFIX
from . import openai_api as oa
from .manifest import Batch, Request, reference_problem
from .paths import RepoPaths
from .pricing import USD_PER_MTOK_IMAGE_OUT, estimate_usd, output_tokens, prompt_usd
from .provenance import asset_id, file_sha256, image_info, lfs_pointer_oid, new_master, next_index, write_sidecar

log = logging.getLogger("imagegen.pipeline")

DEFAULT_MAX_USD = 5.0

SOURCES: Mapping[str, Mapping[str, str]] = {
    "chatgpt": {"kind": "chatgpt", "tool": "ChatGPT Images", "terms": "OpenAI Terms of Use"},
    "codex": {"kind": "codex", "tool": "Codex image tool", "terms": "OpenAI Terms of Use"},
    "higgsfield": {"kind": "connector", "tool": "Higgsfield MCP connector", "terms": "Higgsfield Terms of Use"},
    "elevenlabs": {"kind": "connector", "tool": "ElevenLabs Creative MCP connector", "terms": "ElevenLabs Image & Video Terms"},
    "human": {"kind": "human", "tool": "hand-made", "terms": "project-owned"},
    "other": {"kind": "other", "tool": "", "terms": ""},
}
# Formats `record` accepts: the ones the repository's .gitattributes routes to Git LFS. Provider bytes are
# stored unmodified (R9), so a GIF, TIFF or BMP would land in Git history as a plain binary.
RECORD_FORMATS: tuple[str, ...] = ("png", "jpeg", "webp")
API_SOURCE = {"kind": "api", "tool": "tools/imagegen/imagegen.py (OpenAI Images API)",
              "terms": "OpenAI Services Agreement (customer owns Output)"}


class RefusedError(RuntimeError):
    """The pipeline refused to act (no key, over budget, not confirmed, policy)."""


@dataclass
class PlannedRequest:
    batch: Batch
    request: Request
    endpoint: str | None
    body: dict[str, Any] | None
    tokens_per_image: int | None
    cost_usd: float | None
    prompt_usd: float | None

    @property
    def blocked(self) -> bool:
        return self.request.blocked_by is not None

    @property
    def sendable(self) -> bool:
        return self.request.provider == "openai"


def plan_batch(batch: Batch, paths: RepoPaths, only: Iterable[str] | None = None) -> list[PlannedRequest]:
    wanted = set(only or [])
    unknown = wanted - {r.id for r in batch.requests}
    if unknown:
        raise RefusedError(f"{batch.path.name} has no requests {sorted(unknown)}")
    plans = []
    for req in batch.requests:
        if wanted and req.id not in wanted:
            continue
        assert req.prompt is not None
        if req.provider == "openai":
            assert req.model is not None
            endpoint, body = oa.build_request(
                model=req.model, prompt_text=req.prompt.final_text, params=req.params,
                references=[paths.root / r.path for r in req.references])
            tokens = output_tokens(req.size, req.quality, req.model)
            plans.append(PlannedRequest(batch, req, endpoint, body, tokens,
                                        estimate_usd(req.size, req.quality, req.n, req.model),
                                        prompt_usd(len(req.prompt.final_text))))
        else:
            plans.append(PlannedRequest(batch, req, None, None, None, None, None))
    return plans


def totals(plans: Iterable[PlannedRequest], include_blocked: bool = True) -> dict[str, float | int]:
    plans = [p for p in plans if include_blocked or not p.blocked]
    api = [p for p in plans if p.sendable]
    return {
        "requests": len(plans),
        "api_requests": len(api),
        "images": sum(p.request.n for p in plans),
        "image_output_usd": round(sum(p.cost_usd or 0.0 for p in api), 3),
        "prompt_text_usd": round(sum(p.prompt_usd or 0.0 for p in api), 4),
        "record_requests": len(plans) - len(api),
    }


# ------------------------------------------------------------------------------------- storage
def _ext(fmt: str) -> str:
    return {"jpeg": "jpg"}.get(fmt, fmt or "png")


def store_asset(
    paths: RepoPaths,
    batch: Batch,
    req: Request,
    data: bytes,
    *,
    generator: Mapping[str, Any],
    source: Mapping[str, Any],
    prompt: Mapping[str, Any],
    ai_generated: bool = True,
) -> Path:
    """Write the provider's bytes unmodified into the review queue, with a pending sidecar."""
    _w, _h, _alpha, fmt = image_info(data)
    aid = asset_id(req.use, req.subject, req.id, next_index(paths, req.id))
    paths.review_dir.mkdir(parents=True, exist_ok=True)
    image = paths.review_dir / f"{aid}.{_ext(fmt)}"
    if image.exists():
        raise RefusedError(f"{paths.rel(image)} already exists")
    image.write_bytes(data)
    request_block = {
        "batch": batch.batch, "id": req.id, "manifest": paths.rel(batch.path), "manifest_sha256": batch.sha256,
        "use": req.use, "subject": req.subject, "tier": req.tier, "owner": req.owner,
        "ship_intent": req.ship_intent, "out_dir": req.out_dir,
    }
    refs = [{"path": r.path, "sha256": file_sha256(paths.root / r.path), "role": r.role} for r in req.references]
    side = new_master(aid=aid, file_name=image.name, data=data, request=request_block, generator=generator,
                      source=source, prompt=prompt, references=refs, ai_generated=ai_generated,
                      license_terms=source.get("terms"))
    write_sidecar(paths.review_dir / f"{aid}{SIDECAR_SUFFIX}", side)
    log.info("queued %s", paths.rel(image))
    return image


# ----------------------------------------------------------------------------------- openai run
def preflight(plan: PlannedRequest, paths: RepoPaths) -> list[str]:
    """Problems that would make a paid request useless or lose its output. Checked before anything is sent.

    - The manifest must be ``art/requests/<batch>.yaml`` (the request of record; the sidecar stores its
      repository path, so a manifest elsewhere would fail only after the images were paid for).
    - Every reference must be a real image in ``art/`` (rule R4), not a Git LFS pointer left by a
      checkout without LFS content, which would otherwise be uploaded as a "picture".
    """
    req = plan.request
    problems: list[str] = []
    manifest = plan.batch.path.resolve()
    if manifest.parent != paths.requests_dir.resolve():
        problems.append(f"{req.id}: manifest {plan.batch.path} is not in {paths.requests_dir}; "
                        "requests of record live in art/requests/")
    for ref in req.references:
        why = reference_problem(ref.path, paths)
        if why:
            problems.append(f"{req.id}: {why}")
            continue
        ref_path = paths.root / ref.path
        if lfs_pointer_oid(ref_path):
            problems.append(f"{req.id}: reference {ref.path} is a Git LFS pointer; run `git lfs pull` first")
            continue
        try:
            image_info(ref_path.read_bytes())
        except (OSError, ValueError) as exc:  # PIL raises UnidentifiedImageError (an OSError)
            problems.append(f"{req.id}: reference {ref.path} is not a readable image ({exc})")
    return problems


def run_batch(
    plans: list[PlannedRequest],
    paths: RepoPaths,
    *,
    api_key: str | None,
    transport: oa.Transport | None = None,
    include_blocked: bool = False,
    max_usd: float = DEFAULT_MAX_USD,
    assume_yes: bool = False,
    confirm: Callable[[str], bool] | None = None,
) -> list[Path]:
    """Send the sendable plans. Callers only reach this with ``--send``; dry runs never call it."""
    selected = [p for p in plans if p.sendable and (include_blocked or not p.blocked)]
    skipped = [p.request.id for p in plans if p.sendable and p.blocked and not include_blocked]
    if skipped:
        log.warning("skipping blocked requests %s (use --include-blocked to send them)", skipped)
    if not selected:
        raise RefusedError("nothing to send: no unblocked openai requests selected")
    if not api_key:
        raise RefusedError(f"{oa.KEY_ENV} is not set; nothing was sent")
    problems = [msg for p in selected for msg in preflight(p, paths)]
    if problems:
        raise RefusedError("nothing was sent:\n  - " + "\n  - ".join(problems))
    total = round(sum((p.cost_usd or 0.0) + (p.prompt_usd or 0.0) for p in selected), 3)
    caps = [max_usd] + [p.batch.budget_usd for p in selected if p.batch.budget_usd is not None]
    cap = min(caps)
    if total > cap:
        raise RefusedError(f"estimated ${total:.3f} (image output + prompt text) exceeds the cap ${cap:.2f} "
                           "(--max-usd / budget_usd); nothing was sent")
    if not assume_yes:
        question = (f"Send {len(selected)} request(s), {sum(p.request.n for p in selected)} image(s), "
                    f"estimated ${total:.3f} (image output + prompt text) to {oa.base_url()}? type 'yes': ")
        if confirm is None or not confirm(question):
            raise RefusedError("not confirmed; nothing was sent")
    transport = transport or oa.requests_transport
    written: list[Path] = []
    for p in selected:
        req = p.request
        assert p.endpoint is not None and p.body is not None and req.prompt is not None
        log.info("sending %s (%s x %s %s)", req.id, req.n, req.size, req.quality)
        payload, headers = oa.send(p.endpoint, p.body, api_key=api_key, transport=transport)
        images = oa.decode_images(payload)
        usage = payload.get("usage")
        out_tokens = usage.get("output_tokens") if isinstance(usage, dict) else None
        generator = {
            "adapter": "openai", "provider": "openai", "endpoint": p.endpoint,
            "model_requested": req.model, "model_returned": payload.get("model"),
            "params": {k: v for k, v in p.body.items() if k not in ("prompt", "images")},
            "params_verified": True, "request_id": headers.get("x-request-id"),
            "usage": usage, "usage_scope": f"request of {len(images)} image(s)",
            "cost_usd_est": estimate_usd(req.size, req.quality, 1, req.model or ""),
            "cost_usd_from_usage": round(out_tokens * USD_PER_MTOK_IMAGE_OUT / 1e6 / len(images), 4)
            if isinstance(out_tokens, int) else None,
        }
        for data in images:
            written.append(store_asset(paths, p.batch, req, data, generator=generator, source=API_SOURCE,
                                       prompt=req.prompt.to_dict()))
    return written


# ---------------------------------------------------------------------------------- record adapter
def record_files(
    paths: RepoPaths,
    batch: Batch,
    req: Request,
    files: list[Path],
    *,
    source_key: str,
    model: str | None,
    job_id: str | None = None,
    url: str | None = None,
    prompt_as_typed: str | None = None,
    tool: str | None = None,
    terms: str | None = None,
) -> list[Path]:
    """Register externally generated files. The originals are copied, never moved or changed."""
    if source_key not in SOURCES:
        raise RefusedError(f"unknown source {source_key!r}; one of {sorted(SOURCES)}")
    base = dict(SOURCES[source_key])
    if tool:
        base["tool"] = tool
    if terms:
        base["terms"] = terms
    if not base["tool"]:
        raise RefusedError("--tool is required for --source other")
    human = base["kind"] == "human"
    if not human and not (model or req.model):
        raise RefusedError("--model is required: name the model the external tool used")
    assert req.prompt is not None
    prompt = req.prompt.to_dict()
    if prompt_as_typed is not None:
        prompt["rendered_text"] = prompt["final_text"]
        prompt["final_text"] = prompt_as_typed
        prompt["as_typed"] = True
    loaded: list[tuple[Path, bytes, int, int]] = []
    for f in files:  # check every file before writing anything, so a batch is recorded whole or not at all
        data = f.read_bytes()
        try:
            w, h, _alpha, fmt = image_info(data)
        except (OSError, ValueError) as exc:
            raise RefusedError(f"{f}: not a readable image ({exc}); nothing was recorded") from exc
        if fmt not in RECORD_FORMATS:
            raise RefusedError(f"{f}: {fmt or 'unknown'} files are not accepted ({', '.join(RECORD_FORMATS)} only: "
                               "those are the formats .gitattributes stores in Git LFS); nothing was recorded")
        loaded.append((f, data, w, h))
    written = []
    for f, data, w, h in loaded:
        if f"{w}x{h}" != req.size:
            log.warning("%s is %dx%d; the request asked for %s", f.name, w, h, req.size)
        generator = {
            "adapter": "record", "provider": source_key, "endpoint": None,
            "model_requested": model or req.model, "model_returned": None,
            "params": dict(req.params), "params_verified": False, "observed_size": f"{w}x{h}",
            "request_id": job_id, "usage": None, "cost_usd_est": None,
        }
        source = {**base, "original_name": f.name, "job_id": job_id, "url": url}
        written.append(store_asset(paths, batch, req, data, generator=generator, source=source,
                                   prompt=prompt, ai_generated=not human))
    return written
