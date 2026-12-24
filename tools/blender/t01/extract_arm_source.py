"""One-off: cut the posed right forearm, hand and jacket sleeve out of the CC0 MakeHuman player body.

Run (Blender 5.3, background):

    blender -b --factory-startup -P tools/blender/t01/extract_arm_source.py -- \
        --bare <bare_body.gltf> --clothed <player_body.gltf> --out tools/blender/t01/source

Inputs
    --bare      the player body rebuilt WITHOUT clothes, so the skin under the sleeve still exists:
                `dot_assets.character.build(mpfb_zip, system_assets_zip, out, "bare_body", spec)` with
                `spec = DEFAULT_SPEC` and `spec["proxies"] = []` (tools/assets on branch wave/assets-reviewed).
    --clothed   game/assets/characters/player_body/player_body.gltf from the same branch (the suit mesh).

Output (committed, so build_t01.py never needs the MakeHuman archives)
    source/arm_source.glb     meshes `ArmSkin` and `ArmSleeve` in the T-01 device frame (metres, +Y along the
                              forearm towards the hand, +Z out of the back of the hand, wrist joint at ARM_WRIST_Y),
                              with the original MakeHuman UVs and textures embedded.
    source/arm_source.json    measurements the device build needs (forearm cross-sections, joint positions).

The pose is authored here: palm down, wrist dropped, fingers half curled, thumb relaxed.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

ARM_WRIST_Y = 0.105          # wrist joint position on the device's forward axis
UPPER_ARM_KEEP_M = 0.17      # how much of the upper arm stays behind the elbow
SLEEVE_HEM_Y = -0.026        # the sleeve ends here, under the rear band of the cuff
SKIN_BACK_Y = -0.062         # skin further back than this is hidden by the sleeve and removed

# Flexion in degrees per joint (knuckle, middle, end), fingers curl more towards the little finger.
FINGER_CURL = {
    "index": (10.0, 20.0, 12.0),
    "middle": (17.0, 27.0, 16.0),
    "ring": (23.0, 32.0, 18.0),
    "pinky": (28.0, 35.0, 20.0),
}
FINGER_SPREAD = {"index": -3.0, "middle": 0.0, "ring": 2.0, "pinky": 5.0}
THUMB_CURL = (4.0, 8.0, 12.0)
WRIST_DROP = 14.0
WRIST_ULNAR = 5.0


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--bare", required=True, type=Path)
    parser.add_argument("--clothed", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    return parser.parse_args(argv)


def import_gltf(path: Path) -> list[bpy.types.Object]:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    return [o for o in bpy.data.objects if o not in before]


def bone_head(arm: bpy.types.Object, name: str) -> Vector:
    return arm.matrix_world @ arm.data.bones[name].head_local


def bone_dir(arm: bpy.types.Object, name: str) -> Vector:
    bone = arm.data.bones[name]
    return (arm.matrix_world.to_3x3() @ (bone.tail_local - bone.head_local)).normalized()


def rotate_bone(arm: bpy.types.Object, name: str, world_axis: Vector, degrees: float) -> None:
    """Adds a rotation about a world-space axis (through the bone head) to the bone's pose."""
    pose_bone = arm.pose.bones[name]
    rest = (arm.matrix_world @ arm.data.bones[name].matrix_local).to_3x3()
    local_axis = (rest.inverted() @ world_axis).normalized()
    pose_bone.rotation_mode = "QUATERNION"
    pose_bone.rotation_quaternion = Quaternion(local_axis, math.radians(degrees)) @ pose_bone.rotation_quaternion


