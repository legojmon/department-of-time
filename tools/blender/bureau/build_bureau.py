"""Models the small bureau props the CC0 scans do not cover.

telephone, handwheel, gauge, date_stamp, wall_switch and letter_tray, each saved as its own
.glb with the moving part as a separate node whose origin is its hinge or axis. Everything is
black, white and grey (docs/art/style-bible.md). Metres; -Y in Blender is the front, which
becomes +Z in Godot.

Run: blender -b --python tools/blender/bureau/build_bureau.py -- <out_dir> [preview.png]
"""

import math
import sys

import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1 :]
OUT = ARGS[0]
PREVIEW = ARGS[1] if len(ARGS) > 1 else ""


def material(name, value, roughness, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (value, value, value, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    mat.diffuse_color = (value, value, value, 1.0)
    mat.roughness = roughness
    mat.metallic = metallic
    return mat


bpy.ops.wm.read_factory_settings(use_empty=True)
BAKELITE = material("bakelite", 0.018, 0.22)
STEEL = material("steel", 0.42, 0.34, 0.9)
IRON = material("cast_iron", 0.09, 0.58, 0.6)
ENAMEL = material("enamel", 0.62, 0.35)
PAPER = material("dial_paper", 0.78, 0.7)
INK = material("ink", 0.02, 0.6)
WOOD = material("wood", 0.12, 0.5)
RUBBER = material("rubber", 0.03, 0.85)


def finish(obj, mat, bevel=0.0, segments=2, smooth=True):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    if bevel > 0.0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(35)
    if smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = True
        mod = obj.modifiers.new("normals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
    return obj


def box(size, at, mat, bevel=0.0, segments=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=at)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, mat, bevel, segments)


def rod(radius, depth, at, mat, axis="Z", bevel=0.0, sides=32, top=None):
    bpy.ops.mesh.primitive_cone_add(
        radius1=radius, radius2=radius if top is None else top, depth=depth, vertices=sides, location=at
    )
    obj = bpy.context.object
    if axis == "Y":  # radius1 faces the front (-Y)
        obj.rotation_euler = (-math.pi / 2, 0, 0)
    elif axis == "X":
        obj.rotation_euler = (0, math.pi / 2, 0)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return finish(obj, mat, bevel)


def ring(major, minor, at, mat, axis="Y", major_segments=48, minor_segments=12):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major,
        minor_radius=minor,
        major_segments=major_segments,
        minor_segments=minor_segments,
        location=at,
    )
    obj = bpy.context.object
    if axis == "Y":
        obj.rotation_euler = (math.pi / 2, 0, 0)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return finish(obj, mat)


def tube(points, radius, mat, resolution=3):
    curve = bpy.data.curves.new("tube", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = resolution
    curve.use_fill_caps = True
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for point, target in zip(spline.bezier_points, points):
        point.co = target
        point.handle_left_type = point.handle_right_type = "AUTO"
    obj = bpy.data.objects.new("tube", curve)
    bpy.context.scene.collection.objects.link(obj)
    for other in bpy.context.selected_objects:
        other.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    return finish(bpy.context.object, mat)


def loft(sections, mat, bevel=0.0):
    """Joins rectangles (half width, half depth, centre y, z) into a tapered solid."""
    verts, faces = [], []
    for half_w, half_d, y, z in sections:
        verts += [(-half_w, y - half_d, z), (half_w, y - half_d, z), (half_w, y + half_d, z), (-half_w, y + half_d, z)]
    for level in range(len(sections) - 1):
        a = level * 4
        for side in range(4):
            nxt = (side + 1) % 4
            faces.append((a + side, a + nxt, a + 4 + nxt, a + 4 + side))
    faces.append((3, 2, 1, 0))
    last = (len(sections) - 1) * 4
    faces.append((last, last + 1, last + 2, last + 3))
    mesh = bpy.data.meshes.new("loft")
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("loft", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return finish(obj, mat, bevel, 4)


def join(name, parts, origin=(0, 0, 0)):
    for obj in bpy.context.selected_objects:
        obj.select_set(False)
    for part in parts:
        bpy.context.view_layer.objects.active = part
        for mod in list(part.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.data.transform(Matrix.Translation(-Vector(origin)))
    obj.location = origin
    return obj


def telephone():
    body = [
        loft(
            [
                (0.108, 0.098, 0.0, 0.012),
                (0.106, 0.096, 0.0, 0.03),
                (0.088, 0.07, 0.014, 0.075),
                (0.066, 0.044, 0.03, 0.108),
            ],
            BAKELITE,
            0.008,
        ),
        box((0.05, 0.05, 0.012), (0, 0.03, 0.112), BAKELITE, 0.004),
    ]
    for x in (-0.085, 0.085):
        for y in (-0.075, 0.075):
            body.append(rod(0.011, 0.012, (x, y, 0.006), RUBBER, sides=16))
    for x in (-0.052, 0.052):  # the cradle's two forks
        body.append(box((0.012, 0.062, 0.012), (x, 0.03, 0.118), BAKELITE, 0.003))
        for y in (0.002, 0.058):
            body.append(box((0.012, 0.009, 0.026), (x, y, 0.133), BAKELITE, 0.003))
    body.append(tube([(-0.07, 0.08, 0.03), (-0.13, 0.11, 0.008), (-0.2, 0.09, 0.005), (-0.25, 0.14, 0.005)], 0.0032, RUBBER))
    base = join("telephone_body", body)

    # The dial sits on the sloping front face.
    slope = math.atan2(0.075 - 0.03, (0.096 - 0.0) - (0.07 - 0.014))
    centre = Vector((0.0, -0.0775, 0.056))
    plate = [rod(0.043, 0.006, (0, 0, 0), STEEL, bevel=0.0015, sides=48), rod(0.037, 0.003, (0, 0, 0.0035), PAPER, sides=48)]
    wheel = [ring(0.0345, 0.0035, (0, 0, 0.007), STEEL, axis="Z"), rod(0.0135, 0.006, (0, 0, 0.007), STEEL, bevel=0.001)]
    for index in range(10):
        angle = math.radians(60 + index * 30)
        wheel.append(ring(0.0062, 0.0012, (0.0245 * math.cos(angle), 0.0245 * math.sin(angle), 0.007), STEEL, "Z", 16, 6))
        plate.append(rod(0.0026, 0.0006, (0.0245 * math.cos(angle), 0.0245 * math.sin(angle), 0.0053), INK, sides=10))
    turn = Matrix.Translation(centre) @ Matrix.Rotation(math.pi / 2 - (math.pi / 2 - slope), 4, "X")
    dial_plate = join("telephone_plate", plate)
    dial_plate.data.transform(turn)
    dial = join("telephone_dial", wheel)
    dial.matrix_world = turn

    grip = [tube([(-0.098, 0, 0.0), (-0.06, 0, 0.022), (0, 0, 0.028), (0.06, 0, 0.022), (0.098, 0, 0.0)], 0.0115, BAKELITE, 5)]
    for side in (-1, 1):
        grip.append(rod(0.026, 0.024, (side * 0.096, 0, -0.012), BAKELITE, bevel=0.004, sides=36, top=0.017))
        grip.append(rod(0.02, 0.002, (side * 0.096, 0, -0.0245), STEEL, sides=24))
    handset = join("telephone_handset", grip)
    handset.location = (0, 0.03, 0.142)
    return [base, dial_plate, dial, handset]


def handwheel():
    stand = [
        rod(0.045, 0.02, (0, -0.01, 0), IRON, "Y", 0.003, 24),
        rod(0.022, 0.09, (0, -0.06, 0), IRON, "Y", 0.002, 24),
        rod(0.032, 0.02, (0, -0.095, 0), IRON, "Y", 0.003, 6),
    ]
    for index in range(4):
        angle = math.pi / 4 + index * math.pi / 2
        stand.append(rod(0.006, 0.008, (0.034 * math.cos(angle), -0.022, 0.034 * math.sin(angle)), STEEL, "Y", sides=6))
    base = join("handwheel_base", stand)
    wheel = [ring(0.125, 0.0125, (0, 0, 0), ENAMEL, "Y", 56, 14), rod(0.028, 0.034, (0, 0, 0), ENAMEL, "Y", 0.004, 28)]
    for index in range(5):
        angle = math.pi / 2 + index * 2 * math.pi / 5
        tip = Vector((0.12 * math.cos(angle), 0, 0.12 * math.sin(angle)))
        bend = Vector((0.07 * math.cos(angle + 0.12), 0.012, 0.07 * math.sin(angle + 0.12)))
        wheel.append(tube([(0, 0, 0), bend, tip], 0.0085, ENAMEL))
    wheel.append(rod(0.011, 0.03, (0, -0.02, 0), STEEL, "Y", 0.002, 6))
    turning = join("handwheel_rim", wheel)
    turning.location = (0, -0.115, 0)
    return [base, turning]


def gauge():
    case = [
        rod(0.012, 0.05, (0, 0, -0.085), STEEL, sides=20),
        rod(0.018, 0.018, (0, 0, -0.07), STEEL, bevel=0.002, sides=6),
        rod(0.066, 0.036, (0, 0, 0), IRON, "Y", 0.004, 48),
        ring(0.0625, 0.006, (0, -0.018, 0), STEEL, "Y", 56, 10),
        rod(0.059, 0.002, (0, -0.0185, 0), PAPER, "Y", sides=48),
    ]
    for index in range(28):
        angle = math.radians(225 - index * 10)
        long = index % 9 == 0
        reach = 0.047 if long else 0.05
        size = (0.0024 if long else 0.0011, 0.0006, 0.013 if long else 0.007)
        tick = box(size, (0, 0, 0), INK)
        tick.data.transform(
            Matrix.Translation((reach * math.cos(angle), -0.0198, reach * math.sin(angle)))
            @ Matrix.Rotation(math.pi / 2 - angle, 4, "Y")
        )
        case.append(tick)
    base = join("gauge_case", case)
    needle = [box((0.0028, 0.0012, 0.05), (0, 0, 0.017), INK), rod(0.006, 0.004, (0, 0, 0), INK, "Y", sides=20)]
    pointer = join("gauge_needle", needle)
    pointer.location = (0, -0.0215, 0)
    return [base, pointer]


def date_stamp():
    parts = [
        rod(0.014, 0.05, (0, 0, 0.088), WOOD, bevel=0.005, sides=28, top=0.017),
        rod(0.009, 0.03, (0, 0, 0.055), STEEL, sides=20),
        box((0.034, 0.02, 0.03), (0, 0, 0.032), STEEL, 0.002),
        box((0.04, 0.026, 0.012), (0, 0, 0.012), IRON, 0.002),
        box((0.036, 0.022, 0.006), (0, 0, 0.003), RUBBER, 0.001),
    ]
    for index in range(4):  # the four date bands' setting wheels
        parts.append(rod(0.0135, 0.0045, (-0.0105 + index * 0.007, 0, 0.034), RUBBER, "X", sides=14))
    return [join("date_stamp", parts)]


def wall_switch():
    parts = [box((0.08, 0.014, 0.12), (0, -0.007, 0), ENAMEL, 0.003), box((0.022, 0.006, 0.034), (0, -0.016, 0), INK, 0.001)]
    for z in (-0.044, 0.044):
        parts.append(rod(0.004, 0.003, (0, -0.0152, z), STEEL, "Y", sides=16))
    parts.append(rod(0.009, 0.5, (0, -0.012, 0.31), STEEL, sides=16))
    parts.append(box((0.034, 0.016, 0.014), (0, -0.01, 0.2), STEEL, 0.002))
    parts.append(box((0.034, 0.016, 0.014), (0, -0.01, 0.46), STEEL, 0.002))
    base = join("switch_plate", parts)
    lever = [rod(0.0055, 0.026, (0, -0.013, 0), STEEL, "Y", 0.002, 16, 0.0035), rod(0.0068, 0.007, (0, -0.026, 0), STEEL, "Y", 0.002, 16)]
    toggle = join("switch_lever", lever)
    toggle.location = (0, -0.014, 0)
    return [base, toggle]


def letter_tray():
    parts = []
    for level in range(2):
        z = 0.012 + level * 0.075
        parts.append(box((0.25, 0.33, 0.003), (0, 0, z), STEEL, 0.0008))
        for x in (-0.125, 0.125):
            parts.append(box((0.003, 0.33, 0.035), (x, 0, z + 0.017), STEEL, 0.0008))
        parts.append(box((0.25, 0.003, 0.035), (0, 0.165, z + 0.017), STEEL, 0.0008))
    for x in (-0.122, 0.122):
        for y in (-0.15, 0.15):
            parts.append(rod(0.004, 0.09, (x, y, 0.045), IRON, sides=12))
    return [join("letter_tray", parts)]


groups = {
    "telephone": telephone(),
    "handwheel": handwheel(),
    "gauge": gauge(),
    "date_stamp": date_stamp(),
    "wall_switch": wall_switch(),
    "letter_tray": letter_tray(),
}
for name, objects in groups.items():
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in objects)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_apply=True)
    triangles = sum(len(p.vertices) - 2 for obj in objects for p in obj.data.polygons)
    print(f"BUREAU {name}: {triangles} triangles, {[obj.name for obj in objects]}")

if PREVIEW:
    spots = {"telephone": (0, 0), "handwheel": (0.42, 0.2), "gauge": (0.68, 0.2), "date_stamp": (0.27, -0.12), "wall_switch": (0.85, 0.2), "letter_tray": (-0.36, 0)}
    for name, (x, y) in spots.items():
        lift = {"handwheel": 0.14, "gauge": 0.12, "wall_switch": 0.07}.get(name, 0.0)
        for obj in groups[name]:
            obj.location += Vector((x, y, lift))
    scene = bpy.context.scene
    floor = box((4, 4, 0.02), (0.2, 0, -0.01), ENAMEL)
    for at, energy in (((-0.8, -1.2, 1.5), 40), ((1.6, -0.6, 1.0), 14)):
        light = bpy.data.lights.new("key", "AREA")
        light.energy = energy
        light.size = 0.7
        lamp = bpy.data.objects.new("key", light)
        lamp.location = at
        lamp.rotation_euler = (Vector((0.2, 0, 0)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(lamp)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.location = (0.2, -1.55, 0.62)
    cam.rotation_euler = (Vector((0.22, 0.05, 0.08)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 48
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.world = bpy.data.worlds.new("w")
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1400, 700
    scene.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
