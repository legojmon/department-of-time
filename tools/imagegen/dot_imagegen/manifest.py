"""Batch request manifests (``art/requests/*.yaml``).

A manifest is the request of record: it is committed before anything is generated, so the Git
history shows what was asked for, by whom and when. Shape (``dot.imagegen.batch/1``)::

    schema: dot.imagegen.batch/1
    batch: vertical_slice            # file stem
    title: ...
    owner: art
    budget_usd: 10                   # optional cap for `run --send`
    defaults: {provider: openai}     # merged into every request
    requests:
      - id: vs001                    # unique across all manifests
        use: concept                 # see uses.USES
        subject: edu01-entry         # part of the asset file name
        template: T01_location_concept
        variant: concrete            # optional template preset
        tier: explore                # picks size, quality and n from the use's fixed table
        params: {n: 2}               # optional overrides; size must stay one of the use's sizes
        slots: {...}
        blocks: []                   # optional extra style blocks
        references: [{path: ..., role: ...}]
        ship_intent: concept-only    # concept-only | candidate
        blocked_by: O3               # optional; `run --send` skips it unless --include-blocked
        out_dir: art/concept/...     # optional; defaults from the use
"""

from __future__ import annotations

import hashlib
import re
from collections.abc import Iterable, Mapping
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath, PureWindowsPath
from typing import Any

import yaml

from . import BATCH_SCHEMA
from .paths import RepoPaths
from .style import Style
from .templates import PromptRecord, Template, TemplateError, load_template, render
from .uses import (
    BACKGROUNDS,
    MODELS,
    OUTPUT_FORMATS,
    QUALITIES,
    RETIRED_MODELS,
    USES,
    SizeError,
    default_model,
    parse_size,
)

REQUEST_ID = re.compile(r"^[a-z][a-z0-9]{2,15}$")
SUBJECT = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
BATCH_NAME = re.compile(r"^[a-z0-9]+(?:[_-][a-z0-9]+)*$")
PROVIDERS: tuple[str, ...] = ("openai", "record")
SHIP_INTENTS: tuple[str, ...] = ("concept-only", "candidate")
COMPLEXITIES: tuple[str, ...] = ("low", "medium", "high")
PARAM_KEYS = frozenset({"size", "quality", "n", "background", "output_format", "complexity"})
REQUEST_KEYS = frozenset(
    {"id", "use", "subject", "template", "variant", "provider", "model", "tier", "params", "slots", "blocks",
     "references", "out_dir", "ship_intent", "owner", "blocked_by", "notes", "title"}
)
BATCH_KEYS = frozenset({"schema", "batch", "title", "owner", "budget_usd", "defaults", "requests", "notes"})
MAX_REFERENCES = 3  # project rule (research 4.6); the API allows 16
REFERENCE_SUFFIXES = frozenset({".png", ".jpg", ".jpeg", ".webp"})


class ManifestError(ValueError):
    """One or more problems in a manifest. ``problems`` lists all of them."""

    def __init__(self, problems: Iterable[str]) -> None:
        self.problems = list(problems)
        super().__init__("\n".join(self.problems))


@dataclass(frozen=True)
class Reference:
    path: str
    role: str


@dataclass
class Request:
    id: str
    use: str
    subject: str
    template: str
    variant: str | None
    provider: str
    model: str | None
    tier: str
    params: dict[str, Any]
    slots: dict[str, Any]
    blocks: list[str]
    references: list[Reference]
    out_dir: str
    ship_intent: str
    owner: str | None
    blocked_by: str | None
    notes: str
    title: str = ""
    prompt: PromptRecord | None = None

    @property
    def size(self) -> str:
        return str(self.params["size"])

    @property
    def quality(self) -> str:
        return str(self.params["quality"])

    @property
    def n(self) -> int:
        return int(self.params["n"])


@dataclass
class Batch:
    path: Path
    sha256: str
    batch: str
    title: str
    owner: str | None
    budget_usd: float | None
    requests: list[Request] = field(default_factory=list)

    def get(self, request_id: str) -> Request:
        for req in self.requests:
            if req.id == request_id:
                return req
        raise ManifestError([f"{self.path.name}: no request with id {request_id!r}"])


