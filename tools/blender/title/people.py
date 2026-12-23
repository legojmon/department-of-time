"""The stopped crowd of the title vista and the person in the raincoat (run inside Blender).

Bodies and clothes are signed distance fields turned into meshes with OpenVDB: coats, trouser
legs, shoes and bags read as people by silhouette from behind, with no face towards the camera.
The raincoat comes from `raincoat.py` (cloth simulation), stored in build/title/hero.blend.
"""

from __future__ import annotations

import math
import os

import bpy
import numpy as np
import openvdb
from mathutils import Matrix, Vector

import plan
from kit import Mesh, finish, new_material, rng, solid

Points = list[tuple[float, float, float]]


class Field:
    """A distance field sampled on a grid, built by adding shapes."""

    def __init__(self, lo: tuple[float, float, float], hi: tuple[float, float, float], step: float) -> None:
        self.lo, self.step = lo, step
        axes = [np.arange(lo[i], hi[i], step, dtype=np.float32) for i in range(3)]
        self.x, self.y, self.z = np.meshgrid(*axes, indexing="ij")
        self.d = np.full(self.x.shape, 10.0, dtype=np.float32)

    def join(self, d: np.ndarray, blend: float = 0.0) -> "Field":
        if blend <= 0.0:
            self.d = np.minimum(self.d, d)
        else:
            h = np.clip(0.5 + 0.5 * (self.d - d) / blend, 0.0, 1.0)
            self.d = self.d * (1.0 - h) + d * h - blend * h * (1.0 - h)
        return self

    def limb(self, points: Points, radii: list[float], blend: float = 0.02, flat: float = 1.0) -> "Field":
        """A chain of round cones. `flat` squashes it front to back."""
        for (a, b), (ra, rb) in zip(zip(points, points[1:]), zip(radii, radii[1:])):
            ab = [b[i] - a[i] for i in range(3)]
            length = max(sum(c * c for c in ab), 1e-9)
            t = ((self.x - a[0]) * ab[0] + (self.y - a[1]) * ab[1] + (self.z - a[2]) * ab[2]) / length
            t = np.clip(t, 0.0, 1.0)
            dx = self.x - (a[0] + ab[0] * t)
            dy = (self.y - (a[1] + ab[1] * t)) / flat
            dz = self.z - (a[2] + ab[2] * t)
            self.join(np.sqrt(dx * dx + dy * dy + dz * dz) - (ra + (rb - ra) * t), blend)
        return self

    def blob(self, c: tuple[float, float, float], r: tuple[float, float, float], blend: float = 0.02) -> "Field":
        k = np.sqrt(((self.x - c[0]) / r[0]) ** 2 + ((self.y - c[1]) / r[1]) ** 2 + ((self.z - c[2]) / r[2]) ** 2)
        return self.join((k - 1.0) * min(r), blend)

    def skirt(self, rows: list[tuple[float, float, float, float]], folds: float = 0.0, count: float = 9.0,
              phase: float = 0.0, blend: float = 0.02, lean: tuple[float, float] = (0.0, 0.0)) -> "Field":
        """Loft of ellipses given as (z, radius x, radius y, centre y), highest first, with hanging folds."""
        z = np.array([r[0] for r in rows][::-1])
        rx = np.interp(self.z, z, [r[1] for r in rows][::-1])
        ry = np.interp(self.z, z, [r[2] for r in rows][::-1])
        cy = np.interp(self.z, z, [r[3] for r in rows][::-1])
        drop = np.clip((rows[0][0] - self.z) / (rows[0][0] - rows[-1][0]), 0.0, 1.0)
        px = self.x - lean[0] * drop * drop
        py = self.y - cy - lean[1] * drop * drop
        angle = np.arctan2(py, px)
        wave = np.sin(angle * count + phase) + 0.55 * np.sin(angle * (count * 0.62) + 1.7 * phase + 1.0)
        size = 1.0 + folds * wave * drop * drop
        k = np.sqrt((px / (rx * size)) ** 2 + (py / (ry * size)) ** 2)
        d = (k - 1.0) * np.minimum(rx, ry)
        d = np.maximum(d, self.z - rows[0][0])
        d = np.maximum(d, rows[-1][0] - self.z)
        return self.join(d, blend)

    def mesh(self, name: str) -> bpy.types.Mesh:
        grid = openvdb.FloatGrid(10.0)
        band = np.clip(self.d, -4.0 * self.step, 4.0 * self.step)
        grid.background = 4.0 * self.step
        grid.copyFromArray(band.astype(np.float32))
        points, quads = grid.convertToQuads(0.0)
        points = points * self.step + np.array(self.lo, dtype=np.float32)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points.tolist(), [], quads[:, ::-1].tolist())
        mesh.update()
        return mesh


