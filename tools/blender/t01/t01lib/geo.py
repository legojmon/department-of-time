"""Hard-surface primitives for the T-01 build.

Device frame (Blender units = metres): +X to the wearer's right (little-finger side), +Y forward along the
forearm towards the hand, +Z out of the back of the hand. The forearm axis is the Y axis.

Every primitive returns a `bpy.types.Object` that carries two custom properties the later stages read:
`surf` (bake-time surface type, see materials.py) and `node` (the glTF node the part ends up in).
"""

from __future__ import annotations

import math
from typing import Iterable, Sequence

import bmesh
import bpy
from mathutils import Matrix, Vector

AUX_UV = "aux"       # parametric UVs (tubes: around, metres along; dial face: planar 0..1; arm: source UVs)
ATLAS_UV = "UVMap"   # the exported UV0

_ctx: dict[str, str] = {"node": "Body", "surf": "gunmetal"}


def use(node: str | None = None, surf: str | None = None) -> None:
    """Sets the glTF node and surface type given to the parts created from here on."""
    if node is not None:
        _ctx["node"] = node
    if surf is not None:
        _ctx["surf"] = surf


def _finish(bm: bmesh.types.BMesh, name: str, bevel: float, segments: int, surf: str | None,
            smooth: bool = True) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj["surf"] = surf or _ctx["surf"]
    obj["node"] = _ctx["node"]
    obj["bevel"] = bevel
    obj["bevel_segments"] = segments
    obj["smooth"] = smooth
    return obj


def bake_modifiers(obj: bpy.types.Object) -> None:
    """Replaces the mesh by its evaluated (modifier-applied) version."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), preserve_all_data_layers=True,
                                           depsgraph=depsgraph)
    old = obj.data
    obj.modifiers.clear()
    obj.data = mesh
    bpy.data.meshes.remove(old)


def cut(obj: bpy.types.Object, cutters: Iterable[bpy.types.Object]) -> bpy.types.Object:
    """Boolean difference with every cutter (exact solver); the cutters are removed."""
    cutters = list(cutters)
    for cutter in cutters:
        modifier = obj.modifiers.new("cut", "BOOLEAN")
        modifier.operation = "DIFFERENCE"
        modifier.solver = "EXACT"
        modifier.object = cutter
    bake_modifiers(obj)
    for cutter in cutters:
        mesh = cutter.data
        bpy.data.objects.remove(cutter, do_unlink=True)
        bpy.data.meshes.remove(mesh)
    return obj


def finalize(obj: bpy.types.Object) -> None:
    """Chamfers every hard edge (bevel modifier) and gives the part face-weighted normals."""
    bevel = float(obj.get("bevel", 0.0))
    mesh = obj.data
    if bevel > 0.0:
        modifier = obj.modifiers.new("bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = int(obj.get("bevel_segments", 1))
        modifier.limit_method = "ANGLE"
        modifier.angle_limit = math.radians(32.0)
        modifier.miter_outer = "MITER_ARC"
        modifier.harden_normals = False
        bake_modifiers(obj)
        mesh = obj.data
    if obj.get("smooth", True):
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        modifier = obj.modifiers.new("wn", "WEIGHTED_NORMAL")
        modifier.mode = "FACE_AREA"
        modifier.weight = 100
        modifier.keep_sharp = True
        bake_modifiers(obj)
    else:
        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))


def mark_sharp(obj: bpy.types.Object, degrees: float) -> None:
    """Marks edges sharper than the angle so weighted normals keep them crisp (used on unbevelled parts)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    limit = math.radians(degrees)
    for edge in bm.edges:
        if len(edge.link_faces) == 2 and edge.calc_face_angle(0.0) > limit:
            edge.smooth = False
    bm.to_mesh(obj.data)
    bm.free()


# ---------------------------------------------------------------- profiles