def reference_problem(path: str, paths: RepoPaths, *, must_exist: bool = True) -> str | None:
    """Why ``path`` may not be used as a reference image, or None.

    References are uploaded to the provider, so they are confined to committed project art (rule R4,
    research 4.6): a repository-relative path under ``art/`` (anchors, approved outputs, engine
    captures copied there first), never the review queue, the inbox, contact sheets or anything
    outside the repository.
    """
    if PureWindowsPath(path).drive or PureWindowsPath(path).is_absolute() or PurePosixPath(path).is_absolute():
        return f"reference {path!r} must be a repository-relative path under art/"
    resolved = (paths.root / path).resolve()
    if not paths.is_under(resolved, paths.art):
        return f"reference {path!r} must be inside art/ (copy engine captures into art/ and commit them first)"
    for forbidden in (paths.review_dir, paths.inbox_dir, paths.sheets_dir, paths.requests_dir):
        if paths.is_under(resolved, forbidden):
            return f"reference {path!r} may not come from {paths.rel(forbidden)} (unreviewed or scratch files)"
    if resolved.suffix.lower() not in REFERENCE_SUFFIXES:
        return f"reference {path!r} must be one of {sorted(REFERENCE_SUFFIXES)}"
    if must_exist and not resolved.is_file():
        return f"reference not found: {path}"
    return None


