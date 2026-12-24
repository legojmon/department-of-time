"""Shared mesh-building helpers for the exterior kits (run inside Blender, `blender -b --python ...`).

Everything is built from Python lists (no `bpy.ops` modelling), so a rebuild is deterministic.
Conventions:
    * Blender space while building: Z up, metres, the asset's front faces -Y.
      The glTF exporter converts to Y up, so in Godot the front faces +Z.
    * Every face carries a material *name* and a grey *shade* (0..1) written to the vertex colour.
      Godot replaces the glTF materials by name with the shared exterior shader presets
      (`game/stages/exterior/shared/exterior_kit.gd`), so the names below are the contract.
    * One object per kit piece, at the origin. LODs are objects named `<piece>_lod1`, `<piece>_lod2`;
      collision hulls are `<piece>_col`.
"""

from __future__ import annotations

import math
import os
from typing import Iterable, Sequence

import bpy
from mathutils import Matrix, Vector

MATERIALS: dict[str, tuple[float, float, float, float, float]] = {
    # name: (grey, roughness, metallic, emission, detail). Greys are display-referred (sRGB-like).
    "concrete": (0.52, 0.86, 0.0, 0.0, 1.0),
    "concrete_dark": (0.33, 0.9, 0.0, 0.0, 1.0),
    "plaster": (0.68, 0.8, 0.0, 0.0, 0.7),
    "tile": (0.62, 0.3, 0.0, 0.0, 0.35),
    "brick": (0.38, 0.85, 0.0, 0.0, 0.9),
    "metal_paint": (0.46, 0.45, 0.2, 0.0, 0.3),
    "metal_dark": (0.15, 0.5, 0.5, 0.0, 0.2),
    "chrome": (0.78, 0.18, 1.0, 0.0, 0.0),
    "glass": (0.07, 0.06, 0.0, 0.0, 0.0),
    "glass_lit": (0.8, 0.4, 0.0, 0.55, 0.2),
    "roofing": (0.2, 0.9, 0.0, 0.0, 1.0),
    "rubber": (0.05, 0.75, 0.0, 0.0, 0.2),
    "sign_light": (0.84, 0.45, 0.0, 0.0, 0.25),
    "sign_dark": (0.12, 0.45, 0.0, 0.0, 0.25),
    "awning": (0.56, 0.7, 0.0, 0.0, 0.5),
    "wood": (0.33, 0.7, 0.0, 0.0, 0.8),
    "foliage": (0.2, 0.85, 0.0, 0.0, 0.9),
    "car_paint": (0.5, 0.22, 0.3, 0.0, 0.0),
    "lamp": (1.0, 0.3, 0.0, 1.0, 0.0),
    "lamp_dim": (0.8, 0.25, 0.0, 0.3, 0.0),
    "figure": (1.0, 0.78, 0.0, 0.0, 0.3),
    "brass": (0.62, 0.32, 1.0, 0.0, 0.0),
    "tag": (0.86, 0.6, 0.0, 0.0, 0.2),
    "numeral": (0.88, 0.7, 0.0, 0.0, 0.6),
    "numeral_paint": (0.9, 0.7, 0.0, 0.14, 0.5),
    "window_wall": (0.3, 0.6, 0.0, 0.0, 0.3),
    "pipe": (0.42, 0.42, 0.5, 0.0, 0.3),
    "grating": (0.24, 0.55, 0.6, 0.0, 0.2),
}

# Faces of these materials keep their own glTF material (the optional colour hint); every other
# face goes into the single `ext_mono` material, with its look packed into the vertex colour:
# R grey, G roughness, B metallic (0..0.5) or emission (0.5..1), A detail-texture strength.
SEPARATE = {"brass": "ext_brass", "tag": "ext_tag"}


def encode(name: str, shade: float) -> tuple[float, float, float, float]:
    grey, rough, metal, emit, detail = MATERIALS[name]
    blue = 0.5 + 0.5 * emit if emit > 0.0 else 0.5 * metal
    return (min(max(grey * shade, 0.0), 1.0), rough, blue, detail)


_FONT = None


def reset_scene() -> None:
    global _FONT
    _FONT = None
    bpy.ops.wm.read_factory_settings(use_empty=True)


def font():
    """Noto Sans CJK shipped with Blender (SIL OFL): the only font used for sign and plate text."""
    global _FONT
    if _FONT is None:
        path = os.path.join(bpy.utils.resource_path("LOCAL"), "datafiles", "fonts", "Noto Sans CJK Regular.woff2")
        _FONT = bpy.data.fonts.load(path)
    return _FONT


def material(name: str):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    return mat


