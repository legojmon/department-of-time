"""Makes the person in the yellow raincoat: body, cloth-simulated coat, boots and case.

    blender -b --python tools/blender/title/raincoat.py [-- --frames=44]

The person faces +Y with the feet on Z = 0. The coat starts as a wide shell around the body and
is dropped onto it, so its folds are those of heavy wet cloth. Saved as build/title/hero.blend.
"""

from __future__ import annotations

import math
import os
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import plan  # noqa: E402
from kit import Mesh, Nodes, finish, new_material, solid  # noqa: E402
from people import Field  # noqa: E402

ELBOWS = {-1.0: (-0.272, -0.030, 1.135), 1.0: (0.270, -0.050, 1.140)}
WRISTS = {-1.0: (-0.322, 0.030, 0.880), 1.0: (0.312, 0.050, 0.895)}
HEM = 0.44


def body_field(step: float, grow: float = 0.0) -> Field:
    f = Field((-0.62, -0.56, 0.0), (0.62, 0.56, 1.92), step)
    f.limb([(0, 0, 0.94), (0, 0.005, 1.15), (0, -0.01, 1.33)], [0.145 + grow, 0.125 + grow, 0.145 + grow], 0.05, 0.78)
    f.limb([(-0.165, -0.01, 1.41), (0.165, -0.01, 1.41)], [0.062 + grow, 0.062 + grow], 0.05)
    f.limb([(0, 0, 1.40), (0, 0.02, 1.55)], [0.06 + grow, 0.055 + grow], 0.03)
    f.blob((0, 0.035, 1.625), (0.082 + grow, 0.102 + grow, 0.118 + grow), 0.03)
    for side in (-1.0, 1.0):
        f.limb([(side * 0.178, -0.01, 1.40), ELBOWS[side], WRISTS[side]], [0.055 + grow, 0.045 + grow, 0.036 + grow], 0.02)
        spread = 0.115
        ahead = 0.035 if side < 0 else -0.03
        f.limb([(side * 0.09, 0, 0.92), (side * 0.105, ahead + 0.02, 0.50), (side * spread, ahead, 0.10)],
               [0.095 + grow, 0.066 + grow, 0.05 + grow], 0.03)
    return f


def coat_field(step: float) -> Field:
    f = Field((-0.70, -0.62, 0.30), (0.70, 0.62, 1.92), step)
    rows = [(1.50, 0.105, 0.105, 0.0), (1.455, 0.170, 0.125, -0.01), (1.40, 0.212, 0.142, -0.012), (1.25, 0.210, 0.165, -0.01),
            (1.05, 0.205, 0.185, 0.0), (0.86, 0.218, 0.215, 0.0), (0.74, 0.285, 0.265, 0.0), (HEM - 0.1, 0.420, 0.375, 0.0)]
    f.skirt(rows, 0.045, 7.0, 0.8, 0.0)
    for side in (-1.0, 1.0):
        e, w = ELBOWS[side], WRISTS[side]
        beyond = tuple(w[i] + (w[i] - e[i]) * 0.18 for i in range(3))
        f.limb([(side * 0.158, -0.01, 1.385), e, w, beyond], [0.076, 0.068, 0.070, 0.071], 0.02)
    # The hood: fuller at the back, coming to a soft peak above the brow.
    hood = Field((-0.70, -0.62, 0.30), (0.70, 0.62, 1.92), step)
    hood.blob((0, 0.030, 1.645), (0.118, 0.148, 0.140), 0.0)
    hood.blob((0, -0.045, 1.625), (0.112, 0.112, 0.118), 0.05)
    hood.limb([(0, -0.02, 1.735), (0, 0.10, 1.750)], [0.050, 0.045], 0.05)
    # Below the crown the cloth is loose: it hangs out over the collar and rests on the shoulders.
    hood.limb([(0, -0.030, 1.565), (0, -0.030, 1.47)], [0.118, 0.150], 0.05, 0.86)
    f.join(hood.d, 0.035)
    return f