def _request(raw: Mapping[str, Any], defaults: Mapping[str, Any], where: str, paths: RepoPaths,
             problems: list[str], check_references: bool) -> Request | None:
    data = {**defaults, **raw}
    unknown = set(raw) - REQUEST_KEYS
    if unknown:
        problems.append(f"{where}: unknown keys {sorted(unknown)}")
    rid = data.get("id")
    if not isinstance(rid, str) or not REQUEST_ID.match(rid):
        problems.append(f"{where}: id must match {REQUEST_ID.pattern} (got {rid!r})")
        return None
    where = f"{where} ({rid})"
    start = len(problems)

    use = data.get("use")
    if not isinstance(use, str) or use not in USES:
        problems.append(f"{where}: unknown use {use!r}; one of {sorted(USES)}")
        return None
    spec = USES[use]
    subject = data.get("subject")
    if not isinstance(subject, str) or not SUBJECT.match(subject):
        problems.append(f"{where}: subject must be lower-case kebab-case (got {subject!r})")
    template = data.get("template")
    if not isinstance(template, str):
        problems.append(f"{where}: template is required")
    provider = data.get("provider", "openai")
    if provider not in PROVIDERS:
        problems.append(f"{where}: provider must be one of {PROVIDERS}")

    tier = data.get("tier", "explore")
    if tier not in spec.tiers:
        problems.append(f"{where}: use {use!r} has no tier {tier!r}; one of {sorted(spec.tiers)}")
        return None
    tier_spec = spec.tiers[tier]
    overrides = dict(data.get("params") or {})
    bad_params = set(overrides) - PARAM_KEYS
    if bad_params:
        problems.append(f"{where}: unknown params {sorted(bad_params)}; allowed {sorted(PARAM_KEYS)}")
    params: dict[str, Any] = {
        "size": overrides.get("size", tier_spec.size),
        "quality": overrides.get("quality", tier_spec.quality),
        "n": overrides.get("n", tier_spec.n),
        "background": overrides.get("background", spec.background),
        "output_format": overrides.get("output_format", "png"),
    }
    if "complexity" in overrides:
        params["complexity"] = overrides["complexity"]
    try:
        parse_size(params["size"])
    except SizeError as exc:
        problems.append(f"{where}: {exc}")
    if params["size"] not in spec.sizes:
        problems.append(f"{where}: size {params['size']} is not a fixed size of use {use!r} ({sorted(spec.sizes)})")
    if params["quality"] not in QUALITIES:
        problems.append(f"{where}: quality must be one of {QUALITIES}")
    if not isinstance(params["n"], int) or isinstance(params["n"], bool) or not 1 <= params["n"] <= 10:
        problems.append(f"{where}: n must be an integer 1..10")
    if params["background"] not in BACKGROUNDS:
        problems.append(f"{where}: background must be one of {BACKGROUNDS}")
    elif params["background"] != spec.background:
        problems.append(f"{where}: use {use!r} requires background {spec.background!r}")
    if params["output_format"] not in OUTPUT_FORMATS:
        problems.append(f"{where}: output_format must be one of {OUTPUT_FORMATS}")
    if params["background"] == "transparent" and params["output_format"] not in ("png", "webp"):
        problems.append(f"{where}: a transparent background needs png or webp")
    if "complexity" in params and params["complexity"] not in COMPLEXITIES:
        problems.append(f"{where}: complexity must be one of {COMPLEXITIES}")

    references: list[Reference] = []
    for i, ref in enumerate(data.get("references") or []):
        if not isinstance(ref, Mapping) or not isinstance(ref.get("path"), str) or not isinstance(ref.get("role"), str):
            problems.append(f"{where}: references[{i}] needs `path` and `role`")
            continue
        references.append(Reference(ref["path"], " ".join(ref["role"].split())))
        problem = reference_problem(ref["path"], paths, must_exist=check_references)
        if problem:
            problems.append(f"{where}: {problem}")
    if len(references) > MAX_REFERENCES:
        problems.append(f"{where}: at most {MAX_REFERENCES} reference images per request (project rule)")

    model = data.get("model")
    if provider == "openai":
        model = model or default_model(tier, bool(references))
        if model in RETIRED_MODELS:
            problems.append(f"{where}: model {model} is {RETIRED_MODELS[model]}; use one of {MODELS}")
        elif model not in MODELS:
            problems.append(f"{where}: model must be one of {MODELS}")
    elif model is not None and not (isinstance(model, str) and model.strip()):
        problems.append(f"{where}: model must be a non-empty string when given")

    ship_intent = data.get("ship_intent")
    if ship_intent not in SHIP_INTENTS:
        problems.append(f"{where}: ship_intent must be one of {SHIP_INTENTS}")
    elif ship_intent == "candidate" and not spec.ships:
        problems.append(f"{where}: use {use!r} never ships ({spec.note}); ship_intent must be concept-only")

    out_dir = data.get("out_dir") or (spec.default_out_dir(subject) if isinstance(subject, str) else "")
    out_abs = (paths.root / out_dir).resolve()
    if not paths.is_under(out_abs, paths.art) or out_abs == paths.art.resolve():
        problems.append(f"{where}: out_dir must be a folder under art/ (got {out_dir!r})")
    for forbidden in (paths.review_dir, paths.sheets_dir, paths.inbox_dir, paths.requests_dir):
        if paths.is_under(out_abs, forbidden):
            problems.append(f"{where}: out_dir may not be inside {paths.rel(forbidden)}")

    blocks = list(data.get("blocks") or [])
    slots = data.get("slots") or {}
    if not isinstance(slots, Mapping):
        problems.append(f"{where}: slots must be a mapping")
        slots = {}
    blocked_by = data.get("blocked_by")
    if blocked_by is not None and not (isinstance(blocked_by, str) and blocked_by.strip()):
        problems.append(f"{where}: blocked_by must be a non-empty string")

    if len(problems) > start:
        return None
    assert isinstance(subject, str) and isinstance(template, str) and isinstance(ship_intent, str)  # checked above
    return Request(
        id=rid, use=use, subject=subject, template=template, variant=data.get("variant"), provider=provider,
        model=model, tier=tier, params=params, slots=dict(slots), blocks=blocks, references=references,
        out_dir=Path(out_dir).as_posix(), ship_intent=ship_intent, owner=data.get("owner"),
        blocked_by=blocked_by, notes=" ".join(str(data.get("notes") or "").split()),
        title=str(data.get("title") or ""),
    )