def link(mesh: bpy.types.Mesh, material, matrix: Matrix | None = None, layer: str = "world",
         relax: int = 3) -> bpy.types.Object:
    obj = bpy.data.objects.new(mesh.name, mesh)
    obj["layer"] = layer
    mesh.materials.clear()
    mesh.materials.append(material)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    if matrix is not None:
        obj.matrix_world = matrix
    if relax > 0 and not mesh.get("relaxed"):
        mod = obj.modifiers.new("Relax", "SMOOTH")
        mod.factor, mod.iterations = 0.5, relax
    bpy.context.scene.collection.objects.link(obj)
    return obj


# ----------------------------------------------------------------------------------- crowd

def _walker(kind: str, stride: float, seed: int) -> dict[str, bpy.types.Mesh]:
    """One citizen facing +Y. `stride` is the half length of the step in metres."""
    lo, hi = (-0.62, -0.62, 0.0), (0.62, 0.62, 1.86)
    step = 0.0165
    cloth, legs, skin = Field(lo, hi, step), Field(lo, hi, step), Field(lo, hi, step)
    s = stride
    hip = 0.90
    for side, reach in ((-1.0, s), (1.0, -s)):
        foot_y, lift = reach, 0.0 if reach > 0 else 0.055 * min(s / 0.3, 1.0)
        knee = (side * 0.085, foot_y * 0.55 + 0.05 * min(s / 0.3, 1.0), 0.50)
        ankle = (side * 0.08, foot_y - 0.03, 0.10 + lift)
        width = 0.058 if kind == "skirt" else 0.085
        legs.limb([(side * 0.09, 0.0, hip), knee, ankle], [0.10, 0.075 if kind != "skirt" else 0.058, width * 0.8], 0.03)
        toe = (side * 0.09, foot_y + 0.15, 0.042 + lift * 0.1)
        heel = (side * 0.08, foot_y - 0.055, 0.05 + lift * 1.3)
        legs.limb([heel, toe], [0.048, 0.042], 0.02)
    hem = {"coat": 0.50, "jacket": 0.80, "skirt": 0.52}[kind]
    if kind == "jacket":
        rows = [(1.47, 0.09, 0.08, 0.0), (1.43, 0.205, 0.115, 0.0), (1.28, 0.225, 0.135, 0.0), (1.0, 0.19, 0.13, 0.0),
                (hem, 0.205, 0.145, 0.0)]
        cloth.skirt(rows, 0.02, 5.0, seed)
    else:
        rows = [(1.47, 0.09, 0.08, 0.0), (1.43, 0.195, 0.115, 0.0), (1.28, 0.215, 0.135, 0.0), (1.03, 0.185, 0.135, 0.0),
                (0.86, 0.215, 0.165, 0.0), (hem, 0.27 + 0.1 * s, 0.22 + 0.35 * s, 0.0)]
        cloth.skirt(rows, 0.055, 8.0, seed * 1.3, lean=(-0.03, 0.02))
    # The right arm holds the umbrella up in front of the chest, the left one hangs.
    cloth.limb([(0.18, 0.0, 1.39), (0.235, 0.02, 1.13), (0.15, 0.20, 1.24)], [0.066, 0.056, 0.046], 0.03)
    swing = 0.16 * s / 0.3
    cloth.limb([(-0.18, 0.0, 1.39), (-0.235, -0.03 - swing * 0.4, 1.13), (-0.24, 0.05 - swing, 0.88)],
               [0.066, 0.056, 0.047], 0.03)
    skin.limb([(-0.24, 0.05 - swing, 0.87), (-0.235, 0.06 - swing, 0.78)], [0.034, 0.03], 0.01, 1.0)
    skin.limb([(0.0, 0.0, 1.40), (0.0, 0.015, 1.56)], [0.058, 0.055], 0.02)
    skin.blob((0.0, 0.035, 1.615), (0.076, 0.094, 0.112), 0.03)
    hair = Field(lo, hi, step)
    if kind == "jacket":
        hair.blob((0.0, 0.015, 1.645), (0.086, 0.106, 0.098), 0.02)
    else:
        hair.blob((0.0, 0.01, 1.63), (0.094, 0.110, 0.112), 0.02)
        hair.limb([(0.0, -0.045, 1.62), (0.0, -0.06, 1.47)], [0.082, 0.07], 0.03, 0.75)
    out = {"cloth": cloth.mesh("cloth"), "legs": legs.mesh("legs"), "skin": skin.mesh("skin"), "hair": hair.mesh("hair")}
    return out


