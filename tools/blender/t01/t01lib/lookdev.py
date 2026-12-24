"""Look-dev renders (Cycles, CPU): the four orthographic views of the turnaround sheet, a comparison strip
against the concept sheet and a three-quarter beauty shot."""

from __future__ import annotations

import math
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

CELL = (672, 380)


def setup(samples: int) -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    world = scene.world or bpy.data.worlds.new("lookdev")
    scene.world = world
    world.use_nodes = True
    nodes = world.node_tree.nodes
    nodes.clear()
    background = nodes.new("ShaderNodeBackground")
    background.inputs[0].default_value = (0.66, 0.67, 0.68, 1.0)
    background.inputs[1].default_value = 0.5
    world.node_tree.links.new(background.outputs[0], nodes.new("ShaderNodeOutputWorld").inputs[0])
    for name, location, energy, size in (("key", (-0.5, -0.35, 0.7), 8.0, 0.5), ("fill", (0.6, 0.5, 0.35), 2.5, 0.8),
                                         ("rim", (0.1, -0.7, 0.25), 3.5, 0.4)):
        if name in bpy.data.objects:
            continue
        light = bpy.data.lights.new(name, "AREA")
        light.energy = energy
        light.size = size
        obj = bpy.data.objects.new(name, light)
        obj.location = location
        obj.rotation_euler = (Vector((0.0, 0.03, 0.06)) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(obj)
    if "lookdev_camera" not in bpy.data.objects:
        camera = bpy.data.objects.new("lookdev_camera", bpy.data.cameras.new("lookdev_camera"))
        scene.collection.objects.link(camera)
    scene.camera = bpy.data.objects["lookdev_camera"]


def _shoot(path: Path, location: tuple[float, float, float], target: tuple[float, float, float], up: str,
           ortho_scale: float | None, size: tuple[int, int], lens: float = 60.0,
           euler: tuple[float, float, float] | None = None) -> None:
    scene = bpy.context.scene
    camera = scene.camera
    camera.location = location
    camera.rotation_euler = euler or (Vector(target) - Vector(location)).to_track_quat("-Z", up).to_euler()
    camera.data.type = "ORTHO" if ortho_scale else "PERSP"
    if ortho_scale:
        camera.data.ortho_scale = ortho_scale
    camera.data.lens = lens
    camera.data.clip_start = 0.01
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def _pixels(path: Path) -> np.ndarray:
    image = bpy.data.images.load(str(path), check_existing=False)
    w, h = image.size
    data = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    bpy.data.images.remove(image)
    return data.reshape(h, w, 4)[::-1, :, :3]            # top row first


def _save(array: np.ndarray, path: Path) -> None:
    h, w, _ = array.shape
    image = bpy.data.images.new("out", w, h, alpha=False)
    rgba = np.concatenate([array[::-1], np.ones((h, w, 1), dtype=np.float32)], axis=2)
    image.pixels.foreach_set(rgba.astype(np.float32).ravel())
    image.filepath_raw = str(path)
    image.file_format = "JPEG" if path.suffix.lower() in (".jpg", ".jpeg") else "PNG"
    image.save()
    bpy.data.images.remove(image)


def _resize(array: np.ndarray, size: tuple[int, int]) -> np.ndarray:
    h, w, _ = array.shape
    ys = np.clip((np.arange(size[1]) + 0.5) * h / size[1], 0, h - 1).astype(int)
    xs = np.clip((np.arange(size[0]) + 0.5) * w / size[0], 0, w - 1).astype(int)
    return array[ys][:, xs]


def turnaround(work: Path, concept_sheet: Path | None, hide: list[bpy.types.Object]) -> Path:
    """Renders left side, top, rear and front like the concept sheet and stacks the two for comparison."""
    for obj in hide:
        obj.hide_render = True
    views = {
        "side": ((-1.0, 0.060, 0.040), (0.0, 0.060, 0.040), "Y", 0.345),
        "top": ((0.0, 0.060, 1.0), (0.0, 0.060, 0.0), "X", 0.345),
        "rear": ((0.0, -1.0, 0.036), (0.0, 0.0, 0.036), "Y", 0.33),
        "front": ((0.0, 1.0, 0.036), (0.0, 0.0, 0.036), "Y", 0.33),
    }
    cells = {}
    for name, (location, target, up, scale) in views.items():
        path = work / f"view_{name}.png"
        # top view: screen up = +X so the tips point left, like the sheet
        euler = (0.0, 0.0, math.radians(-90.0)) if name == "top" else None
        _shoot(path, location, target, up, scale, CELL, euler=euler)
        cells[name] = _pixels(path)
    for obj in hide:
        obj.hide_render = False
    sheet = np.concatenate([np.concatenate([cells["side"], cells["top"]], axis=1),
                            np.concatenate([cells["rear"], cells["front"]], axis=1)], axis=0)
    _save(sheet, work / "turnaround_render.png")
    out = work / "turnaround_compare.jpg"
    if concept_sheet is not None and concept_sheet.exists():
        concept = _resize(_pixels(concept_sheet), (sheet.shape[1], sheet.shape[0]))
        _save(np.concatenate([concept, sheet], axis=1), out)
    else:
        _save(sheet, out)
    return out


def beauty(work: Path, name: str = "beauty") -> Path:
    path = work / f"{name}.png"
    _shoot(path, (-0.33, -0.30, 0.25), (0.0, 0.045, 0.045), "Y", None, (1280, 860), 62.0)
    _shoot(work / f"{name}_close.png", (-0.20, -0.05, 0.16), (-0.01, 0.02, 0.07), "Y", None, (1280, 860), 85.0)
    return path
