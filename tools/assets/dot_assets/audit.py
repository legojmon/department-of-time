"""Offline audit of game/assets against the manifest and the lock (no cache, no network).

docs/tech/research/assets.md 4.1 and risks 1 and 4: every third-party file under game/assets must be traceable to a
lock entry, only allow-listed licences may ship, and no texture may silently import lossless or with an undetected
normal map. The audit reads only text files and file names, so it also runs on a checkout made with
GIT_LFS_SKIP_SMUDGE=1 (CI).

Checks:
    lock       every manifest entry is locked with the current manifest digest, every lock licence is allow-listed,
               every locked file has a pinned sha256
    layout     game/assets holds only the kind folders, `_review/`, `generated/`, CREDITS.md and .gitattributes;
               every folder under a kind folder is a manifest target; `_review/` carries a .gdignore
    files      each target holds exactly what the pipeline writes (asset.json, the textures it declares, the
               scene/buffer/material/HDRI file, their sidecars) plus Godot companions of existing files
    metadata   asset.json names the entry, its source and an allow-listed licence that matches the lock
    sidecars   every expected .import exists and carries the pipeline's params for the file's role
    glTF       a scene references only declared textures and the `<id>.bin` buffer
    credits    CREDITS.md and licenses/provenance.json equal what the manifest and lock generate
"""

from __future__ import annotations

import json
from pathlib import Path, PurePosixPath
from typing import Any

from . import credits, sidecars
from .lock import Lock, check_against_manifest
from .manifest import KINDS, LICENSE_ALLOW, TEXTURE_ROLES, AssetEntry, Manifest
from .pipeline import GODOT_COMPANIONS, SidecarSpec, scene_sidecar_spec, texture_sidecar_spec

# Entries allowed directly under game/assets besides the kind folders.
TOP_LEVEL_EXTRAS = {"_review", "generated", "CREDITS.md", ".gitattributes"}


def _sidecar_problem(path: Path, spec: SidecarSpec) -> str | None:
    if not path.exists():
        return "missing"
    desired = sidecars.render(spec.importer, spec.resource_type, spec.params, importer_version=spec.importer_version)
    if not sidecars.matches(path.read_text(encoding="utf-8"), desired):
        return "params differ from the pipeline preset"
    return None


def _expected_files(entry: AssetEntry, info: dict[str, Any], problems: list[str]) -> dict[str, SidecarSpec | None]:
    """Files the pipeline writes for this entry -> the sidecar spec of each (None when it has no sidecar)."""
    wants_sidecars = "sidecars" in entry.process
    expected: dict[str, SidecarSpec | None] = {"asset.json": None}
    for rel, tex in sorted((info.get("textures") or {}).items()):
        role = tex.get("role") if isinstance(tex, dict) else None
        if role not in TEXTURE_ROLES:
            problems.append(f"{entry.id}: asset.json texture {rel} has unknown role {role!r}")
            continue
        expected[rel] = texture_sidecar_spec(role) if wants_sidecars else None
    if entry.kind in ("model", "character"):
        expected[f"{entry.id}.gltf"] = scene_sidecar_spec(entry) if "scene_sidecar" in entry.process else None
        expected[f"{entry.id}.bin"] = None
    elif entry.kind == "material" and "material_tres" in entry.process:
        expected[f"{entry.id}.tres"] = None
    elif entry.kind == "hdri":
        hdr = (info.get("hdri") or {}).get("file")
        if not hdr:
            problems.append(f"{entry.id}: asset.json has no hdri.file")
        else:
            expected[str(hdr)] = texture_sidecar_spec("hdri") if wants_sidecars else None
    return expected


def _audit_gltf(entry: AssetEntry, target: Path, textures: set[str], problems: list[str]) -> None:
    path = target / f"{entry.id}.gltf"
    if not path.exists():
        return
    try:
        doc = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as exc:
        problems.append(f"{entry.id}: {path.name} is not valid JSON ({exc})")
        return
    for img in doc.get("images", []):
        uri = img.get("uri")
        if uri is not None and uri not in textures:
            problems.append(f"{entry.id}: {path.name} references undeclared image {uri}")
    for buf in doc.get("buffers", []):
        if buf.get("uri") not in (None, f"{entry.id}.bin"):
            problems.append(f"{entry.id}: {path.name} references buffer {buf.get('uri')} instead of {entry.id}.bin")


