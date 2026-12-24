"""UV atlas, texture bake and texture post-processing."""

from __future__ import annotations

import math
from pathlib import Path

import bmesh
import bpy
import numpy as np

from . import materials as mats
from .geo import ATLAS_UV, AUX_UV


def _activate(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def join(objects: list[bpy.types.Object], name: str) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    joined.data.name = name
    return joined


def ensure_uv(obj: bpy.types.Object) -> None:
    layers = obj.data.uv_layers
    if ATLAS_UV not in layers:
        layers.new(name=ATLAS_UV)
    layers.active = layers[ATLAS_UV]
    layers[ATLAS_UV].active_render = True


def smart_project(obj: bpy.types.Object) -> None:
    ensure_uv(obj)
    _activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.0, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def tube_uv(obj: bpy.types.Object, slot: int) -> None:
    """Unrolls a tube from its parametric layer: one rectangular island, true to size, parked clear of the
    other islands until the atlas is packed."""
    ensure_uv(obj)
    mesh = obj.data
    radius = float(obj["tube_radius"])
    aux, atlas = mesh.uv_layers[AUX_UV].data, mesh.uv_layers[ATLAS_UV].data
    for index in range(len(mesh.loops)):
        u, v = aux[index].uv
        atlas[index].uv = (10.0 + slot + u * 2.0 * math.pi * radius, v)


def stacked_uv(obj: bpy.types.Object) -> None:
    """Planar UVs in the part's own bounding box: identical parts (screws) land on the same texels."""
    ensure_uv(obj)
    mesh = obj.data
    coords = np.array([v.co for v in mesh.vertices])
    centre = coords.mean(axis=0)
    _, _, axes = np.linalg.svd(coords - centre, full_matrices=False)
    flat = (coords - centre) @ axes[:2].T
    layer = mesh.uv_layers[ATLAS_UV].data
    for loop in mesh.loops:
        layer[loop.index].uv = (5.0 + float(flat[loop.vertex_index][0]), 5.0 + float(flat[loop.vertex_index][1]))


def pack(obj: bpy.types.Object, margin: float, boosts: dict[int, float]) -> None:
    """Equalises texel density, enlarges the islands of some material slots and packs the atlas."""
    _activate(obj)
    bpy.context.scene.tool_settings.use_uv_select_sync = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    if boosts:
        mesh = obj.data
        layer = mesh.uv_layers[ATLAS_UV].data
        for polygon in mesh.polygons:
            scale = boosts.get(polygon.material_index)
            if scale:
                for index in polygon.loop_indices:
                    layer[index].uv = layer[index].uv * scale
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, rotate_method="CARDINAL", margin_method="FRACTION", margin=margin,
                            shape_method="AABB", merge_overlap=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def _target(name: str, size: int) -> bpy.types.Image:
    image = bpy.data.images.new(name, size, size, alpha=False, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    return image


def _read(image: bpy.types.Image) -> np.ndarray:
    w, h = image.size
    data = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    return data.reshape(h, w, 4)[:, :, :3]


def _write(array: np.ndarray, path: Path) -> None:
    h, w, _ = array.shape
    image = bpy.data.images.new(path.stem, w, h, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    rgba = np.concatenate([np.clip(array, 0.0, 1.0), np.ones((h, w, 1), dtype=np.float32)], axis=2)
    image.pixels.foreach_set(rgba.astype(np.float32).ravel())
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


def _srgb(linear: np.ndarray) -> np.ndarray:
    linear = np.clip(linear, 0.0, 1.0)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * np.power(linear, 1.0 / 2.4) - 0.055)


def _settings(samples: int, margin: int) -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    settings = scene.render.bake
    settings.margin = margin
    settings.margin_type = "EXTEND"
    settings.use_clear = True
    settings.use_selected_to_active = False
    settings.target = "IMAGE_TEXTURES"
    settings.normal_space = "TANGENT"


def bake_masks(obj: bpy.types.Object, size: int, samples: int, margin: int) -> bpy.types.Image:
    """Bakes the edge/cavity masks of the atlas object; the surface materials read them back."""
    _settings(samples, margin)
    image = _target("t01_masks", size)
    material = mats.mask_material()
    material.node_tree.nodes["bake_target"].image = image
    original = [slot.material for slot in obj.material_slots]
    for index in range(len(original)):
        obj.data.materials[index] = material
    _activate(obj)
    ensure_uv(obj)
    bpy.ops.object.bake(type="EMIT")
    for index, source in enumerate(original):
        obj.data.materials[index] = source
    bpy.data.materials.remove(material)
    image.pack()
    print("T01 bake masks done", flush=True)
    return image


def bake(obj: bpy.types.Object, materials: dict[str, bpy.types.Material], size: int, samples: int, margin: int,
         out_dir: Path, stem: str, saturation: float, ao_distance: float = 0.03) -> dict[str, Path]:
    """Bakes albedo, ORM and tangent-space normal for one atlas object and writes three PNGs."""
    _settings(samples, margin)
    scene = bpy.context.scene
    scene.world.light_settings.distance = ao_distance
    _activate(obj)
    ensure_uv(obj)
    baked: dict[str, np.ndarray] = {}
    for channel, bake_type, route in (("albedo", "EMIT", "albedo"), ("orm", "EMIT", "orm"), ("normal", "NORMAL", "beauty"),
                                      ("ao", "AO", "beauty")):
        image = _target(f"{stem}_{channel}_bake", size)
        mats.set_channel(materials, route, image)
        scene.cycles.samples = samples * (3 if channel == "ao" else 1)
        bpy.ops.object.bake(type=bake_type)
        baked[channel] = _read(image)
        bpy.data.images.remove(image)
        print(f"T01 bake {stem} {channel} done", flush=True)
    mats.set_channel(materials, "beauty", None)
    albedo = baked["albedo"]
    grey = albedo @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    albedo = grey[:, :, None] + (albedo - grey[:, :, None]) * saturation
    ao = np.clip(baked["ao"][:, :, 0] * 1.15, 0.0, 1.0) ** 1.1
    orm = np.dstack([ao, baked["orm"][:, :, 1], baked["orm"][:, :, 2]])
    out_dir.mkdir(parents=True, exist_ok=True)
    paths = {"albedo": out_dir / f"{stem}_albedo.png", "orm": out_dir / f"{stem}_orm.png",
             "normal": out_dir / f"{stem}_normal.png"}
    _write(_srgb(albedo), paths["albedo"])
    _write(orm, paths["orm"])
    _write(baked["normal"], paths["normal"])
    return paths


def triangulate(obj: bpy.types.Object) -> None:
    """Triangulates in place, keeping the weighted normals. Baking and the exported tangents then use the
    same triangles, so the normal map decodes in the game exactly as it was baked."""
    _activate(obj)
    modifier = obj.modifiers.new("triangulate", "TRIANGULATE")
    modifier.quad_method = "BEAUTY"
    modifier.ngon_method = "BEAUTY"
    modifier.min_vertices = 4
    if hasattr(modifier, "keep_custom_normals"):
        modifier.keep_custom_normals = True
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def split_by_node(obj: bpy.types.Object, node_names: list[str]) -> dict[str, bpy.types.Object]:
    """Splits the atlas mesh back into one object per glTF node (face attribute `node_id`)."""
    mesh = obj.data
    ids = [0] * len(mesh.polygons)
    mesh.attributes["node_id"].data.foreach_get("value", ids)
    mesh.materials.clear()
    for name in node_names:
        mesh.materials.append(bpy.data.materials.get(f"split_{name}") or bpy.data.materials.new(f"split_{name}"))
    mesh.polygons.foreach_set("material_index", ids)
    _activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    out: dict[str, bpy.types.Object] = {}
    for part in bpy.context.selected_objects:
        used = {polygon.material_index for polygon in part.data.polygons}
        slot = part.data.materials[next(iter(used))].name.removeprefix("split_")
        part.name = slot
        part.data.name = slot
        out[slot] = part
    return out


def tag_node_ids(objects: list[bpy.types.Object], node_names: list[str]) -> None:
    for obj in objects:
        mesh = obj.data
        attribute = mesh.attributes.get("node_id") or mesh.attributes.new("node_id", "INT", "FACE")
        attribute.data.foreach_set("value", [node_names.index(obj["node"])] * len(mesh.polygons))


def triangles(obj: bpy.types.Object) -> int:
    return sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)
