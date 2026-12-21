"""Shipping: copy approved, cleared images into ``game/assets/generated/`` with sidecars.

Plates, matte strips and UI illustrations are copied unchanged, decals are baked to luminance, and
texture masters become a tileable albedo + normal + ORM set. Before anything is written the master's
bytes are checked against the reviewed sha256, and rule R5 (a logged human pass) is enforced.

Rule R1: nothing reaches ``game/assets/generated/`` except through ``promote`` or ``texture``;
``audit.py`` enforces it. Every shipped file gets

- its own provenance sidecar ``<file>.prov.json`` (role ``shipped``, pointing at its master), and
- a partial Godot ``<file>.import`` with explicit compression settings for its role.

The master sidecar in ``art/`` records every shipped copy in ``ship.shipped_as``.
"""

from __future__ import annotations

import copy
import io
import logging
import shutil
import sys
from collections.abc import Mapping, Sequence
from pathlib import Path
from types import ModuleType
from typing import Any

import numpy as np
import yaml
from PIL import Image

from .godot_import import ROLES, role_for_file, write_import
from .paths import TOOL_DIR, RepoPaths
from .provenance import (
    BAKE_STEP,
    COMPOSE_STEP,
    TEXTURE_STEP,
    file_sha256,
    find_sidecar,
    image_info,
    image_of,
    lfs_pointer_oid,
    now_utc,
    read_sidecar,
    sha256_bytes,
    ship_blockers,
    shipped_sidecar_path,
    write_sidecar,
)
from .review import register_derived
from .uses import USES

log = logging.getLogger("imagegen.promote")

PLATE_USES = ("poster_plate", "paper", "badge", "sign_plate", "ui_illustration")


class PromoteError(RuntimeError):
    """An asset may not ship, or the destination is wrong."""


def _post() -> ModuleType:
    if str(TOOL_DIR) not in sys.path:
        sys.path.insert(0, str(TOOL_DIR))
    import post  # tools/imagegen/post.py

    return post


def _cleared(paths: RepoPaths, aid: str, pending_step: str | None = None) -> tuple[Path, dict[str, Any]]:
    """Sidecar of an asset that may ship, with its image verified against the reviewed hash.

    ``pending_step`` is the transformation the caller is about to apply (``texture_set``,
    ``bake_luminance``); it counts as the logged pass that rule R5 asks for.
    """
    sp = find_sidecar(paths, aid)
    side = read_sidecar(sp)
    blockers = ship_blockers(side, pending_step=pending_step)
    if blockers:
        raise PromoteError(f"{aid} may not ship:\n  - " + "\n  - ".join(blockers))
    source = image_of(sp, side)
    if not source.is_file():
        raise PromoteError(f"{paths.rel(source)} is missing")
    if file_sha256(source) != side["sha256"]:
        raise PromoteError(f"{paths.rel(source)} no longer matches its sidecar hash; it was changed after review "
                           "(register edits with `imagegen.py human-edit --file`)")
    if lfs_pointer_oid(source):
        raise PromoteError(f"{paths.rel(source)} is a Git LFS pointer; run `git lfs pull` first")
    return sp, side


def _dest(paths: RepoPaths, dest: str | Path, replace: bool) -> Path:
    target = Path(dest)
    target = (target if target.is_absolute() else paths.root / target).resolve()
    if not paths.is_under(target, paths.ship_root) or target == paths.ship_root.resolve():
        raise PromoteError(f"destination must be a file under {paths.rel(paths.ship_root)}/ (got {dest})")
    if target.exists() and not replace:
        raise PromoteError(f"{paths.rel(target)} exists; pass --replace to overwrite it")
    return target


def _ship(paths: RepoPaths, sp: Path, side: dict[str, Any], targets: Sequence[tuple[Path, str]],
          step: Mapping[str, Any] | None = None, normal_res: str | None = None) -> None:
    master_image = image_of(sp, side)
    date = now_utc()
    if step:
        side["post"].append({**step, "date": date, "outputs": [paths.rel(t) for t, _ in targets]})
    for target, role in targets:
        data = target.read_bytes()
        w, h, alpha, _fmt = image_info(data)
        shipped = copy.deepcopy(side)
        shipped.update({
            "role": "shipped", "file": target.name, "sha256": sha256_bytes(data), "bytes": len(data),
            "width": w, "height": h, "has_alpha": alpha, "import_role": role,
            "derived_from": [side["asset_id"]],
            "master": {"asset_id": side["asset_id"], "path": paths.rel(master_image), "sha256": side["sha256"]},
        })
        shipped["ship"] = {**side["ship"], "clearance": "cleared", "shipped_as": []}
        write_sidecar(shipped_sidecar_path(target), shipped)
        write_import(target, role, normal_res_path=normal_res if role == "orm" else None)
        side["ship"]["shipped_as"] = [e for e in side["ship"]["shipped_as"] if e["path"] != paths.rel(target)]
        side["ship"]["shipped_as"].append({"path": paths.rel(target), "sha256": shipped["sha256"], "role": role, "date": date})
    side["ship"]["clearance"] = "cleared"
    write_sidecar(sp, side)


