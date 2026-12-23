"""glTF JSON patching (no Blender), docs/tech/research/assets.md 4.6 and its verification.

Poly Haven glTFs need three fixes before Godot imports them:

1. occlusionTexture: absent in every probed file although the `_arm` texture carries AO in R. We point the occlusion
   slot at the same texture. Only done when that texture's image is an ARM/ORM map (name test), because in other
   exporters the red channel of a metallic-roughness texture is often unused (black) and would darken everything.
2. doubleSided: true on almost every material, which makes Godot disable back-face culling. We switch it off on
   OPAQUE materials, except names that are genuinely thin (leaves, paper, cloth, ...).
3. Glass: matched case-insensitively by material name. Imported glTF glass is plain alpha, and transmission-only
   glass (no alphaMode) imports fully opaque. We tag the material with `extras.dot_material = "glass"` so a
   post-import script can swap in the project glass shader, and make opaque glass BLEND with alpha <= 0.25 so the
   fallback import is not a solid slab.

It can also rename the buffer and remap image URIs (used when a texture is resized and renamed).
"""

from __future__ import annotations

import json
import re
from collections.abc import Mapping
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

PATCH_VERSION = "dot-gltf-patch/1"
KEEP_DOUBLE_SIDED = ("leaf", "leaves", "foliage", "paper", "cloth", "fabric", "flame", "cable", "hair", "card",
                     "decal", "label", "sticker", "notepad", "postcard")
GLASS_WORDS = ("glass",)
ARM_IMAGE = re.compile(r"(^|[_\-.])(arm|orm)([_\-.]|$)", re.IGNORECASE)
GLASS_FALLBACK_ALPHA = 0.25


@dataclass
class PatchReport:
    ao_added: list[str] = field(default_factory=list)
    single_sided: list[str] = field(default_factory=list)
    kept_double_sided: list[str] = field(default_factory=list)
    glass: list[str] = field(default_factory=list)
    glass_made_transparent: list[str] = field(default_factory=list)
    uris_remapped: dict[str, str] = field(default_factory=dict)

    def summary(self) -> str:
        return (f"ao+{len(self.ao_added)} single-sided {len(self.single_sided)} "
                f"double-sided kept {len(self.kept_double_sided)} glass {len(self.glass)}")


def _image_uri_of_texture(doc: Mapping[str, Any], texture_index: int) -> str:
    try:
        tex = doc["textures"][texture_index]
        source = tex.get("source")
        if source is None:
            return ""
        return str(doc["images"][source].get("uri", "") or doc["images"][source].get("name", ""))
    except (KeyError, IndexError, TypeError):
        return ""


def has_word(name: str, words: tuple[str, ...]) -> bool:
    """Whole-word, case-insensitive match that also splits camelCase (`SchoolChair_01` has no word `hair`,
    `cardboard_box` has no word `card`, `office_notepads` has `notepad` + plural s)."""
    spaced = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", name).lower()
    tokens = re.split(r"[^a-z]+", spaced)
    return any(tok == w or tok == w + "s" for tok in tokens for w in words)


def is_glass(name: str) -> bool:
    return has_word(name, GLASS_WORDS)


def patch_document(doc: dict[str, Any], *, uri_map: Mapping[str, str] | None = None,
                   buffer_uri: str | None = None, add_ao: bool = True) -> PatchReport:
    """Patch a parsed glTF document in place and report what changed."""
    report = PatchReport()
    for mat in doc.get("materials", []):
        name = str(mat.get("name", ""))
        pbr = mat.get("pbrMetallicRoughness", {})
        mr = pbr.get("metallicRoughnessTexture")
        if add_ao and mr and "occlusionTexture" not in mat:
            uri = _image_uri_of_texture(doc, mr.get("index", -1))
            if ARM_IMAGE.search(Path(uri).stem if uri else ""):
                occ: dict[str, Any] = {"index": mr["index"]}
                if "texCoord" in mr:
                    occ["texCoord"] = mr["texCoord"]
                mat["occlusionTexture"] = occ
                report.ao_added.append(name)
        glass = is_glass(name)
        alpha_mode = mat.get("alphaMode", "OPAQUE")
        if glass:
            extras = mat.setdefault("extras", {})
            extras["dot_material"] = "glass"
            report.glass.append(name)
            if alpha_mode == "OPAQUE":
                mat["alphaMode"] = "BLEND"
                factor = list(pbr.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0]))
                factor[3] = min(float(factor[3]), GLASS_FALLBACK_ALPHA)
                pbr["baseColorFactor"] = factor
                mat["pbrMetallicRoughness"] = pbr
                report.glass_made_transparent.append(name)
        elif alpha_mode == "OPAQUE" and mat.get("doubleSided", False):
            if has_word(name, KEEP_DOUBLE_SIDED):
                report.kept_double_sided.append(name)
            else:
                mat["doubleSided"] = False
                report.single_sided.append(name)
    if uri_map:
        for img in doc.get("images", []):
            uri = img.get("uri")
            if uri in uri_map:
                img["uri"] = uri_map[uri]
                report.uris_remapped[uri] = uri_map[uri]
    if buffer_uri is not None:
        buffers = doc.get("buffers", [])
        if len(buffers) != 1:
            raise ValueError(f"expected exactly one buffer to rename, found {len(buffers)}")
        buffers[0]["uri"] = buffer_uri
    asset = doc.setdefault("asset", {})
    asset.setdefault("extras", {})["dot_patched"] = PATCH_VERSION
    return report


def image_uris(doc: Mapping[str, Any]) -> list[str]:
    return [str(img["uri"]) for img in doc.get("images", []) if "uri" in img]


def load(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def save(doc: Mapping[str, Any], path: Path) -> None:
    """Write indented JSON so patches stay reviewable in diffs."""
    path.write_text(json.dumps(doc, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