def _umbrella(radius: float = 0.56) -> tuple[Mesh, Mesh]:
    """Eight taut panels with a scalloped rim, standing on the shaft's top at the origin."""
    canopy, metal = Mesh(), Mesh()
    ribs, across, down = 8, 7, 9
    count = ribs * across
    pts = []
    for j in range(down + 1):
        t = j / down
        for k in range(count):
            a = 2 * math.pi * k / count
            within = (k % across) / across
            sag = math.sin(math.pi * within)
            r = radius * t * (1.0 - 0.075 * sag * t)
            z = -0.27 * (t ** 1.85) - 0.012 * sag * t * (1.0 - t) * 4.0 + 0.012 * sag * t * t
            pts.append((r * math.cos(a), r * math.sin(a), z))
    faces = []
    for j in range(down):
        for k in range(count):
            a, b = j * count + k, j * count + (k + 1) % count
            faces.append((a, a + count, b + count, b) if j > 0 else (a, a + count, b + count))
    canopy.add(pts, faces)
    metal.tube([(0, 0, 0.07), (0, 0, -0.80)], 0.0055, 8)
    for k in range(ribs):
        a = 2 * math.pi * k / ribs
        path = [(radius * t * math.cos(a), radius * t * math.sin(a), -0.27 * (t ** 1.85) - 0.006) for t in (0.0, 0.3, 0.6, 0.85, 1.0)]
        metal.tube(path, 0.0028, 5)
        metal.tube([(0, 0, -0.36), (radius * 0.52 * math.cos(a), radius * 0.52 * math.sin(a), -0.27 * 0.52 ** 1.85 - 0.01)], 0.0025, 5)
    return canopy, metal


def _fabric(name: str, grey: float, through: float) -> bpy.types.Material:
    """Soaked umbrella cloth: glossy, and a little light comes through it."""
    mat, n = new_material(name)
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": (grey, grey, grey, 1.0), "Roughness": 0.32, "Coat Weight": 0.4,
                                              "Coat Roughness": 0.15})
    back = n.add("ShaderNodeBsdfTranslucent", {"Color": (grey * 1.6, grey * 1.6, grey * 1.6, 1.0)})
    mix = n.add("ShaderNodeMixShader", {0: through})
    n.tree.links.new(bsdf.outputs[0], mix.inputs[1])
    n.tree.links.new(back.outputs[0], mix.inputs[2])
    return finish(mat, n, mix.outputs[0])


# (x, y, heading in degrees (0 walks away from the camera), kind, umbrella, scale)
CROWD: list[tuple[float, float, float, int, bool, float]] = [
    (-1.75, 14.2, 6.0, 0, True, 1.00),
    (-3.3, 17.5, -12.0, 1, True, 1.02),
    (-0.75, 19.8, 14.0, 2, True, 0.96),
    (4.55, 15.8, -10.0, 3, True, 1.03),
    (6.2, 18.8, -24.0, 4, True, 0.97),
    (3.45, 23.5, 8.0, 1, True, 1.00),
    (-2.6, 25.5, 4.0, 3, True, 1.00),
    (7.9, 25.5, -60.0, 0, True, 1.01),
    (0.1, 29.0, 2.0, 4, True, 0.98),
    (5.2, 31.0, -6.0, 2, True, 1.02),
    (-1.5, 36.0, 0.0, 0, True, 1.00),
    (4.0, 39.0, -4.0, 3, True, 1.00),
    (6.9, 42.0, -8.0, 1, True, 0.98),
    (0.7, 45.0, 5.0, 2, True, 1.02),
    (-3.2, 47.0, 10.0, 4, True, 1.00),
    (3.0, 52.0, 0.0, 1, True, 1.00),
    (5.2, 57.0, -6.0, 0, True, 1.00),
    (0.4, 60.0, 4.0, 3, True, 1.00),
    (2.2, 68.0, 0.0, 2, True, 1.00),
    (4.4, 73.0, -4.0, 4, True, 1.00),
    (-0.6, 76.0, 4.0, 1, True, 1.00),
]


