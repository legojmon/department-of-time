"""Builds the frozen pedestrians of the surface with the CC0 character pipeline.

    blender -b --factory-startup --python tools/blender/exterior/build_figures.py -- <mpfb.zip> <system_assets.zip> [names]

The two archives are the ones pinned in tools/assets/manifest.lock.json for `player_body`
(`python tools/assets/fetch.py --sync --only player_body` puts them in .cache/assets/url/player_body/).
Only the data functions of `dot_assets.character` are used: phenotype targets, proxy fitting, the
game_engine rig and its weights. Each figure is posed once (linear blend skinning in numpy), baked to a
static mesh whose vertex colour is the luminance of the MakeHuman textures, decimated to three LODs and
given its props. No textures are shipped: the figures are silhouettes in a black-and-white street.

Output: game/stages/exterior/kit/surface/figures.glb with `fig_<name>`, `fig_<name>_lod1`, `fig_<name>_lod2`.
"""

from __future__ import annotations

import math
import os
import sys
import tempfile
import types

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "tools", "assets"))

# `dot_assets.character` imports Pillow for its texture copies; Blender's Python has none and this
# script never calls those functions, so an empty stand-in module is enough.
if "PIL" not in sys.modules:
    try:
        import PIL  # noqa: F401
    except ImportError:
        stub = types.ModuleType("PIL")
        stub.Image = types.ModuleType("PIL.Image")
        sys.modules["PIL"] = stub
        sys.modules["PIL.Image"] = stub.Image

from dot_assets import character as ch  # noqa: E402

import common  # noqa: E402
from common import PLAIN, MeshBuilder, export_glb, material, reset_scene  # noqa: E402

OUT = os.path.join(REPO, "game", "stages", "exterior", "kit", "surface", "figures.glb")
LOD_TRIANGLES = (6400, 1100, 260)
# What a corner is made of: roughness, metal, strength of the detail texture.
CLOTH, SKIN, HAIR, NYLON, LEATHER = (0.86, 0.0, 0.5), (0.58, 0.0, 0.0), (0.42, 0.0, 0.2), (0.24, 0.0, 0.1), (0.4, 0.0, 0.25)


# ------------------------------------------------------------------------------------------ raw meshes

class Raw:
    """Triangles with one grey value and one `look` (roughness, metal, detail) per corner."""

    def __init__(self, verts: np.ndarray, tris: np.ndarray, grey: np.ndarray, look=LEATHER) -> None:
        self.verts = np.asarray(verts, dtype=np.float64).reshape(-1, 3)
        self.tris = np.asarray(tris, dtype=np.int64).reshape(-1, 3)
        self.grey = np.asarray(grey, dtype=np.float64).reshape(-1)
        look = np.asarray(look, dtype=np.float64)
        self.look = np.tile(look, (len(self.grey), 1)) if look.ndim == 1 else look

    def append(self, other: "Raw") -> "Raw":
        return Raw(np.concatenate([self.verts, other.verts]), np.concatenate([self.tris, other.tris + len(self.verts)]),
                   np.concatenate([self.grey, other.grey]), np.concatenate([self.look, other.look]))

    def moved(self, offset: np.ndarray) -> "Raw":
        return Raw(self.verts + offset, self.tris, self.grey, self.look)


def raw_from_builder(b: MeshBuilder, look=LEATHER) -> Raw:
    tris: list[tuple[int, int, int]] = []
    grey: list[float] = []
    for face, shade in zip(b.faces, b.face_shade):
        for k in range(1, len(face) - 1):
            tris.append((face[0], face[k], face[k + 1]))
            grey += [shade] * 3
    return Raw(np.array(b.verts), np.array(tris), np.array(grey), look)


def raw_to_object(raw: Raw, name: str):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(raw.verts.tolist(), [], raw.tris.tolist())
    mesh.materials.append(material("ext_mono"))
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    rgba = np.zeros((len(raw.grey), 4))
    rgba[:, 0] = np.clip(raw.grey, 0.0, 1.0)
    rgba[:, 1:] = raw.look
    attr.data.foreach_set("color", rgba.reshape(-1))
    mesh.color_attributes.active_color = attr
    # Cloth is told apart from the rest by its place in the UV map.
    cloth = np.repeat(raw.look[:, 0].reshape(-1, 3).mean(axis=1) > 0.74, 3)
    uv = np.ones((len(raw.grey), 2))
    uv[:, 0] = np.where(cloth, common.CLOTH, PLAIN)
    mesh.uv_layers.new(name="UVMap").uv.foreach_set("vector", uv.reshape(-1))
    mesh.update()
    mesh.set_sharp_from_angle(angle=math.radians(62))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def raw_from_object(obj) -> Raw:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    mesh.calc_loop_triangles()
    verts = np.zeros(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", verts)
    loops = np.zeros(len(mesh.loop_triangles) * 3, dtype=np.int64)
    mesh.loop_triangles.foreach_get("loops", loops)
    tris = np.zeros(len(mesh.loop_triangles) * 3, dtype=np.int64)
    mesh.loop_triangles.foreach_get("vertices", tris)
    colours = np.zeros(len(mesh.loops) * 4)
    mesh.color_attributes[0].data.foreach_get("color", colours)
    corner = colours.reshape(-1, 4)[loops]
    raw = Raw(verts, tris, corner[:, 0], corner[:, 1:])
    bpy.data.meshes.remove(mesh)
    return raw


def vertex_normals(raw: Raw) -> np.ndarray:
    corners = raw.verts[raw.tris]
    face = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    normals = np.zeros_like(raw.verts)
    for k in range(3):
        np.add.at(normals, raw.tris[:, k], face)
    return normals / np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)