class MeshBuilder:
    """Accumulates polygons with a material name, a grey shade and a smooth flag."""

    def __init__(self) -> None:
        self.verts: list[tuple[float, float, float]] = []
        self.faces: list[tuple[int, ...]] = []
        self.face_mat: list[str] = []
        self.face_shade: list[float] = []
        self.face_smooth: list[bool] = []
        self._stack: list[Matrix] = [Matrix.Identity(4)]

    # ---------------------------------------------------------------- transform stack
    def push(self, matrix: Matrix) -> None:
        self._stack.append(self._stack[-1] @ matrix)

    def pop(self) -> None:
        self._stack.pop()

    def _add_vert(self, p: Sequence[float]) -> int:
        w = self._stack[-1] @ Vector((p[0], p[1], p[2]))
        self.verts.append((w.x, w.y, w.z))
        return len(self.verts) - 1

    # ---------------------------------------------------------------- primitives
    def poly(self, pts: Iterable[Sequence[float]], mat: str, shade: float = 1.0, smooth: bool = False) -> None:
        idx = tuple(self._add_vert(p) for p in pts)
        flip = self._stack[-1].to_3x3().determinant() < 0
        self.faces.append(tuple(reversed(idx)) if flip else idx)
        self.face_mat.append(mat)
        self.face_shade.append(shade)
        self.face_smooth.append(smooth)

    def box(self, center: Sequence[float], size: Sequence[float], mat: str, shade: float = 1.0,
            skip: str = "", mats: dict[str, str] | None = None) -> None:
        """Axis-aligned box. `skip` lists faces to leave out, from "xXyYzZ" (lower = min side)."""
        cx, cy, cz = center
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        x0, x1, y0, y1, z0, z1 = cx - hx, cx + hx, cy - hy, cy + hy, cz - hz, cz + hz
        faces = {
            "x": [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
            "X": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
            "y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
            "Y": [(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)],
            "z": [(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)],
            "Z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
        }
        for key, pts in faces.items():
            if key in skip:
                continue
            self.poly(pts, (mats or {}).get(key, mat), shade)

    def cyl(self, p0: Sequence[float], p1: Sequence[float], r0: float, mat: str, n: int = 12, r1: float | None = None,
            shade: float = 1.0, caps: bool = True, smooth: bool = True) -> None:
        """Cylinder or cone frustum between two points."""
        a, b = Vector(p0), Vector(p1)
        axis = b - a
        length = axis.length
        if length < 1e-9:
            return
        r1 = r0 if r1 is None else r1
        rot = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
        self.push(Matrix.Translation(a) @ rot)
        ring0 = [(r0 * math.cos(2 * math.pi * i / n), r0 * math.sin(2 * math.pi * i / n), 0.0) for i in range(n)]
        ring1 = [(r1 * math.cos(2 * math.pi * i / n), r1 * math.sin(2 * math.pi * i / n), length) for i in range(n)]
        for i in range(n):
            j = (i + 1) % n
            self.poly([ring0[i], ring0[j], ring1[j], ring1[i]], mat, shade, smooth)
        if caps:
            if r0 > 1e-6:
                self.poly(list(reversed(ring0)), mat, shade)
            if r1 > 1e-6:
                self.poly(ring1, mat, shade)
        self.pop()

    def lathe(self, profile: Sequence[tuple[float, float]], mat: str, n: int = 12, shade: float = 1.0,
              arc: float = 2 * math.pi, smooth: bool = True) -> None:
        """Revolves (radius, z) points around Z. With a partial `arc` the surface stays open."""
        closed = abs(arc - 2 * math.pi) < 1e-6
        steps = n if closed else n + 1
        rings = [[(r * math.cos(arc * i / n), r * math.sin(arc * i / n), z) for i in range(steps)] for r, z in profile]
        for k in range(len(profile) - 1):
            for i in range(n):
                j = (i + 1) % steps
                self.poly([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]], mat, shade, smooth)

    def prism(self, outline: Sequence[tuple[float, float]], y0: float, y1: float, mat: str, shade: float = 1.0,
              caps: bool = True, smooth: bool = False) -> None:
        """Extrudes an XZ outline (counter-clockwise seen from -Y) along Y."""
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            (xa, za), (xb, zb) = outline[i], outline[j]
            self.poly([(xa, y0, za), (xa, y1, za), (xb, y1, zb), (xb, y0, zb)], mat, shade, smooth)
        if caps:
            self.poly([(x, y0, z) for x, z in outline], mat, shade)
            self.poly([(x, y1, z) for x, z in reversed(outline)], mat, shade)

    def tube(self, points: Sequence[Sequence[float]], radius: float, mat: str, n: int = 6, shade: float = 1.0) -> None:
        for a, b in zip(points, points[1:]):
            self.cyl(a, b, radius, mat, n=n, shade=shade, caps=False)

    def text(self, body: str, height: float, mat: str, depth: float = 0.0, shade: float = 1.0,
             align: str = "CENTER", spacing: float = 1.0) -> float:
        """Text in the XZ plane facing -Y, baseline centred at the local origin. Returns its width."""
        curve = bpy.data.curves.new("tmp_text", "FONT")
        curve.body = body
        curve.font = font()
        curve.resolution_u = 2
        curve.size = 1.0
        curve.space_character = spacing
        curve.extrude = 0.0
        obj = bpy.data.objects.new("tmp_text", curve)
        bpy.context.scene.collection.objects.link(obj)
        depsgraph = bpy.context.evaluated_depsgraph_get()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
        xs = [v.co.x for v in mesh.vertices] or [0.0]
        ys = [v.co.y for v in mesh.vertices] or [0.0]
        scale = height / max(max(ys) - min(ys), 1e-6)
        width = (max(xs) - min(xs)) * scale
        ox = {"CENTER": -(max(xs) + min(xs)) / 2, "LEFT": -min(xs), "RIGHT": -max(xs)}[align]
        oy = -(max(ys) + min(ys)) / 2

        def place(co, y: float) -> tuple[float, float, float]:
            return ((co.x + ox) * scale, y, (co.y + oy) * scale)

        for polygon in mesh.polygons:
            pts = [mesh.vertices[i].co for i in polygon.vertices]
            self.poly([place(p, -depth) for p in pts], mat, shade)
        if depth > 0.0:
            # Side walls along boundary edges only.
            count: dict[tuple[int, int], int] = {}
            for polygon in mesh.polygons:
                ids = list(polygon.vertices)
                for a, b in zip(ids, ids[1:] + ids[:1]):
                    count[(min(a, b), max(a, b))] = count.get((min(a, b), max(a, b)), 0) + 1
            for polygon in mesh.polygons:
                ids = list(polygon.vertices)
                for a, b in zip(ids, ids[1:] + ids[:1]):
                    if count[(min(a, b), max(a, b))] == 1:
                        pa, pb = mesh.vertices[a].co, mesh.vertices[b].co
                        self.poly([place(pa, 0.0), place(pb, 0.0), place(pb, -depth), place(pa, -depth)], mat,
                                  shade * 0.8)
        bpy.data.objects.remove(obj)
        bpy.data.curves.remove(curve)
        bpy.data.meshes.remove(mesh)
        return width

    def merge(self, other: "MeshBuilder") -> None:
        base = len(self.verts)
        flip = self._stack[-1].to_3x3().determinant() < 0
        for p in other.verts:
            self._add_vert(p)
        for face in other.faces:
            shifted = tuple(i + base for i in face)
            self.faces.append(tuple(reversed(shifted)) if flip else shifted)
        self.face_mat += other.face_mat
        self.face_shade += other.face_shade
        self.face_smooth += other.face_smooth

    # ---------------------------------------------------------------- output
    def triangle_count(self) -> int:
        return sum(len(f) - 2 for f in self.faces)

    def to_object(self, name: str):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        slots = [SEPARATE.get(m, "ext_mono") for m in self.face_mat]
        names: list[str] = []
        for slot in slots:
            if slot not in names:
                names.append(slot)
        for slot in names:
            mesh.materials.append(material(slot))
        mesh.polygons.foreach_set("material_index", [names.index(s) for s in slots])
        mesh.polygons.foreach_set("use_smooth", self.face_smooth)
        attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        colours: list[float] = []
        for polygon, mat, shade in zip(mesh.polygons, self.face_mat, self.face_shade):
            colours += list(encode(mat, shade)) * polygon.loop_total
        attr.data.foreach_set("color", colours)
        mesh.color_attributes.active_color = attr
        mesh.color_attributes.render_color_index = 0
        mesh.update()
        mesh.validate()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def rot_z(degrees: float) -> Matrix:
    return Matrix.Rotation(math.radians(degrees), 4, "Z")


def rot_x(degrees: float) -> Matrix:
    return Matrix.Rotation(math.radians(degrees), 4, "X")


def rot_y(degrees: float) -> Matrix:
    return Matrix.Rotation(math.radians(degrees), 4, "Y")


def move(x: float, y: float, z: float) -> Matrix:
    return Matrix.Translation((x, y, z))


def scale(x: float, y: float, z: float) -> Matrix:
    return Matrix.Diagonal((x, y, z, 1.0))


def decimated_copy(obj, name: str, ratio: float):
    """A decimated duplicate (collapse), used for explicit LODs."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = name
    copy.data.name = name
    bpy.context.scene.collection.objects.link(copy)
    modifier = copy.modifiers.new("decimate", "DECIMATE")
    modifier.ratio = ratio
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(copy.evaluated_get(depsgraph))
    copy.modifiers.clear()
    old = copy.data
    copy.data = mesh
    mesh.name = name
    bpy.data.meshes.remove(old)
    return copy


def export_glb(path: str, objects: list) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_tangents=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_extras=False,
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objects)
    print(f"exported {os.path.basename(path)}: {len(objects)} objects, {tris} triangles")
