"""Renders what is seen through the shop windows of the avenue: eight small interiors.

    blender -b --factory-startup --python tools/blender/exterior/render_shop_windows.py -- [k ...]

Each room is dressed with the photo-scanned models the game already ships (CC0, see their
asset.json) and simple shapes, lit by its own lamps, and seen from the pavement. The pictures go
to build/shop_windows/window_<k>.png; bake_street_textures.py puts them on the sign sheet.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
MODELS = os.path.join(REPO, "game", "assets", "models")
OUT = os.path.join(REPO, "build", "shop_windows")
WIDE, HIGH, DEEP, CEILING = 5.2, 2.43, 3.4, 2.9
SILL = 0.35  # the window starts this far above the shop's floor
PIXELS = (1016, 474)

_loaded = {}


def grey(name, value, rough=0.7, metal=0.0, grain=0.0):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (value, value, value, 1)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    if grain:
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 6.0
        noise.inputs["Detail"].default_value = 8.0
        ramp = nodes.new("ShaderNodeMapRange")
        ramp.inputs["To Min"].default_value = value * (1 - grain)
        ramp.inputs["To Max"].default_value = value * (1 + grain)
        links.new(noise.outputs["Fac"], ramp.inputs["Value"])
        links.new(ramp.outputs["Result"], shader.inputs["Base Color"])
    return mat


def glow(name, strength):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    shader.inputs["Emission Strength"].default_value = strength
    return mat


def shared(kind, mat, build):
    """One mesh for every object of a shape and material: hundreds of boxes stay cheap."""
    name = f"{kind}:{mat.name}"
    mesh = bpy.data.meshes.get(name)
    if mesh is None:
        mesh = bpy.data.meshes.new(name)
        shape = bmesh.new()
        build(shape)
        shape.to_mesh(mesh)
        shape.free()
        mesh.materials.append(mat)
    return mesh


def put(mesh, at, size=(1, 1, 1), turn=(0, 0, 0)):
    obj = bpy.data.objects.new(mesh.name, mesh)
    obj.location, obj.scale, obj.rotation_euler = at, size, turn
    bpy.context.scene.collection.objects.link(obj)
    return obj


def box(at, size, mat, turn=0.0):
    return put(shared("box", mat, lambda shape: bmesh.ops.create_cube(shape, size=1)), at, size, (0, 0, turn))


def rod(at, radius, height, mat, top=None):
    top = radius if top is None else top

    def build(shape):
        bmesh.ops.create_cone(shape, cap_ends=True, segments=24, radius1=1, radius2=top / radius, depth=1)
        for face in shape.faces:
            face.smooth = len(face.verts) == 4

    kind = f"rod{top / radius:.2f}"
    return put(shared(kind, mat, build), (at[0], at[1], at[2] + height / 2), (radius, radius, height))


def ball(at, size, mat, shape_it=None, kind="ball"):
    def build(shape):
        bmesh.ops.create_uvsphere(shape, u_segments=28, v_segments=18, radius=1)
        for vert in shape.verts:
            if shape_it:
                shape_it(vert.co)
        for face in shape.faces:
            face.smooth = True

    return put(shared(kind, mat, build), at, size)


def model(name, at, turn=0.0, height=None, width=None):
    """Places a scanned model with its foot at [at]; returns its size there."""
    if name not in _loaded:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, name, name + ".gltf"))
        fresh = [o for o in bpy.data.objects if o not in before]
        parts = [o for o in fresh if o.type == "MESH" and not o.name.lower().endswith(("_col", "-col", "colonly"))]
        bpy.context.view_layer.update()
        corners = [o.matrix_world @ Vector(c) for o in parts for c in o.bound_box]
        low = Vector([min(c[i] for c in corners) for i in range(3)])
        high = Vector([max(c[i] for c in corners) for i in range(3)])
        keep = []
        for part in parts:
            mesh = part.data.copy()
            mesh.transform(part.matrix_world)
            keep.append(mesh)
        for obj in fresh:
            bpy.data.objects.remove(obj)
        _loaded[name] = (keep, low, high)
    meshes, low, high = _loaded[name]
    size = high - low
    k = height / size.z if height else (width / size.x if width else 1.0)
    foot = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z))
    for mesh in meshes:
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.scale = (k, k, k)
        obj.rotation_euler = (0, 0, turn)
        shift = Vector((foot.x * math.cos(turn) - foot.y * math.sin(turn),
                        foot.x * math.sin(turn) + foot.y * math.cos(turn), foot.z)) * k
        obj.location = Vector(at) - shift
    return size * k


def lamp(at, power, size=0.3, wide=None):
    data = bpy.data.lights.new("lamp", "AREA")
    data.energy = power
    data.shape = "RECTANGLE"
    data.size, data.size_y = wide or size, size
    obj = bpy.data.objects.new("lamp", data)
    obj.location = at
    bpy.context.scene.collection.objects.link(obj)


def tube_light(x, y, power=60):
    box((x, y, CEILING - 0.05), (1.25, 0.14, 0.06), grey("fixture", 0.7))
    box((x, y, CEILING - 0.1), (1.18, 0.05, 0.04), glow("tube", 14))
    lamp((x, y, CEILING - 0.14), power, 0.12, 1.2)


def bulb(x, y, z, power=35):
    rod((x, y, z + 0.1), 0.006, CEILING - z - 0.1, grey("cord", 0.02))
    rod((x, y, z), 0.2, 0.14, grey("shade", 0.12, 0.4), 0.05)
    ball((x, y, z), (0.05, 0.05, 0.05), glow("bulb", 40))
    lamp((x, y, z - 0.07), power, 0.12)


def shell(wall=0.42, floor=0.16, dado=None):
    plaster = grey("wall", wall, 0.85, grain=0.25)
    box((0, DEEP + 0.05, CEILING / 2), (WIDE + 2, 0.1, CEILING), plaster)
    for side in (-1, 1):
        box((side * (WIDE / 2 + 0.05), DEEP / 2, CEILING / 2), (0.1, DEEP, CEILING), plaster)
    box((0, DEEP / 2, CEILING + 0.05), (WIDE, DEEP, 0.1), grey("ceiling", 0.5, 0.9, grain=0.1))
    tiles = grey("floor", floor, 0.35, grain=0.3)
    box((0, DEEP / 2, -0.05), (WIDE, DEEP, 0.1), tiles)
    if dado:
        box((0, DEEP - 0.01, 0.5), (WIDE, 0.04, 1.0), grey("dado", dado, 0.4, grain=0.2))


def shelves(rng, x0, x1, y, levels, fill, deep=0.32, wood=0.2):
    mat = grey("shelf", wood, 0.6, grain=0.3)
    for side in (x0, (x0 + x1) / 2, x1):
        box((side, y, CEILING * 0.42), (0.035, deep, CEILING * 0.84), mat)
    for z in levels:
        box(((x0 + x1) / 2, y, z), (x1 - x0, deep, 0.03), mat)
        x = x0 + 0.06
        while x < x1 - 0.12:
            x += fill(rng, x, y - deep * 0.12, z + 0.016)


def packets(rng, x, y, z):
    wide, high = rng.uniform(0.07, 0.17), rng.uniform(0.09, 0.22)
    if rng.random() < 0.3:
        value = rng.choice((0.03, 0.2, 0.5))
        rod((x + 0.045, y, z), 0.04, high * 0.8, grey(f"jar{value}", value, 0.15))
        rod((x + 0.045, y, z + high * 0.8), 0.025, 0.04, grey("lid", 0.6, 0.3))
        return 0.1
    for k in range(rng.choice((1, 1, 2))):
        value = rng.choice((0.08, 0.25, 0.45, 0.7, 0.8))
        box((x + wide / 2, y - 0.02 * k, z + high * (0.5 + k * 0.55) * (1 if k == 0 else 0.98)),
            (wide, 0.1, high if k == 0 else high * 0.1), grey(f"box{value}", value, 0.6))
    return wide + rng.uniform(0.005, 0.04)


def cartons(rng, x, y, z):
    size = model("cardboard_box", (x + 0.2, y, z), rng.uniform(-0.15, 0.15), height=rng.uniform(0.2, 0.32))
    return size.x + rng.uniform(0.03, 0.2)


def volumes(rng, x, y, z):
    thick, high = rng.uniform(0.018, 0.05), rng.uniform(0.17, 0.27)
    value = rng.choice((0.04, 0.09, 0.16, 0.3, 0.5, 0.7))
    lean = rng.uniform(-0.03, 0.03)
    book = box((x + thick / 2, y, z + high / 2), (thick, 0.17, high), grey(f"book{value}", value, 0.55))
    book.rotation_euler[1] = lean
    if rng.random() < 0.5:
        box((x + thick / 2, y - 0.0865, z + high * 0.72), (thick * 0.98, 0.002, 0.02), grey("gilt", 0.75, 0.4))
    return thick + 0.003


def coat(x, y, value):
    """A garment on a hanger: a flattened, folded bag."""
    def fold(co):
        co.z = math.copysign(abs(co.z) ** 0.45, co.z)  # square shoulders and a straight hem
        t = (1 - co.z) / 2
        wide = (0.5 + 0.5 * min(t * 4, 1)) * (1 + 0.12 * math.sin(math.atan2(co.y, co.x) * 7))
        co.x, co.y = co.x * wide, co.y * wide

    ball((x, y, 1.18), (0.07, 0.24, 0.52), grey(f"cloth{value}", value, 0.9), fold, "coat")
    rod((x, y, 1.68), 0.004, 0.1, grey("wire", 0.5, 0.3, 1.0))


def table(x, y, value=0.25):
    rod((x, y, 0.71), 0.36, 0.035, grey(f"top{value}", value, 0.3))
    rod((x, y, 0.0), 0.03, 0.71, grey("leg", 0.05, 0.3))
    rod((x, y, 0.0), 0.2, 0.025, grey("leg", 0.05, 0.3))


def counter(x0, x1, y, height=0.95, value=0.18):
    box(((x0 + x1) / 2, y, height / 2), (x1 - x0, 0.5, height), grey(f"counter{value}", value, 0.5, grain=0.3))
    box(((x0 + x1) / 2, y - 0.02, height + 0.02), (x1 - x0 + 0.08, 0.58, 0.04), grey("slab", 0.55, 0.2))


def pharmacy(rng):
    shell(0.5, 0.3)
    shelves(rng, -2.5, 2.5, DEEP - 0.2, (0.4, 0.75, 1.1, 1.45, 1.8, 2.15), packets, wood=0.55)
    counter(-2.1, 1.3, 1.7, 0.95, 0.6)
    for x in (-1.7, -1.2, 0.6):
        packets(rng, x, 1.55, 1.0)
    model("wall_clock", (1.9, DEEP - 0.42, 2.3), 0.0, height=0.36)
    model("stool_metal", (1.9, 1.3, 0), 0.4)
    model("potted_plant", (-2.2, 0.55, 0), 0.0, height=1.05)
    tube_light(-1.2, 1.6), tube_light(1.2, 1.6)


def tearoom(rng):
    shell(0.16, 0.08, 0.06)
    for x, y in ((-1.7, 0.9), (0.1, 1.5), (1.8, 0.8), (-0.9, 2.5), (1.2, 2.6)):
        table(x, y, 0.3)
        model("tea_cups", (x, y, 0.745), rng.uniform(0, 6), width=0.42)
        for a in (0.4, 2.9):
            model("stool_metal", (x + 0.62 * math.cos(a), y + 0.62 * math.sin(a), 0), a)
        bulb(x, y, 1.75, 22)
    model("potted_plant", (2.25, 0.4, 0), 1.0, height=1.35)
    model("potted_plant", (-2.3, 2.7, 0), 2.0, height=1.5)
    model("wall_clock", (0, DEEP - 0.12, 2.0), 0.0, height=0.4)


def bookshop(rng):
    shell(0.3, 0.1)
    for x0, x1 in ((-2.55, -0.1), (0.1, 2.55)):
        shelves(rng, x0, x1, DEEP - 0.2, (0.15, 0.5, 0.85, 1.2, 1.55, 1.9, 2.25), volumes, 0.28, 0.12)
    box((0, 1.4, 0.4), (3.0, 0.8, 0.8), grey("stand", 0.14, 0.6, grain=0.3))
    x = -1.35
    while x < 1.3:
        for k in range(rng.randint(3, 9)):
            value = rng.choice((0.06, 0.15, 0.35, 0.6, 0.75))
            box((x, 1.35 + rng.uniform(-0.02, 0.02), 0.82 + k * 0.034), (0.19, 0.26, 0.032),
                grey(f"pile{value}", value, 0.5), rng.uniform(-0.1, 0.1))
        x += 0.26
    model("books_encyclopedia", (1.9, 0.9, 0), 0.0, width=0.6)
    bulb(-1.1, 1.4, 2.05, 45), bulb(1.1, 1.4, 2.05, 45)


def workshop(rng):
    shell(0.32, 0.12)
    model("shelving_metal", (-1.55, DEEP - 0.4, 0), 0.0, height=2.1)
    model("shelving_metal", (1.35, DEEP - 0.4, 0), 0.0, height=2.1)
    shelves(rng, -0.4, 0.5, DEEP - 0.15, (0.6, 1.0, 1.4, 1.8), cartons, 0.35, 0.2)
    counter(-1.6, 1.9, 1.35, 0.85, 0.12)
    model("desk_lamp", (0.9, 1.3, 0.9), 2.4)
    for k in range(4):
        value = (0.1, 0.35, 0.6, 0.2)[k]
        at = -1.3 + k * 0.5
        box((at, 1.4, 1.05 + 0.04 * (k % 2)), (0.42, 0.26, 0.28 + 0.08 * (k % 2)), grey(f"set{value}", value, 0.35))
        rod((at + 0.13, 1.262, 1.05), 0.035, 0.012, grey("dial", 0.8, 0.2, 0.8)).rotation_euler = (math.pi / 2, 0, 0)
        box((at - 0.06, 1.266, 1.06), (0.2, 0.01, 0.16), grey("cloth", 0.03, 0.9))
    for k in range(5):
        model("cardboard_box", (-2.1 + (k % 2) * 0.35, 0.7 + (k // 2) * 0.1, 0.28 * (k // 2)), rng.uniform(-0.3, 0.3),
              height=0.28)
    model("waste_bin", (2.2, 0.8, 0), 0.0, height=0.4)
    tube_light(0, 1.5, 70)


def office(rng):
    shell(0.45, 0.14, 0.2)
    model("office_desk", (-0.9, 1.9, 0), 0.0)
    model("office_chair", (-0.9, 2.65, 0), 0.3)
    model("desk_lamp", (-1.4, 1.9, 0.74), 0.6)
    model("notepads", (-0.7, 1.75, 0.75), 0.3, width=0.3)
    model("drawer_cabinet", (1.2, DEEP - 0.4, 0), 0.0, height=1.3)
    model("drawer_cabinet", (1.75, DEEP - 0.4, 0), 0.0, height=1.3)
    model("cardboard_box", (1.5, DEEP - 0.4, 1.3), 0.2, height=0.28)
    model("wall_clock", (0.3, DEEP - 0.12, 2.0), 0.0, height=0.36)
    for k in range(3):  # maps and notices on the wall
        box((-2.0 + k * 0.72, DEEP - 0.01, 1.75), (0.6, 0.012, 0.82), grey(f"map{k}", 0.75 - k * 0.12, 0.8, grain=0.5))
    for x in (0.6, 1.15):
        model("stool_metal", (x, 1.2, 0), rng.uniform(0, 3))
    model("potted_plant", (2.2, 0.7, 0), 0.0, height=1.2)
    tube_light(-0.6, 1.8, 75)


def bakery(rng):
    shell(0.6, 0.28, 0.5)
    counter(-2.2, 2.2, 1.0, 0.8, 0.5)
    for k in range(6):
        x = -1.85 + k * 0.72
        rod((x, 0.95, 0.84), 0.04, 0.1 + 0.08 * (k % 2), grey("stand2", 0.7, 0.2))
        rod((x, 0.95, 0.94 + 0.08 * (k % 2)), 0.2, 0.012, grey("plate", 0.85, 0.15))
        model("birthday_cake", (x, 0.95, 0.952 + 0.08 * (k % 2)), rng.uniform(0, 6), width=0.32)
    shelves(rng, -2.4, 1.0, DEEP - 0.2, (0.9, 1.3, 1.7, 2.1), loaves, 0.4, 0.5)
    model("wall_clock", (1.8, DEEP - 0.12, 2.05), 0.0, height=0.36)
    model("tea_cups", (1.9, 1.05, 0.84), 0.0, width=0.4)
    bulb(-1.4, 1.2, 1.95, 40), bulb(0.1, 1.2, 1.95, 40), bulb(1.6, 1.2, 1.95, 40)


def loaves(rng, x, y, z):
    ball((x + 0.13, y, z + 0.06), (0.12, 0.09, 0.07), grey("crust", 0.22, 0.6, grain=0.5))
    return rng.uniform(0.25, 0.33)


def tailor(rng):
    shell(0.36, 0.12)
    rail = grey("rail", 0.5, 0.25, 1.0)
    for y, x0 in ((2.6, -2.2), (1.7, 0.4)):
        bar = rod((x0, y, 1.78), 0.014, 1.9, rail)
        bar.rotation_euler = (0, math.pi / 2, 0)
        bar.location = (x0 + 0.95, y, 1.78)
        for x in (x0, x0 + 1.9):
            rod((x, y, 0), 0.014, 1.78, rail)
        x = x0 + 0.08
        while x < x0 + 1.84:
            coat(x, y, rng.choice((0.03, 0.05, 0.1, 0.2, 0.45, 0.75)))
            x += rng.uniform(0.1, 0.17)
    # A dressmaker's bust and a mirror.
    rod((-1.4, 1.0, 0), 0.02, 1.0, grey("leg", 0.05, 0.3))
    rod((-1.4, 1.0, 0), 0.2, 0.03, grey("leg", 0.05, 0.3))

    def waist(co):
        co.x *= 1 - 0.25 * math.cos(co.z * 3 + 0.4)

    ball((-1.4, 1.0, 1.26), (0.2, 0.13, 0.34), grey("linen", 0.55, 0.9, grain=0.15), waist, "bust")
    box((-0.4, DEEP - 0.05, 1.2), (0.7, 0.05, 1.7), grey("frame", 0.08, 0.4))
    box((-0.4, DEEP - 0.08, 1.2), (0.6, 0.01, 1.6), grey("mirror", 0.8, 0.03, 1.0))
    counter(-0.7, 0.2, 1.2, 0.85, 0.2)
    model("desk_lamp", (-0.3, 1.2, 0.9), 0.0)
    bulb(-1.2, 1.6, 2.1, 45), bulb(1.3, 1.1, 2.1, 45)


def diner(rng):
    shell(0.5, 0.2, 0.32)
    for x, y in ((-1.7, 1.0), (0.05, 1.1), (1.8, 1.0), (-0.9, 2.3), (1.0, 2.3)):
        box((x, y, 0.72), (1.05, 0.65, 0.035), grey("formica", 0.62, 0.25))
        for dx in (-0.45, 0.45):
            for dy in (-0.25, 0.25):
                rod((x + dx, y + dy, 0), 0.014, 0.71, grey("chrome", 0.7, 0.2, 1.0))
        for dx in (-0.3, 0.3):
            model("stool_metal", (x + dx, y - 0.55, 0), rng.uniform(0, 3))
        rod((x + 0.32, y + 0.1, 0.74), 0.035, 0.13, grey("tin", 0.7, 0.25, 1.0))
        rod((x + 0.2, y + 0.14, 0.74), 0.028, 0.16, grey("soy", 0.03, 0.1))
    for k in range(7):  # the menu, one strip for each dish
        box((-1.9 + k * 0.42, DEEP - 0.01, 2.0), (0.2, 0.014, 0.75), grey("strip", 0.8, 0.8))
        for m in range(4):
            box((-1.9 + k * 0.42, DEEP - 0.022, 2.24 - m * 0.16), (0.1, 0.004, 0.09), grey("ink", 0.02, 0.8))
    model("wall_clock", (1.7, DEEP - 0.12, 2.1), 0.0, height=0.36)
    tube_light(-1.2, 1.5, 65), tube_light(1.2, 1.5, 65)


ROOMS = [pharmacy, tearoom, bookshop, workshop, office, bakery, tailor, diner]


# ---------------------------------------------------------------- upper floors, seen from below


def upper_room(lit):
    """A plain office behind an upper window: the ceiling is what the street sees."""
    plaster = grey("wall", 0.4, 0.85, grain=0.25)
    box((0, 4.05, 1.3), (7, 0.1, 3.4), plaster)
    for side in (-1, 1):
        box((side * 2.6, 2, 1.3), (0.1, 4, 3.4), plaster)
    box((0, 2.2, 2.05), (5.2, 4.4, 0.06), grey("ceiling", 0.55, 0.9, grain=0.1))
    box((0, 0.16, -0.03), (1.6, 0.26, 0.05), grey("sill", 0.4, 0.5))
    if lit:
        for y in (1.0, 2.6):
            box((0, y, 1.97), (1.3, 0.14, 0.06), grey("fixture", 0.7))
            box((0, y, 1.93), (1.2, 0.05, 0.03), glow("tube", 10))
            lamp((0, y, 1.9), 45, 0.12, 1.2)
    lamp((0, -1.2, 1.4), 26, 1.6)  # what daylight there is, on the things behind the glass


def slats(top, bottom, tilt, bent=()):
    mat = grey("slat", 0.62, 0.45)
    z, k = top, 0
    while z > bottom:
        droop = 0.09 if k in bent else 0.0
        put(shared("box", mat, lambda shape: bmesh.ops.create_cube(shape, size=1)), (0, 0.1, z), (1.5, 0.05, 0.003),
            (tilt, droop, 0))
        z, k = z - 0.045, k + 1
    box((0, 0.1, top + 0.02), (1.5, 0.05, 0.04), mat)
    for x in (-0.5, 0.5):
        box((x, 0.07, (top + bottom) / 2), (0.006, 0.004, top - bottom), grey("cord", 0.3))


def drape(x0, x1, value, depth=0.05, folds=9):
    def wave(shape):
        steps = 96
        rows = [[shape.verts.new((i / steps - 0.5, math.sin(i / steps * folds * math.tau) * 0.5
                                  + 0.25 * math.sin(i / steps * folds * 2.3 * math.tau + 1.0), z))
                 for i in range(steps + 1)] for z in (-0.5, 0.5)]
        for i in range(steps):
            shape.faces.new((rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i])).smooth = True

    put(shared(f"drape{folds}", grey(f"drape{value}", value, 0.9), wave), ((x0 + x1) / 2, 0.14, 0.75), (x1 - x0, depth, 1.6))


def sash_blind(_rng):
    upper_room(False)
    slats(1.48, 0.0, 1.05, (9, 10, 21))


def sash_half_blind(_rng):
    upper_room(True)
    slats(1.48, 0.7, 0.35, (14,))
    model("potted_plant", (0.35, 0.25, 0), 0.0, height=0.45)


def sash_curtains(_rng):
    upper_room(True)
    drape(-0.75, -0.3, 0.5, folds=5), drape(0.36, 0.75, 0.5, folds=5)


def sash_drawn(_rng):
    upper_room(False)
    drape(-0.76, 0.03, 0.34, folds=8), drape(-0.02, 0.76, 0.34, folds=8)


def sash_files(rng):
    upper_room(True)
    x = -0.72
    while x < 0.5:
        x += volumes(rng, x, 0.2, 0.0)
    model("cardboard_box", (0.42, 0.3, 0.0), 0.2, height=0.42)
    model("cardboard_box", (-0.35, 0.42, 0.24), -0.1, height=0.36)


def sash_empty(_rng):
    upper_room(True)
    model("ceiling_fluorescent", (1.0, 1.7, 1.86), 0.0)


def sash_papered(rng):
    upper_room(False)
    for row in range(3):
        for column in range(3):
            sheet = grey(f"news{(row + column) % 3}", 0.42 + 0.09 * ((row * 2 + column) % 3), 0.9, grain=0.4)
            obj = box((-0.5 + column * 0.5, 0.06 + 0.002 * column, 0.25 + row * 0.5), (0.53, 0.001, 0.52), sheet)
            obj.rotation_euler[1] = rng.uniform(-0.05, 0.05)
            for line in range(9):
                box((-0.5 + column * 0.5, 0.05, 0.06 + row * 0.5 + line * 0.045), (0.4, 0.001, 0.014), grey("ink", 0.05))


def sash_shade(_rng):
    upper_room(True)
    box((0, 0.1, 1.05), (1.46, 0.003, 0.9), grey("holland", 0.6, 0.85, grain=0.12))
    box((0, 0.1, 0.59), (1.46, 0.02, 0.03), grey("shelf", 0.2, 0.6))
    rod((0, 0.09, 0.42), 0.003, 0.17, grey("cord", 0.3))
    model("desk_lamp", (-0.35, 0.3, 0.0), 1.0, height=0.45)


def sash_plants(_rng):
    upper_room(True)
    for x, height in ((-0.48, 0.62), (0.02, 0.8), (0.5, 0.5)):
        model("potted_plant", (x, 0.28, 0.0), x * 5, height=height)


SASHES = [sash_blind, sash_half_blind, sash_curtains, sash_drawn, sash_files, sash_empty, sash_papered, sash_shade,
          sash_plants]


def camera(wide=WIDE, high=HIGH, sill=SILL, away=5.5, eye=1.35):
    """Square to the window plane, with the lens shifted to it: a picture that fits the opening."""
    data = bpy.data.cameras.new("eye")
    data.sensor_width = 36.0
    data.lens = 36.0 * away / wide
    data.sensor_fit = "HORIZONTAL"
    obj = bpy.data.objects.new("eye", data)
    obj.location = (0, -away, eye)
    obj.rotation_euler = (math.pi / 2, 0, 0)
    data.shift_y = (sill + high / 2 - eye) / wide
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.scene.camera = obj


def picture(name, room, seed, size, samples, **view):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _loaded.clear()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.adaptive_threshold = 0.04
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 2  # two runs side by side leave the machine usable
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world = bpy.data.worlds.new("dusk")
    scene.world.color = (0.02, 0.02, 0.02)
    room(random.Random(seed))
    camera(**view)
    scene.render.image_settings.color_mode = "BW"
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print(f"{name}: {room.__name__}")


def main():
    """Words are numbers of shop windows, or s0..s8 for the upper windows. None: everything."""
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    words = words or [str(k) for k in range(len(ROOMS))] + [f"s{k}" for k in range(len(SASHES))]
    os.makedirs(OUT, exist_ok=True)
    for word in words:
        k = int(word.lstrip("s"))
        if word[0] == "s":
            picture(f"sash_{k}", SASHES[k], 200 + k, (472, 456), 40, wide=1.5, high=1.45, sill=0.0, away=6.0, eye=-3.6)
        else:
            picture(f"window_{k}", ROOMS[k], 100 + k, PIXELS, 56)


main()