def _audit_target(entry: AssetEntry, lock: Lock, game_assets: Path, problems: list[str]) -> None:
    target = game_assets / entry.target
    if not target.is_dir():
        problems.append(f"{entry.id}: {entry.target} is missing (run process.py --all)")
        return
    info_path = target / "asset.json"
    try:
        info = json.loads(info_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        problems.append(f"{entry.id}: cannot read asset.json ({exc})")
        return
    locked = lock.assets.get(entry.id)
    if info.get("id") != entry.id or info.get("kind") != entry.kind:
        problems.append(f"{entry.id}: asset.json describes {info.get('kind')} {info.get('id')!r}")
    if info.get("license") not in LICENSE_ALLOW:
        problems.append(f"{entry.id}: asset.json licence {info.get('license')!r} is not in {LICENSE_ALLOW}")
    if locked is not None and (info.get("license") != locked.license or info.get("source") != locked.source
                               or info.get("source_id") != locked.api_id or info.get("page") != locked.page):
        problems.append(f"{entry.id}: asset.json source/licence does not match the lock (run process.py --all)")

    expected = _expected_files(entry, info, problems)
    for rel, spec in expected.items():
        p = target / rel
        if rel != f"{entry.id}.bin" and not p.exists():
            problems.append(f"{entry.id}: {rel} is missing")
        if spec is not None:
            issue = _sidecar_problem(target / (rel + ".import"), spec)
            if issue:
                problems.append(f"{entry.id}: {rel}.import {issue}")
    allowed = set(expected) | {rel + ".import" for rel, spec in expected.items() if spec is not None}
    for p in sorted(target.rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(target).as_posix()
        if rel in allowed:
            continue
        base = next((rel[: -len(c)] for c in GODOT_COMPANIONS if rel.endswith(c)), None)
        if base is not None and base in expected and (target / base).exists():
            continue
        problems.append(f"{entry.id}: {rel} is not produced by the pipeline")
    if entry.kind in ("model", "character"):
        _audit_gltf(entry, target, set(info.get("textures") or {}), problems)


def audit(manifest: Manifest, lock: Lock, game_assets: Path, credits_path: Path, licenses_dir: Path) -> list[str]:
    """Return every problem found; an empty list means game/assets is exactly what the pipeline produces."""
    problems = check_against_manifest(lock, {e.id: e.fetch_digest() for e in manifest.assets})
    for asset_id, a in sorted(lock.assets.items()):
        if a.license not in LICENSE_ALLOW:
            problems.append(f"{asset_id}: lock licence {a.license!r} is not in {LICENSE_ALLOW}")
        unpinned = [f.path for f in a.files if not f.sha256]
        if unpinned:
            problems.append(f"{asset_id}: lock has no sha256 for {unpinned} (run fetch.py --sync)")

    if not game_assets.is_dir():
        return [*problems, f"{game_assets} does not exist"]
    kind_dirs = set(KINDS.values())
    for p in sorted(game_assets.iterdir()):
        if p.name not in kind_dirs | TOP_LEVEL_EXTRAS:
            problems.append(f"game/assets/{p.name} is not produced by the asset pipeline")
    review_dir = game_assets / "_review"
    if review_dir.is_dir() and not (review_dir / ".gdignore").exists():
        # Without it Godot imports the captures and an "all resources" export ships them in the game.
        problems.append("game/assets/_review has no .gdignore (Godot would import and export the review captures)")
    targets = {PurePosixPath(e.target) for e in manifest.assets}
    for kind_dir in sorted(kind_dirs):
        base = game_assets / kind_dir
        if not base.is_dir():
            continue
        for p in sorted(base.iterdir()):
            if PurePosixPath(kind_dir, p.name) not in targets:
                problems.append(f"game/assets/{kind_dir}/{p.name} is not a manifest target (process.py --all --prune)")
    for entry in manifest.assets:
        _audit_target(entry, lock, game_assets, problems)

    if not credits_path.exists() or credits_path.read_text(encoding="utf-8") != credits.render_credits(manifest, lock):
        problems.append(f"{credits_path.name} is stale (run process.py --credits)")
    prov = licenses_dir / "provenance.json"
    if not prov.exists() or prov.read_text(encoding="utf-8") != credits.provenance_text(manifest, lock):
        problems.append("licenses/provenance.json is stale (run process.py --credits)")
    return problems
