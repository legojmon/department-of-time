"""Writes what Godot needs besides the plates: light geometry to project them on.

    blender -b build/title/title.blend --python tools/blender/title/export_scene.py

`vista.glb` holds two meshes without materials: `World` (ground as plain surfaces, buildings,
thinned people, a backing for the sky) and `Near` (shelter, bench, pole). The person is drawn
on a card, so no geometry is needed for them. Relief of the paving lives in the plates.
"""

from __future__ import annotations

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import plan  # noqa: E402

OUT = os.path.join(plan.ROOT, "game", "ui", "title_scene", "vista.glb")
SKIPPED = ("Setts", "Rails", "Paving", "Wires", "BureauDial", "BureauDoors", "FlagPoles", "ClockMarks")
SKY_Y = 170.0
PERSON_FACES = 700


def gather(layer: str) -> bpy.types.Object:
    graph = bpy.context.evaluated_depsgraph_get()
    verts: list[tuple[float, float, float]] = []
    faces: list[tuple[int, ...]] = []
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH" or obj.get("layer", "world") != layer or obj.name in SKIPPED:
            continue
        if obj.name.split(".")[0].endswith(("_sills", "_pipe")):
            continue
        for mod in obj.modifiers:  # Edges this fine stay in the plate.
            if mod.type == "BEVEL" and layer == "world":
                mod.show_viewport = False
        count = len(obj.data.polygons)
        if layer == "world" and obj.dimensions.z < 2.6 and count > PERSON_FACES * 2:
            thin = obj.modifiers.new("Thin", "DECIMATE")
            thin.ratio = PERSON_FACES / count
    graph.update()
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH" or obj.get("layer", "world") != layer or obj.name in SKIPPED:
            continue
        if obj.name.split(".")[0].endswith(("_sills", "_pipe")):
            continue
        shape = obj.evaluated_get(graph)
        mesh = shape.to_mesh()
        base = len(verts)
        verts.extend((shape.matrix_world @ v.co).to_tuple() for v in mesh.vertices)
        faces.extend(tuple(base + i for i in p.vertices) for p in mesh.polygons)
        print("export: %s %s %d" % (layer, obj.name, len(mesh.polygons)))
        shape.to_mesh_clear()
    if layer == "world":
        base = len(verts)
        verts.extend([(-190.0, SKY_Y, -60.0), (190.0, SKY_Y, -60.0), (190.0, SKY_Y, 150.0), (-190.0, SKY_Y, 150.0)])
        faces.append((base, base + 1, base + 2, base + 3))
    mesh = bpy.data.meshes.new(layer.capitalize())
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    joined = bpy.data.objects.new(layer.capitalize(), mesh)
    bpy.context.scene.collection.objects.link(joined)
    return joined


def main() -> None:
    parts = [gather("world"), gather("near")]
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in parts)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_normals=False,
                              export_texcoords=False, export_materials="NONE", export_animations=False,
                              export_yup=True)
    for obj in parts:
        print("export: %s, %d faces" % (obj.name, len(obj.data.polygons)))


main()
