"""Printed face of the rear dial, drawn analytically (no font files): two arcs, graduated ticks, a hatched
overload band and the numerals 0 2 4 6 8 10 in a single-stroke instrument hand."""

from __future__ import annotations

import math

import bpy
import numpy as np

STROKES: dict[str, list[tuple[float, float]]] = {
    "0": [(0.3, 0), (0.7, 0), (1, 0.25), (1, 0.75), (0.7, 1), (0.3, 1), (0, 0.75), (0, 0.25), (0.3, 0)],
    "1": [(0.25, 0.75), (0.55, 1), (0.55, 0)],
    "2": [(0, 0.75), (0.3, 1), (0.7, 1), (1, 0.75), (1, 0.55), (0, 0), (1, 0)],
    "4": [(0.72, 0), (0.72, 1), (0, 0.3), (1, 0.3)],
    "6": [(0.85, 0.95), (0.5, 1), (0.2, 0.85), (0, 0.5), (0, 0.25), (0.3, 0), (0.7, 0), (1, 0.2), (1, 0.4), (0.7, 0.6),
          (0.3, 0.6), (0, 0.4)],
    "8": [(0.3, 0.55), (0.05, 0.7), (0.05, 0.85), (0.3, 1), (0.7, 1), (0.95, 0.85), (0.95, 0.7), (0.7, 0.55), (0.3, 0.55),
          (0, 0.38), (0, 0.2), (0.3, 0), (0.7, 0), (1, 0.2), (1, 0.38), (0.7, 0.55)],
}


def _segment_distance(x: np.ndarray, y: np.ndarray, a: tuple[float, float], b: tuple[float, float]) -> np.ndarray:
    ax, ay, bx, by = a[0], a[1], b[0], b[1]
    dx, dy = bx - ax, by - ay
    t = np.clip(((x - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-12), 0.0, 1.0)
    return np.hypot(x - (ax + t * dx), y - (ay + t * dy))


def draw(width_mm: float, height_mm: float, pivot_mm: tuple[float, float], sweep_deg: float,
         pixels_per_mm: float = 16.0) -> bpy.types.Image:
    """Returns a greyscale image: 1 = bare face, 0 = ink. Origin bottom-left, like Blender images."""
    w, h = int(round(width_mm * pixels_per_mm)), int(round(height_mm * pixels_per_mm))
    ys, xs = np.mgrid[0:h, 0:w]
    x = (xs + 0.5) / pixels_per_mm - pivot_mm[0]
    y = (ys + 0.5) / pixels_per_mm - pivot_mm[1]
    r = np.hypot(x, y)
    theta = np.degrees(np.arctan2(x, y))                  # 0 = straight up, positive to the right
    ink = np.zeros((h, w), dtype=np.float32)
    aa = 0.7 / pixels_per_mm

    def stroke(distance: np.ndarray, half_width: float) -> None:
        np.maximum(ink, np.clip((half_width - distance) / aa + 0.5, 0.0, 1.0), out=ink)

    inside = np.abs(theta) <= sweep_deg + 0.15
    outer, inner = 21.5, 15.2
    stroke(np.where(inside, np.abs(r - outer), 9.0), 0.11)
    stroke(np.where(inside, np.abs(r - inner), 9.0), 0.07)
    majors = 10
    step = 2.0 * sweep_deg / majors
    for index in range(majors * 5 + 1):
        angle = -sweep_deg + index * step / 5.0
        major = index % 5 == 0
        length = 2.7 if major else 1.3
        across = np.abs(np.radians(theta - angle)) * r
        along = np.maximum(outer - r, r - (outer + length))
        stroke(np.maximum(across - (0.13 if major else 0.07), along) + (0.13 if major else 0.07), 0.13 if major else 0.07)
        if index % 2 == 0 and angle >= -sweep_deg:
            along_inner = np.maximum((inner - 0.9) - r, r - inner)
            stroke(np.maximum(across - 0.05, along_inner) + 0.05, 0.05)
    # hatched overload band over the last fifth of the scale
    band = (theta >= sweep_deg - 2.0 * step) & (theta <= sweep_deg) & (r >= outer + 0.45) & (r <= outer + 1.25)
    hatch = (np.mod(theta * 2.4 + r * 3.0, 1.0) < 0.55)
    np.maximum(ink, (band & hatch).astype(np.float32), out=ink)
    # numerals
    size = 2.5
    for index in range(0, majors + 1, 2):
        angle = math.radians(-sweep_deg + index * step)
        cx, cy = math.sin(angle) * 18.4, math.cos(angle) * 18.4
        text = str(index)
        advance = size * 0.78
        start = cx - (len(text) - 1) * advance / 2.0 - size * 0.3
        for position, character in enumerate(text):
            ox, oy = start + position * advance, cy - size / 2.0
            points = [(ox + px * size * 0.6, oy + py * size) for (px, py) in STROKES[character]]
            for a, b in zip(points, points[1:]):
                stroke(_segment_distance(x, y, a, b), 0.15)
    # a fine frame line and the pivot ring
    stroke(np.abs(r - 2.3), 0.08)
    image = bpy.data.images.new("t01_dial_art", w, h, alpha=False, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    value = 1.0 - ink
    rgba = np.dstack([value, value, value, np.ones_like(value)]).astype(np.float32)
    image.pixels.foreach_set(rgba.ravel())
    image.pack()
    return image
