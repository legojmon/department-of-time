"""Godot .import sidecars, written before the first import.

Why (docs/tech/research/assets.md 4.5, verified): in `--headless --import` Godot's "Detect 3D" never runs, so a
texture without a sidecar imports Lossless without mipmaps and a normal map is not detected. A partial sidecar
(importer + the params we care about) is accepted; Godot completes it and adds a `uid`.

Presets by role, exactly as verified in Godot 4.8 (resulting GPU format in brackets):
    albedo / emission / orm   VRAM compressed, mipmaps, normal map off            [DXT1 / BC1]
    normal                    VRAM compressed, mipmaps, normal map on             [RGTC_RG / BC5]
    roughness / ao / metallic / opacity   as orm                                  [DXT1 / BC1]
    hdri                      VRAM compressed, high quality, mipmaps              [BPTC_RGBFU / BC6H]

Godot 4 has no per-texture sRGB flag: linear vs sRGB is decided by the material hint (ORMMaterial3D and our shaders
read ORM as linear). Data maps keep the default "sRGB friendly" channel packing so they stay BC1 as verified. The
"Optimized" packing is deliberately not used: it turns a red-only map into RGTC_R, which samples G and B as zero,
and Poly Haven glTFs read roughness from the G channel of standalone `_rough` maps.

Re-running the pipeline must not churn committed sidecars: `merge_sidecar` keeps an existing file untouched when
importer and our params already match, and preserves its `uid` when it must rewrite it.
"""

from __future__ import annotations

import re
from collections.abc import Mapping
from typing import Any

TEXTURE_BASE: dict[str, str] = {
    "compress/mode": "2",
    "mipmaps/generate": "true",
    "compress/normal_map": "2",
    "detect_3d/compress_to": "0",
}

PRESETS: dict[str, dict[str, str]] = {
    "color": dict(TEXTURE_BASE),
    "orm": dict(TEXTURE_BASE),
    "mask": dict(TEXTURE_BASE),
    "normal": {**TEXTURE_BASE, "compress/normal_map": "1"},
    "hdri": {"compress/mode": "2", "compress/high_quality": "true", "mipmaps/generate": "true",
             "detect_3d/compress_to": "0"},
}

ROLE_PRESET: dict[str, str] = {
    "albedo": "color",
    "emission": "color",
    "orm": "orm",
    "normal": "normal",
    "roughness": "mask",
    "ao": "mask",
    "metallic": "mask",
    "opacity": "mask",
    "hdri": "hdri",
}

LIGHT_BAKING = {"disabled": 0, "static": 1, "static_lightmaps": 2, "dynamic": 3}

SCENE_DEFAULTS: dict[str, Any] = {
    "ensure_tangents": True,
    "generate_lods": True,
    "create_shadow_meshes": True,
    "light_baking": "static_lightmaps",
    "lightmap_texel_size": 0.05,
}

_SCENE_KEY = {
    "ensure_tangents": "meshes/ensure_tangents",
    "generate_lods": "meshes/generate_lods",
    "create_shadow_meshes": "meshes/create_shadow_meshes",
    "light_baking": "meshes/light_baking",
    "lightmap_texel_size": "meshes/lightmap_texel_size",
    "import_animation": "animation/import",
    "animation_fps": "animation/fps",
}


def subresources_for_loops(names: list[str]) -> str:
    """Godot `_subresources` value that imports the named animations with linear looping."""
    inner = ", ".join(f'"{n}": {{"settings/loop_mode": 1}}' for n in sorted(names))
    return '{"animations": {' + inner + "}}"


def _godot_value(value: Any) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, float):
        return repr(value)
    return str(value)


def texture_params(role: str) -> dict[str, str]:
    """Import params for a texture role; raises KeyError for an unknown role."""
    return dict(PRESETS[ROLE_PRESET[role]])


def scene_params(overrides: Mapping[str, Any] | None = None) -> dict[str, str]:
    """Scene importer params from SCENE_DEFAULTS plus manifest `import:` overrides."""
    merged = dict(SCENE_DEFAULTS)
    merged.update(overrides or {})
    out: dict[str, str] = {}
    loops = merged.pop("loop_animations", None)
    for key, value in merged.items():
        if key == "light_baking":
            value = LIGHT_BAKING[value]
        out[_SCENE_KEY[key]] = _godot_value(value)
    if loops:
        out["_subresources"] = subresources_for_loops(list(loops))
    return out


