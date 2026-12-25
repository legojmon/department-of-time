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

import contextlib
import json
import math
import os
from typing import Iterable, Sequence

import bmesh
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
    "aluminium": (0.6, 0.38, 0.6, 0.0, 0.5),
    "shutter": (0.62, 0.5, 0.2, 0.0, 1.0),
    "crate": (0.42, 0.75, 0.0, 0.0, 1.0),
    "clay": (0.34, 0.8, 0.0, 0.0, 0.6),
    "cable": (0.05, 0.75, 0.0, 0.0, 0.0),
    "canvas": (0.5, 0.82, 0.0, 0.0, 0.5),
    "rope": (0.5, 0.85, 0.0, 0.0, 0.4),
    "dial": (0.92, 0.35, 0.0, 0.16, 0.0),
    # Faces that show a picture of the sign sheet (MeshBuilder.picture). The grey only dims it.
    "print": (1.0, 0.5, 0.0, 0.0, 0.0),
    "print_lit": (1.0, 0.35, 0.0, 0.3, 0.0),
    "pane": (0.62, 0.05, 0.0, 0.0, 0.0),
    "pane_lit": (1.0, 0.05, 0.0, 0.5, 0.0),
}

# What the surface of a material is made of: a layer of street_surfaces.webp, in the order
# tools/blender/exterior/bake_street_textures.py lays them out. Materials not named here are plain.
LAYERS = ("concrete", "plaster", "tile", "brick", "metal", "asphalt", "wood", "shutter")
LAYER_OF = {
    "concrete": "concrete", "concrete_dark": "concrete", "plaster": "plaster", "tile": "tile", "brick": "brick",
    "metal_paint": "metal", "metal_dark": "metal", "roofing": "asphalt", "wood": "wood", "window_wall": "concrete",
    "pipe": "metal", "aluminium": "metal", "shutter": "shutter", "crate": "wood", "clay": "plaster",
}
# The UV map tells the shader what a face shows: u in 0..1 is a place on the sign sheet,
# u = -(layer + 1) / 8 names a surface layer, u = -9 / 8 a plain face, -10 / 8 a wire and -11 / 8 cloth.
PLAIN = -9.0 / 8.0
# Overhead wires: the shader keeps them at least a pixel wide however far away they are.
CABLE = -10.0 / 8.0
# Hanging cloth: the shader draws its folds and weave.
CLOTH = -11.0 / 8.0

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
_SHEET = os.path.join(REPO, "game", "stages", "exterior", "kit", "textures", "street_signs.json")
_SHEET_SIZE = (4096, 3072)
_pictures: dict[str, list[float]] = {}


def picture_place(key: str) -> list[float]:
    """Where the picture called `key` lies on the sign sheet: u0, v0, u1, v1, with v down."""
    if not _pictures:
        with open(_SHEET, encoding="utf-8") as handle:
            _pictures.update(json.load(handle))
    return _pictures[key]


