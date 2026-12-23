"""Mesh and material helpers of the title vista (run inside Blender)."""

from __future__ import annotations

import math
import os
import random
from typing import Iterable, Sequence

import bpy
from mathutils import Matrix, Vector

import plan


class Mesh:
    """Collects vertices and faces for one object."""

    def __init__(self) -> None:
        self.verts: list[tuple[float, float, float]] = []
        self.faces: list[tuple[int, ...]] = []
        self.slots: list[int] = []

    def add(self, pts: Iterable[Sequence[float]], faces: Iterable[Sequence[int]], slot: int = 0,
            matrix: Matrix | None = None) -> None:
        base = len(self.verts)
        for p in pts:
            v = Vector(p) if matrix is None else matrix @ Vector(p)
            self.verts.append((v.x, v.y, v.z))
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.slots.append(slot)

    def box(self, lo: Sequence[float], hi: Sequence[float], slot: int = 0, matrix: Matrix | None = None) -> None:
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        pts = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
               (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.add(pts, faces, slot, matrix)

    def tube(self, points: Sequence[Sequence[float]], radius: float | Sequence[float], n: int = 12, slot: int = 0,
             caps: bool = True) -> None:
        """Round bar through `points` with parallel-transported rings."""
        pts = [Vector(p) for p in points]
        radii = [radius] * len(pts) if isinstance(radius, (int, float)) else list(radius)
        base = len(self.verts)
        axis = (pts[1] - pts[0]).normalized()
        side = axis.orthogonal().normalized()
        for i, p in enumerate(pts):
            ahead = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            ahead.normalize()
            side = (side - ahead * side.dot(ahead)).normalized()
            up = ahead.cross(side)
            for k in range(n):
                a = 2 * math.pi * k / n
                v = p + (side * math.cos(a) + up * math.sin(a)) * radii[i]
                self.verts.append((v.x, v.y, v.z))
        for i in range(len(pts) - 1):
            for k in range(n):
                a, b = base + i * n + k, base + i * n + (k + 1) % n
                self.faces.append((a, b, b + n, a + n))
                self.slots.append(slot)
        if caps:
            self.faces.append(tuple(base + k for k in reversed(range(n))))
            self.slots.append(slot)
            top = base + (len(pts) - 1) * n
            self.faces.append(tuple(top + k for k in range(n)))
            self.slots.append(slot)

    def lathe(self, profile: Sequence[tuple[float, float]], n: int = 24, slot: int = 0,
              matrix: Matrix | None = None) -> None:
        """Revolves (radius, z) points around Z."""
        pts = [(r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n), z)
               for r, z in profile for k in range(n)]
        faces = []
        for i in range(len(profile) - 1):
            for k in range(n):
                a, b = i * n + k, i * n + (k + 1) % n
                faces.append((a, b, b + n, a + n))
        self.add(pts, faces, slot, matrix)

    def build(self, name: str, materials: Sequence[bpy.types.Material], bevel: float = 0.0, segments: int = 2,
              smooth: float | None = 40.0, layer: str = "world") -> bpy.types.Object:
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        for m in materials:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", self.slots)
        mesh.validate()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        obj["layer"] = layer
        bpy.context.scene.collection.objects.link(obj)
        if bevel > 0.0:
            mod = obj.modifiers.new("Bevel", "BEVEL")
            mod.width = bevel
            mod.segments = segments
            mod.limit_method = "ANGLE"
            mod.angle_limit = math.radians(35)
        if smooth is not None:
            shade_smooth(obj, smooth)
        return obj


def shade_smooth(obj: bpy.types.Object, angle: float) -> None:
    bpy.context.view_layer.objects.active = obj
    for other in bpy.context.selected_objects:
        other.select_set(False)
    obj.select_set(True)
    if angle >= 180.0:
        bpy.ops.object.shade_smooth()
    else:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))


# ------------------------------------------------------------------------------- materials

