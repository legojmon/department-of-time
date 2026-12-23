"""Renders the title vista from build/title/title.blend.

    blender -b build/title/title.blend --python tools/blender/title/render.py -- \
        --layer=all|world|near|figure --height=396 --samples=24 --out=<path without extension> [--png]

Layers: `world` is everything except the shelter side and the person (whose shadows and
reflections stay in it), `near` the shelter, bench and pole alone, `figure` the person alone.
"""

from __future__ import annotations

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def option(name: str, fallback: str) -> str:
    for argument in sys.argv:
        if argument.startswith("--%s=" % name):
            return argument.split("=", 1)[1]
    return fallback


def main() -> None:
    scene = bpy.context.scene
    layer = option("layer", "all")
    height = int(option("height", "396"))
    out = option("out", "")
    scene.render.engine = "CYCLES"
    cycles = scene.cycles
    cycles.device = "CPU"
    cycles.samples = int(option("samples", "24"))
    cycles.use_adaptive_sampling = True
    cycles.adaptive_threshold = float(option("noise", "0.03"))
    cycles.use_denoising = True
    cycles.denoiser = "OPENIMAGEDENOISE"
    cycles.max_bounces = 6
    cycles.diffuse_bounces = 3
    cycles.glossy_bounces = 3
    cycles.transmission_bounces = 3
    cycles.sample_clamp_indirect = 3.0
    cycles.sample_clamp_direct = 0.0
    cycles.blur_glossy = 0.6
    cycles.caustics_reflective = False
    cycles.caustics_refractive = False
    scene.render.threads_mode = "FIXED"
    scene.render.threads = int(option("threads", "5"))
    scene.render.resolution_y = height
    scene.render.resolution_x = int(round(height * 16 / 9 / 2)) * 2
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = layer in ("near", "figure")
    border = option("border", "")
    if border:
        x0, x1, y0, y1 = (float(v) for v in border.split(","))
        scene.render.use_border = True
        scene.render.use_crop_to_border = "--crop" in sys.argv
        scene.render.border_min_x, scene.render.border_max_x = x0, x1
        scene.render.border_min_y, scene.render.border_max_y = y0, y1
    if layer != "all":
        for obj in scene.objects:
            if obj.type == "MESH":
                obj.visible_camera = obj.get("layer", "world") == layer
    settings = scene.render.image_settings
    if "--png" in sys.argv:
        settings.file_format = "PNG"
        settings.color_mode = "RGB"
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
        scene.view_settings.exposure = float(option("exposure", "1.0"))
    else:
        settings.file_format = "OPEN_EXR"
        settings.color_mode = "RGBA"
        settings.color_depth = "16"
        settings.exr_codec = "ZIP"
    scene.render.filepath = out
    scene.render.use_file_extension = True
    bpy.ops.render.render(write_still=True)


main()