def pose_hand(arm: bpy.types.Object) -> Vector:
    """Poses the right hand; returns the palm normal of the rest pose (pointing out of the palm)."""
    wrist = bone_head(arm, "hand_r")
    to_index = bone_head(arm, "index_01_r") - wrist
    to_pinky = bone_head(arm, "pinky_01_r") - wrist
    palm = to_index.cross(to_pinky).normalized()          # right hand: out of the palm
    hand_dir = ((to_index + to_pinky) * 0.5).normalized()
    across = hand_dir.cross(palm).normalized()             # flexion axis: turns the fingers towards the palm
    rotate_bone(arm, "hand_r", across, WRIST_DROP)
    rotate_bone(arm, "hand_r", palm, -WRIST_ULNAR)
    for finger, curls in FINGER_CURL.items():
        for joint, curl in enumerate(curls, start=1):
            name = f"{finger}_0{joint}_r"
            axis = bone_dir(arm, name).cross(palm).normalized()
            rotate_bone(arm, name, axis, curl)
        rotate_bone(arm, f"{finger}_01_r", palm, FINGER_SPREAD[finger])
    index_base = bone_head(arm, "index_01_r")
    for joint, curl in enumerate(THUMB_CURL, start=1):
        name = f"thumb_0{joint}_r"
        towards = (index_base + palm * 0.03 - bone_head(arm, name)).normalized()
        axis = bone_dir(arm, name).cross(towards).normalized()
        rotate_bone(arm, name, axis, curl)
    return palm


def device_frame(arm: bpy.types.Object, palm: Vector) -> Matrix:
    """World -> device transform: forearm along +Y, back of the hand +Z, wrist at (0, ARM_WRIST_Y, 0)."""
    elbow = bone_head(arm, "lowerarm_r")
    wrist = bone_head(arm, "hand_r")
    y_axis = (wrist - elbow).normalized()
    z_axis = (-palm - y_axis * (-palm).dot(y_axis)).normalized()
    x_axis = y_axis.cross(z_axis).normalized()
    basis = Matrix((x_axis, y_axis, z_axis))               # rows: world -> device rotation
    rotation = basis.to_4x4()
    return Matrix.Translation(Vector((0.0, ARM_WRIST_Y, 0.0))) @ rotation @ Matrix.Translation(-wrist)


def baked_copy(obj: bpy.types.Object, name: str) -> bpy.types.Object:
    """Static copy of a skinned mesh in its current pose (world space)."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = obj.evaluated_get(depsgraph)
    mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True, depsgraph=depsgraph)
    mesh.transform(obj.matrix_world)
    copy = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(copy)
    for group in obj.vertex_groups:
        copy.vertex_groups.new(name=group.name)
    return copy


def weights_by_vertex(source: bpy.types.Object, prefixes: tuple[str, ...]) -> list[float]:
    names = {g.index: g.name for g in source.vertex_groups}
    out = []
    for vertex in source.data.vertices:
        out.append(sum(g.weight for g in vertex.groups
                       if names[g.group].endswith("_r") and names[g.group].startswith(prefixes)))
    return out


def keep_vertices(obj: bpy.types.Object, keep: list[bool]) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    doomed = [v for v in bm.verts if not keep[v.index]]
    bmesh.ops.delete(bm, geom=doomed, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def weld_seams(obj: bpy.types.Object) -> None:
    """glTF splits vertices along UV seams; weld them so the surface is closed again (UVs live on loops)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1.0e-5)
    bm.to_mesh(obj.data)
    bm.free()


def cap_open_loops(obj: bpy.types.Object) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    boundary = [e for e in bm.edges if e.is_boundary]
    if boundary:
        bmesh.ops.holes_fill(bm, edges=boundary, sides=0)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(obj.data)
    bm.free()


def cross_section(obj: bpy.types.Object, y: float) -> dict[str, float]:
    """Bounds of the mesh outline where the plane at forward position y cuts it."""
    vertices = obj.data.vertices
    xs: list[float] = []
    zs: list[float] = []
    for edge in obj.data.edges:
        a = vertices[edge.vertices[0]].co
        b = vertices[edge.vertices[1]].co
        if (a.y - y) * (b.y - y) > 0.0 or a.y == b.y:
            continue
        point = a.lerp(b, (y - a.y) / (b.y - a.y))
        xs.append(point.x)
        zs.append(point.z)
    if not xs:
        return {"y": y}
    return {"y": y, "x_min": min(xs), "x_max": max(xs), "z_min": min(zs), "z_max": max(zs)}


