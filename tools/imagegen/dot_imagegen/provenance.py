"""Provenance sidecars (``*.prov.json``): creation, validation, lookup.

One sidecar sits next to every image. Masters in ``art/`` are named ``<asset_id>.prov.json``;
shipped files in ``game/assets/generated/`` carry ``<file name>.prov.json`` (for example
``concrete_albedo.png.prov.json``). Shape: ``docs/tech/imagegen-pipeline.md`` ("Provenance").

Differences from the research draft (``docs/tech/research/imagegen.md`` section 5.3), all
deliberate: a top-level ``ai_generated`` flag; ``role`` (master, derived, shipped); review status
``pending`` instead of ``draft``; ``license.contains_generated_text`` (text produced by the model,
which must be false to ship) separated from ``license.typeset_text`` (text set with real fonts by
``compose``, which is allowed); shipped sidecars describe the shipped bytes and point to their
master instead of repeating the master's hash.
"""

from __future__ import annotations

import datetime as dt
import hashlib
import io
import json
import re
from collections.abc import Iterable, Mapping
from pathlib import Path
from typing import Any

from . import PROVENANCE_SCHEMA, SIDECAR_SUFFIX
from .paths import RepoPaths
from .uses import USES

CHECKLIST: tuple[str, ...] = (
    "matches_style_bible",
    "no_baked_text",
    "no_real_person_logo_or_ip",
    "no_ai_artifacts_at_100pct",
    "luminance_reads_in_grayscale",
    "correct_size_and_alpha",
    "tileable_or_na",
    "human_pass_done_or_na",
)
ROLES = ("master", "derived", "shipped")
REVIEW_STATES = ("pending", "approved", "rejected")
CLEARANCE = ("not-cleared", "cleared")
LICENSE_STATES = ("ai-generated", "ai-generated+human-edited", "human-made", "third-party")
SOURCE_KINDS = ("api", "chatgpt", "codex", "connector", "human", "other", "derived")
ADAPTERS = ("openai", "record", "derived")
STEAM = ("pre-generated", "none")
SHIP_INTENTS = ("concept-only", "candidate")
# Post steps that are themselves the human pass of rule R5 ("edit, tiling, grading, composition"): a person
# decides to tile a master into a texture set, bake a decal to luminance or typeset a plate.
TEXTURE_STEP = "texture_set"
BAKE_STEP = "bake_luminance"
COMPOSE_STEP = "compose_text"
PASS_STEPS = frozenset({TEXTURE_STEP, BAKE_STEP, COMPOSE_STEP})

_HEX64 = re.compile(r"^[0-9a-f]{64}$")
_UTC = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
_LFS_HEADER = b"version https://git-lfs.github.com/spec/v1"


def now_utc() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def lfs_pointer_oid(path: Path) -> str | None:
    """sha256 recorded in a Git LFS pointer file, or None if ``path`` holds real content.

    An LFS oid is the sha256 of the file content, so CI can check hashes without downloading.
    """
    if path.stat().st_size > 1024:
        return None
    head = path.read_bytes()
    if not head.startswith(_LFS_HEADER):
        return None
    match = re.search(rb"^oid sha256:([0-9a-f]{64})\r?$", head, flags=re.M)
    return match[1].decode() if match else None


def file_sha256(path: Path) -> str:
    """sha256 of a file's content (read from the LFS pointer when the file is not checked out)."""
    oid = lfs_pointer_oid(path)
    if oid:
        return oid
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def image_info(data: bytes) -> tuple[int, int, bool, str]:
    """(width, height, has_alpha, format) of encoded image bytes."""
    from PIL import Image

    with Image.open(io.BytesIO(data)) as im:
        has_alpha = im.mode in ("RGBA", "LA", "PA") or "transparency" in im.info
        return im.width, im.height, bool(has_alpha), (im.format or "").lower()