def shaded(raw: Raw, rays: int = 20, reach: float = 0.45) -> Raw:
    """Darkens what little light gets into: armpits, the inside of a coat, under a chin."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(raw.verts.tolist(), raw.tris.tolist())
    normals = vertex_normals(raw)
    turn = np.arange(rays) * math.pi * (3.0 - math.sqrt(5.0))
    height = 1.0 - (np.arange(rays) + 0.5) / rays * 2.0
    ball = np.stack([np.cos(turn) * np.sqrt(1 - height**2), np.sin(turn) * np.sqrt(1 - height**2), height], axis=1)
    open_sky = np.ones(len(raw.verts))
    for index, (at, normal) in enumerate(zip(raw.verts, normals)):
        ways = ball + normal * 1.05      # cosine weighted
        start = Vector(at + normal * 0.006)
        blocked = 0
        for way in ways:
            if tree.ray_cast(start, Vector(way), reach)[0] is not None:
                blocked += 1
        open_sky[index] = 1.0 - blocked / rays
    light = (0.34 + 0.66 * open_sky)[raw.tris.reshape(-1)]
    return Raw(raw.verts, raw.tris, raw.grey * light, raw.look)


def decimate(raw: Raw, triangles: int) -> Raw:
    if len(raw.tris) <= triangles:
        return raw
    obj = raw_to_object(raw, "tmp_decimate")
    weld = obj.modifiers.new("weld", "WELD")
    weld.merge_threshold = 0.0005
    modifier = obj.modifiers.new("decimate", "DECIMATE")
    modifier.ratio = triangles / len(raw.tris)
    out = raw_from_object(obj)
    mesh = obj.data
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    return out


# ------------------------------------------------------------------------------------------ textures

_IMAGES: dict[str, np.ndarray] = {}


def texture_luma(ar: ch.Archives, member: str) -> np.ndarray:
    """Luminance of a pack texture as (H, W), row 0 at the bottom (same as OBJ texture coordinates)."""
    if member not in _IMAGES:
        with tempfile.NamedTemporaryFile(suffix=os.path.splitext(member)[1], delete=False) as handle:
            handle.write(ar.read(member))
            path = handle.name
        image = bpy.data.images.load(path)
        width, height = image.size
        pixels = np.zeros(width * height * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        rgba = pixels.reshape(height, width, 4)
        _IMAGES[member] = rgba[:, :, 0] * 0.2126 + rgba[:, :, 1] * 0.7152 + rgba[:, :, 2] * 0.0722
        bpy.data.images.remove(image)
        os.unlink(path)
    return _IMAGES[member]


def sample(luma: np.ndarray, uv: np.ndarray) -> np.ndarray:
    height, width = luma.shape
    x = np.clip((uv[:, 0] % 1.0) * width, 0, width - 1).astype(np.int64)
    y = np.clip((uv[:, 1] % 1.0) * height, 0, height - 1).astype(np.int64)
    return luma[y, x]


# ------------------------------------------------------------------------------------------ people

def quat_matrix(q: np.ndarray) -> np.ndarray:
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def to_blender(points: np.ndarray) -> np.ndarray:
    """glTF space (Y up, facing +Z) to Blender space (Z up, facing -Y)."""
    points = np.asarray(points, dtype=np.float64)
    return np.stack([points[..., 0], -points[..., 2], points[..., 1]], axis=-1)


class Person:
    """A phenotype with fitted clothes, ready to be posed."""

    def __init__(self, ar: ch.Archives, phenotype: dict, skin: str, proxies: list[dict],
                 sleeves: float | None = None, tights: float | None = None) -> None:
        base = ch.parse_obj(ar.text("data/3dobjs/base.obj"))
        verts = base.verts.copy()
        for target, weight in sorted(ch.macro_target_weights(phenotype).items()):
            idx, off = ch.parse_target(ar.text(f"data/targets/macrodetails/{target}.target.gz"))
            if len(idx):
                verts[idx] += weight * off
        groups: dict[str, set[int]] = {}
        for face, group in zip(base.faces_v, base.face_group):
            groups.setdefault(group, set()).update(face)
        group_idx = {g: np.array(sorted(v)) for g, v in groups.items()}
        verts[:, 1] -= verts[group_idx["body"], 1].min()
        verts *= ch.SCALE
        rig = __import__("json").loads(ar.text("data/rigs/standard/rig.game_engine.json"))
        self.bones = ch.build_skeleton(rig, verts, group_idx)
        self.info = ch.rest_info(self.bones)
        index = {b.name: i for i, b in enumerate(self.bones)}
        weights = np.zeros((len(verts), len(self.bones)))
        wdata = __import__("json").loads(ar.text("data/rigs/standard/weights.game_engine.json"))["weights"]
        for bone, pairs in wdata.items():
            for vertex, weight in pairs:
                weights[vertex, index[bone]] += weight
        # Parts: (rest positions, skin weights, triangles, corner grey).
        self.parts: list[tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, tuple]] = []
        core = [index[b.name] for b in self.bones if b.name.startswith(("pelvis", "thigh", "calf", "spine_01"))]
        deleted: set[int] = set()
        for spec in proxies:
            member = spec["mhclo"]
            proxy = ch.parse_mhclo(ar.text(member))
            pobj = ch.parse_obj(ar.text(ch.resolve(member, proxy.obj_file)))
            fitted = ch.fit_proxy(proxy, verts / ch.SCALE) * ch.SCALE
            pweights = np.einsum("kj,kjb->kb", proxy.weights, weights[proxy.refs])
            tv, tt = ch.triangulate(pobj.faces_v, pobj.faces_t)
            mat_member = spec.get("material") or ch.resolve(member, proxy.material)
            mhmat = ch.parse_mhmat(ar.text(mat_member))
            grey = np.full(len(tv) * 3, spec.get("grey", 0.5))
            if "diffuseTexture" in mhmat and not spec.get("flat", False):
                luma = texture_luma(ar, ch.resolve(mat_member, mhmat["diffuseTexture"]))
                grey = sample(luma, pobj.uvs[tt.reshape(-1)])
            if "tone" in spec:
                # The texture gives the seams and folds; how dark the garment is, is ours to say.
                belt = verts[group_idx["body"], 1].max() * spec["belt"]
                above = fitted[tv.reshape(-1), 1] > belt
                for half in (above, ~above):
                    if half.any():
                        grey[half] = np.clip(grey[half] / max(float(grey[half].mean()), 0.02), 0.45, 1.7) ** 1.15
                grey = np.clip(grey * np.where(above, spec["tone"], spec["legs"]), 0.02, 0.92)
            self.parts.append((fitted, pweights, tv, grey, spec.get("look", CLOTH)))
            if not spec.get("keep_body", False):
                deleted.update(int(v) for v in proxy.delete_verts)
        faces = [(fv, ft) for fv, ft, g in zip(base.faces_v, base.faces_t, base.face_group)
                 if g == "body" and not any(v in deleted for v in fv)]
        tv, tt = ch.triangulate([f[0] for f in faces], [f[1] for f in faces])
        skin_mat = ch.parse_mhmat(ar.text(skin))
        luma = texture_luma(ar, ch.resolve(skin, skin_mat["diffuseTexture"]))
        grey = sample(luma, base.uvs[tt.reshape(-1)])
        grey = np.clip((grey / grey.mean()) ** 1.5 * 0.6, 0.05, 0.9)
        look = np.tile(np.asarray(SKIN), (len(grey), 1))
        worn = verts.copy()
        rest = Raw(verts, tv, grey)
        # It is a cold evening: sleeves and tights are drawn over the bare arms and legs.
        for tone, names in ((sleeves, ("upperarm", "lowerarm", "clavicle", "spine_02", "spine_03")), (tights, ("thigh", "calf", "pelvis", "foot"))):
            if tone is None:
                continue
            columns = [index[b.name] for b in self.bones if b.name.startswith(names)]
            covered = weights[:, columns].sum(axis=1) / np.maximum(weights.sum(axis=1), 1e-9) > 0.55
            worn[covered] += vertex_normals(rest)[covered] * (0.009 if tone is sleeves else 0.002)
            corner = np.repeat(covered[tv].all(axis=1), 3)
            grey[corner], look[corner] = tone, CLOTH
        self.parts.insert(0, (worn, weights, tv, grey, look))
        self.core = np.asarray(core)

    def posed(self, pose: dict[str, np.ndarray], offset: np.ndarray) -> tuple[Raw, dict[str, np.ndarray], dict[str, np.ndarray]]:
        """Skins every part. Returns the mesh and each bone's posed head and delta matrix (Blender space)."""
        by_name = {b.name: b for b in self.bones}
        delta: dict[str, np.ndarray] = {}
        head: dict[str, np.ndarray] = {}
        for bone in self.bones:
            local = quat_matrix(pose.get(bone.name, ch.IDENTITY))
            if bone.parent:
                parent = by_name[bone.parent]
                delta[bone.name] = delta[parent.name] @ local
                head[bone.name] = head[parent.name] + delta[parent.name] @ (bone.head - parent.head)
            else:
                delta[bone.name] = local
                head[bone.name] = bone.head.copy()
            if bone.name == "pelvis":
                head[bone.name] = head[bone.name] + offset
        rotations = np.stack([delta[b.name] for b in self.bones])
        translations = np.stack([head[b.name] - delta[b.name] @ b.head for b in self.bones])
        raw: Raw | None = None
        self.trunk = np.zeros((0, 3))   # hips and legs as posed, for a coat to hang from
        for rest, weights, tris, grey, look in self.parts:
            used = np.unique(tris)
            remap = np.full(len(rest), -1, dtype=np.int64)
            remap[used] = np.arange(len(used))
            points = rest[used]
            w = weights[used]
            w = w / np.maximum(w.sum(axis=1, keepdims=True), 1e-9)
            moved = np.einsum("vb,bij,vj->vi", w, rotations, points) + w @ translations
            part = Raw(to_blender(moved), remap[tris], grey, look)
            self.trunk = np.concatenate([self.trunk, part.verts[w[:, self.core].sum(axis=1) > 0.6]])
            raw = part if raw is None else raw.append(part)
        assert raw is not None
        tails = {b.name: to_blender(head[b.name] + delta[b.name] @ (b.tail - b.head)) for b in self.bones}
        return raw, {k: to_blender(v) for k, v in head.items()}, tails