def rect(cx: float, cy: float, w: float, h: float, chamfer: float | Sequence[float] = 0.0) -> list[tuple[float, float]]:
    """Rectangle outline (counter-clockwise) with 45 degree corner chamfers: bottom-left, bottom-right,
    top-right, top-left."""
    c = [chamfer] * 4 if isinstance(chamfer, (int, float)) else list(chamfer)
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - h / 2, cy + h / 2
    out: list[tuple[float, float]] = []
    for (px, py, dx, dy, k) in ((x0, y0, 1, 1, c[0]), (x1, y0, -1, 1, c[1]), (x1, y1, -1, -1, c[2]),
                                (x0, y1, 1, -1, c[3])):
        if k <= 0.0:
            out.append((px, py))
        elif (dx, dy) in ((1, 1), (-1, -1)):
            out += [(px, py + dy * k), (px + dx * k, py)]
        else:
            out += [(px + dx * k, py), (px, py + dy * k)]
    return out


def rounded(cx: float, cy: float, w: float, h: float, radius: float | Sequence[float], steps: int = 5) -> list[tuple[float, float]]:
    """Rounded rectangle outline; radii order bottom-left, bottom-right, top-right, top-left."""
    r = [radius] * 4 if isinstance(radius, (int, float)) else list(radius)
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - h / 2, cy + h / 2
    corners = ((x0 + r[0], y0 + r[0], 180.0, r[0]), (x1 - r[1], y0 + r[1], 270.0, r[1]),
               (x1 - r[2], y1 - r[2], 0.0, r[2]), (x0 + r[3], y1 - r[3], 90.0, r[3]))
    out: list[tuple[float, float]] = []
    for (px, py, start, rad) in corners:
        for i in range(steps + 1):
            a = math.radians(start + 90.0 * i / steps)
            out.append((px + rad * math.cos(a), py + rad * math.sin(a)))
    return out


def _axis_point(axis: str, u: float, v: float, t: float) -> Vector:
    if axis == "Y":
        return Vector((u, t, v))
    if axis == "X":
        return Vector((t, u, v))
    return Vector((u, v, t))


# ---------------------------------------------------------------- solids


def prism(name: str, profile: Sequence[tuple[float, float]], axis: str, t0: float, t1: float, bevel: float = 0.0006,
          surf: str | None = None, segments: int = 1, taper: float = 1.0) -> bpy.types.Object:
    """Extrudes a 2D outline along an axis. Axis Y: outline in (x, z); X: (y, z); Z: (x, y).
    `taper` scales the far outline about its centre (a draft angle)."""
    bm = bmesh.new()
    cu = sum(p[0] for p in profile) / len(profile)
    cv = sum(p[1] for p in profile) / len(profile)
    near = [bm.verts.new(_axis_point(axis, u, v, t0)) for (u, v) in profile]
    far = [bm.verts.new(_axis_point(axis, cu + (u - cu) * taper, cv + (v - cv) * taper, t1)) for (u, v) in profile]
    bm.faces.new(near)
    bm.faces.new(list(reversed(far)))
    count = len(profile)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((near[i], near[j], far[j], far[i]))
    return _finish(bm, name, bevel, segments, surf)


