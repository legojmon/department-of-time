"""Godot 4.8 texture ``.import`` sidecars for promoted files.

In a headless import Godot's "Detect 3D" never fires, so textures would stay Lossless without
mipmaps and normal maps would not be detected (``docs/tech/research/assets.md`` 4.5, verified).
Promotion therefore writes a partial ``.import`` (``[remap]`` plus the ``[params]`` that matter);
Godot accepts it and fills in the rest, including the ``uid`` (assets.md 4.4, verified).

Enum values checked in the 4.8 binary (imagegen.md L4): ``compress/mode`` 0 Lossless, 1 Lossy,
2 VRAM Compressed, 3 VRAM Uncompressed, 4 Basis Universal; ``compress/normal_map`` 0 Detect,
1 Enable, 2 Disabled; ``roughness/mode`` 0 Detect, 1 Disabled, 2 Red, 3 Green, ...
"""

from __future__ import annotations

from collections.abc import Mapping
from pathlib import Path

ParamValue = int | float | bool | str

_VRAM_3D: dict[str, ParamValue] = {
    "compress/mode": 2,
    "compress/normal_map": 2,
    "mipmaps/generate": True,
    "detect_3d/compress_to": 0,
}

ROLE_PARAMS: Mapping[str, Mapping[str, ParamValue]] = {
    "albedo": _VRAM_3D,
    "normal": {**_VRAM_3D, "compress/normal_map": 1},
    "orm": {**_VRAM_3D, "roughness/mode": 3},  # roughness lives in G; src_normal is added per file
    "decal": {**_VRAM_3D, "process/fix_alpha_border": True},
    "plate": _VRAM_3D,
    "matte": _VRAM_3D,
    "ui": {"compress/mode": 0, "mipmaps/generate": False, "detect_3d/compress_to": 0},
}
ROLES: tuple[str, ...] = tuple(ROLE_PARAMS)


def _fmt(value: ParamValue) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, str):
        return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'
    return str(value)


def render_import(role: str, *, normal_res_path: str | None = None) -> str:
    if role not in ROLE_PARAMS:
        raise ValueError(f"unknown import role {role!r}; one of {ROLES}")
    params = dict(ROLE_PARAMS[role])
    if role == "orm" and normal_res_path:
        params["roughness/src_normal"] = normal_res_path
    lines = ["[remap]", "", 'importer="texture"', 'type="CompressedTexture2D"', "", "[params]", ""]
    lines += [f"{k}={_fmt(v)}" for k, v in params.items()]
    return "\n".join(lines) + "\n"


def write_import(image: Path, role: str, *, normal_res_path: str | None = None) -> Path:
    target = image.with_name(image.name + ".import")
    target.write_text(render_import(role, normal_res_path=normal_res_path), encoding="utf-8", newline="\n")
    return target


def role_for_file(name: str, default: str) -> str:
    """Texture-set files are named ``<stem>_albedo|_normal|_orm.png``; everything else uses ``default``."""
    stem = name.rsplit(".", 1)[0]
    for suffix in ("albedo", "normal", "orm"):
        if stem.endswith("_" + suffix):
            return suffix
    return default