class Nodes:
    """Terse node-graph writer."""

    def __init__(self, tree: bpy.types.NodeTree) -> None:
        self.tree = tree

    def add(self, kind: str, inputs: dict | None = None, **props) -> bpy.types.Node:
        node = self.tree.nodes.new(kind)
        for key, value in props.items():
            setattr(node, key, value)
        for key, value in (inputs or {}).items():
            socket = node.inputs[key]
            if isinstance(value, bpy.types.NodeSocket):
                self.tree.links.new(value, socket)
            else:
                socket.default_value = value
        return node

    def math(self, op: str, a, b=0.0, c=0.0, clamp: bool = False):
        node = self.tree.nodes.new("ShaderNodeMath")
        node.operation = op
        node.use_clamp = clamp
        for index, value in enumerate((a, b, c)):
            if isinstance(value, bpy.types.NodeSocket):
                self.tree.links.new(value, node.inputs[index])
            else:
                node.inputs[index].default_value = value
        return node.outputs[0]

    def ramp(self, value, lo: float, hi: float, to_lo: float = 0.0, to_hi: float = 1.0):
        node = self.add("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        self.tree.links.new(value, node.inputs[0])
        for index, number in enumerate((lo, hi, to_lo, to_hi)):
            node.inputs[index + 1].default_value = number
        return node.outputs[0]

    def noise(self, vector, scale: float, detail: float = 4.0, rough: float = 0.55):
        return self.add("ShaderNodeTexNoise", {"Vector": vector, "Scale": scale, "Detail": detail,
                                               "Roughness": rough}).outputs[0]

    def scan(self, name: str, scale: float, part: str = "albedo"):
        """Grey of a scanned CC0 material (game/assets/materials), projected from three sides."""
        path = os.path.join(plan.ROOT, "game", "assets", "materials", name, "%s_%s.jpg" % (name, part))
        image = bpy.data.images.load(path, check_existing=True)
        if part != "albedo":
            image.colorspace_settings.name = "Non-Color"
        node = self.add("ShaderNodeTexImage", projection="BOX", projection_blend=0.25)
        node.image = image
        self.tree.links.new(self.scaled(self.position(), (scale, scale, scale)), node.inputs[0])
        if part == "albedo":
            grey = self.add("ShaderNodeRGBToBW")
            self.tree.links.new(node.outputs[0], grey.inputs[0])
            return grey.outputs[0]
        split = self.add("ShaderNodeSeparateColor")
        self.tree.links.new(node.outputs[0], split.inputs[0])
        return split.outputs[1]  # Roughness of the packed occlusion, roughness, metalness.

    def axes(self):
        """X, Y and Z of the shaded point."""
        split = self.add("ShaderNodeSeparateXYZ")
        self.tree.links.new(self.position(), split.inputs[0])
        return split.outputs[0], split.outputs[1], split.outputs[2]

    def mix(self, fac, a, b):
        """a where fac is 0, b where it is 1."""
        return self.math("ADD", self.math("MULTIPLY", a, self.math("SUBTRACT", 1.0, fac)), self.math("MULTIPLY", b, fac))

    def position(self):
        return self.add("ShaderNodeNewGeometry").outputs["Position"]

    def scaled(self, vector, scale: Sequence[float]):
        node = self.add("ShaderNodeVectorMath", operation="MULTIPLY")
        self.tree.links.new(vector, node.inputs[0])
        node.inputs[1].default_value = scale
        return node.outputs[0]

    def grey(self, value):
        node = self.add("ShaderNodeCombineColor")
        for index in range(3):
            if isinstance(value, bpy.types.NodeSocket):
                self.tree.links.new(value, node.inputs[index])
            else:
                node.inputs[index].default_value = value
        return node.outputs[0]


HAZE_LENGTH = 104.0
HAZE_LOW = 0.165
HAZE_HIGH = 0.045
HAZE_TOP = 34.0


def haze_value(n: Nodes, height, across):
    """Grey of the wet air: lighter near the ground and towards the lit doorway."""
    up = n.ramp(height, 0.0, HAZE_TOP, HAZE_LOW, HAZE_HIGH)
    near_door = n.ramp(n.math("ABSOLUTE", n.math("DIVIDE", across, 0.42)), 0.0, 1.0, 1.35, 0.72)
    return n.math("MULTIPLY", up, near_door)


def finish(mat: bpy.types.Material, n: Nodes, surface, haze: bool = True, displacement=None) -> bpy.types.Material:
    """Mixes the shader with the haze by distance from the camera and wires the output."""
    out = n.add("ShaderNodeOutputMaterial")
    if haze:
        pos = n.position()
        rel = n.add("ShaderNodeVectorMath", operation="SUBTRACT")
        n.tree.links.new(pos, rel.inputs[0])
        rel.inputs[1].default_value = plan.CAM
        dist = n.add("ShaderNodeVectorMath", operation="LENGTH")
        n.tree.links.new(rel.outputs[0], dist.inputs[0])
        xyz = n.add("ShaderNodeSeparateXYZ")
        n.tree.links.new(rel.outputs[0], xyz.inputs[0])
        across = n.math("DIVIDE", xyz.outputs[0], n.math("MAXIMUM", xyz.outputs[1], 1.0))
        ratio = n.math("DIVIDE", dist.outputs["Value"], HAZE_LENGTH)
        fac = n.math("SUBTRACT", 1.0, n.math("EXPONENT", n.math("MULTIPLY", n.math("POWER", ratio, 1.35), -1.0)))
        height = n.math("ABSOLUTE", n.math("ADD", xyz.outputs[2], plan.CAM[2]))
        glow = n.add("ShaderNodeEmission", {"Color": n.grey(haze_value(n, height, across)), "Strength": 1.0})
        mix = n.add("ShaderNodeMixShader", {0: fac})
        n.tree.links.new(surface, mix.inputs[1])
        n.tree.links.new(glow.outputs[0], mix.inputs[2])
        surface = mix.outputs[0]
    n.tree.links.new(surface, out.inputs[0])
    if displacement is not None:
        n.tree.links.new(displacement, out.inputs[2])
    return mat


def new_material(name: str) -> tuple[bpy.types.Material, Nodes]:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.node_tree.nodes.clear()
    return mat, Nodes(mat.node_tree)


def solid(name: str, grey: float, rough: float, metal: float = 0.0, vary: float = 0.25, scale: float = 6.0,
          bump: float = 0.0, bump_scale: float = 60.0, streaks: float = 0.0, coat: float = 0.0,
          stretch: Sequence[float] = (1.0, 1.0, 1.0)) -> bpy.types.Material:
    """A greyscale material with uneven tone, optional rain streaks and fine relief."""
    mat, n = new_material(name)
    pos = n.scaled(n.position(), stretch)
    tone = n.ramp(n.noise(pos, scale, 6.0), 0.25, 0.75, 1.0 - vary, 1.0 + vary)
    value = n.math("MULTIPLY", tone, grey)
    if streaks > 0.0:
        run = n.noise(n.scaled(n.position(), (3.1, 3.1, 0.12)), 2.4, 5.0, 0.6)
        value = n.math("MULTIPLY", value, n.ramp(run, 0.35, 0.7, 1.0 - streaks, 1.0))
    rough_value = n.ramp(n.noise(pos, scale * 2.3, 4.0), 0.3, 0.7, rough * 0.75, min(rough * 1.2, 1.0))
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": n.grey(value), "Roughness": rough_value,
                                              "Metallic": metal, "Coat Weight": coat, "Coat Roughness": 0.12})
    if bump > 0.0:
        relief = n.add("ShaderNodeBump", {"Height": n.noise(pos, bump_scale, 5.0), "Strength": bump,
                                          "Distance": 0.004})
        n.tree.links.new(relief.outputs[0], bsdf.inputs["Normal"])
    return finish(mat, n, bsdf.outputs[0])