def load_batch(path: Path, paths: RepoPaths, style: Style, *, check_references: bool = True) -> Batch:
    """Load, validate and render every request of one manifest. Raises ``ManifestError``."""
    raw_bytes = path.read_bytes()
    try:
        data = yaml.safe_load(raw_bytes.decode("utf-8"))
    except yaml.YAMLError as exc:
        raise ManifestError([f"{path.name}: invalid YAML: {exc}"]) from exc
    problems: list[str] = []
    if not isinstance(data, dict):
        raise ManifestError([f"{path.name}: top level must be a mapping"])
    if data.get("schema") != BATCH_SCHEMA:
        problems.append(f"{path.name}: schema must be {BATCH_SCHEMA!r}")
    unknown = set(data) - BATCH_KEYS
    if unknown:
        problems.append(f"{path.name}: unknown top-level keys {sorted(unknown)}")
    name = data.get("batch")
    if name != path.stem or not isinstance(name, str) or not BATCH_NAME.match(name):
        problems.append(f"{path.name}: `batch` must equal the file stem {path.stem!r}")
    budget = data.get("budget_usd")
    if budget is not None and (not isinstance(budget, (int, float)) or isinstance(budget, bool) or budget <= 0):
        problems.append(f"{path.name}: budget_usd must be a positive number")
    raw_requests = data.get("requests")
    if not isinstance(raw_requests, list) or not raw_requests:
        problems.append(f"{path.name}: `requests` must be a non-empty list")
        raise ManifestError(problems)
    defaults = data.get("defaults") or {}
    if not isinstance(defaults, Mapping):
        problems.append(f"{path.name}: `defaults` must be a mapping")
        defaults = {}
    bad_defaults = set(defaults) - (REQUEST_KEYS - {"id", "subject", "slots", "title"})
    if bad_defaults:
        problems.append(f"{path.name}: keys not allowed in `defaults`: {sorted(bad_defaults)}")
    if "owner" in data:
        defaults = {"owner": data["owner"], **defaults}

    batch = Batch(path=path, sha256=hashlib.sha256(raw_bytes).hexdigest(), batch=str(name),
                  title=str(data.get("title") or ""), owner=data.get("owner"),
                  budget_usd=float(budget) if isinstance(budget, (int, float)) and not isinstance(budget, bool) else None)
    templates: dict[str, Template] = {}
    seen: set[str] = set()
    for i, raw in enumerate(raw_requests):
        where = f"{path.name}: requests[{i}]"
        if not isinstance(raw, Mapping):
            problems.append(f"{where}: must be a mapping")
            continue
        req = _request(raw, defaults, where, paths, problems, check_references)
        if req is None:
            continue
        if req.id in seen:
            problems.append(f"{where}: duplicate id {req.id!r}")
            continue
        seen.add(req.id)
        try:
            tpl = templates.get(req.template) or load_template(paths.templates_dir, req.template)
            templates[req.template] = tpl
            if tpl.use != req.use:
                raise TemplateError(f"template {tpl.id} is for use {tpl.use!r}, request is {req.use!r}")
            req.prompt = render(tpl, style, req.slots, variant=req.variant, extra_blocks=req.blocks,
                                references=[{"path": r.path, "role": r.role} for r in req.references])
        except TemplateError as exc:
            problems.append(f"{where} ({req.id}): {exc}")
            continue
        batch.requests.append(req)
    if problems:
        raise ManifestError(problems)
    return batch


def load_all(paths: RepoPaths, style: Style, files: Iterable[Path] | None = None,
             *, check_references: bool = True) -> list[Batch]:
    """Load several manifests and check that request ids are unique across all of them."""
    files = sorted(files) if files is not None else sorted(paths.requests_dir.glob("*.yaml"))
    batches: list[Batch] = []
    problems: list[str] = []
    for f in files:
        try:
            batches.append(load_batch(f, paths, style, check_references=check_references))
        except ManifestError as exc:
            problems += exc.problems
    owner_of: dict[str, str] = {}
    for b in batches:
        for r in b.requests:
            if r.id in owner_of:
                problems.append(f"request id {r.id!r} is used in both {owner_of[r.id]} and {b.path.name}")
            owner_of[r.id] = b.path.name
    if problems:
        raise ManifestError(problems)
    return batches


def find_request(paths: RepoPaths, style: Style, request_id: str) -> tuple[Batch, Request]:
    """Locate a request id in any manifest under ``art/requests``."""
    for batch in load_all(paths, style, check_references=False):
        for req in batch.requests:
            if req.id == request_id:
                return batch, req
    raise ManifestError([f"no manifest under {paths.rel(paths.requests_dir)} has request {request_id!r}"])
