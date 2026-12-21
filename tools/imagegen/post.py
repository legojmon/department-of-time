#!/usr/bin/env python3
"""Deterministic post-processing for generated images (numpy, scipy, Pillow).

Library functions (importable as ``post`` once ``tools/imagegen`` is on ``sys.path``):

- measurements: ``seam_error``, ``lighting_gradient``, ``chroma``, ``chroma_outside``, ``alpha_report``
- tileable albedo: ``flatten_lighting``, ``make_tileable`` (variance-preserving cross-fade)
- heuristic PBR maps: ``height_from_albedo``, ``normal_from_height`` (OpenGL Y+), ``roughness_from_albedo``,
  ``ao_from_height``, ``pack_orm`` (R = AO, G = roughness, B = metallic), ``texture_set``
- the game's look offline: ``chroma_for_level``, ``grade_selective`` (monochrome plus one colour),
  ``bake_luminance`` (decals)
- real type on text-free plates: ``compose_text`` with real font files (OFL fonts from
  ``game/ui/fonts`` once they exist; pass ``--font`` / ``--font-dir`` meanwhile)

Every filter that touches a tileable texture uses wrap mode, so derived maps stay tileable.
Origin: ``docs/tech/research/imagegen.md`` appendix B, tested there on synthetic images (L5).

Command line: ``python tools/imagegen/post.py --help``.
"""

from __future__ import annotations

import argparse
import logging
import sys
from collections.abc import Mapping, Sequence
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

log = logging.getLogger("imagegen.post")

REC709 = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)  # same weights as the in-game chroma shader
SEAM_THRESHOLD = 1.2  # review checklist: tileable_or_na
GRADIENT_THRESHOLD = 0.10
CHROMA_FLOOR = 0.15  # CONTRACTS.md section 3: Lifeline.chroma = lerp(0.15, 1.0, level ** 0.6) for level > 0
TONES: Mapping[str, tuple[float, float, float]] = {
    "neutral": (1.0, 1.0, 1.0),
    "warm": (1.02, 1.0, 0.975),  # live office zones (style bible section 2: sepia 2%)
    "cool": (0.975, 1.0, 1.025),  # dead zones (blue-gray 2%)
}

FloatImage = np.ndarray


# ------------------------------------------------------------------------------- measurements
def seam_error(img: np.ndarray) -> float:
    """Wrap-seam difference divided by the ordinary neighbour difference. About 1.0 means seamless."""
    f = img.astype(np.float32)
    wrap = np.abs(f[0] - f[-1]).mean() / max(float(np.abs(np.diff(f, axis=0)).mean()), 1e-6)
    wrap += np.abs(f[:, 0] - f[:, -1]).mean() / max(float(np.abs(np.diff(f, axis=1)).mean()), 1e-6)
    return float(wrap / 2)


def luminance(img: np.ndarray) -> FloatImage:
    return img[..., :3].astype(np.float32) @ REC709


def lighting_gradient(img: np.ndarray) -> float:
    """Low-frequency luminance spread as a fraction of the mean. A flat albedo should be below 0.10."""
    lum = luminance(img)
    low = ndi.gaussian_filter(lum, 0.25 * min(lum.shape), mode="nearest")
    return float((low.max() - low.min()) / max(float(low.mean()), 1e-6))


def chroma(img: np.ndarray) -> FloatImage:
    f = img[..., :3].astype(np.float32) / 255.0
    return f.max(axis=2) - f.min(axis=2)


def chroma_outside(img: np.ndarray, mask: np.ndarray | None = None) -> float:
    """99th percentile of chroma where ``mask`` is 0. A monochrome frame should be below 0.02."""
    c = chroma(img)
    return float(np.percentile(c if mask is None else c[mask < 0.5], 99))


def alpha_report(img: np.ndarray) -> dict[str, Any]:
    """A real cut-out has transparent corners and soft edge pixels; a drawn checkerboard does not."""
    if img.ndim < 3 or img.shape[2] < 4:
        return {"has_alpha": False}
    a = img[..., 3].astype(np.float32) / 255.0
    corners = [a[0, 0], a[0, -1], a[-1, 0], a[-1, -1]]
    return {
        "has_alpha": True,
        "coverage": round(float((a > 0.02).mean()), 3),
        "soft_pixels": round(float(((a > 0.02) & (a < 0.98)).mean()), 3),
        "corners_transparent": bool(max(corners) < 0.02),
        "touches_frame": bool(max(a[0].max(), a[-1].max(), a[:, 0].max(), a[:, -1].max()) > 0.02),
    }