def promote(paths: RepoPaths, aid: str, dest: str | Path, *, role: str | None = None,
            replace: bool = False) -> list[Path]:
    """Ship an approved image: plates, matte strips and UI illustrations are copied unchanged; decals are
    baked to luminance with their alpha kept.

    Grime is never a registered object, and a ``Decal`` is blended after the surface shader, so a
    coloured decal would show colour on a monochrome wall whatever the selective-colour effect does
    (research 3.2: "ship them baked to luminance").
    """
    sp = find_sidecar(paths, aid)
    use = read_sidecar(sp)["request"]["use"]
    role = role or USES[use].import_role
    if role not in ROLES:
        raise PromoteError(f"no import role for use {use!r}; pass --role ({', '.join(ROLES)})")
    bake = use == "decal" or role == "decal"
    sp, side = _cleared(paths, aid, pending_step=BAKE_STEP if bake else None)
    source = image_of(sp, side)
    target = _dest(paths, dest, replace)
    if bake and target.suffix.lower() != ".png":
        raise PromoteError("decals are baked to luminance and written as PNG; give a .png destination")
    if not bake and target.suffix.lower() != source.suffix.lower():
        raise PromoteError(f"destination must keep the extension {source.suffix} (the bytes are copied unchanged)")
    target.parent.mkdir(parents=True, exist_ok=True)
    step: dict[str, Any] | None = None
    if bake:
        with Image.open(source) as im:
            rgba = np.asarray(im.convert("RGBA"))
        Image.fromarray(_post().bake_luminance(rgba)).save(target, optimize=True)
        step = {"step": BAKE_STEP, "tool": "tools/imagegen/post.py", "params": {"weights": "Rec. 709", "alpha": "kept"}}
    else:
        shutil.copyfile(source, target)
    _ship(paths, sp, side, [(target, role_for_file(target.name, role))], step)
    log.info("shipped %s", paths.rel(target))
    return [target]


def texture(paths: RepoPaths, aid: str, dest_stem: str | Path, *, size: int = 2048, mono: bool = False,
            metallic: float = 0.0, replace: bool = False) -> list[Path]:
    """Ship a tileable albedo + normal + ORM set derived from an approved texture master."""
    sp, side = _cleared(paths, aid, pending_step=TEXTURE_STEP)
    if side["request"]["use"] != "texture":
        raise PromoteError(f"{aid} is a {side['request']['use']!r}; `texture` needs a texture master")
    if size not in (512, 1024, 2048):
        raise PromoteError("size must be 512, 1024 or 2048")
    stem = _dest(paths, Path(str(dest_stem) + "_albedo.png"), replace)
    stem = stem.with_name(stem.name[: -len("_albedo.png")])
    for suffix in ("_normal.png", "_orm.png"):
        _dest(paths, stem.with_name(stem.name + suffix), replace)
    outputs = _post().texture_set(image_of(sp, side), stem, size, metallic=metallic, mono=mono)
    normal_res = paths.res_path(outputs["normal"])
    step = {"step": TEXTURE_STEP, "tool": "tools/imagegen/post.py",
            "params": {"size": size, "mono": mono, "metallic": metallic}}
    _ship(paths, sp, side, [(outputs[k], k) for k in ("albedo", "normal", "orm")], step, normal_res)
    return [outputs[k] for k in ("albedo", "normal", "orm")]


def compose(paths: RepoPaths, aid: str, layers_file: Path, *, font: Path | None = None,
            font_dirs: Sequence[Path] = (), tag: str = "ko") -> Path:
    """Typeset text onto an approved text-free plate. The result is queued for review as a derived asset."""
    sp = find_sidecar(paths, aid)
    side = read_sidecar(sp)
    if side["review"]["status"] != "approved":
        raise PromoteError(f"{aid} is not approved")
    if side["request"]["use"] not in PLATE_USES:
        raise PromoteError(f"compose works on plates ({', '.join(PLATE_USES)}), not {side['request']['use']!r}")
    raw = yaml.safe_load(layers_file.read_text(encoding="utf-8"))
    layers = raw.get("layers", []) if isinstance(raw, dict) else raw
    if not isinstance(layers, list) or not layers:
        raise PromoteError(f"{layers_file}: expected a non-empty list of layers")
    post = _post()
    dirs = paths.font_dirs(list(font_dirs))
    with Image.open(image_of(sp, side)) as plate:
        out = post.compose_text(plate, layers, dirs, default_font=font)
    buf = io.BytesIO()
    out.save(buf, format="PNG", optimize=True)
    fonts = sorted({post.find_font(layer.get("font") or font, dirs) for layer in layers}, key=str)
    step = {
        "step": COMPOSE_STEP, "tool": "tools/imagegen/post.py", "date": now_utc(),
        "params": {"layers": paths.rel(layers_file) if paths.is_under(layers_file, paths.root) else layers_file.as_posix(), "layers_sha256": file_sha256(layers_file),
                   "fonts": [{"file": f.name, "sha256": file_sha256(f)} for f in fonts]},
    }
    return register_derived(paths, sp, side, buf.getvalue(), tag=tag, post_step=step, typeset_text=True)