# ------------------------------------------------------------------------------------------ poses

def hang_arm(pose: dict, info: ch.RestInfo, side: str) -> None:
    base = ch._base_pose(info)
    pose[f"upperarm_{side}"] = base[f"upperarm_{side}"]
    pose[f"lowerarm_{side}"] = base[f"lowerarm_{side}"]


def arm(pose: dict, info: ch.RestInfo, side: str, forward: float, out: float, elbow: float) -> None:
    """Upper arm raised `forward` degrees to the front and `out` degrees to the side, elbow bent."""
    hang_arm(pose, info, side)
    sign = 1.0 if side == "l" else -1.0
    ch._compose(pose, f"upperarm_{side}", ch.qaxis((0, 0, 1), sign * out))
    ch._compose(pose, f"upperarm_{side}", ch.qaxis((1, 0, 0), -forward))
    ch._compose(pose, f"lowerarm_{side}", ch._qaxis_vec(info.elbow_axis[side], elbow))


def fist(pose: dict, info: ch.RestInfo, sides: str) -> None:
    """Closes the hand round a handle."""
    for side in sides:
        for finger in ("index", "middle", "ring", "pinky", "thumb"):
            for joint, bend in enumerate((26, 34, 22) if finger == "thumb" else (62, 84, 48), 1):
                bone = f"{finger}_0{joint}_{side}"
                if bone in info.curl_axis:
                    pose[bone] = ch._qaxis_vec(info.curl_axis[bone], bend)


