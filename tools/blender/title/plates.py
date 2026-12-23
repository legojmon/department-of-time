"""Turns the rendered plates into the textures of the title scene. Needs numpy only.

    blender -b --python tools/blender/title/plates.py

Reads build/title/plate_{world,near,figure}.exr and env.exr; writes game/ui/title_scene/*.exr.
Colour is spread past the edge of the cut-out layers so filtering never pulls in black, and
everything but the person is reduced to one grey.
"""

from __future__ import annotations

import json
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


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    world = "plate_world" if os.path.exists(os.path.join(plan.WORK, "plate_world.exr")) else "plate_world_standin"
    write("plate_world", grey(read(world)), False)
    write("plate_near", spread(grey(read("plate_near")), SPREAD), False)
    figure = read("plate_figure")
    rows = np.where(figure[..., 3].max(axis=1) > 0.002)[0]
    columns = np.where(figure[..., 3].max(axis=0) > 0.002)[0]
    pad = 8
    top, left = max(rows[0] - pad, 0) // 4 * 4, max(columns[0] - pad, 0) // 4 * 4
    bottom = top + -(-(rows[-1] + pad - top) // 4) * 4
    right = left + -(-(columns[-1] + pad - left) // 4) * 4
    height, width = figure.shape[:2]
    write("plate_figure", spread(figure[top:bottom, left:right], 8), True)
    print("plates: figure rect " + json.dumps([left / width, top / height, (right - left) / width,
                                               (bottom - top) / height]))
    env = "env" if os.path.exists(os.path.join(plan.WORK, "env.exr")) else "env_standin"
    if env:
        write("env", np.minimum(read(env), LIMIT), False)


main()
