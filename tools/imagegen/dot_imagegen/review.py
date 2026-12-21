"""Review workflow: the ``art/review/`` queue, approve, reject, human edits, derived assets.

- New images wait in ``art/review/`` with ``review.status = pending``.
- ``approve`` records the reviewer and checklist and moves image and sidecar to the request's
  ``out_dir`` (committed; images go to Git LFS).
- ``reject`` moves the sidecar to ``<out_dir>/rejected/`` (kept as the record of what was tried)
  and the image to ``art/review/rejected/`` (git-ignored; empty it by hand when you like).
- ``human_edit`` logs a person's pass (rule R5) and can register an edited file as a derived asset,
  so the provider's bytes stay untouched (R9).
"""

from __future__ import annotations

import copy
import logging
import re
import shutil
from collections.abc import Iterable, Mapping
from pathlib import Path
from typing import Any

from . import SIDECAR_SUFFIX
from .paths import RepoPaths
from .provenance import (
    CHECKLIST,
    file_sha256,
    find_sidecar,
    image_info,
    now_utc,
    read_sidecar,
    sha256_bytes,
    write_sidecar,
)

log = logging.getLogger("imagegen.review")


class ReviewError(RuntimeError):
    """A review action is not possible in the asset's current state."""


def list_queue(paths: RepoPaths) -> list[tuple[Path, dict[str, Any]]]:
    if not paths.review_dir.exists():
        return []
    return [(p, read_sidecar(p)) for p in sorted(paths.review_dir.glob(f"*{SIDECAR_SUFFIX}"))]


def _locate_image(paths: RepoPaths, sidecar_path: Path, side: Mapping[str, Any]) -> Path:
    for folder in (sidecar_path.parent, paths.review_rejected_dir):
        candidate = folder / str(side["file"])
        if candidate.is_file():
            return candidate
    raise ReviewError(f"image {side['file']} for {side['asset_id']} not found (looked next to the sidecar "
                      f"and in {paths.rel(paths.review_rejected_dir)})")


def _move(src: Path, dst: Path) -> Path:
    if src.resolve() == dst.resolve():
        return dst
    if dst.exists():
        raise ReviewError(f"{dst} already exists")
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(str(src), str(dst))
    return dst


def _history(side: dict[str, Any]) -> None:
    rev = side["review"]
    if rev.get("status") != "pending" or rev.get("by"):
        rev.setdefault("history", []).append(
            {k: rev.get(k) for k in ("status", "by", "date", "notes")} | {"checklist": dict(rev.get("checklist", {}))})


def approve(
    paths: RepoPaths,
    aid: str,
    *,
    by: str,
    checks: Iterable[str] = (),
    all_checks: bool = False,
    note: str = "",
    terms_note: str | None = None,
) -> Path:
    """Approve an asset. Returns the sidecar's new path."""
    if not by.strip():
        raise ReviewError("--by is required")
    checks = list(checks)
    unknown = set(checks) - set(CHECKLIST)
    if unknown:
        raise ReviewError(f"unknown checklist items {sorted(unknown)}; known: {', '.join(CHECKLIST)}")
    sp = find_sidecar(paths, aid)
    side = read_sidecar(sp)
    if side["ship"].get("clearance") == "cleared":
        raise ReviewError(f"{aid} has already shipped; its review can no longer change")
    image = _locate_image(paths, sp, side)
    if file_sha256(image) != side["sha256"]:
        raise ReviewError(f"{paths.rel(image)} no longer matches the sha256 in its sidecar: the bytes under review "
                          "are not the ones recorded. Provider bytes stay untouched (R9); register an edited file "
                          "with `imagegen.py human-edit --file` instead")
    _history(side)
    ticked = set(CHECKLIST) if all_checks else set(checks)
    side["review"].update({"status": "approved", "by": by, "date": now_utc(),
                           "checklist": {c: c in ticked for c in CHECKLIST}, "notes": note})
    lic = side["license"]
    lic["contains_generated_text"] = False if "no_baked_text" in ticked else None
    if "no_real_person_logo_or_ip" in ticked:
        lic["contains_real_person"] = False
        lic["contains_third_party_ip"] = False
    if terms_note:
        lic["terms_reviewed"] = True
        lic["terms_note"] = terms_note
    out_dir = paths.abs(side["request"]["out_dir"])
    new_image = _move(image, out_dir / image.name)
    new_sp = out_dir / sp.name
    write_sidecar(new_sp, side)
    if sp.resolve() != new_sp.resolve():
        sp.unlink()
    log.info("approved %s -> %s", aid, paths.rel(new_image))
    return new_sp