def walk(info: ch.RestInfo, phase: float) -> tuple[dict, np.ndarray]:
    return ch.walk_pose(phase % 1.0, 1.0, info)


def stand(info: ch.RestInfo, phase: float) -> tuple[dict, np.ndarray]:
    pose, offset = ch.idle_pose(phase * 4.0, 4.0, info)
    ch._compose(pose, "pelvis", ch.qaxis((0, 0, 1), 3.0))
    ch._compose(pose, "spine_02", ch.qaxis((0, 0, 1), -3.0))
    ch._compose(pose, "thigh_r", ch.qaxis((1, 0, 0), -6.0))
    ch._compose(pose, "calf_r", ch.qaxis((1, 0, 0), 12.0))
    return pose, offset


def run(info: ch.RestInfo, phase: float) -> tuple[dict, np.ndarray]:
    pose, offset = ch.walk_pose(phase % 1.0, 1.0, info)
    lead, rear = ("l", "r") if math.sin(2 * math.pi * phase) > 0 else ("r", "l")
    ch._compose(pose, f"thigh_{lead}", ch.qaxis((1, 0, 0), -34.0))
    ch._compose(pose, f"calf_{lead}", ch.qaxis((1, 0, 0), 38.0))
    ch._compose(pose, f"thigh_{rear}", ch.qaxis((1, 0, 0), 22.0))
    ch._compose(pose, f"calf_{rear}", ch.qaxis((1, 0, 0), 62.0))
    ch._compose(pose, "spine_01", ch.qaxis((1, 0, 0), 13.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), -9.0))
    arm(pose, info, rear, 42.0, 6.0, 88.0)
    arm(pose, info, lead, -38.0, 8.0, 80.0)
    return pose, offset + np.array([0.0, 0.03, 0.0])


# ------------------------------------------------------------------------------------------ props

def align_z(direction: np.ndarray):
    from mathutils import Matrix, Vector
    return Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4(), Matrix


def umbrella(grip: np.ndarray, apex: np.ndarray, shade: float, simple: bool = False) -> Raw:
    """An open umbrella with its grip at `grip` and the canopy top at `apex`."""
    from mathutils import Matrix
    axis = apex - grip
    length = float(np.linalg.norm(axis))
    rotation, _ = align_z(axis)
    canopy, frame = MeshBuilder(), MeshBuilder()
    for b in (canopy, frame):
        b.push(Matrix.Translation(grip.tolist()) @ rotation)
    gores, across = 8, 1 if simple else 4
    radius, drop = 0.57, 0.21
    rings = (0.0, 0.5, 1.0) if simple else (0.0, 0.22, 0.45, 0.68, 0.86, 1.0)

    def cloth(gore: int, u: float, r: float) -> tuple[float, float, float]:
        """Taut over the ribs, a little slack between them, and cut in a curve at the edge."""
        angle = (gore + u) * math.tau / gores
        slack = math.sin(math.pi * u)
        flat = math.cos(math.pi / gores) / math.cos((u - 0.5) * math.tau / gores)
        reach = radius * r * (1.0 + (flat - 1.0) * slack * 0.9) * (1.0 - 0.07 * slack * r**3)
        return (math.cos(angle) * reach, math.sin(angle) * reach, length - drop * r**2.1 - 0.02 * slack * r)

    for gore in range(gores):
        for k in range(across):
            for inner, outer in zip(rings, rings[1:]):
                u0, u1 = k / across, (k + 1) / across
                quad = [cloth(gore, u0, outer), cloth(gore, u1, outer), cloth(gore, u1, inner), cloth(gore, u0, inner)]
                quad = quad[:3] if inner == 0.0 else quad
                lit = shade * (1.0 if (gore + k) % 2 else 0.95)
                canopy.poly(quad, "figure", lit)
                canopy.poly([(x, y, z - 0.004) for x, y, z in quad[::-1]], "figure", shade * 0.5)
    frame.cyl((0, 0, -0.06), (0, 0, length + 0.06), 0.008, "figure", n=4 if simple else 6, shade=0.4)
    if not simple:
        frame.tube([(0, 0, -0.06), (0, 0, -0.13), (0.03, 0, -0.16), (0.06, 0, -0.13)], 0.014, "figure", n=6, shade=0.2)
        for k in range(gores):
            angle = k * math.tau / gores
            way = np.array([math.cos(angle), math.sin(angle)])
            points = [(*(way * radius * r), length - drop * r**2.1 - 0.012) for r in (0.04, 0.35, 0.7, 1.02)]
            frame.tube(points, 0.0035, "figure", n=3, shade=0.45)
            frame.cyl((0, 0, length - 0.36), (*(way * radius * 0.5), length - drop * 0.5**2.1 - 0.014), 0.003, "figure", n=3,
                      shade=0.4, caps=False)
    return welded(raw_from_builder(canopy, NYLON)).append(raw_from_builder(frame, LEATHER))


def welded(raw: Raw) -> Raw:
    """Shares the vertices of neighbouring faces that look the same way, so they shade as one."""
    corners = raw.verts[raw.tris]
    face = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    under = np.repeat(face[:, 2] < 0, 3)
    keys = np.column_stack([np.round(corners.reshape(-1, 3) * 5000).astype(np.int64), under])
    _, first, back = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    return Raw(corners.reshape(-1, 3)[first], back.reshape(-1, 3), raw.grey, raw.look)