# ----------------------------------------------------------------------------- tileable albedo
def flatten_lighting(img: np.ndarray, sigma_frac: float = 0.25) -> np.ndarray:
    """Divide out the low-frequency luminance gradient a generator bakes in."""
    f = img[..., :3].astype(np.float32)
    lum = f @ REC709
    low = ndi.gaussian_filter(lum, sigma_frac * min(lum.shape), mode="nearest")
    return np.clip(f * (low.mean() / np.maximum(low, 1.0))[..., None], 0, 255).astype(np.uint8)


def _blend_axis(f: FloatImage, axis: int, band: float, detail_sigma: float) -> FloatImage:
    """Cross-fade both edges along one axis with the half-rolled copy.

    The rolled copy's own seam sits at the centre, where its weight is zero. Low frequencies blend
    linearly; high frequencies blend with a variance-preserving weight (divide by sqrt(a^2 + b^2))
    so the band does not turn soft.
    """
    n = f.shape[axis]
    g = np.roll(f, n // 2, axis=axis)
    a = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / (n * band), 0.0, 1.0)
    a = a * a * (3 - 2 * a)
    shape = [1] * f.ndim
    shape[axis] = n
    a = a.reshape(shape)
    b = 1.0 - a
    sig = tuple(detail_sigma if i < 2 else 0 for i in range(f.ndim))
    f_lo = ndi.gaussian_filter(f, sig, mode="wrap")
    g_lo = ndi.gaussian_filter(g, sig, mode="wrap")
    return a * f_lo + b * g_lo + (a * (f - f_lo) + b * (g - g_lo)) / np.sqrt(a * a + b * b)


def make_tileable(img: np.ndarray, band: float = 0.2, detail_sigma: float = 6.0) -> np.ndarray:
    """Make a stochastic texture tile: two separable passes, x then y.

    The centre ``1 - 2 * band`` of each axis is left untouched. Structured patterns (tile grids,
    planks, bricks) ghost under a cross-fade: build those procedurally instead.
    """
    if not 0.0 < band <= 0.5:
        raise ValueError("band must be in (0, 0.5]")
    f = img[..., :3].astype(np.float32)
    f = _blend_axis(f, 1, band, detail_sigma)
    f = _blend_axis(f, 0, band, detail_sigma)
    return np.clip(np.rint(f), 0, 255).astype(np.uint8)


# ----------------------------------------------------------------- PBR maps from albedo (heuristic)
def height_from_albedo(albedo: np.ndarray, fine: float = 1.5, coarse: float = 24.0) -> FloatImage:
    """Band-passed luminance as height, 0..1. Brightness is not height: fine for walls, wrong for depth."""
    lum = luminance(albedo) / 255.0
    mid = ndi.gaussian_filter(lum, fine, mode="wrap")
    h = 0.35 * (lum - mid) + 0.65 * (mid - ndi.gaussian_filter(lum, coarse, mode="wrap"))
    return ((h - h.min()) / max(float(h.max() - h.min()), 1e-6)).astype(np.float32)