def main() -> None:
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)

    bare = {o.name: o for o in import_gltf(args.bare)}
    arm_bare = next(o for o in bare.values() if o.type == "ARMATURE")
    body = next(o for o in bare.values() if o.type == "MESH" and o.name.startswith("body"))
    clothed = {o.name: o for o in import_gltf(args.clothed)}
    arm_clothed = next(o for o in clothed.values() if o.type == "ARMATURE")
    suit = next(o for o in clothed.values() if o.type == "MESH" and o.name.startswith("suit"))
    for armature in (arm_bare, arm_clothed):
        armature.animation_data_clear()
        for pose_bone in armature.pose.bones:
            pose_bone.matrix_basis = Matrix.Identity(4)

    palm = pose_hand(arm_bare)
    pose_hand(arm_clothed)
    to_device = device_frame(arm_bare, palm)
    bpy.context.view_layer.update()

    arm_prefixes = ("lowerarm", "hand", "index", "middle", "ring", "pinky", "thumb")
    skin_weights = weights_by_vertex(body, arm_prefixes)
    sleeve_weights = weights_by_vertex(suit, arm_prefixes + ("upperarm",))
    skin = baked_copy(body, "ArmSkin")
    sleeve = baked_copy(suit, "ArmSleeve")
    skin.data.transform(to_device)
    sleeve.data.transform(to_device)

    elbow_y = (to_device @ bone_head(arm_bare, "lowerarm_r")).y
    shoulder_dir = (to_device.to_3x3() @ -bone_dir(arm_bare, "upperarm_r")).normalized()
    elbow = to_device @ bone_head(arm_bare, "lowerarm_r")

    keep_skin = [w > 0.5 and v.co.y > SKIN_BACK_Y for w, v in zip(skin_weights, skin.data.vertices)]
    keep_vertices(skin, keep_skin)
    keep_sleeve = [
        w > 0.5 and v.co.y < SLEEVE_HEM_Y and (v.co - elbow).dot(shoulder_dir) < UPPER_ARM_KEEP_M
        for w, v in zip(sleeve_weights, sleeve.data.vertices)
    ]
    keep_vertices(sleeve, keep_sleeve)
    weld_seams(skin)
    weld_seams(sleeve)
    cap_open_loops(skin)

    for obj in list(bpy.data.objects):
        if obj not in (skin, sleeve):
            bpy.data.objects.remove(obj, do_unlink=True)
    for obj in (skin, sleeve):
        obj.vertex_groups.clear()

    sections = [cross_section(skin, y) for y in (-0.05, -0.03, 0.0, 0.03, 0.05, 0.07, 0.085, 0.095)]
    info = {
        "frame": "+Y along the forearm towards the hand, +Z out of the back of the hand, metres",
        "wrist": [0.0, ARM_WRIST_Y, 0.0],
        "elbow": [round(c, 5) for c in elbow],
        "elbow_y": round(elbow_y, 5),
        "shoulder_direction": [round(c, 5) for c in shoulder_dir],
        "sleeve_hem_y": SLEEVE_HEM_Y,
        "skin_sections": [{k: round(v, 5) for k, v in s.items()} for s in sections],
        "triangles": {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in (skin, sleeve)},
        "pose": {"finger_curl": FINGER_CURL, "finger_spread": FINGER_SPREAD, "thumb_curl": THUMB_CURL,
                 "wrist_drop": WRIST_DROP, "wrist_ulnar": WRIST_ULNAR},
    }
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "arm_source.json").write_text(json.dumps(info, indent=2) + "\n", encoding="utf-8")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in (skin, sleeve):
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(args.out / "arm_source.glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=False, export_animations=False, export_skins=False,
                              export_image_format="AUTO")
    print("ARM_SOURCE", json.dumps(info["triangles"]), "elbow", info["elbow"])


if __name__ == "__main__":
    main()
