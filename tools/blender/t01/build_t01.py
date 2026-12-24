"""Builds the T-01 hero asset: model, UV atlas, baked PBR textures, look-dev renders and the game glb.

    blender -b --factory-startup -P tools/blender/t01/build_t01.py -- [options]

See README.md next to this file for the options and the pipeline.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
sys.path.insert(0, str(HERE))

from t01lib import bake, dial_art, geo, lookdev, materials, parts  # noqa: E402

RUNTIME_MATERIALS = {"body": "T01_Body", "arm": "T01_Arm", "glass": "T01_Glass", "crystal": "T01_Crystal",
                     "barcode": "T01_Barcode", "dial": "T01_Dial"}
ARM_SURFACES = ("skin", "fabric")
SLEEVE_RADIUS_AT_CUFF = 0.0360
TRIANGLE_BUDGET = 60000


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", type=Path, default=REPO / "game/entities/t01_tool/art",
                        help="game folder that receives t01.glb and textures/")
    parser.add_argument("--work", type=Path, default=HERE / "out", help="look-dev renders and the build report")
    parser.add_argument("--library", type=Path, default=None,
                        help="game/assets/materials of branch wave/assets-reviewed (CC0 detail photos); optional")
    parser.add_argument("--concept", type=Path, default=REPO / "art/concepts/t01/final/t01_turnaround.png")
    parser.add_argument("--size", type=int, default=2048, help="device atlas size (the arm atlas is half of it)")
    parser.add_argument("--samples", type=int, default=16, help="bake samples")
    parser.add_argument("--render-samples", type=int, default=64)
    parser.add_argument("--saturation", type=float, default=0.22,
                        help="how much colour the shipped albedo keeps (the T-01 is unregistered: near monochrome)")
    parser.add_argument("--skip-bake", action="store_true", help="model and renders only")
    parser.add_argument("--skip-renders", action="store_true")
    parser.add_argument("--beauty-only", action="store_true", help="render only the three-quarter view (fast look-dev)")
    parser.add_argument("--save-blend", action="store_true", help="also write out/t01_lookdev.blend")
    return parser.parse_args(argv)


def import_arm() -> tuple[bpy.types.Object, bpy.types.Object, bpy.types.Image | None]:
    """Loads the posed forearm and sleeve, tapers the sleeve into the cuff and prepares their UV layers."""
    bpy.ops.import_scene.gltf(filepath=str(HERE / "source" / "arm_source.glb"))
    skin, sleeve = bpy.data.objects["ArmSkin"], bpy.data.objects["ArmSleeve"]
    skin_image = None
    for obj in (skin, sleeve):
        obj.data.transform(obj.matrix_world)
        obj.matrix_world = Matrix.Identity(4)
        for node in obj.data.materials[0].node_tree.nodes:
            if obj is skin and node.bl_idname == "ShaderNodeTexImage" and node.image is not None and skin_image is None:
                skin_image = node.image
        obj.data.materials.clear()
        layer = obj.data.uv_layers[0]
        layer.name = geo.AUX_UV
        atlas = obj.data.uv_layers.new(name=geo.ATLAS_UV)
        obj.data.uv_layers.active = atlas
    # gather the sleeve under the rear band of the cuff
    for vertex in sleeve.data.vertices:
        co = vertex.co
        blend = min(max((co.y + 0.115) / 0.085, 0.0), 1.0)
        blend = blend * blend * (3.0 - 2.0 * blend)
        radius = (co.x * co.x + co.z * co.z) ** 0.5
        if radius > 1.0e-6:
            scale = (radius + (min(radius, SLEEVE_RADIUS_AT_CUFF) - radius) * blend) / radius
            co.x *= scale
            co.z *= scale
    # the skin inside the cuff stays clear of the sleeve
    for vertex in skin.data.vertices:
        co = vertex.co
        if co.y < -0.008:
            scale = 1.0 - 0.10 * min((-0.008 - co.y) / 0.02, 1.0)
            co.x *= scale
            co.z *= scale
    # arm atlas: the MakeHuman islands, repacked below at an even texel density
    for obj in (skin, sleeve):
        source, target = obj.data.uv_layers[geo.AUX_UV].data, obj.data.uv_layers[geo.ATLAS_UV].data
        for index in range(len(source)):
            target[index].uv = source[index].uv
    skin["surf"], skin["node"] = "skin", "Arm"
    sleeve["surf"], sleeve["node"] = "fabric", "Arm"
    return skin, sleeve, skin_image


def set_origin(obj: bpy.types.Object, pivot: Vector) -> None:
    obj.data.transform(Matrix.Translation(-pivot))
    obj.matrix_world = Matrix.Translation(pivot)


def main() -> None:
    args = parse_args()
    started = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    args.work.mkdir(parents=True, exist_ok=True)
    skin, sleeve, skin_image = import_arm()
    port = parts.build_all(skin)
    parts.PIVOTS["WristPort"] = port["centre"].copy()

    meshes = [o for o in bpy.data.objects if o.type == "MESH" and "surf" in o]
    device = [o for o in meshes if o not in (skin, sleeve)]
    for obj in device:
        geo.finalize(obj)

    art = dial_art.draw(47.0, 37.0, (23.5, (parts.DIAL_PIVOT.z - (parts.DIAL_WINDOW[1] - parts.DIAL_WINDOW[3] / 2 - 0.0005)) * 1000.0),
                        parts.NEEDLE_SWEEP_DEG)
    surfaces = materials.build(args.library, art, skin_image, port)
    for obj in meshes:
        obj.data.materials.clear()
        obj.data.materials.append(surfaces[obj["surf"]])

    # --- UV atlas of the device
    atlas_parts = [o for o in device if o["surf"] not in ("glass", "crystal", "barcode")]
    node_names = sorted({o["node"] for o in atlas_parts})
    bake.tag_node_ids(atlas_parts, node_names)
    tubes = [o for o in atlas_parts if "tube_radius" in o]
    screws = [o for o in atlas_parts if "_bolt" in o.name]
    auto = [o for o in atlas_parts if o not in tubes and o not in screws]
    for index, obj in enumerate(tubes):
        bake.tube_uv(obj, index)
    for obj in screws:
        bake.stacked_uv(obj)
    for obj in auto:
        bake.ensure_uv(obj)
    body = bake.join(auto, "T01_atlas")
    bake.smart_project(body)
    body = bake.join([body] + tubes + screws, "T01_atlas")
    slots = [slot.material.name for slot in body.material_slots]
    bake.pack(body, 0.0016, {slots.index("bake_dial"): 2.6})
    arm = bake.join([skin, sleeve], "Arm")
    arm["node"] = "Arm"
    bake.pack(arm, 0.006, {})
    bake.triangulate(body)
    bake.triangulate(arm)
    for extra in [o for o in bpy.data.objects if o.type == "MESH" and o.get("surf") in ("glass", "crystal")
                  and not o.get("explicit_uv")]:
        bake.smart_project(extra)

    lookdev.setup(args.render_samples)
    masks = bake.bake_masks(body, args.size, max(args.samples, 12), 3)
    materials.build(args.library, art, skin_image, port, masks)

    report: dict[str, object] = {"port": {k: [round(c, 5) for c in v] for k, v in port.items()}}
    if not args.skip_renders:
        lookdev.setup(args.render_samples)      # the mask bake switched denoising off
        concept = args.concept if args.concept.exists() else None
        if not args.beauty_only:
            lookdev.turnaround(args.work, concept, [arm])
        lookdev.beauty(args.work)
        print("T01 renders done", round(time.time() - started), "s", flush=True)

    if not args.skip_bake:
        texture_dir = args.out / "textures"
        bake.bake(body, surfaces, args.size, args.samples, 3, texture_dir, "t01_body", args.saturation)
        bake.bake(arm, surfaces, args.size // 2, args.samples, 6, texture_dir, "t01_arm", 1.0)
        print("T01 bake done", round(time.time() - started), "s", flush=True)
    if args.save_blend:
        bpy.ops.wm.save_as_mainfile(filepath=str(args.work / "t01_lookdev.blend"))

    # --- split into the glTF nodes
    nodes = bake.split_by_node(body, node_names)
    nodes["Arm"] = arm
    loose: dict[str, list[bpy.types.Object]] = {}
    for obj in [o for o in bpy.data.objects if o.type == "MESH" and o.get("surf") in ("glass", "crystal", "barcode")]:
        loose.setdefault(obj["node"], []).append(obj)
    for name, members in loose.items():
        merged = bake.join(members, name + "_loose")
        if name in nodes:
            merged = bake.join([nodes[name], merged], name)
        merged.name = name
        nodes[name] = merged
    # The look-dev materials own the runtime names; free them, or Blender appends ".001".
    for name in RUNTIME_MATERIALS.values():
        existing = bpy.data.materials.get(name)
        if existing is not None:
            existing.name = name + "_lookdev"
    runtime = {key: bpy.data.materials.new(name) for key, name in RUNTIME_MATERIALS.items()}
    for key, name in RUNTIME_MATERIALS.items():
        if runtime[key].name != name:
            raise RuntimeError(f"material name {name} is taken: got {runtime[key].name}")
    for material in runtime.values():
        material.use_nodes = True
    by_surface = {"bake_skin": "arm", "bake_fabric": "arm", "T01_Glass_lookdev": "glass", "T01_Crystal_lookdev": "crystal",
                  "T01_Barcode_lookdev": "barcode"}
    totals: dict[str, int] = {}
    for name, obj in nodes.items():
        mesh = obj.data
        for index, slot in enumerate(obj.material_slots):
            source = slot.material.name.split(".")[0]
            mesh.materials[index] = runtime["dial" if name == "Dial_Face" else by_surface.get(source, "body")]
        for layer in [layer for layer in mesh.uv_layers if layer.name != geo.ATLAS_UV]:
            mesh.uv_layers.remove(layer)
        for attribute in [a for a in mesh.attributes if a.name == "node_id"]:
            mesh.attributes.remove(attribute)
        set_origin(obj, parts.PIVOTS.get(name, Vector((0.0, 0.0, 0.0))))
        totals[name] = bake.triangles(obj)
    root = bpy.data.objects.new("T01", None)
    bpy.context.scene.collection.objects.link(root)
    for marker in [o for o in bpy.data.objects if o.type == "EMPTY" and o is not root]:
        nodes[marker.name] = marker
    for name, obj in nodes.items():
        parent = nodes.get(parts.PARENTS.get(name) or "", root)
        world = obj.matrix_world.copy()
        obj.parent = parent
        obj.matrix_world = world
    bpy.context.view_layer.update()

    total = sum(totals.values())
    report.update({"triangles": totals, "triangles_total": total, "nodes": sorted(nodes),
                   "materials": sorted(RUNTIME_MATERIALS.values()), "atlas": args.size,
                   "library": str(args.library) if args.library else None})
    (args.work / "build_report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("T01 triangles", total, json.dumps(totals), flush=True)
    if total > TRIANGLE_BUDGET:
        raise SystemExit(f"triangle budget exceeded: {total} > {TRIANGLE_BUDGET}")

    args.out.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [root, *nodes.values()]:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(args.out / "t01.glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=False, export_animations=False, export_skins=False, export_tangents=True,
                              export_materials="EXPORT", export_image_format="NONE", export_cameras=False,
                              export_lights=False, export_extras=False)
    print("T01 done", round(time.time() - started), "s", flush=True)


if __name__ == "__main__":
    main()