def reject(paths: RepoPaths, aid: str, *, by: str, note: str) -> Path:
    """Reject an asset. Returns the sidecar's new path."""
    if not by.strip() or not note.strip():
        raise ReviewError("--by and --note are required to reject")
    sp = find_sidecar(paths, aid)
    side = read_sidecar(sp)
    if side["ship"].get("clearance") == "cleared":
        raise ReviewError(f"{aid} has shipped; remove the shipped files before rejecting it")
    image = _locate_image(paths, sp, side)
    _history(side)
    side["review"].update({"status": "rejected", "by": by, "date": now_utc(), "notes": note})
    _move(image, paths.review_rejected_dir / image.name)
    new_sp = paths.abs(side["request"]["out_dir"]) / "rejected" / sp.name
    write_sidecar(new_sp, side)
    if sp.resolve() != new_sp.resolve():
        sp.unlink()
    log.info("rejected %s", aid)
    return new_sp


def _next_tag(paths: RepoPaths, aid: str, prefix: str) -> str:
    pattern = re.compile(rf"^{re.escape(aid)}\.{prefix}(\d+){re.escape(SIDECAR_SUFFIX)}$")
    used = [int(m[1]) for p in paths.art.rglob(f"{aid}.{prefix}*{SIDECAR_SUFFIX}") if (m := pattern.match(p.name))]
    return f"{prefix}{max(used, default=0) + 1}"


def register_derived(
    paths: RepoPaths,
    master_sp: Path,
    master: Mapping[str, Any],
    data: bytes,
    *,
    tag: str,
    post_step: Mapping[str, Any] | None = None,
    human_edit: Mapping[str, Any] | None = None,
    typeset_text: bool = False,
) -> Path:
    """Queue a file derived from an approved master (an edit or a typeset composite)."""
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", tag):
        raise ReviewError(f"tag must be lower-case kebab-case, got {tag!r}")
    if master["review"]["status"] != "approved":
        raise ReviewError(f"{master['asset_id']} is not approved; derive only from approved masters")
    aid = f"{master['asset_id']}.{tag}"
    w, h, alpha, fmt = image_info(data)
    image = paths.review_dir / f"{aid}.{'jpg' if fmt == 'jpeg' else fmt}"
    if (paths.review_dir / f"{aid}{SIDECAR_SUFFIX}").exists() or any(paths.art.rglob(f"{aid}{SIDECAR_SUFFIX}")):
        raise ReviewError(f"{aid} already exists")
    side = copy.deepcopy(dict(master))
    side.update({"role": "derived", "asset_id": aid, "file": image.name, "sha256": sha256_bytes(data),
                 "bytes": len(data), "width": w, "height": h, "has_alpha": alpha, "created_utc": now_utc(),
                 "derived_from": [master["asset_id"]], "master": {
                     "asset_id": master["asset_id"], "path": paths.rel(master_sp.with_name(master["file"])),
                     "sha256": master["sha256"]}})
    side["post"] = list(master.get("post", [])) + ([dict(post_step)] if post_step else [])
    side["human_edits"] = list(master.get("human_edits", [])) + ([dict(human_edit)] if human_edit else [])
    side["review"] = {"status": "pending", "by": None, "date": None, "checklist": {}, "notes": "", "history": []}
    side["ship"] = {**master["ship"], "clearance": "not-cleared", "shipped_as": []}
    if human_edit and side["license"]["status"] == "ai-generated":
        side["license"]["status"] = "ai-generated+human-edited"
    if typeset_text:
        side["license"]["typeset_text"] = True
    paths.review_dir.mkdir(parents=True, exist_ok=True)
    image.write_bytes(data)
    write_sidecar(paths.review_dir / f"{aid}{SIDECAR_SUFFIX}", side)
    log.info("queued derived %s", paths.rel(image))
    return image


def human_edit(
    paths: RepoPaths,
    aid: str,
    *,
    by: str,
    what: str,
    tool: str = "",
    file: Path | None = None,
) -> Path:
    """Log a human pass on an asset. With ``file``, queue the edited file as a derived asset."""
    if not by.strip() or not what.strip():
        raise ReviewError("--by and --what are required")
    sp = find_sidecar(paths, aid)
    side = read_sidecar(sp)
    entry = {"who": by, "what": what, "tool": tool or None, "date": now_utc()}
    if file is not None:
        return register_derived(paths, sp, side, file.read_bytes(), tag=_next_tag(paths, aid, "e"), human_edit=entry)
    if side["ship"].get("clearance") == "cleared":
        raise ReviewError(f"{aid} has shipped; register the edited file with --file instead")
    side["human_edits"].append(entry)
    if side["license"]["status"] == "ai-generated":
        side["license"]["status"] = "ai-generated+human-edited"
    write_sidecar(sp, side)
    return sp