def place() -> None:
    random = rng(1647)
    kinds = [("coat", 0.27), ("skirt", 0.20), ("jacket", 0.31), ("coat", 0.10), ("jacket", 0.22)]
    bodies = [_walker(kind, stride, index) for index, (kind, stride) in enumerate(kinds)]
    cloths = [solid("cloth_%d" % i, g, 0.75, 0.0, 0.2, 5.0) for i, g in enumerate((0.020, 0.045, 0.030, 0.012, 0.070))]
    trousers = solid("trousers", 0.018, 0.7, 0.0, 0.2, 5.0)
    stockings = solid("stockings", 0.10, 0.6, 0.0, 0.2, 5.0)
    skin = solid("skin", 0.34, 0.55, 0.0, 0.1, 5.0)
    hair = solid("hair", 0.012, 0.45, 0.0, 0.2, 40.0)
    metal = solid("umbrella_metal", 0.4, 0.3, 0.9)
    fabrics = [_fabric("umbrella_%d" % i, g, 0.35) for i, g in enumerate((0.014, 0.022, 0.012, 0.055, 0.018))]
    case = solid("case", 0.02, 0.4, 0.0, 0.2, 8.0)
    canopy, frame = _umbrella()
    for index, (x, y, heading, kind, umbrella, scale) in enumerate(CROWD):
        ground = plan.ROAD_Z if plan.KERB_X < x < 12.0 else 0.0
        turn = Matrix.Translation((x, y, ground)) @ Matrix.Rotation(math.radians(-heading), 4, "Z") @ Matrix.Scale(scale, 4)
        body = bodies[kind]
        link(body["cloth"], cloths[(index * 3 + kind) % 5], turn)
        link(body["legs"], stockings if kinds[kind][0] == "skirt" else trousers, turn)
        link(body["skin"], skin, turn)
        link(body["hair"], hair, turn)
        if index % 3 == 0:
            bag = Mesh()
            bag.box((-0.29, -0.23, 0.44), (-0.20, 0.17, 0.72), 0, turn)
            bag.build("Case_%d" % index, [case], bevel=0.015)
        if umbrella:
            lean = Matrix.Rotation(math.radians(random.uniform(-9, 5)), 4, "X") @ Matrix.Rotation(math.radians(random.uniform(-7, 7)), 4, "Y")
            spot = turn @ Matrix.Translation((0.10, 0.12, 1.98)) @ lean @ Matrix.Rotation(random.uniform(0, 0.7), 4, "Z")
            top, rods = Mesh(), Mesh()
            top.add(canopy.verts, canopy.faces, 0, spot)
            rods.add(frame.verts, frame.faces, 0, spot)
            top.build("Umbrella_%d" % index, [fabrics[index % 5]], smooth=28.0)
            rods.build("UmbrellaRods_%d" % index, [metal], smooth=50.0)
    hero()


def hero() -> None:
    """Appends the person in the raincoat, if it has been simulated."""
    path = os.path.join(plan.WORK, "hero.blend")
    if not os.path.exists(path):
        print("title: no hero.blend; run raincoat.py first")
        return
    with bpy.data.libraries.load(path) as (source, target):
        target.objects = [name for name in source.objects if name.startswith("Hero")]
    turn = Matrix.Translation((plan.FIGURE[0], plan.FIGURE[1], plan.ROAD_Z)) @ Matrix.Rotation(plan.FIGURE_YAW, 4, "Z")
    for obj in target.objects:
        obj["layer"] = "figure"
        obj.matrix_world = turn @ obj.matrix_world
        bpy.context.scene.collection.objects.link(obj)