def picture_aspect(key: str) -> float:
    """Width over height of a picture of the sign sheet."""
    u0, v0, u1, v1 = picture_place(key)
    return (u1 - u0) * _SHEET_SIZE[0] / ((v1 - v0) * _SHEET_SIZE[1])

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
    """The game's own bold gothic (Pretendard, SIL OFL), for the few letters that are cut or cast."""
    global _FONT
    if _FONT is None:
        _FONT = bpy.data.fonts.load(os.path.join(REPO, "game", "ui", "fonts", "pretendard", "Pretendard-Bold.otf"))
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
        self.face_uv: list[list[tuple[float, float]] | None] = []
        self.face_fine: list[bool] = []
        self._fine = 0
        self._stack: list[Matrix] = [Matrix.Identity(4)]

    # ---------------------------------------------------------------- transform stack
    def push(self, matrix: Matrix) -> None:
        self._stack.append(self._stack[-1] @ matrix)

    def pop(self) -> None:
        self._stack.pop()

    @contextlib.contextmanager
    def fine(self):
        """Faces added inside `with b.fine():` are left out of the coarse copy (see `coarse`)."""
        self._fine += 1
        yield
        self._fine -= 1

    def coarse(self) -> "MeshBuilder":
        """A copy without the fine parts: the same thing from across the street."""
        out = MeshBuilder()
        for index, face in enumerate(self.faces):
            if self.face_fine[index]:
                continue
            base = len(out.verts)
            out.verts += [self.verts[i] for i in face]
            out.faces.append(tuple(range(base, base + len(face))))
            out.face_mat.append(self.face_mat[index])
            out.face_shade.append(self.face_shade[index])
            out.face_smooth.append(self.face_smooth[index])
            out.face_uv.append(self.face_uv[index])
            out.face_fine.append(False)
        return out

    def _add_vert(self, p: Sequence[float]) -> int:
        w = self._stack[-1] @ Vector((p[0], p[1], p[2]))
        self.verts.append((w.x, w.y, w.z))
        return len(self.verts) - 1

    # ---------------------------------------------------------------- primitives
    def poly(self, pts: Iterable[Sequence[float]], mat: str, shade: float = 1.0, smooth: bool = False,
             uv: list[tuple[float, float]] | None = None) -> None:
        idx = tuple(self._add_vert(p) for p in pts)
        flip = self._stack[-1].to_3x3().determinant() < 0
        self.faces.append(tuple(reversed(idx)) if flip else idx)
        self.face_uv.append(uv[::-1] if uv and flip else uv)
        self.face_fine.append(self._fine > 0)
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

    def picture(self, key: str, x0: float, x1: float, z0: float, z1: float, y: float, mat: str = "print",
                shade: float = 1.0, crop: Sequence[float] = (0.0, 0.0, 1.0, 1.0)) -> None:
        """A picture of the sign sheet on a face towards -Y. `crop` is the part shown, v down."""
        u0, v0, u1, v1 = picture_place(key)
        ua, ub = u0 + (u1 - u0) * crop[0], u0 + (u1 - u0) * crop[2]
        va, vb = v0 + (v1 - v0) * crop[1], v0 + (v1 - v0) * crop[3]
        # The glTF exporter turns v over, so what the sheet counts down is written as 1 - v.
        self.poly([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], mat, shade,
                  uv=[(ua, 1 - vb), (ub, 1 - vb), (ub, 1 - va), (ua, 1 - va)])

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
        self.face_fine += [fine or self._fine > 0 for fine in other.face_fine]
        self.face_uv += [uv[::-1] if uv and flip else uv for uv in other.face_uv]
        self.face_mat += other.face_mat
        self.face_shade += other.face_shade
        self.face_smooth += other.face_smooth

    def warp(self, shape, start: int = 0) -> None:
        """Moves every vertex from number `start` on through `shape(x, y, z)`."""
        for index in range(start, len(self.verts)):
            self.verts[index] = shape(*self.verts[index])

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
        layer = mesh.uv_layers.new(name="UVMap")
        spots: list[float] = []
        for polygon, mat, uv in zip(mesh.polygons, self.face_mat, self.face_uv):
            if uv:
                for corner in uv:
                    spots += corner
            else:
                made_of = LAYER_OF.get(mat)
                u = -(LAYERS.index(made_of) + 1) / 8.0 if made_of else {"cable": CABLE, "canvas": CLOTH}.get(mat, PLAIN)
                spots += [u, 1.0] * polygon.loop_total
        layer.uv.foreach_set("vector", spots)
        mesh.update()
        mesh.validate()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def soften(obj, width: float, paint_grey: tuple[float, float], angle: float = 24.0) -> None:
    """Rounds the edges between painted body panels, so sheet metal catches a line of light.

    Only edges with a face of `paint_grey` (roughness, blue of the vertex colour) on both sides are
    bevelled; glass, lamps and rubber stay sharp. The normals keep the panels flat."""
    mesh = obj.data
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=0.0004)
    colours = work.loops.layers.float_color["Col"]

    def painted(face) -> bool:
        colour = face.loops[0][colours]
        return abs(colour[1] - paint_grey[0]) < 0.01 and abs(colour[2] - paint_grey[1]) < 0.01

    limit = math.radians(angle)
    edges = [edge for edge in work.edges
             if len(edge.link_faces) == 2 and all(painted(face) for face in edge.link_faces)
             and edge.calc_face_angle(0.0) > limit and edge.calc_length() > width * 2.5]
    bmesh.ops.bevel(work, geom=edges, offset=width, offset_type="OFFSET", segments=2, profile=0.6, affect="EDGES",
                    clamp_overlap=True, harden_normals=False)
    for face in work.faces:
        face.smooth = face.smooth or painted(face)
    for edge in work.edges:
        edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(0.0) < math.radians(50)
    work.to_mesh(mesh)
    work.free()
    modifier = obj.modifiers.new("weighted", "WEIGHTED_NORMAL")
    modifier.keep_sharp = True
    depsgraph = bpy.context.evaluated_depsgraph_get()
    fresh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    obj.modifiers.clear()
    fresh.name = mesh.name + "_soft"
    obj.data = fresh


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
        export_texcoords=True,
        export_normals=True,
        export_all_vertex_colors=False,
        export_tangents=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_extras=False,
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objects)
    print(f"exported {os.path.basename(path)}: {len(objects)} objects, {tris} triangles")