def cut(obj: bpy.types.Object) -> None:
    """Opens the hem, the cuffs and the face of the coat."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    planes = [((0, 0, HEM), (0, 0, -1))]
    for side in (-1.0, 1.0):
        e, w = Vector(ELBOWS[side]), Vector(WRISTS[side])
        planes.append((tuple(w + (w - e) * 0.10), tuple((w - e).normalized())))
    for index, (co, no) in enumerate(planes):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        if index > 0:  # Only the sleeve on that side.
            sign = -1.0 if index == 1 else 1.0
            keep = [v for v in bm.verts if v.co.x * sign > 0.238 and 0.76 < v.co.z < 1.05]
            chosen = set(keep)
            geom = keep + [e for e in bm.edges if e.verts[0] in chosen and e.verts[1] in chosen]
            geom += [f for f in bm.faces if all(v in chosen for v in f.verts)]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_outer=False)
        gone = []
        for v in bm.verts:
            beyond = (v.co - Vector(co)).dot(Vector(no)) > 1e-5
            if index > 0:
                sign = -1.0 if index == 1 else 1.0
                beyond = beyond and v.co.x * sign > 0.238 and 0.76 < v.co.z < 1.05
            if beyond:
                gone.append(v)
        bmesh.ops.delete(bm, geom=gone, context="VERTS")
    face = [v for v in bm.verts if v.co.y > 0.105 and 1.50 < v.co.z < 1.755 and abs(v.co.x) < 0.095]
    bmesh.ops.delete(bm, geom=face, context="VERTS")
    parts = []  # Keep the largest island.
    seen: set = set()
    bm.verts.ensure_lookup_table()
    for v in bm.verts:
        if v in seen:
            continue
        stack, island = [v], []
        seen.add(v)
        while stack:
            u = stack.pop()
            island.append(u)
            for e in u.link_edges:
                o = e.other_vert(u)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        parts.append(island)
    parts.sort(key=len, reverse=True)
    for island in parts[1:]:
        bmesh.ops.delete(bm, geom=island, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def simulate(coat: bpy.types.Object, body: bpy.types.Object, frames: int) -> None:
    pins = coat.vertex_groups.new(name="Pin")
    for v in coat.data.vertices:
        x, y, z = v.co
        hold = 0.0
        if z > 1.43 and abs(x) < 0.135:
            hold = 0.04 + 0.7 * min(max(z - 1.60, 0.0) / 0.10, 1.0)
        elif z > 1.415:
            hold = 0.25
        side = -1.0 if x < 0 else 1.0
        w = Vector(WRISTS[side])
        if (Vector((x, y, z)) - w).length < 0.10 and abs(x) > 0.235:
            hold = max(hold, 0.12)
        if hold > 0.0:
            pins.add([v.index], hold, "REPLACE")
    collision = body.modifiers.new("Collision", "COLLISION")
    del collision
    body.collision.thickness_outer = 0.010
    body.collision.cloth_friction = 12.0
    mod = coat.modifiers.new("Cloth", "CLOTH")
    s = mod.settings
    s.quality = 5
    s.mass = 0.42
    s.tension_stiffness = 28.0
    s.compression_stiffness = 22.0
    s.shear_stiffness = 9.0
    s.bending_stiffness = 1.6
    s.tension_damping = 8.0
    s.compression_damping = 8.0
    s.shear_damping = 6.0
    s.bending_damping = 0.8
    s.air_damping = 2.4
    s.vertex_group_mass = "Pin"
    s.pin_stiffness = 6.0
    s.shrink_min = -0.075
    c = mod.collision_settings
    c.collision_quality = 2
    c.distance_min = 0.006
    c.use_self_collision = False
    wind = bpy.data.objects.new("Wind", None)
    bpy.context.scene.collection.objects.link(wind)
    bpy.context.view_layer.objects.active = wind
    wind.select_set(True)
    bpy.ops.object.forcefield_toggle()
    wind.field.type = "WIND"
    wind.field.strength = 60.0
    wind.field.noise = 1.2
    wind.field.seed = 7
    wind.location = (3.0, 1.4, 0.6)
    wind.rotation_euler = Vector((-3.0, -1.2, -0.1)).to_track_quat("Z", "Y").to_euler()
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, frames
    mod.point_cache.frame_start, mod.point_cache.frame_end = 1, frames
    began = time.time()
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
        print("raincoat: frame %d/%d, %.0f s" % (frame, frames, time.time() - began), flush=True)
    graph = bpy.context.evaluated_depsgraph_get()
    result = bpy.data.meshes.new_from_object(coat.evaluated_get(graph))
    coat.modifiers.clear()
    old = coat.data
    coat.data = result
    bpy.data.meshes.remove(old)
    bpy.data.objects.remove(wind)


def coat_material() -> bpy.types.Material:
    """Yellow rubberised cloth: light comes through it, water beads on it."""
    mat, n = new_material("raincoat")
    pos = n.add("ShaderNodeTexCoord").outputs["Object"]
    tone = n.ramp(n.noise(pos, 7.0, 5.0), 0.25, 0.75, 0.86, 1.08)
    base = n.add("ShaderNodeVectorMath", operation="SCALE")
    base.inputs[0].default_value = (0.92, 0.60, 0.012)
    n.tree.links.new(tone, base.inputs["Scale"])
    fine = n.add("ShaderNodeTexVoronoi", {"Vector": pos, "Scale": 105.0}, feature="F1")
    wide = n.add("ShaderNodeTexVoronoi", {"Vector": n.scaled(pos, (1.0, 1.0, 0.72)), "Scale": 46.0}, feature="F1")
    pick = n.noise(pos, 21.0, 2.0)
    small = n.math("MULTIPLY", n.ramp(fine.outputs["Distance"], 0.10, 0.36, 1.0, 0.0), n.ramp(pick, 0.46, 0.56))
    large = n.math("MULTIPLY", n.ramp(wide.outputs["Distance"], 0.08, 0.24, 1.0, 0.0), n.ramp(pick, 0.50, 0.44))
    bead = n.math("MAXIMUM", small, large)
    crease = n.add("ShaderNodeBump", {"Height": n.noise(n.scaled(pos, (1.0, 1.0, 0.5)), 16.0, 5.0, 0.6), "Strength": 0.22,
                                      "Distance": 0.012})
    relief = n.add("ShaderNodeBump", {"Height": bead, "Strength": 0.75, "Distance": 0.0028})
    n.tree.links.new(crease.outputs[0], relief.inputs["Normal"])
    rough = n.ramp(bead, 0.0, 0.5, 0.30, 0.10)
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": base.outputs[0], "Roughness": rough, "Coat Weight": 0.55,
                                              "Coat Roughness": 0.10})
    n.tree.links.new(relief.outputs[0], bsdf.inputs["Normal"])
    n.tree.links.new(relief.outputs[0], bsdf.inputs["Coat Normal"])
    glow = n.add("ShaderNodeVectorMath", operation="SCALE")
    glow.inputs[0].default_value = (1.0, 0.70, 0.020)
    glow.inputs["Scale"].default_value = 0.92
    through = n.add("ShaderNodeBsdfTranslucent", {"Color": glow.outputs[0]})
    mix = n.add("ShaderNodeMixShader", {0: 0.42})
    n.tree.links.new(bsdf.outputs[0], mix.inputs[1])
    n.tree.links.new(through.outputs[0], mix.inputs[2])
    return finish(mat, n, mix.outputs[0])


def dress(coat: bpy.types.Object) -> None:
    """Storm flap over the shoulders, welts at hem and cuffs, thickness."""
    bm = bmesh.new()
    bm.from_mesh(coat.data)
    bm.normal_update()
    bm.verts.ensure_lookup_table()
    # The flap: a second layer over the upper back, its edge a shallow curve.
    chosen = []
    for f in bm.faces:
        c = f.calc_center_median()
        edge = 1.205 + 0.35 * abs(c.x) * abs(c.x)
        if c.y < 0.035 and edge < c.z < 1.468 and abs(c.x) < 0.205:
            chosen.append(f)
    copy = bmesh.ops.duplicate(bm, geom=chosen)
    lifted = [g for g in copy["geom"] if isinstance(g, bmesh.types.BMVert)]
    for v in lifted:
        near_edge = max(0.0, 1.0 - (v.co.z - 1.205) / 0.16)
        v.co += v.normal * (0.0045 + 0.008 * near_edge * near_edge)
        v.co.z -= 0.004 * near_edge
    for g in copy["geom"]:
        if isinstance(g, bmesh.types.BMFace):
            g.normal_flip() if g.normal.dot(Vector((0, -1, 0))) < -0.5 else None
    bm.to_mesh(coat.data)
    bm.free()
    coat.data.polygons.foreach_set("use_smooth", [True] * len(coat.data.polygons))
    relax = coat.modifiers.new("Relax", "SMOOTH")
    relax.factor, relax.iterations = 0.5, 2
    thick = coat.modifiers.new("Thick", "SOLIDIFY")
    thick.thickness, thick.offset = 0.0026, 1.0
    fine = coat.modifiers.new("Fine", "SUBSURF")
    fine.levels = fine.render_levels = 2


def extras() -> None:
    rubber = solid("boot_rubber", 0.022, 0.16, 0.0, 0.2, 8.0, coat=0.6)
    leather = solid("case_leather", 0.030, 0.30, 0.0, 0.35, 10.0, 0.4, 160.0, coat=0.5)
    brass = solid("case_metal", 0.45, 0.25, 1.0)
    wool = solid("glove", 0.03, 0.7)
    boots = Field((-0.35, -0.35, 0.0), (0.35, 0.45, 0.62), 0.0085)
    for side in (-1.0, 1.0):
        ahead = 0.035 if side < 0 else -0.03
        x = side * 0.115
        boots.limb([(x * 0.95, ahead + 0.01, 0.50), (x, ahead - 0.005, 0.26), (x, ahead, 0.10)], [0.082, 0.070, 0.056], 0.02)
        boots.limb([(x, ahead - 0.055, 0.052), (x + side * 0.012, ahead + 0.15, 0.050)], [0.053, 0.050], 0.045)
        boots.limb([(x, ahead - 0.055, 0.018), (x + side * 0.012, ahead + 0.155, 0.018)], [0.058, 0.057], 0.006)
    boots.d = np.maximum(boots.d, 0.004 - boots.z)
    _save(boots.mesh("HeroBoots"), rubber, 2)
    hands = Field((-0.42, -0.2, 0.62), (0.42, 0.25, 1.0), 0.0075)
    for side in (-1.0, 1.0):
        w, e = Vector(WRISTS[side]), Vector(ELBOWS[side])
        reach = (w - e).normalized()
        palm, tip = w + reach * 0.07, w + reach * 0.135 + Vector((-side * 0.012, 0.015, 0))
        hands.limb([tuple(w), tuple(palm), tuple(tip)], [0.030, 0.036, 0.024], 0.015, 1.2)
    _save(hands.mesh("HeroHands"), wool, 2)
    # The case in the left hand, swung slightly by the last step.
    grip = Vector(WRISTS[-1.0]) + (Vector(WRISTS[-1.0]) - Vector(ELBOWS[-1.0])).normalized() * 0.115
    turn = Matrix.Translation(grip) @ Matrix.Rotation(math.radians(4), 4, "X") @ Matrix.Rotation(math.radians(-11), 4, "Z")
    case = Mesh()
    case.box((-0.058, -0.215, -0.345), (0.058, 0.215, -0.045), 0, turn)
    case.box((-0.062, -0.218, -0.150), (0.062, 0.218, -0.142), 0, turn)
    case.build("HeroCase", [leather], bevel=0.016, segments=3)
    handle = Mesh()
    handle.tube([turn @ Vector((0, -0.075, -0.045)), turn @ Vector((0, -0.066, -0.008)), turn @ Vector((0, 0, 0.004)),
                 turn @ Vector((0, 0.066, -0.008)), turn @ Vector((0, 0.075, -0.045))], 0.0085, 10)
    handle.build("HeroHandle", [leather], smooth=60.0)
    locks = Mesh()
    for y in (-0.13, 0.13):
        locks.box((-0.066, y - 0.018, -0.165), (0.066, y + 0.018, -0.128), 0, turn)
    locks.build("HeroLocks", [brass], bevel=0.003)


def _save(mesh: bpy.types.Mesh, material, relax: int) -> bpy.types.Object:
    obj = bpy.data.objects.new(mesh.name, mesh)
    mesh.materials.append(material)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mod = obj.modifiers.new("Relax", "SMOOTH")
    mod.factor, mod.iterations = 0.5, relax
    bpy.context.scene.collection.objects.link(obj)
    return obj


def main() -> None:
    frames = 44
    for argument in sys.argv:
        if argument.startswith("--frames="):
            frames = int(argument.split("=")[1])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body_mesh = body_field(0.022).mesh("HeroBody")
    body = bpy.data.objects.new("HeroBody", body_mesh)
    bpy.context.scene.collection.objects.link(body)
    coat_mesh = coat_field(0.0120).mesh("HeroCoat")
    coat = bpy.data.objects.new("HeroCoat", coat_mesh)
    bpy.context.scene.collection.objects.link(coat)
    cut(coat)
    print("raincoat: %d vertices" % len(coat.data.vertices), flush=True)
    simulate(coat, body, frames)
    body.modifiers.clear()
    dress(coat)
    coat.data.materials.clear()
    coat.data.materials.append(coat_material())
    dark = solid("under", 0.012, 0.8)
    body.data.materials.append(dark)
    body.data.polygons.foreach_set("use_smooth", [True] * len(body.data.polygons))
    extras()
    os.makedirs(plan.WORK, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(plan.WORK, "hero.blend"), compress=True)


main()
