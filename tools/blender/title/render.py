"""Renders the title vista from build/title/title.blend.

    blender -b build/title/title.blend --python tools/blender/title/render.py -- \
        --layer=all|world|near|figure --height=396 --samples=24 --out=<path without extension> [--png]

`--light=lamp` leaves only the shelter's lamp burning; `--turn=<degrees>` turns the head of the
person. Layers: `world` is everything except the shelter side and the person (whose shadows and
reflections stay in it), `near` the shelter, bench and pole alone, `figure` the person alone, `sign` the hanging stop plate.
The minute hand (`hand`) is left out of every plate: the game draws it.
"""

from __future__ import annotations

import ctypes
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


LAMP_POWER = 80.0
LAMP_GLOW = 20.0


def option(name: str, fallback: str) -> str:
    for argument in sys.argv:
        if argument.startswith("--%s=" % name):
            return argument.split("=", 1)[1]
    return fallback


def only_lamp(scene: bpy.types.Scene) -> None:
    """Puts out everything but the shelter's lamp, haze included."""
    for light in bpy.data.lights:
        light.energy = LAMP_POWER if light.name == "Lamp" else 0.0
    for node in scene.world.node_tree.nodes:
        if node.type == "BACKGROUND":
            node.inputs["Strength"].default_value = 0.0
    for mat in bpy.data.materials:
        if mat.node_tree is None:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "EMISSION":
                socket = node.inputs["Strength"]
                for link in list(socket.links):
                    mat.node_tree.links.remove(link)
                socket.default_value = LAMP_GLOW if mat.name == "lamp_bulb" else 0.0


def turn_head(degrees: float) -> None:
    """Turns the hooded head to the left; the cloth on the shoulders follows less and less."""
    if degrees == 0.0:
        return
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or not obj.name.startswith(("HeroCoat", "HeroBody")):
            continue
        for vertex in obj.data.vertices:
            x, y, z = vertex.co
            high = min(max((z - 1.415) / 0.20, 0.0), 1.0)
            wide = min(max((math.hypot(x, y) - 0.155) / 0.08, 0.0), 1.0)
            weight = high * high * (3.0 - 2.0 * high) * (1.0 - wide * (1.0 - high))
            angle = math.radians(degrees) * weight
            vertex.co = (x * math.cos(angle) - y * math.sin(angle), x * math.sin(angle) + y * math.cos(angle), z)
        obj.data.update()


def stay_in_background() -> None:
    """Renders take long; leave the computer usable (below normal priority on Windows)."""
    if sys.platform == "win32":
        kernel = ctypes.windll.kernel32
        kernel.GetCurrentProcess.restype = ctypes.c_void_p
        kernel.SetPriorityClass(ctypes.c_void_p(kernel.GetCurrentProcess()), 0x4000)


def main() -> None:
    stay_in_background()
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
    scene.render.film_transparent = layer in ("near", "figure", "sign")
    border = option("border", "")
    if border:
        x0, x1, y0, y1 = (float(v) for v in border.split(","))
        scene.render.use_border = True
        scene.render.use_crop_to_border = "--crop" in sys.argv
        scene.render.border_min_x, scene.render.border_max_x = x0, x1
        scene.render.border_min_y, scene.render.border_max_y = y0, y1
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        own = obj.get("layer", "world")
        if layer != "all":
            obj.visible_camera = own == layer
        if own == "hand" and layer != "all":
            obj.hide_render = True  # Its shadow would stay behind when it moves.
    if option("light", "") == "lamp":
        only_lamp(scene)
    turn_head(float(option("turn", "0")))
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