def coat(person: "Person", heads: dict, grey: float, hem: float, wind: float = 0.0, seed: float = 0.0, size: float = 1.0) -> Raw:
    """The skirt of a raincoat: hung round the hips and both legs, in folds, open at the front,
    with a belt; and its collar turned up. `hem` is the height of the hem over the ground."""
    trunk = person.trunk
    floor = trunk[:, 2].min()
    pelvis = heads["pelvis"]
    top = pelvis[2] + 0.1 * size
    around, levels = 72, 17
    angles = np.linspace(0.05, math.tau - 0.05, around) - math.pi / 2     # the opening faces the front, -Y
    ways = np.stack([np.cos(angles), np.sin(angles)], axis=1)
    rings, last = [], np.zeros(around)
    for level in range(levels):
        t = level / (levels - 1)
        z = top + (floor + hem - top) * t
        near = trunk[np.abs(trunk[:, 2] - z) < 0.045][:, :2] - pelvis[:2]
        near = near[np.linalg.norm(near, axis=1) < 0.55]
        hull = (near @ ways.T).max(axis=0) if len(near) else last
        # Support function to radius: the narrowest of the planes that bound the legs.
        meet = np.cos(angles[:, None] - angles[None, :])
        radius = np.where(meet > 0.08, hull[None, :] / np.maximum(meet, 0.08), 9.0).min(axis=1)
        radius = np.convolve(np.concatenate([radius[-4:], radius, radius[:4]]), np.ones(9) / 9, mode="valid")
        # It comes out from under the jacket at the waist and never narrows below it.
        emerge = min(t / 0.14, 1.0)
        radius = np.maximum(radius * (0.93 + 0.07 * emerge) + (0.014 + 0.035 * t) * emerge, last * 0.995)
        last = radius
        fold = np.sin(angles * 9 + seed + 0.8 * np.sin(angles * 2 + seed)) + 0.6 * np.sin(angles * 16 + seed * 2.3)
        radius = radius + 0.026 * size * t**0.7 * fold
        at = ways * radius[:, None] + pelvis[:2] + np.array([wind * 0.5, wind]) * t**2
        lift = 0.02 * np.abs(np.sin(angles * 4.5 + seed)) * t**3 + abs(wind) * 0.35 * t**3
        rings.append(np.column_stack([at, np.full(around, z) + lift]))
    verts = np.concatenate(rings)
    tris, shades = [], []
    for level in range(levels - 1):
        for k in range(around - 1):
            a, b, c, d = level * around + k, level * around + k + 1, (level + 1) * around + k + 1, (level + 1) * around + k
            seam = 0.92 if level == levels - 2 else 1.0
            tris += [(a, d, c), (a, c, b)]
            shades += [grey * seam] * 6
    outer = Raw(verts, np.array(tris), np.array(shades), CLOTH)
    inner = Raw(verts * 1.0, np.array(tris)[:, ::-1], np.array(shades) * 0.45, CLOTH)
    out = outer.append(inner)
    # Belt.
    b = MeshBuilder()
    snug = trunk[np.abs(trunk[:, 2] - top) < 0.03][:, :2] - pelvis[:2]
    waist = ways * (np.convolve(np.pad((snug @ ways.T).max(axis=0), 3, mode="edge"), np.ones(7) / 7, mode="valid") * 0.97)[:, None]
    for k in range(around - 1):
        one, two = waist[k] + pelvis[:2], waist[k + 1] + pelvis[:2]
        z = top + 0.004
        b.poly([(*one, z - 0.022), (*two, z - 0.022), (*two, z + 0.022), (*one, z + 0.022)], "figure", grey * 0.6)
    # Collar, turned up against the rain.
    neck, head = heads["neck_01"], heads["head"]
    lean = (head - neck)[:2]
    turns = np.linspace(-math.pi / 2 + 0.55, math.pi * 1.5 - 0.55, 17)
    for one, two in zip(turns, turns[1:]):
        quad = []
        for angle, rise, wide in ((one, 0.0, 0.082 * size), (two, 0.0, 0.082 * size), (two, 0.058 * size, 0.092 * size), (one, 0.058 * size, 0.092 * size)):
            back = 0.5 + 0.5 * math.sin(angle)
            quad.append((neck[0] + math.cos(angle) * wide + lean[0] * rise * 6, neck[1] + 0.012 + math.sin(angle) * wide * 1.02 + lean[1] * rise * 6,
                         neck[2] - 0.028 + 0.03 * back + rise * (0.65 + 0.5 * back)))
        b.poly(quad, "figure", grey * 1.08)
        b.poly(quad[::-1], "figure", grey * 0.55)
    return out.append(raw_from_builder(b, CLOTH))


def closed_umbrella(grip: np.ndarray, tip: np.ndarray) -> Raw:
    from mathutils import Matrix
    axis = tip - grip
    rotation, _ = align_z(axis)
    b = MeshBuilder()
    b.push(Matrix.Translation(grip.tolist()) @ rotation)
    length = float(np.linalg.norm(axis))
    b.lathe([(0.012, 0.1), (0.035, 0.2), (0.028, length * 0.7), (0.008, length - 0.05), (0.004, length)], "figure", n=6, shade=0.14)
    b.tube([(0, 0, 0.1), (0, 0, -0.03), (0.03, 0, -0.07), (0.07, 0, -0.04)], 0.012, "figure", n=5, shade=0.3)
    b.pop()
    return raw_from_builder(b)


def box_prop(centre: np.ndarray, size: tuple[float, float, float], shade: float, yaw: float = 0.0, pitch: float = 0.0) -> Raw:
    from mathutils import Matrix
    b = MeshBuilder()
    b.push(Matrix.Translation(centre.tolist()) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Rotation(math.radians(pitch), 4, "X"))
    b.box((0, 0, 0), size, "figure", shade)
    b.pop()
    return raw_from_builder(b)