def scanned(name: str, source: str, grey: float, scale: float, contrast: float = 1.0, rough: float = 1.0,
            streaks: float = 0.0, relief: float = 0.4) -> bpy.types.Material:
    """A scanned surface brought to the grey it has in this light, with rain streaks."""
    mat, n = new_material(name)
    tone = n.scan(source, scale)
    average = _average(source)
    value = n.math("ADD", 1.0, n.math("MULTIPLY", n.math("SUBTRACT", n.math("DIVIDE", tone, average), 1.0), contrast))
    value = n.math("MULTIPLY", n.math("MAXIMUM", value, 0.08), grey)
    if streaks > 0.0:
        run = n.noise(n.scaled(n.position(), (3.1, 3.1, 0.12)), 2.4, 5.0, 0.6)
        value = n.math("MULTIPLY", value, n.ramp(run, 0.35, 0.7, 1.0 - streaks, 1.0))
    bump = n.add("ShaderNodeBump", {"Height": tone, "Strength": relief, "Distance": 0.01})
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": n.grey(value),
                                              "Roughness": n.math("MULTIPLY", n.scan(source, scale, "orm"), rough)})
    n.tree.links.new(bump.outputs[0], bsdf.inputs["Normal"])
    return finish(mat, n, bsdf.outputs[0])


_averages: dict[str, float] = {}


def _average(source: str) -> float:
    """Mean linear grey of a scan's colour."""
    if source not in _averages:
        path = os.path.join(plan.ROOT, "game", "assets", "materials", source, source + "_albedo.jpg")
        image = bpy.data.images.load(path, check_existing=True)
        small = image.copy()
        small.scale(32, 32)
        pixels = list(small.pixels)
        bpy.data.images.remove(small)
        grey = [((0.2126 * pixels[k] + 0.7152 * pixels[k + 1] + 0.0722 * pixels[k + 2]) ** 2.2) for k in range(0, len(pixels), 4)]
        _averages[source] = max(sum(grey) / len(grey), 0.01)
    return _averages[source]


def emitter(name: str, grey: float, strength: float, haze: bool = True) -> bpy.types.Material:
    mat, n = new_material(name)
    glow = n.add("ShaderNodeEmission", {"Color": (grey, grey, grey, 1.0), "Strength": strength})
    return finish(mat, n, glow.outputs[0], haze)


def rng(seed: int) -> random.Random:
    return random.Random(seed)
