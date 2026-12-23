"""Models and renders the steel clip of the menus' clipboard as a cut-out with its shadow.

    blender -b --python tools/blender/title/clip.py

Seen straight on from above, lit from the upper right. The picture is 336 x 168 interface
pixels at twice the size; 100 of those pixels are one Blender unit.
"""

from __future__ import annotations

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import plan  # noqa: E402
from kit import Mesh, Nodes, new_material, solid  # noqa: E402

WIDTH, HEIGHT = 336, 168
ANCHOR = (168.0, 92.0)  # Where the top edge of the form lies in the picture.
OUT = os.path.join(plan.ROOT, "game", "ui", "menus", "board", "clip.png")


def steel(name: str, grey: float, rough: float) -> bpy.types.Material:
    """Nickel-plated sheet: drawn lines, rubbed edges, small dents."""
    mat, n = new_material(name)
    pos = n.add("ShaderNodeTexCoord").outputs["Object"]
    lines = n.noise(n.scaled(pos, (1.6, 90.0, 90.0)), 2.2, 4.0, 0.6)
    marks = n.noise(pos, 3.1, 7.0, 0.65)
    value = n.math("MULTIPLY", n.ramp(marks, 0.25, 0.8, 1.12, 0.66), grey)
    roughness = n.math("ADD", n.ramp(lines, 0.3, 0.7, rough * 0.8, rough * 1.25), n.ramp(marks, 0.45, 0.8, 0.0, 0.16))
    relief = n.add("ShaderNodeBump", {"Height": n.noise(pos, 1.7, 3.0), "Strength": 0.16, "Distance": 0.06})
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": n.grey(value), "Metallic": 1.0, "Roughness": roughness})
    n.tree.links.new(relief.outputs[0], bsdf.inputs["Normal"])
    out = n.add("ShaderNodeOutputMaterial")
    n.tree.links.new(bsdf.outputs[0], out.inputs[0])
    return mat


def pressed_plate() -> Mesh:
    """The jaw: a sheet bent over the form, its lower lip curled down, two pressed ribs."""
    out = Mesh()
    columns, rows = 72, 40
    half = 1.18
    pts = []
    for j in range(rows + 1):
        v = j / rows  # 0 at the hinge, 1 at the lip.
        for i in range(columns + 1):
            u = i / columns * 2.0 - 1.0
            # Narrower at the hinge, with full round shoulders.
            reach = half * (0.80 + 0.20 * math.sin(min(v / 0.42, 1.0) * math.pi / 2))
            y = 0.36 - 0.80 * v
            z = 0.235 * math.cos(v * math.pi / 2) ** 0.8 + 0.055
            z += 0.018 * math.exp(-((v - 0.34) / 0.055) ** 2) * (1.0 if abs(u) < 0.80 else 0.0)
            z += 0.030 * math.exp(-((v - 0.97) / 0.045) ** 2)
            fall = max(abs(u) - 0.955, 0.0) / 0.045
            z -= 0.05 * fall * fall
            pts.append((u * reach, y, z))
    faces = [(j * (columns + 1) + i, (j + 1) * (columns + 1) + i, (j + 1) * (columns + 1) + i + 1,
              j * (columns + 1) + i + 1) for j in range(rows) for i in range(columns)]
    out.add(pts, faces)
    return out


def main() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    plated = steel("plated", 0.62, 0.24)
    dark = steel("dark", 0.36, 0.34)
    jaw = pressed_plate().build("Jaw", [plated], smooth=60.0)
    jaw.modifiers.new("Thick", "SOLIDIFY").thickness = 0.022
    base = Mesh()
    base.box((-1.30, 0.20, 0.0), (1.30, 0.46, 0.035))
    base.build("Base", [dark], bevel=0.018, segments=3)
    hinge = Mesh()
    hinge.tube([(-1.02, 0.385, 0.215), (1.02, 0.385, 0.215)], 0.062, 28)
    for side in (-1.0, 1.0):
        hinge.tube([(side * 1.02, 0.385, 0.215), (side * 1.055, 0.385, 0.215)], 0.078, 24)
        hinge.box((side * 0.93 - 0.035, 0.30, 0.02), (side * 0.93 + 0.035, 0.45, 0.2))
    hinge.build("Hinge", [dark], smooth=50.0)
    loop = Mesh()  # Hanging loop of bent wire.
    path = [(-0.30, 0.40, 0.10)]
    path += [(-0.30 * math.cos(a), 0.52 + 0.20 * math.sin(a), 0.10) for a in [math.pi * k / 24 for k in range(25)]]
    path.append((0.30, 0.40, 0.10))
    loop.tube(path, 0.021, 14)
    loop.build("Loop", [plated], smooth=60.0)
    rivets = Mesh()
    for side in (-1.0, 1.0):
        rivets.lathe([(0.0, 0.075), (0.03, 0.07), (0.05, 0.05), (0.056, 0.035)], 24, 0)
        for index in range(len(rivets.verts) - 96, len(rivets.verts)):
            x, y, z = rivets.verts[index]
            rivets.verts[index] = (x + side * 1.215, y + 0.33, z)
    rivets.build("Rivets", [plated], smooth=60.0)
    # What it lies on takes only its shadow.
    ground = Mesh()
    ground.add([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [(0, 1, 2, 3)])
    ground.build("Ground", [solid("matte", 0.5, 1.0)], smooth=None).is_shadow_catcher = True

    data = bpy.data.cameras.new("Above")
    data.lens_unit = "MILLIMETERS"
    data.sensor_fit = "HORIZONTAL"
    data.sensor_width = 36.0
    distance = 11.0
    data.lens = 36.0 * distance / (WIDTH / 100.0)
    camera = bpy.data.objects.new("Above", data)
    camera.location = (0.0, (ANCHOR[1] - HEIGHT * 0.5) / 100.0, distance)
    scene.collection.objects.link(camera)
    scene.camera = camera
    for name, at, size, power in (("Key", (3.4, 3.2, 4.2), 0.9, 210.0), ("Fill", (-4.5, -1.5, 5.0), 4.0, 26.0),
                                  ("Strip", (0.6, 5.5, 2.4), 1.6, 70.0)):
        light = bpy.data.lights.new(name, "AREA")
        light.size = size
        light.energy = power
        lamp = bpy.data.objects.new(name, light)
        lamp.location = at
        lamp.rotation_euler = (-camera.location.copy() * 0 + lamp.location).to_track_quat("Z", "Y").to_euler()
        scene.collection.objects.link(lamp)
    world = bpy.data.worlds.new("Room")
    scene.world = world
    world.use_nodes = True
    n = Nodes(world.node_tree)
    world.node_tree.nodes.clear()
    split = n.add("ShaderNodeSeparateXYZ")
    n.tree.links.new(n.add("ShaderNodeTexCoord").outputs["Generated"], split.inputs[0])
    # The street behind it: open sky above the page, dark shelter below.
    value = n.math("ADD", n.ramp(split.outputs[1], -0.35, 0.45, 0.035, 0.62), n.ramp(split.outputs[0], 0.0, 0.7, 0.0, 0.22))
    back = n.add("ShaderNodeBackground", {"Color": n.grey(value), "Strength": 0.8})
    n.tree.links.new(back.outputs[0], n.add("ShaderNodeOutputWorld").inputs[0])

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 160
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 5
    scene.render.resolution_x, scene.render.resolution_y = WIDTH * 2, HEIGHT * 2
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    settings = scene.render.image_settings
    settings.file_format = "PNG"
    settings.color_mode = "RGBA"
    scene.render.filepath = OUT
    bpy.ops.render.render(write_still=True)


main()