def render(importer: str, resource_type: str, params: Mapping[str, str], uid: str | None = None,
           importer_version: int | None = None) -> str:
    """Render a partial sidecar in Godot's format (LF line endings)."""
    lines = ["[remap]", "", f'importer="{importer}"']
    if importer_version is not None:
        lines.append(f"importer_version={importer_version}")
    lines.append(f'type="{resource_type}"')
    if uid:
        lines.append(f'uid="{uid}"')
    lines += ["", "[params]", ""]
    lines += [f"{k}={v}" for k, v in sorted(params.items())]
    return "\n".join(lines) + "\n"


def texture_sidecar(role: str, uid: str | None = None) -> str:
    return render("texture", "CompressedTexture2D", texture_params(role), uid)


def scene_sidecar(overrides: Mapping[str, Any] | None = None, uid: str | None = None) -> str:
    return render("scene", "PackedScene", scene_params(overrides), uid, importer_version=1)


def _balance(text: str) -> int:
    depth = 0
    in_str = False
    escaped = False
    for ch in text:
        if in_str:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_str = False
        elif ch == '"':
            in_str = True
        elif ch in "{[(":
            depth += 1
        elif ch in "}])":
            depth -= 1
    return depth


def parse(text: str) -> dict[str, dict[str, str]]:
    """Parse a Godot .import / config-style file into {section: {key: raw value}} (multi-line values joined)."""
    sections: dict[str, dict[str, str]] = {}
    current: dict[str, str] | None = None
    key: str | None = None
    buf: list[str] = []
    depth = 0
    for line in text.splitlines():
        if key is not None:
            buf.append(line)
            depth += _balance(line)
            if depth <= 0:
                assert current is not None
                current[key] = "\n".join(buf)
                key, buf, depth = None, [], 0
            continue
        stripped = line.strip()
        if not stripped or stripped.startswith(";"):
            continue
        m = re.match(r"^\[([^\]]+)\]$", stripped)
        if m:
            current = sections.setdefault(m.group(1), {})
            continue
        if "=" in line and current is not None:
            k, v = line.split("=", 1)
            depth = _balance(v)
            if depth > 0:
                key, buf = k.strip(), [v]
            else:
                current[k.strip()] = v.strip()
    if key is not None and current is not None:
        current[key] = "\n".join(buf)
    return sections


def _unquote(value: str) -> str:
    value = value.strip()
    return value[1:-1] if len(value) >= 2 and value[0] == value[-1] == '"' else value


def matches(existing_text: str, desired_text: str) -> bool:
    """True when the existing sidecar already has the desired importer and every desired param value."""
    have = parse(existing_text)
    want = parse(desired_text)
    if _unquote(have.get("remap", {}).get("importer", "")) != _unquote(want["remap"]["importer"]):
        return False
    have_params = have.get("params", {})
    for k, v in want.get("params", {}).items():
        if k.startswith("_"):
            # Godot expands sub-resource dictionaries on import; require every name we set to be present.
            names = re.findall(r'"([^"]+)": \{"settings/', v)
            if k not in have_params or not all(f'"{n}"' in have_params[k] for n in names) or \
                    (names and "loop_mode" not in have_params[k]):
                return False
        elif have_params.get(k, "").strip() != v.strip():
            return False
    return True


def existing_uid(text: str) -> str | None:
    uid = parse(text).get("remap", {}).get("uid")
    return _unquote(uid) if uid else None


def merge_sidecar(existing_text: str | None, importer: str, resource_type: str, params: Mapping[str, str],
                  importer_version: int | None = None) -> str | None:
    """Return the text to write, or None when the existing sidecar already satisfies our params."""
    desired = render(importer, resource_type, params, importer_version=importer_version)
    if existing_text is not None and matches(existing_text, desired):
        return None
    uid = existing_uid(existing_text) if existing_text else None
    return render(importer, resource_type, params, uid=uid, importer_version=importer_version)
