"""Texture steps that are cheaper outside Godot: downscaling by policy and ORM packing (Pillow + numpy).

Rules (docs/tech/research/assets.md sections 4.8 and 5):
- Never upscale. When no resize is needed the upstream bytes are copied unchanged (no JPEG generation loss).
- Resized JPEGs use Lanczos, quality 90 for colour maps and 92 for data maps, 4:4:4 chroma (no subsampling).
- ORM packing follows the glTF/Godot convention: R = ambient occlusion, G = roughness, B = metallic.
  Missing AO becomes white (no occlusion), missing metallic becomes black (dielectric).
- Albedo stays RGB even though the world is grey: the chroma shader needs real colour (section 5.3).
"""

from __future__ import annotations

import logging
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

log = logging.getLogger(__name__)

Image.MAX_IMAGE_PIXELS = None

COLOR_ROLES = ("albedo", "emission")
JPEG_QUALITY_COLOR = 90
JPEG_QUALITY_DATA = 92


def jpeg_quality(role: str) -> int:
    return JPEG_QUALITY_COLOR if role in COLOR_ROLES else JPEG_QUALITY_DATA


def _save(im: Image.Image, dst: Path, role: str) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    suffix = dst.suffix.lower()
    if suffix in (".jpg", ".jpeg"):
        if im.mode not in ("RGB", "L"):
            im = im.convert("RGB")
        im.save(dst, format="JPEG", quality=jpeg_quality(role), subsampling=0, optimize=True)
    elif suffix == ".png":
        im.save(dst, format="PNG", optimize=True)
    else:
        raise ValueError(f"unsupported output format {dst.suffix}")


def scaled_size(width: int, height: int, max_px: int) -> tuple[int, int]:
    """Scale (w, h) so the longer edge is at most max_px, keeping the aspect ratio and integer pixels."""
    longest = max(width, height)
    if longest <= max_px:
        return width, height
    factor = max_px / longest
    return max(1, round(width * factor)), max(1, round(height * factor))


def fit(src: Path, dst: Path, max_px: int, role: str) -> tuple[int, int]:
    """Write `src` to `dst` with its longer edge limited to max_px. Copies bytes when nothing changes."""
    with Image.open(src) as im:
        w, h = im.size
        new = scaled_size(w, h, max_px)
        same_format = src.suffix.lower() == dst.suffix.lower()
        if new == (w, h) and same_format:
            dst.parent.mkdir(parents=True, exist_ok=True)
            if src.resolve() != dst.resolve():
                shutil.copyfile(src, dst)
            return w, h
        im.load()
        out = im.resize(new, Image.Resampling.LANCZOS) if new != (w, h) else im.copy()
    if role == "normal":
        out = renormalize(out)
    _save(out, dst, role)
    log.debug("fit %s %sx%s -> %s %sx%s", src.name, w, h, dst.name, *new)
    return new


def renormalize(im: Image.Image) -> Image.Image:
    """Re-normalise a tangent-space normal map after filtering (keeps vectors unit length)."""
    a = np.asarray(im.convert("RGB"), dtype=np.float32) / 127.5 - 1.0
    n = np.linalg.norm(a, axis=2, keepdims=True)
    a = a / np.maximum(n, 1e-6)
    return Image.fromarray(np.clip((a + 1.0) * 127.5 + 0.5, 0, 255).astype(np.uint8), "RGB")


def pack_orm(dst: Path, roughness: Path, ao: Path | None = None, metallic: Path | None = None,
             max_px: int | None = None) -> tuple[int, int]:
    """Pack separate AO / roughness / metallic maps into one ORM image (R=AO, G=rough, B=metal)."""
    with Image.open(roughness) as r_im:
        r = r_im.convert("L")
    size = r.size
    if max_px:
        size = scaled_size(*size, max_px)
    r = r.resize(size, Image.Resampling.LANCZOS) if r.size != size else r

    def channel(path: Path | None, fill: int) -> Image.Image:
        if path is None:
            return Image.new("L", size, fill)
        with Image.open(path) as im:
            ch = im.convert("L")
        return ch.resize(size, Image.Resampling.LANCZOS) if ch.size != size else ch

    orm = Image.merge("RGB", (channel(ao, 255), r, channel(metallic, 0)))
    _save(orm, dst, "orm")
    return size


def image_size(path: Path) -> tuple[int, int]:
    with Image.open(path) as im:
        return im.size