def bag(centre: np.ndarray, size: tuple[float, float, float], shade: float, pitch: float = 0.0, handle: bool = True) -> Raw:
    """A leather bag, `size` = thickness, length, height: round corners, a flap with a clasp, a handle."""
    from mathutils import Matrix
    thick, length, high = size
    b = MeshBuilder()
    b.push(Matrix.Translation(centre.tolist()) @ Matrix.Rotation(math.radians(pitch), 4, "X") @ Matrix.Rotation(math.radians(90), 4, "Z"))

    def outline(grow: float) -> list[tuple[float, float]]:
        r, hl, hh = 0.035, length / 2 + grow, high / 2 + grow
        return [(sx * (hl - r) + r * math.cos(a), sz * (hh - r) + r * math.sin(a))
                for sx, sz, start in ((1, -1, -90), (1, 1, 0), (-1, 1, 90), (-1, -1, 180))
                for a in (math.radians(start), math.radians(start + 45), math.radians(start + 90))]

    b.prism(outline(-0.008), -thick / 2, thick / 2, "figure", shade)
    b.prism(outline(0.0), -thick * 0.36, thick * 0.36, "figure", shade * 0.8)
    for side in (-1, 1):
        b.box((0, side * (thick / 2 + 0.003), high * 0.2), (length * 0.86, 0.008, high * 0.44), "figure", shade * 1.15)
        b.box((0, side * (thick / 2 + 0.009), -high * 0.01), (0.04, 0.008, 0.03), "figure", 0.75)
    if handle:
        top = high / 2
        b.tube([(-0.07, 0, top - 0.01), (-0.055, 0, top + 0.045), (0.055, 0, top + 0.045), (0.07, 0, top - 0.01)], 0.009, "figure", n=6, shade=shade * 0.7)
    b.pop()
    return raw_from_builder(b)


def briefcase(hand: np.ndarray, shade: float = 0.2) -> Raw:
    return bag(hand + np.array([0.0, 0.0, -0.2]), (0.1, 0.41, 0.29), shade)


def newspaper(left: np.ndarray, right: np.ndarray, head_top: np.ndarray) -> Raw:
    b = MeshBuilder()
    mid = (left + right) / 2
    ridge = np.array([mid[0], mid[1] - 0.02, max(mid[2], head_top[2]) + 0.1])
    for hand, shade in ((left, 0.86), (right, 0.74)):
        corner_a = hand + np.array([0.0, -0.2, 0.02])
        corner_b = hand + np.array([0.0, 0.16, 0.02])
        quad = [corner_a, corner_b, ridge + np.array([0, 0.18, 0]), ridge + np.array([0, -0.18, 0])]
        b.poly(quad, "figure", shade)
        b.poly(quad[::-1], "figure", shade * 0.7)
    return raw_from_builder(b)


# ------------------------------------------------------------------------------------------ figures

MALE_HAIR = {"name": "hair", "mhclo": "hair/short04/short04.mhclo", "flat": True, "grey": 0.07, "keep_body": True, "look": HAIR}


def hair(style: str, grey: float = 0.07) -> dict:
    return {"name": "hair", "mhclo": f"hair/{style}/{style}.mhclo", "flat": True, "grey": grey, "keep_body": True, "look": HAIR}


def clothes(name: str, tone: float, legs: float | None = None, belt: float = 0.57, look=CLOTH) -> dict:
    """A garment of the pack as dark as `tone`; a two-piece set has its lower half as dark as `legs`."""
    return {"name": name, "mhclo": f"clothes/{name}/{name}.mhclo", "tone": tone, "legs": tone if legs is None else legs,
            "belt": belt, "look": look}


def shoes(name: str) -> dict:
    return clothes(name, 0.11, look=LEATHER)


EYES = {"name": "eyes", "mhclo": "eyes/low-poly/low-poly.mhclo", "material": "eyes/materials/brown.mhmat", "keep_body": True, "look": NYLON}


def phenotype(gender: float, age: float, weight: float = 0.5, height: float = 0.5, muscle: float = 0.5) -> dict:
    return {"gender": gender, "age_years": age, "muscle": muscle, "weight": weight, "height": height,
            "race": {"asian": 1.0, "caucasian": 0.0, "african": 0.0}}


def grounded(raw: Raw, clearance: float = 0.0) -> tuple[Raw, np.ndarray]:
    shift = np.array([0.0, 0.0, clearance - raw.verts[:, 2].min()])
    return raw.moved(shift), shift


def lods(body: Raw, props: list[Raw], simple_props: list[Raw], skirt: Raw | None = None) -> list[Raw]:
    whole = shaded(body if skirt is None else body.append(skirt))
    out: list[Raw] = []
    for level, triangles in enumerate(LOD_TRIANGLES):
        mesh = decimate(whole, triangles)
        for prop in (props if level < 1 else simple_props):
            mesh = mesh.append(prop)
        out.append(mesh)
    return out


def umbrella_apex(heads: dict, tails: dict, grip: np.ndarray, lean: float = 0.0) -> np.ndarray:
    top = tails["head"]
    return np.array([grip[0] * 0.45 + top[0] * 0.55, grip[1] * 0.4 + top[1] * 0.6 - lean, top[2] + 0.42])


def grip_point(heads: dict, tails: dict, side: str) -> np.ndarray:
    hand, tip = heads[f"hand_{side}"], tails[f"hand_{side}"]
    return hand + (tip - hand) * 0.9