def box(name: str, lo: Sequence[float], hi: Sequence[float], bevel: float = 0.0006, surf: str | None = None,
        chamfer: float = 0.0, chamfer_axis: str = "Y") -> bpy.types.Object:
    """Axis-aligned box from two corners, optionally with modelled 45 degree chamfers around one axis."""
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    if chamfer_axis == "Y":
        outline = rect((x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0, chamfer)
        return prism(name, outline, "Y", y0, y1, bevel, surf)
    if chamfer_axis == "X":
        outline = rect((y0 + y1) / 2, (z0 + z1) / 2, y1 - y0, z1 - z0, chamfer)
        return prism(name, outline, "X", x0, x1, bevel, surf)
    outline = rect((x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0, chamfer)
    return prism(name, outline, "Z", z0, z1, bevel, surf)


def lathe(name: str, profile: Sequence[tuple[float, float]], origin: Sequence[float], axis: Sequence[float],
          segments: int = 20, bevel: float = 0.0, surf: str | None = None, smooth: bool = True,
          phase: float = 0.0) -> bpy.types.Object:
    """Revolves (radius, distance along the axis) pairs around an axis through `origin`."""
    direction = Vector(axis).normalized()
    reference = Vector((0.0, 0.0, 1.0)) if abs(direction.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    side = (reference - direction * reference.dot(direction)).normalized()
    other = direction.cross(side)
    base = Vector(origin)
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    for (radius, t) in profile:
        if radius <= 1.0e-7:
            rings.append([bm.verts.new(base + direction * t)])
            continue
        ring = []
        for i in range(segments):
            a = phase + 2.0 * math.pi * i / segments
            ring.append(bm.verts.new(base + direction * t + (side * math.cos(a) + other * math.sin(a)) * radius))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1:
                bm.faces.new((a[i], a[j], b[0]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    for ring, flip in ((rings[0], False), (rings[-1], True)):
        if len(ring) > 1:
            bm.faces.new(list(reversed(ring)) if flip else ring)
    return _finish(bm, name, bevel, 1, surf, smooth)


def cyl(name: str, radius: float, start: Sequence[float], end: Sequence[float], segments: int = 20,
        bevel: float = 0.0005, surf: str | None = None) -> bpy.types.Object:
    """Capped cylinder between two points."""
    a, b = Vector(start), Vector(end)
    return lathe(name, [(radius, 0.0), (radius, (b - a).length)], a, b - a, segments, bevel, surf)


def tube(name: str, points: Sequence[Sequence[float]], radius: float, segments: int = 10, surf: str | None = None,
         caps: bool = True) -> bpy.types.Object:
    """Sweeps a circle along a polyline (parallel-transport frames). Writes the parametric UV layer `aux`:
    u = turn fraction around the tube, v = metres along it."""
    pts = [Vector(p) for p in points]
    tangents = []
    for i in range(len(pts)):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        tangents.append((b - a).normalized())
    normal = tangents[0].orthogonal().normalized()
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(AUX_UV)
    rings = []
    lengths = [0.0]
    for i, (p, t) in enumerate(zip(pts, tangents)):
        if i > 0:
            lengths.append(lengths[-1] + (p - pts[i - 1]).length)
            normal = (normal - t * normal.dot(t)).normalized()
        binormal = t.cross(normal)
        rings.append([bm.verts.new(p + (normal * math.cos(2 * math.pi * k / segments)
                                        + binormal * math.sin(2 * math.pi * k / segments)) * radius)
                      for k in range(segments)])
    for i in range(len(rings) - 1):
        for k in range(segments):
            j = (k + 1) % segments
            face = bm.faces.new((rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]))
            for loop, (uu, vv) in zip(face.loops, ((k, i), (k + 1, i), (k + 1, i + 1), (k, i + 1))):
                loop[uv].uv = (uu / segments, lengths[vv])
    if caps:
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[-1])))
    obj = _finish(bm, name, 0.0, 1, surf)
    obj["tube_radius"] = radius
    return obj


def ring_segment(name: str, r_in: float, r_out: float, a0: float, a1: float, y0: float, y1: float, steps: int = 6,
                 bevel: float = 0.0008, surf: str | None = None, centre: tuple[float, float] = (0.0, 0.0)) -> bpy.types.Object:
    """Arc-shaped block around the forearm (Y) axis. Angles in degrees from +Z towards +X."""
    outline: list[tuple[float, float]] = []
    for i in range(steps + 1):
        a = math.radians(a0 + (a1 - a0) * i / steps)
        outline.append((centre[0] + r_out * math.sin(a), centre[1] + r_out * math.cos(a)))
    for i in range(steps, -1, -1):
        a = math.radians(a0 + (a1 - a0) * i / steps)
        outline.append((centre[0] + r_in * math.sin(a), centre[1] + r_in * math.cos(a)))
    return prism(name, outline, "Y", y0, y1, bevel, surf)


def fillet_path(points: Sequence[Sequence[float]], radius: float, steps: int = 6) -> list[Vector]:
    """Polyline with every inner corner replaced by an arc of the given radius."""
    pts = [Vector(p) for p in points]
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        to_a, to_c = (a - b).normalized(), (c - b).normalized()
        half = to_a.angle(to_c) / 2.0
        reach = min(radius / math.tan(half), (a - b).length * 0.49, (c - b).length * 0.49)
        start, end = b + to_a * reach, b + to_c * reach
        for k in range(steps + 1):
            s = k / steps
            # quadratic Bezier through the corner: close to a circular arc for right angles
            out.append(start.lerp(b, s).lerp(b.lerp(end, s), s))
    out.append(pts[-1])
    return out


def bezier(p0: Sequence[float], p1: Sequence[float], p2: Sequence[float], p3: Sequence[float], steps: int = 16) -> list[Vector]:
    a, b, c, d = Vector(p0), Vector(p1), Vector(p2), Vector(p3)
    out = []
    for i in range(steps + 1):
        s = i / steps
        out.append(a * (1 - s) ** 3 + b * 3 * s * (1 - s) ** 2 + c * 3 * s * s * (1 - s) + d * s ** 3)
    return out


def hex_bolt(name: str, position: Sequence[float], normal: Sequence[float], radius: float = 0.0016,
             height: float = 0.0011, surf: str = "steel") -> bpy.types.Object:
    """Hexagon socket screw head: a washer flange, a hex head and a recessed socket."""
    r, h = radius, height
    profile = [(r * 1.28, 0.0), (r * 1.28, h * 0.28), (r, h * 0.28), (r, h * 0.86), (r * 0.86, h),
               (r * 0.50, h), (r * 0.42, h * 0.45), (0.0, h * 0.45)]
    obj = lathe(name, profile, position, normal, 6, 0.0, surf, True, math.pi / 6.0)
    mark_sharp(obj, 40.0)
    return obj


def transform(obj: bpy.types.Object, matrix: Matrix) -> bpy.types.Object:
    obj.data.transform(matrix)
    if matrix.determinant() < 0.0:
        obj.data.flip_normals()
    return obj


def mirrored(obj: bpy.types.Object, name: str | None = None) -> bpy.types.Object:
    """Copy of a part mirrored across the YZ plane."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = name or obj.name + "_m"
    bpy.context.scene.collection.objects.link(copy)
    transform(copy, Matrix.Scale(-1.0, 4, Vector((1.0, 0.0, 0.0))))
    return copy


def empty(name: str, position: Sequence[float], forward: Sequence[float] | None = None) -> bpy.types.Object:
    """Marker. With `forward`, its Blender +Y axis (Godot -Z, i.e. Node3D forward) points that way."""
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_size = 0.01
    obj.location = Vector(position)
    if forward is not None:
        obj.rotation_euler = Vector(forward).to_track_quat("Y", "Z").to_euler()
    bpy.context.scene.collection.objects.link(obj)
    return obj


def gear(name: str, r_out: float, r_in: float, teeth: int, centre: tuple[float, float], y0: float, y1: float,
         duty: float = 0.5, bevel: float = 0.0003, surf: str | None = None) -> bpy.types.Object:
    """Toothed disc around an axis parallel to Y (knurled knobs, the rotor)."""
    outline: list[tuple[float, float]] = []
    step = 2.0 * math.pi / teeth
    for i in range(teeth):
        for (frac, radius) in ((0.0, r_out), (duty, r_out), (duty, r_in), (1.0, r_in)):
            a = (i + frac) * step
            outline.append((centre[0] + radius * math.sin(a), centre[1] + radius * math.cos(a)))
    return prism(name, outline, "Y", y0, y1, bevel, surf)


def planar_aux_uv(obj: bpy.types.Object, x0: float, x1: float, z0: float, z1: float) -> None:
    """Writes the `aux` UV layer as a planar projection of (x, z) onto 0..1."""
    mesh = obj.data
    layer = mesh.uv_layers.get(AUX_UV) or mesh.uv_layers.new(name=AUX_UV)
    for loop in mesh.loops:
        co = mesh.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = ((co.x - x0) / (x1 - x0), (co.z - z0) / (z1 - z0))


def quad(name: str, corners: Sequence[Sequence[float]], uvs: Sequence[tuple[float, float]], surf: str) -> bpy.types.Object:
    """Single quad with explicit UV0 (barcode strips, glass panes)."""
    bm = bmesh.new()
    layer = bm.loops.layers.uv.new(ATLAS_UV)
    face = bm.faces.new([bm.verts.new(Vector(c)) for c in corners])
    for loop, uv in zip(face.loops, uvs):
        loop[layer].uv = uv
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj["surf"] = surf
    obj["node"] = _ctx["node"]
    obj["bevel"] = 0.0
    obj["smooth"] = False
    obj["explicit_uv"] = True
    return obj