def normal_from_height(height: FloatImage, strength: float = 4.0) -> np.ndarray:
    """OpenGL-style (Y+) tangent-space normal map, the convention Godot expects."""
    dx = ndi.sobel(height, axis=1, mode="wrap") / 8.0
    dy = ndi.sobel(height, axis=0, mode="wrap") / 8.0
    n = np.dstack([-dx * strength, dy * strength, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255.0 + 0.5).astype(np.uint8)


def roughness_from_albedo(albedo: np.ndarray, lo: float = 0.55, hi: float = 0.95,
                          dark_is_rough: bool = True) -> FloatImage:
    v = ndi.gaussian_filter(luminance(albedo) / 255.0, 1.0, mode="wrap")
    v = (v - v.min()) / max(float(v.max() - v.min()), 1e-6)
    return (lo + (hi - lo) * (1.0 - v if dark_is_rough else v)).astype(np.float32)


def ao_from_height(height: FloatImage, radius: float = 12.0, floor: float = 0.6) -> FloatImage:
    cavity = np.clip(ndi.gaussian_filter(height, radius, mode="wrap") - height, 0, None)
    cavity /= max(float(np.percentile(cavity, 99.5)), 1e-6)
    return (1.0 - (1.0 - floor) * np.clip(cavity, 0, 1)).astype(np.float32)


def pack_orm(ao: FloatImage, rough: FloatImage, metallic: float = 0.0) -> np.ndarray:
    """Godot ORM layout: R = ambient occlusion, G = roughness, B = metallic."""
    return (np.dstack([ao, rough, np.full_like(ao, metallic)]) * 255.0 + 0.5).astype(np.uint8)


def derive_maps(albedo: np.ndarray, metallic: float = 0.0, normal_strength: float = 4.0) -> dict[str, np.ndarray]:
    height = height_from_albedo(albedo)
    return {
        "normal": normal_from_height(height, normal_strength),
        "orm": pack_orm(ao_from_height(height), roughness_from_albedo(albedo), metallic),
    }


def texture_set(src: Path, dest_stem: Path, size: int = 2048, metallic: float = 0.0,
                mono: bool = False) -> dict[str, Path]:
    """Colour master -> ``<stem>_albedo.png``, ``<stem>_normal.png``, ``<stem>_orm.png`` (all tileable).

    ``mono`` bakes a luminance-only albedo for sealed surfaces that never carry colour in the game.
    """
    with Image.open(src) as im:  # closed at once: Windows keeps opened files locked
        img = np.asarray(im.convert("RGB").resize((size, size), Image.Resampling.LANCZOS))
    albedo = make_tileable(flatten_lighting(img))
    if mono:
        albedo = grade_selective(albedo, None, grain=0.0)
    maps = {"albedo": albedo, **derive_maps(albedo, metallic)}
    dest_stem.parent.mkdir(parents=True, exist_ok=True)
    out: dict[str, Path] = {}
    for name, arr in maps.items():
        out[name] = dest_stem.with_name(f"{dest_stem.name}_{name}.png")
        Image.fromarray(arr).save(out[name], optimize=True)
    return out


# ------------------------------------------------------------------ the game's look, applied offline
def chroma_for_level(level: float) -> float:
    """Runtime chroma of a registered object at a lifeline level (CONTRACTS.md section 3).

    0 at level 0, else ``lerp(0.15, 1.0, level ** 0.6)``; the ``** 0.6`` curve is from
    docs/story/04-time-units.md section 5.
    """
    if not 0.0 <= level <= 1.0:
        raise ValueError("level must be in 0..1")
    return 0.0 if level == 0 else CHROMA_FLOOR + (1.0 - CHROMA_FLOOR) * level ** 0.6


def grade_selective(img: np.ndarray, mask: np.ndarray | None = None, *, level: float | None = None,
                    chroma_amount: float | None = None, tone: str = "neutral", grain: float = 0.012,
                    seed: int = 0) -> np.ndarray:
    """Monochrome everywhere, colour only where ``mask`` > 0, as the runtime shader does.

    ``out = mix(luma * tone, colour, chroma * mask)`` with Rec. 709 luma. Give either ``level``
    (converted with ``chroma_for_level``) or ``chroma_amount`` (0..1.5, as ``ChromaDriver.set_chroma``);
    default is full colour inside the mask. ``tone`` adds the 2% warm or cool cast of the style bible
    to the gray part only. Use it to lock the look of final style frames instead of trusting the
    generator's grayscale. Grain is added equally to all channels, so it adds no chroma.
    """
    if tone not in TONES:
        raise ValueError(f"tone must be one of {sorted(TONES)}")
    if level is not None and chroma_amount is not None:
        raise ValueError("give level or chroma_amount, not both")
    amount = chroma_for_level(level) if level is not None else (1.0 if chroma_amount is None else chroma_amount)
    if not 0.0 <= amount <= 1.5:
        raise ValueError("chroma must be in 0..1.5")
    f = img[..., :3].astype(np.float32) / 255.0
    luma = (f @ REC709)[..., None]
    if mask is None:
        k = np.zeros_like(luma)
    else:
        m = mask.astype(np.float32)
        if m.max() > 1.0:
            m = m / 255.0
        k = (amount * m[..., :1] if m.ndim == 3 else amount * m[..., None])
    # k may exceed 1 (up to 1.5): that extrapolates away from gray, i.e. over-saturates, like the shader.
    out = luma * np.array(TONES[tone], np.float32) * (1 - k) + f * k
    if grain:
        out = out + np.random.default_rng(seed).normal(0.0, grain, luma.shape).astype(np.float32)
    return (np.clip(out, 0, 1) * 255.0 + 0.5).astype(np.uint8)


def bake_luminance(img: np.ndarray) -> np.ndarray:
    """Rec. 709 luminance in every colour channel; an alpha channel is kept as it is.

    Decals ship this way (research 3.2): grime is never a registered object, so it must stay gray however
    the selective-colour effect is implemented.
    """
    if img.ndim != 3 or img.shape[2] not in (3, 4):
        raise ValueError("expected an RGB or RGBA image")
    luma = np.clip(np.rint(luminance(img)), 0, 255).astype(np.uint8)
    out = np.repeat(luma[..., None], 3, axis=2)
    return np.dstack([out, img[..., 3]]) if img.shape[2] == 4 else out


# ------------------------------------------------------------------- real type on text-free plates
class TextLayoutError(ValueError):
    """Text does not fit its box, or the font lacks a glyph."""


def find_font(font: str | Path, font_dirs: Sequence[Path] = ()) -> Path:
    """Resolve a font file: an existing path, else a file name searched in ``font_dirs`` (recursively)."""
    candidate = Path(font)
    if candidate.is_file():
        return candidate
    for folder in font_dirs:
        folder = Path(folder)
        if (folder / candidate).is_file():
            return folder / candidate
        if folder.is_dir():
            hits = sorted(folder.rglob(candidate.name))
            if hits:
                return hits[0]
    searched = ", ".join(str(d) for d in font_dirs) or "(no font dirs)"
    raise FileNotFoundError(f"font {font!s} not found; searched {searched}. Pass --font PATH or --font-dir DIR")


def missing_glyphs(font: ImageFont.FreeTypeFont, text: str) -> list[str]:
    """Characters of ``text`` the font draws as its .notdef glyph (tofu). Whitespace is ignored."""
    def mask_of(ch: str) -> tuple[tuple[int, int, int, int], bytes]:
        m = font.getmask(ch)
        return m.getbbox() or (0, 0, 0, 0), bytes(m)
    notdef = mask_of("\U0010fffd")
    return sorted({ch for ch in text if not ch.isspace() and mask_of(ch) == notdef})


def compose_text(plate: Image.Image, layers: Sequence[Mapping[str, Any]], font_dirs: Sequence[Path] = (),
                 default_font: Path | None = None) -> Image.Image:
    """Set real type on a text-free plate.

    ``layers``: ``[{text, font, size, color, box: [x0, y0, x1, y1], align, tracking, line_gap, font_index}]``
    in plate pixels. ``font`` is a path or a file name looked up in ``font_dirs``; it may be omitted
    when ``default_font`` is given. Hangul syllables are precomposed, so Pillow's basic layout is
    enough (no libraqm). Raises ``TextLayoutError`` when the drawn ink of a layer (measured glyph by glyph,
    descenders and accents included) would leave its box, or the font lacks a glyph, so neither a broken
    syllable nor a clipped line can be baked silently. Lines start at the top of the box and advance by
    ``size * line_gap``.
    """
    has_alpha = plate.mode in ("RGBA", "LA", "PA") or "transparency" in plate.info
    out = plate.convert("RGBA")
    draw = ImageDraw.Draw(out)
    for i, layer in enumerate(layers):
        text = str(layer["text"])
        font_ref = layer.get("font") or default_font
        if font_ref is None:
            raise TextLayoutError(f"layer {i}: no font given and no default font")
        font_path = find_font(font_ref, font_dirs)
        size = int(layer["size"])
        font = ImageFont.truetype(str(font_path), size, index=int(layer.get("font_index", 0)))
        missing = missing_glyphs(font, text)
        if missing:
            raise TextLayoutError(f"layer {i}: {font_path.name} has no glyph for {''.join(missing)!r}")
        x0, y0, x1, y1 = (int(v) for v in layer["box"])
        track = float(layer.get("tracking", 0))
        gap = float(layer.get("line_gap", 1.3))
        color = layer.get("color", "#08171D")
        color = tuple(color) if isinstance(color, list) else color
        align = layer.get("align", "left")
        if align not in ("left", "center", "right"):
            raise TextLayoutError(f"layer {i}: align must be left, center or right, not {align!r}")
        glyphs: list[tuple[float, float, str]] = []
        ink: list[float] | None = None
        y = float(y0)
        for line in text.split("\n"):
            width = sum(draw.textlength(ch, font=font) + track for ch in line) - (track if line else 0)
            if width > x1 - x0:
                raise TextLayoutError(f"layer {i}: line does not fit its box ({width:.0f} > {x1 - x0}): {line!r}")
            x = {"left": float(x0), "center": x0 + (x1 - x0 - width) / 2, "right": x1 - width}[align]
            for ch in line:
                glyphs.append((x, y, ch))
                if not ch.isspace():
                    bb = draw.textbbox((x, y), ch, font=font)
                    ink = list(bb) if ink is None else [min(ink[0], bb[0]), min(ink[1], bb[1]),
                                                        max(ink[2], bb[2]), max(ink[3], bb[3])]
                x += draw.textlength(ch, font=font) + track
            y += int(size * gap)
        if ink is not None:
            if ink[1] < y0 or ink[3] > y1:
                raise TextLayoutError(f"layer {i}: text is taller than its box (ink spans y {ink[1]:.0f}..{ink[3]:.0f}, "
                                      f"box {y0}..{y1}): {text!r}")
            if ink[0] < x0 or ink[2] > x1:
                raise TextLayoutError(f"layer {i}: text does not fit its box (ink spans x {ink[0]:.0f}..{ink[2]:.0f}, "
                                      f"box {x0}..{x1}): {text!r}")
        for x, y, ch in glyphs:
            draw.text((x, y), ch, font=font, fill=color)
    return out if has_alpha else out.convert("RGB")


# ------------------------------------------------------------------------------------------- CLI
def _load(path: Path) -> np.ndarray:
    with Image.open(path) as im:
        return np.asarray(im.convert("RGBA" if im.mode in ("RGBA", "LA", "PA") or "transparency" in im.info else "RGB"))


def _save(arr: np.ndarray, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr).save(path)
    print(path)


def _cmd_measure(a: argparse.Namespace) -> int:
    img = _load(a.image)
    report: dict[str, Any] = {"size": f"{img.shape[1]}x{img.shape[0]}", "seam_error": round(seam_error(img[..., :3]), 3),
                              "lighting_gradient": round(lighting_gradient(img), 3),
                              "chroma_p99": round(chroma_outside(img), 4), **alpha_report(img)}
    for k, v in report.items():
        print(f"{k}: {v}")
    return 0


def _cmd_tile(a: argparse.Namespace) -> int:
    img = _load(a.image)
    src = flatten_lighting(img) if a.flatten else img[..., :3]
    out = make_tileable(src, band=a.band, detail_sigma=a.detail_sigma)
    log.info("seam %.2f -> %.2f", seam_error(img[..., :3]), seam_error(out))
    _save(out, a.out)
    if a.preview:
        _save(np.tile(out, (2, 2, 1)), a.out.with_name(a.out.stem + "_2x2.png"))
    return 0


def _cmd_maps(a: argparse.Namespace) -> int:
    albedo = _load(a.image)[..., :3]
    for name, arr in derive_maps(albedo, a.metallic, a.normal_strength).items():
        _save(arr, a.out_stem.with_name(f"{a.out_stem.name}_{name}.png"))
    return 0


def _cmd_texture_set(a: argparse.Namespace) -> int:
    for path in texture_set(a.image, a.out_stem, a.size, a.metallic, a.mono).values():
        print(path)
    return 0


def _cmd_grade(a: argparse.Namespace) -> int:
    img = _load(a.image)
    mask = np.asarray(Image.open(a.mask).convert("L")) if a.mask else None
    _save(grade_selective(img, mask, level=a.level, chroma_amount=a.chroma, tone=a.tone, grain=a.grain), a.out)
    return 0


def _cmd_compose(a: argparse.Namespace) -> int:
    import yaml

    layers = yaml.safe_load(a.layers.read_text(encoding="utf-8"))
    if isinstance(layers, dict):
        layers = layers.get("layers", [])
    font_dirs = [*a.font_dir, Path(__file__).resolve().parents[2] / "game" / "ui" / "fonts"]
    out = compose_text(Image.open(a.plate), layers, font_dirs, default_font=a.font)
    a.out.parent.mkdir(parents=True, exist_ok=True)
    out.save(a.out)
    print(a.out)
    return 0


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="post.py", description=__doc__.split("\n\n")[0])
    ap.add_argument("-v", "--verbose", action="store_true", help="log progress to stderr")
    sub = ap.add_subparsers(dest="cmd", required=True)

    m = sub.add_parser("measure", help="seam error, lighting gradient, chroma and alpha report of an image")
    m.add_argument("image", type=Path)
    m.set_defaults(func=_cmd_measure)

    t = sub.add_parser("tile", help="make a stochastic texture tileable")
    t.add_argument("image", type=Path)
    t.add_argument("--out", type=Path, required=True)
    t.add_argument("--band", type=float, default=0.2, help="cross-fade band per edge as a fraction of the size")
    t.add_argument("--detail-sigma", type=float, default=6.0, help="Gaussian sigma splitting low and high frequencies")
    t.add_argument("--flatten", action="store_true", help="flatten baked lighting first")
    t.add_argument("--preview", action="store_true", help="also write a 2x2 tiling preview for the eye check")
    t.set_defaults(func=_cmd_tile)

    mp = sub.add_parser("maps", help="derive normal and ORM maps from a tileable albedo")
    mp.add_argument("image", type=Path)
    mp.add_argument("--out-stem", type=Path, required=True)
    mp.add_argument("--metallic", type=float, default=0.0)
    mp.add_argument("--normal-strength", type=float, default=4.0)
    mp.set_defaults(func=_cmd_maps)

    ts = sub.add_parser("texture-set", help="flatten + tile + derive maps: <stem>_albedo/_normal/_orm.png")
    ts.add_argument("image", type=Path)
    ts.add_argument("--out-stem", type=Path, required=True)
    ts.add_argument("--size", type=int, default=2048)
    ts.add_argument("--metallic", type=float, default=0.0)
    ts.add_argument("--mono", action="store_true", help="luminance-only albedo for sealed surfaces")
    ts.set_defaults(func=_cmd_texture_set)

    g = sub.add_parser("grade", help="monochrome plus one colour, like the runtime shader")
    g.add_argument("image", type=Path)
    g.add_argument("--out", type=Path, required=True)
    g.add_argument("--mask", type=Path, help="grayscale mask; white keeps colour")
    lv = g.add_mutually_exclusive_group()
    lv.add_argument("--level", type=float, help="lifeline level 0..1 (converted with the contract's chroma curve)")
    lv.add_argument("--chroma", type=float, help="chroma 0..1.5 applied directly")
    g.add_argument("--tone", choices=sorted(TONES), default="neutral")
    g.add_argument("--grain", type=float, default=0.012)
    g.set_defaults(func=_cmd_grade)

    c = sub.add_parser("compose", help="set real type on a text-free plate (preview; no provenance)")
    c.add_argument("plate", type=Path)
    c.add_argument("--layers", type=Path, required=True, help="YAML list of layers (see compose_text)")
    c.add_argument("--out", type=Path, required=True)
    c.add_argument("--font", type=Path, help="default font file for layers that name none")
    c.add_argument("--font-dir", type=Path, action="append", default=[], help="extra font folder (repeatable)")
    c.set_defaults(func=_cmd_compose)
    return ap


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    logging.basicConfig(level=logging.INFO if args.verbose else logging.WARNING, format="%(levelname)s %(message)s")
    try:
        return int(args.func(args))
    except (FileNotFoundError, ValueError) as exc:
        print(f"post: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
