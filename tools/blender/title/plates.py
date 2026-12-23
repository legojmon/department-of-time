"""Turns the rendered plates into the textures of the title scene. Needs numpy only.

    blender -b --python tools/blender/title/plates.py

Reads build/title/plate_{world,near,figure}.exr and env.exr; writes game/ui/title_scene/*.exr.
Colour is spread past the edge of the cut-out layers so filtering never pulls in black, and
everything but the person is reduced to one grey.
"""

from __future__ import annotations

import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import plan  # noqa: E402

OUT = os.path.join(plan.ROOT, "game", "ui", "title_scene")
SPREAD = 24
LIMIT = 24.0


def read(name: str) -> np.ndarray:
    """Rows from the top, RGBA, linear, colour premultiplied by alpha."""
    image = bpy.data.images.load(os.path.join(plan.WORK, name + ".exr"))
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "CHANNEL_PACKED"
    width, height = image.size
    data = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    return data.reshape(height, width, 4)[::-1].copy()


def write(name: str, data: np.ndarray, alpha: bool) -> None:
    height, width = data.shape[:2]
    image = bpy.data.images.new(name, width, height, alpha=alpha, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(np.ascontiguousarray(data[::-1], dtype=np.float32).ravel())
    settings = bpy.context.scene.render.image_settings
    settings.file_format = "OPEN_EXR"
    settings.color_mode = "RGBA" if alpha else "RGB"
    settings.color_depth = "16"
    settings.exr_codec = "ZIP"
    bpy.context.scene.view_settings.view_transform = "Raw"
    path = os.path.join(OUT, name + ".exr")
    image.save_render(path)
    print("plates: %s %dx%d %.1f MB" % (name, width, height, os.path.getsize(path) / 1e6))


def grey(data: np.ndarray) -> np.ndarray:
    value = data[..., :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    out = data.copy()
    out[..., :3] = np.minimum(value, LIMIT)[..., None]
    return out


def spread(data: np.ndarray, steps: int) -> np.ndarray:
    """Straight colour, continued `steps` pixels outside the shape."""
    alpha = data[..., 3:4]
    known = (alpha > 0.35).astype(np.float32)
    colour = np.where(known > 0, data[..., :3] / np.maximum(alpha, 1e-4), 0.0).astype(np.float32)
    for _ in range(steps):
        total, weight = colour * known, known.copy()
        for axis in (0, 1):
            for shift in (-1, 1):
                near = np.roll(known, shift, axis)
                weight += near
                total += np.roll(colour, shift, axis) * near
        fill = (known == 0) & (weight > 0)
        colour = np.where(fill, total / np.maximum(weight, 1e-6), colour)
        known = np.maximum(known, fill.astype(np.float32))
    return np.concatenate([colour, alpha], axis=-1)


def exists(name: str) -> bool:
    return os.path.exists(os.path.join(plan.WORK, name + ".exr"))


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name in ("plate_world", "plate_world_lamp"):
        if exists(name):
            write(name, grey(read(name)), False)
    for name in ("plate_near", "plate_near_lamp"):
        if exists(name):
            write(name, spread(grey(read(name)), SPREAD), False)
    if exists("plate_sign"):
        cut_out("plate_sign", ["plate_sign"], True)
    # The person: one frame per step of the head's turn side by side, the lamp's light last.
    turns = [name for name in ("plate_figure_%d" % k for k in range(16)) if exists(name)]
    if turns:
        cut_out("plate_figure", turns + (["plate_figure_lamp"] if exists("plate_figure_lamp") else []), False)
    if exists("env"):
        write("env", np.minimum(read("env"), LIMIT), False)


def cut_out(name: str, sources: list[str], mono: bool) -> None:
    """Crops the frames to what any of them covers and lays them side by side."""
    frames = [read(source) for source in sources]
    cover = np.max([frame[..., 3] for frame in frames], axis=0)
    height, width = cover.shape
    rows = np.where(cover.max(axis=1) > 0.002)[0]
    columns = np.where(cover.max(axis=0) > 0.002)[0]
    pad = 8
    top, left = max(rows[0] - pad, 0) // 4 * 4, max(columns[0] - pad, 0) // 4 * 4
    bottom = top + -(-(rows[-1] + pad - top) // 4) * 4
    right = left + -(-(columns[-1] + pad - left) // 4) * 4
    cut = [spread(grey(frame[top:bottom, left:right]) if mono else frame[top:bottom, left:right], 8) for frame in frames]
    write(name, np.concatenate(cut, axis=1), True)
    rect = [left / width, top / height, (right - left) / width, (bottom - top) / height]
    print("plates: %s, %d frames, rect %s" % (name, len(cut), ", ".join("%.6f" % v for v in rect)))


main()