def read_sidecar(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def write_sidecar(path: Path, data: Mapping[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


def master_sidecar_path(image: Path) -> Path:
    return image.with_name(image.stem + SIDECAR_SUFFIX) if not image.name.endswith(SIDECAR_SUFFIX) else image


def shipped_sidecar_path(image: Path) -> Path:
    return image.with_name(image.name + SIDECAR_SUFFIX)


# --------------------------------------------------------------------------------------- naming
def asset_id(use: str, subject: str, request_id: str, index: int, tag: str | None = None) -> str:
    """``<prefix>_<subject>__<request>-<nn>[.<tag>]`` (research section 5.4)."""
    base = f"{USES[use].prefix}_{subject}__{request_id}-{index:02d}"
    return f"{base}.{tag}" if tag else base


def _art_sidecars(paths: RepoPaths) -> Iterable[Path]:
    if not paths.art.exists():
        return []
    return (p for p in paths.art.rglob(f"*{SIDECAR_SUFFIX}") if not paths.is_under(p, paths.sheets_dir))


def next_index(paths: RepoPaths, request_id: str) -> int:
    """First unused image number for a request, counting queued, approved and rejected assets."""
    pattern = re.compile(rf"__{re.escape(request_id)}-(\d+)(?:\.[a-z0-9-]+)?{re.escape(SIDECAR_SUFFIX)}$")
    used = [int(m[1]) for p in _art_sidecars(paths) if (m := pattern.search(p.name))]
    return max(used, default=0) + 1


def find_sidecar(paths: RepoPaths, aid: str) -> Path:
    hits = [p for p in _art_sidecars(paths) if p.name == f"{aid}{SIDECAR_SUFFIX}"]
    if len(hits) != 1:
        raise LookupError(f"expected one sidecar for {aid!r} under art/, found {len(hits)}")
    return hits[0]


def image_of(sidecar_path: Path, sidecar: Mapping[str, Any]) -> Path:
    return sidecar_path.with_name(str(sidecar["file"]))


# ------------------------------------------------------------------------------------- creation
def new_master(
    *,
    aid: str,
    file_name: str,
    data: bytes,
    request: Mapping[str, Any],
    generator: Mapping[str, Any],
    source: Mapping[str, Any],
    prompt: Mapping[str, Any],
    references: list[dict[str, str]],
    ai_generated: bool,
    license_terms: str | None,
) -> dict[str, Any]:
    width, height, has_alpha, _fmt = image_info(data)
    return {
        "schema": PROVENANCE_SCHEMA,
        "ai_generated": ai_generated,
        "role": "master",
        "asset_id": aid,
        "file": file_name,
        "sha256": sha256_bytes(data),
        "bytes": len(data),
        "width": width,
        "height": height,
        "has_alpha": has_alpha,
        "created_utc": now_utc(),
        "request": dict(request),
        "generator": dict(generator),
        "source": dict(source),
        "prompt": dict(prompt),
        "references": references,
        "derived_from": [],
        "post": [],
        "human_edits": [],
        "review": {"status": "pending", "by": None, "date": None, "checklist": {}, "notes": "", "history": []},
        "license": {
            "status": "ai-generated" if ai_generated else "human-made",
            "terms": license_terms,
            "terms_reviewed": source.get("kind") in ("api", "human"),
            "terms_note": "",
            "contains_generated_text": None,
            "typeset_text": False,
            "contains_real_person": False,
            "contains_third_party_ip": False,
            "notes": "",
        },
        "ship": {
            "intent": request["ship_intent"],
            "clearance": "not-cleared",
            "steam_disclosure": "pre-generated" if ai_generated else "none",
            "shipped_as": [],
        },
    }


# ----------------------------------------------------------------------------------- validation
def _check(problems: list[str], cond: bool, msg: str) -> None:
    if not cond:
        problems.append(msg)


def validate(side: Any) -> list[str]:
    """Schema problems of a sidecar, or an empty list. Checks shape and enumerations, not policy."""
    p: list[str] = []
    if not isinstance(side, dict):
        return ["sidecar is not a JSON object"]
    _check(p, side.get("schema") == PROVENANCE_SCHEMA, f"schema must be {PROVENANCE_SCHEMA!r}")
    _check(p, isinstance(side.get("ai_generated"), bool), "ai_generated must be true or false")
    _check(p, side.get("role") in ROLES, f"role must be one of {ROLES}")
    for key in ("asset_id", "file"):
        _check(p, isinstance(side.get(key), str) and bool(side.get(key)), f"{key} must be a non-empty string")
    _check(p, isinstance(side.get("sha256"), str) and bool(_HEX64.match(side.get("sha256", ""))), "sha256 must be 64 hex digits")
    for key in ("bytes", "width", "height"):
        _check(p, isinstance(side.get(key), int) and not isinstance(side.get(key), bool) and side.get(key, -1) >= 0,
               f"{key} must be a non-negative integer")
    _check(p, isinstance(side.get("has_alpha"), bool), "has_alpha must be a boolean")
    _check(p, isinstance(side.get("created_utc"), str) and bool(_UTC.match(side.get("created_utc", ""))),
           "created_utc must be YYYY-MM-DDTHH:MM:SSZ")

    req = side.get("request")
    if isinstance(req, dict):
        for key in ("batch", "id", "manifest", "use", "tier"):
            _check(p, isinstance(req.get(key), str) and bool(req.get(key)), f"request.{key} must be a non-empty string")
        _check(p, req.get("use") in USES, "request.use is not a known use")
        _check(p, req.get("ship_intent") in SHIP_INTENTS, f"request.ship_intent must be one of {SHIP_INTENTS}")
    else:
        p.append("request must be an object")

    gen = side.get("generator")
    if isinstance(gen, dict):
        _check(p, gen.get("adapter") in ADAPTERS, f"generator.adapter must be one of {ADAPTERS}")
        _check(p, isinstance(gen.get("params"), dict), "generator.params must be an object")
        _check(p, isinstance(gen.get("params_verified"), bool), "generator.params_verified must be a boolean")
        _check(p, gen.get("model_requested") is None or isinstance(gen.get("model_requested"), str),
               "generator.model_requested must be a string or null")
    else:
        p.append("generator must be an object")

    src = side.get("source")
    if isinstance(src, dict):
        _check(p, src.get("kind") in SOURCE_KINDS, f"source.kind must be one of {SOURCE_KINDS}")
        _check(p, isinstance(src.get("tool"), str) and bool(src.get("tool")), "source.tool must be a non-empty string")
    else:
        p.append("source must be an object")

    prompt = side.get("prompt")
    if isinstance(prompt, dict):
        _check(p, isinstance(prompt.get("final_text"), str), "prompt.final_text must be a string")
        _check(p, isinstance(prompt.get("template"), str), "prompt.template must be a string")
    else:
        p.append("prompt must be an object")

    for key in ("references", "derived_from", "post", "human_edits"):
        _check(p, isinstance(side.get(key), list), f"{key} must be a list")

    rev = side.get("review")
    if isinstance(rev, dict):
        _check(p, rev.get("status") in REVIEW_STATES, f"review.status must be one of {REVIEW_STATES}")
        checklist = rev.get("checklist")
        _check(p, isinstance(checklist, dict) and set(checklist) <= set(CHECKLIST)
               and all(isinstance(v, bool) for v in checklist.values()),
               "review.checklist must map known checklist keys to booleans")
        if rev.get("status") in ("approved", "rejected"):
            _check(p, isinstance(rev.get("by"), str) and bool(rev.get("by")), "review.by is required once reviewed")
            _check(p, isinstance(rev.get("date"), str) and bool(_UTC.match(rev.get("date") or "")), "review.date is required once reviewed")
    else:
        p.append("review must be an object")

    lic = side.get("license")
    if isinstance(lic, dict):
        _check(p, lic.get("status") in LICENSE_STATES, f"license.status must be one of {LICENSE_STATES}")
        _check(p, lic.get("contains_generated_text") in (True, False, None), "license.contains_generated_text must be true, false or null")
        for key in ("typeset_text", "contains_real_person", "contains_third_party_ip", "terms_reviewed"):
            _check(p, isinstance(lic.get(key), bool), f"license.{key} must be a boolean")
        if isinstance(side.get("ai_generated"), bool):
            _check(p, side["ai_generated"] == (lic.get("status") != "human-made"),
                   "ai_generated must be false exactly when license.status is human-made")
    else:
        p.append("license must be an object")

    ship = side.get("ship")
    if isinstance(ship, dict):
        _check(p, ship.get("intent") in SHIP_INTENTS, f"ship.intent must be one of {SHIP_INTENTS}")
        _check(p, ship.get("clearance") in CLEARANCE, f"ship.clearance must be one of {CLEARANCE}")
        _check(p, ship.get("steam_disclosure") in STEAM, f"ship.steam_disclosure must be one of {STEAM}")
        _check(p, isinstance(ship.get("shipped_as"), list), "ship.shipped_as must be a list")
    else:
        p.append("ship must be an object")

    if side.get("role") == "shipped":
        master = side.get("master")
        _check(p, isinstance(master, dict) and isinstance(master.get("asset_id"), str)
               and isinstance(master.get("path"), str) and bool(_HEX64.match(str(master.get("sha256", "")))),
               "shipped sidecars need master.asset_id, master.path and master.sha256")
    return p


def human_pass_logged(side: Mapping[str, Any], pending_step: str | None = None) -> bool:
    """Rule R5: a person's edit is logged, or a tiling / grading / composition step was (or is being) applied."""
    if side.get("human_edits"):
        return True
    steps = {str(step.get("step")) for step in side.get("post", []) if isinstance(step, Mapping)}
    if pending_step:
        steps.add(pending_step)
    return bool(steps & PASS_STEPS)


def ship_blockers(side: Mapping[str, Any], *, pending_step: str | None = None) -> list[str]:
    """Policy reasons an asset may not ship (R1-R8), or an empty list.

    ``pending_step`` names the post step the caller is about to apply while shipping (for R5).
    """
    problems: list[str] = []
    review = side.get("review", {})
    lic = side.get("license", {})
    if review.get("status") != "approved":
        problems.append(f"review status is {review.get('status')!r}, not approved")
    if side.get("ship", {}).get("intent") != "candidate":
        problems.append("the request was concept-only (R7); write a new candidate request to ship it")
    use = side.get("request", {}).get("use")
    if use in USES and not USES[use].ships:
        problems.append(f"use {use!r} never ships")
    missing = [c for c in CHECKLIST if not review.get("checklist", {}).get(c)]
    if missing:
        problems.append(f"review checklist incomplete: {', '.join(missing)}")
    if lic.get("contains_generated_text") is not False:
        problems.append("generated text not ruled out (R2)")
    if lic.get("contains_real_person") or lic.get("contains_third_party_ip"):
        problems.append("real person or third-party IP flag set (R3)")
    if not lic.get("terms_reviewed"):
        problems.append("source terms not reviewed and noted (R8); approve with --terms-note")
    if side.get("ai_generated") is not False and not human_pass_logged(side, pending_step):
        problems.append("no human pass logged (R5): log it with `imagegen.py human-edit ASSET --by NAME --what ...` "
                        "(or ship through `texture`, a decal bake, or `compose`)")
    return problems