def build_all(ar: ch.Archives, wanted: set[str]) -> dict[str, list[Raw]]:
    out: dict[str, list[Raw]] = {}
    young_m, young_f = "skins/young_asian_male/young_asian_male.mhmat", "skins/young_asian_female/young_asian_female.mhmat"
    old_m = "skins/old_asian_male/old_asian_male.mhmat"

    def finish(name: str, raw: Raw, props: list[Raw], simple: list[Raw], shift: np.ndarray, skirt: Raw | None = None) -> None:
        if wanted and name not in wanted:
            return
        out[name] = lods(raw, [p.moved(shift) for p in props], [p.moved(shift) for p in simple],
                         None if skirt is None else skirt.moved(shift))
        print(f"  {name}: " + ", ".join(str(len(m.tris)) for m in out[name]) + " tris")

    # 1. Salaryman: briefcase in the right hand, umbrella in the left, mid-stride.
    person = Person(ar, phenotype(1.0, 41, 0.55, 0.55), young_m,
                    [clothes("male_elegantsuit01", 0.17, 0.13), shoes("shoes04"), MALE_HAIR, EYES], sleeves=0.17)
    pose, offset = walk(person.info, 0.14)
    arm(pose, person.info, "l", 28.0, 4.0, 104.0)
    hang_arm(pose, person.info, "r")
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 6.0))
    fist(pose, person.info, "lr")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "l")
    apex = umbrella_apex(heads, tails, grip)
    finish("fig_salaryman", raw, [umbrella(grip, apex, 0.1), briefcase(grip_point(heads, tails, "r"))],
           [umbrella(grip, apex, 0.1, True), briefcase(grip_point(heads, tails, "r"))],
           shift, coat(person, heads, 0.17, 0.34, 0.05, 0.4))

    # 2. Office woman: umbrella in the right hand, bag on the left arm.
    person = Person(ar, phenotype(0.0, 27, 0.42, 0.5), young_f,
                    [clothes("female_elegantsuit01", 0.38, 0.16), shoes("shoes02"), hair("bob02"), EYES], sleeves=0.38, tights=0.13)
    pose, offset = walk(person.info, 0.62)
    arm(pose, person.info, "r", 30.0, 2.0, 108.0)
    arm(pose, person.info, "l", 6.0, 6.0, 62.0)
    fist(pose, person.info, "rl")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip)
    purse = bag(heads["hand_l"] + np.array([0.02, 0.0, -0.2]), (0.09, 0.27, 0.19), 0.24)
    finish("fig_office_woman", raw, [umbrella(grip, apex, 0.82), purse], [umbrella(grip, apex, 0.82, True), purse],
           shift, coat(person, heads, 0.38, 0.42, 0.03, 1.9))

    # 3. Mother and child holding hands; she carries the umbrella over both.
    mother = Person(ar, phenotype(0.0, 34, 0.5, 0.48), young_f,
                    [clothes("female_casualsuit01", 0.3, 0.2), shoes("shoes05"), hair("ponytail01"), EYES], sleeves=0.3, tights=0.12)
    pose, offset = walk(mother.info, 0.2)
    arm(pose, mother.info, "r", 26.0, 0.0, 100.0)
    arm(pose, mother.info, "l", 4.0, 22.0, 8.0)
    ch._compose(pose, "head", ch.qaxis((0, 1, 0), 24.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 12.0))
    fist(pose, mother.info, "rl")
    raw, heads, tails = mother.posed(pose, offset)
    raw, shift = grounded(raw)
    raw = raw.append(coat(mother, heads, 0.3, 0.4, 0.03, 2.6).moved(shift))
    target = grip_point(heads, tails, "l") + shift
    child = Person(ar, phenotype(1.0, 7, 0.5, 0.5), young_m,
                   [clothes("male_casualsuit02", 0.5, 0.2), shoes("shoes01"), MALE_HAIR, EYES], sleeves=0.52, tights=0.2)
    best: tuple[float, Raw] | None = None
    for raise_deg in range(60, 170, 6):
        cpose, coffset = walk(child.info, 0.7)
        arm(cpose, child.info, "r", 0.0, float(raise_deg), 10.0)
        ch._compose(cpose, "head", ch.qaxis((0, 1, 0), -30.0))
        ch._compose(cpose, "head", ch.qaxis((1, 0, 0), -18.0))
        craw, cheads, ctails = child.posed(cpose, coffset)
        craw = craw.append(coat(child, cheads, 0.52, 0.27, 0.02, 1.2, 0.72))
        craw, cshift = grounded(craw)
        hand = grip_point(cheads, ctails, "r") + cshift
        miss = abs(hand[2] - target[2])
        if best is None or miss < best[0]:
            move_by = np.array([target[0] - hand[0], target[1] - hand[1], 0.0])
            best = (miss, craw.moved(move_by))
    assert best is not None
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip) + np.array([0.14, 0.0, 0.0])
    if not wanted or "fig_mother_child" in wanted:
        pair_lods: list[Raw] = []
        raw, small = shaded(raw), shaded(best[1])
        for level, triangles in enumerate(LOD_TRIANGLES):
            mesh = decimate(raw, triangles).append(decimate(small, int(triangles * 0.6)))
            pair_lods.append(mesh.append(umbrella(grip, apex, 0.42, level > 0).moved(shift)))
        out["fig_mother_child"] = pair_lods
        print("  fig_mother_child: " + ", ".join(str(len(m.tris)) for m in pair_lods) + " tris")

    # 4. Runner with a newspaper over his head.
    person = Person(ar, phenotype(1.0, 25, 0.42, 0.6), young_m,
                    [clothes("male_casualsuit03", 0.62, 0.15), shoes("shoes03"), hair("short02"), EYES], sleeves=0.66)
    pose, offset = run(person.info, 0.2)
    arm(pose, person.info, "l", 150.0, 18.0, 70.0)
    arm(pose, person.info, "r", 150.0, 18.0, 70.0)
    fist(pose, person.info, "lr")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw, 0.05)
    paper = newspaper(grip_point(heads, tails, "l"), grip_point(heads, tails, "r"), tails["head"])
    finish("fig_runner", raw, [paper], [paper], shift)

    # 5. Old man in a hat, the closed umbrella used as a cane.
    person = Person(ar, phenotype(1.0, 74, 0.45, 0.42), old_m,
                    [clothes("male_casualsuit06", 0.26, 0.2), shoes("shoes04"), clothes("fedora01", 0.16), EYES], sleeves=0.26)
    pose, offset = walk(person.info, 0.04)
    ch._compose(pose, "spine_02", ch.qaxis((1, 0, 0), 12.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), -6.0))
    arm(pose, person.info, "r", 22.0, 6.0, 26.0)
    fist(pose, person.info, "r")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    cane = closed_umbrella(grip + np.array([0, 0, 0.04]), np.array([grip[0] + 0.03, grip[1] - 0.16, -shift[2]]))
    finish("fig_old_man", raw, [cane], [cane],
           shift, coat(person, heads, 0.26, 0.34, 0.02, 3.1))

    # 6. Student running, satchel held over the head.
    person = Person(ar, phenotype(0.0, 15, 0.42, 0.45), young_f,
                    [clothes("female_casualsuit02", 0.17, 0.12), shoes("shoes01"), hair("ponytail01"), EYES], sleeves=0.16, tights=0.8)
    pose, offset = run(person.info, 0.72)
    arm(pose, person.info, "r", 158.0, 10.0, 58.0)
    fist(pose, person.info, "r")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw, 0.04)
    satchel = bag(grip_point(heads, tails, "r") + np.array([0.08, 0.0, 0.07]), (0.28, 0.34, 0.08), 0.2, 8.0, False)
    finish("fig_student", raw, [satchel], [satchel], shift, coat(person, heads, 0.17, 0.52, 0.1, 0.4, 0.9))

    # 7. Worker without an umbrella, hunched, hand shielding his eyes.
    person = Person(ar, phenotype(1.0, 47, 0.68, 0.45, 0.6), young_m,
                    [clothes("male_worksuit01", 0.24, 0.22), shoes("shoes06"), hair("short01"), EYES], sleeves=0.3)
    pose, offset = walk(person.info, 0.38)
    ch._compose(pose, "spine_02", ch.qaxis((1, 0, 0), 14.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 10.0))
    arm(pose, person.info, "r", 118.0, 24.0, 118.0)
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    finish("fig_worker", raw, [], [], shift)

    # 8. Woman waiting at the kerb under an umbrella.
    person = Person(ar, phenotype(0.0, 52, 0.6, 0.42), young_f,
                    [clothes("female_casualsuit02", 0.4, 0.2), shoes("shoes05"), hair("bob01"), EYES], sleeves=0.4, tights=0.14)
    pose, offset = stand(person.info, 0.3)
    arm(pose, person.info, "l", 24.0, 0.0, 112.0)
    ch._compose(pose, "head", ch.qaxis((0, 1, 0), -28.0))
    fist(pose, person.info, "lr")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "l")
    apex = umbrella_apex(heads, tails, grip)
    purse = bag(heads["hand_r"] + np.array([0.0, -0.02, -0.27]), (0.11, 0.32, 0.23), 0.17)
    finish("fig_waiting_woman", raw, [umbrella(grip, apex, 0.6), purse], [umbrella(grip, apex, 0.6, True), purse],
           shift, coat(person, heads, 0.4, 0.38, 0.0, 4.4))

    # 9. Man checking his watch, umbrella in the other hand.
    person = Person(ar, phenotype(1.0, 33, 0.5, 0.62), young_m,
                    [clothes("male_casualsuit05", 0.45, 0.14), shoes("shoes04"), hair("short03"), EYES], sleeves=0.45)
    pose, offset = stand(person.info, 0.7)
    arm(pose, person.info, "l", 46.0, -18.0, 96.0)
    arm(pose, person.info, "r", 26.0, 2.0, 106.0)
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 22.0))
    ch._compose(pose, "head", ch.qaxis((0, 1, 0), 12.0))
    fist(pose, person.info, "r")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip)
    finish("fig_watch_man", raw, [umbrella(grip, apex, 0.14)], [umbrella(grip, apex, 0.14, True)],
           shift, coat(person, heads, 0.45, 0.33, 0.0, 5.2))

    # 10. Man leaning into the rain behind a tilted umbrella.
    person = Person(ar, phenotype(1.0, 29, 0.5, 0.5), young_m,
                    [clothes("male_casualsuit01", 0.2, 0.12), shoes("shoes03"), MALE_HAIR, EYES], sleeves=0.2)
    pose, offset = walk(person.info, 0.86)
    ch._compose(pose, "spine_02", ch.qaxis((1, 0, 0), 9.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 12.0))
    arm(pose, person.info, "r", 40.0, -8.0, 92.0)
    arm(pose, person.info, "l", 44.0, -14.0, 96.0)
    fist(pose, person.info, "r")
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip, 0.34) + np.array([0.0, 0.0, -0.08])
    finish("fig_umbrella_man", raw, [umbrella(grip, apex, 0.3)], [umbrella(grip, apex, 0.3, True)],
           shift, coat(person, heads, 0.2, 0.36, 0.1, 0.9))
    return out


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) < 2:
        raise SystemExit("usage: blender -b --python build_figures.py -- <mpfb.zip> <system_assets.zip>")
    reset_scene()
    ar = ch.Archives([__import__("pathlib").Path(argv[0]), __import__("pathlib").Path(argv[1])])
    try:
        figures = build_all(ar, set(argv[2:]))
    finally:
        ar.close()
    objects = []
    for name, meshes in figures.items():
        for level, raw in enumerate(meshes):
            objects.append(raw_to_object(raw, name if level == 0 else f"{name}_lod{level}"))
    if argv[2:]:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(REPO, "build", "figures_try.blend"))
        return
    export_glb(OUT, objects)


main()
