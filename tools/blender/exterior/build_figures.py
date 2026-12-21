"""Builds the frozen pedestrians of the surface with the CC0 character pipeline.

    blender -b --factory-startup --python tools/blender/exterior/build_figures.py -- <mpfb.zip> <system_assets.zip>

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

from common import MeshBuilder, export_glb, material, reset_scene  # noqa: E402

OUT = os.path.join(REPO, "game", "stages", "exterior", "kit", "surface", "figures.glb")
LOD_TRIANGLES = (3200, 900, 260)


# ------------------------------------------------------------------------------------------ raw meshes

class Raw:
    """Triangles with one grey value per corner."""

    def __init__(self, verts: np.ndarray, tris: np.ndarray, grey: np.ndarray) -> None:
        self.verts = np.asarray(verts, dtype=np.float64).reshape(-1, 3)
        self.tris = np.asarray(tris, dtype=np.int64).reshape(-1, 3)
        self.grey = np.asarray(grey, dtype=np.float64).reshape(-1)

    def append(self, other: "Raw") -> "Raw":
        return Raw(np.concatenate([self.verts, other.verts]), np.concatenate([self.tris, other.tris + len(self.verts)]),
                   np.concatenate([self.grey, other.grey]))

    def moved(self, offset: np.ndarray) -> "Raw":
        return Raw(self.verts + offset, self.tris, self.grey)


def raw_from_builder(b: MeshBuilder) -> Raw:
    tris: list[tuple[int, int, int]] = []
    grey: list[float] = []
    for face, shade in zip(b.faces, b.face_shade):
        for k in range(1, len(face) - 1):
            tris.append((face[0], face[k], face[k + 1]))
            grey += [shade] * 3
    return Raw(np.array(b.verts), np.array(tris), np.array(grey))


def raw_to_object(raw: Raw, name: str, smooth: bool = True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(raw.verts.tolist(), [], raw.tris.tolist())
    mesh.materials.append(material("ext_mono"))
    mesh.polygons.foreach_set("use_smooth", [smooth] * len(mesh.polygons))
    attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    rgba = np.zeros((len(raw.grey), 4))
    rgba[:, 0] = np.clip(raw.grey, 0.0, 1.0)
    rgba[:, 1], rgba[:, 2], rgba[:, 3] = 0.78, 0.0, 0.3     # roughness, no metal or emission, detail
    attr.data.foreach_set("color", rgba.reshape(-1))
    mesh.color_attributes.active_color = attr
    mesh.update()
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
    grey = colours.reshape(-1, 4)[loops, 0]
    raw = Raw(verts, tris, grey)
    bpy.data.meshes.remove(mesh)
    return raw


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

    def __init__(self, ar: ch.Archives, phenotype: dict, skin: str, proxies: list[dict]) -> None:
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
        self.parts: list[tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]] = []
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
                grey = sample(luma, pobj.uvs[tt.reshape(-1)]) * spec.get("gain", 1.0) + spec.get("lift", 0.0)
            self.parts.append((fitted, pweights, tv, grey))
            if not spec.get("keep_body", False):
                deleted.update(int(v) for v in proxy.delete_verts)
        faces = [(fv, ft) for fv, ft, g in zip(base.faces_v, base.faces_t, base.face_group)
                 if g == "body" and not any(v in deleted for v in fv)]
        tv, tt = ch.triangulate([f[0] for f in faces], [f[1] for f in faces])
        skin_mat = ch.parse_mhmat(ar.text(skin))
        luma = texture_luma(ar, ch.resolve(skin, skin_mat["diffuseTexture"]))
        self.parts.insert(0, (verts, weights, tv, sample(luma, base.uvs[tt.reshape(-1)]) * 1.05))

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
        for rest, weights, tris, grey in self.parts:
            used = np.unique(tris)
            remap = np.full(len(rest), -1, dtype=np.int64)
            remap[used] = np.arange(len(used))
            points = rest[used]
            w = weights[used]
            w = w / np.maximum(w.sum(axis=1, keepdims=True), 1e-9)
            moved = np.einsum("vb,bij,vj->vi", w, rotations, points) + w @ translations
            part = Raw(to_blender(moved), remap[tris], grey)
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
    b = MeshBuilder()
    b.push(Matrix.Translation(grip.tolist()) @ rotation)
    gores = 6 if simple else 8
    radius = 0.56
    profile = [(radius, length - 0.2), (radius * 0.78, length - 0.1), (radius * 0.45, length - 0.035), (0.0, length)]
    b.lathe(profile, "figure", n=gores, shade=shade, smooth=False)
    b.lathe(list(reversed(profile)), "figure", n=gores, shade=shade * 0.55, smooth=False)
    b.cyl((0, 0, -0.06), (0, 0, length + 0.05), 0.008, "figure", n=4, shade=0.25)
    if not simple:
        b.tube([(0, 0, -0.06), (0, 0, -0.13), (0.03, 0, -0.16), (0.06, 0, -0.13)], 0.014, "figure", n=5, shade=0.2)
        for k in range(gores):
            angle = k * math.tau / gores
            tip = (math.cos(angle) * radius, math.sin(angle) * radius, length - 0.2)
            b.cyl((0, 0, length - 0.42), (tip[0] * 0.6, tip[1] * 0.6, length - 0.16), 0.004, "figure", n=3, shade=0.3, caps=False)
    b.pop()
    return raw_from_builder(b)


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


def briefcase(hand: np.ndarray, shade: float = 0.16) -> Raw:
    case = box_prop(hand + np.array([0.0, 0.0, -0.24]), (0.09, 0.42, 0.3), shade)
    handle = box_prop(hand + np.array([0.0, 0.0, -0.07]), (0.02, 0.12, 0.03), shade * 0.8)
    return case.append(handle)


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

MALE_HAIR = {"name": "hair", "mhclo": "hair/short04/short04.mhclo", "flat": True, "grey": 0.05, "keep_body": True}


def hair(style: str, grey: float = 0.05) -> dict:
    return {"name": "hair", "mhclo": f"hair/{style}/{style}.mhclo", "flat": True, "grey": grey, "keep_body": True}


def clothes(name: str, gain: float = 1.0, lift: float = 0.0) -> dict:
    return {"name": name, "mhclo": f"clothes/{name}/{name}.mhclo", "gain": gain, "lift": lift}


EYES = {"name": "eyes", "mhclo": "eyes/low-poly/low-poly.mhclo", "material": "eyes/materials/brown.mhmat", "keep_body": True}


def phenotype(gender: float, age: float, weight: float = 0.5, height: float = 0.5, muscle: float = 0.5) -> dict:
    return {"gender": gender, "age_years": age, "muscle": muscle, "weight": weight, "height": height,
            "race": {"asian": 1.0, "caucasian": 0.0, "african": 0.0}}


def grounded(raw: Raw, clearance: float = 0.0) -> tuple[Raw, np.ndarray]:
    shift = np.array([0.0, 0.0, clearance - raw.verts[:, 2].min()])
    return raw.moved(shift), shift


def lods(body: Raw, props: list[Raw], simple_props: list[Raw]) -> list[Raw]:
    out: list[Raw] = []
    for level, triangles in enumerate(LOD_TRIANGLES):
        mesh = decimate(body, triangles)
        for prop in (props if level < 2 else simple_props):
            mesh = mesh.append(prop)
        out.append(mesh)
    return out


def umbrella_apex(heads: dict, tails: dict, grip: np.ndarray, lean: float = 0.0) -> np.ndarray:
    top = tails["head"]
    return np.array([grip[0] * 0.45 + top[0] * 0.55, grip[1] * 0.4 + top[1] * 0.6 - lean, top[2] + 0.42])


def grip_point(heads: dict, tails: dict, side: str) -> np.ndarray:
    hand, tip = heads[f"hand_{side}"], tails[f"hand_{side}"]
    return hand + (tip - hand) * 0.9


def build_all(ar: ch.Archives) -> dict[str, list[Raw]]:
    out: dict[str, list[Raw]] = {}
    young_m, young_f = "skins/young_asian_male/young_asian_male.mhmat", "skins/young_asian_female/young_asian_female.mhmat"
    old_m = "skins/old_asian_male/old_asian_male.mhmat"

    def finish(name: str, raw: Raw, props: list[Raw], simple: list[Raw], shift: np.ndarray) -> None:
        out[name] = lods(raw, [p.moved(shift) for p in props], [p.moved(shift) for p in simple])
        print(f"  {name}: " + ", ".join(str(len(m.tris)) for m in out[name]) + " tris")

    # 1. Salaryman: briefcase in the right hand, umbrella in the left, mid-stride.
    person = Person(ar, phenotype(1.0, 41, 0.55, 0.55), young_m,
                    [clothes("male_elegantsuit01", 0.8), clothes("shoes04", 0.6), MALE_HAIR, EYES])
    pose, offset = walk(person.info, 0.14)
    arm(pose, person.info, "l", 28.0, 4.0, 104.0)
    hang_arm(pose, person.info, "r")
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 6.0))
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "l")
    apex = umbrella_apex(heads, tails, grip)
    finish("fig_salaryman", raw, [umbrella(grip, apex, 0.1), briefcase(grip_point(heads, tails, "r"))],
           [umbrella(grip, apex, 0.1, True), briefcase(grip_point(heads, tails, "r"))], shift)

    # 2. Office woman: umbrella in the right hand, bag on the left arm.
    person = Person(ar, phenotype(0.0, 27, 0.42, 0.5), young_f,
                    [clothes("female_elegantsuit01", 0.95), clothes("shoes02", 0.7), hair("bob02"), EYES])
    pose, offset = walk(person.info, 0.62)
    arm(pose, person.info, "r", 30.0, 2.0, 108.0)
    arm(pose, person.info, "l", 6.0, 6.0, 62.0)
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip)
    bag = box_prop(heads["hand_l"] + np.array([0.02, 0.02, -0.2]), (0.1, 0.3, 0.22), 0.6)
    finish("fig_office_woman", raw, [umbrella(grip, apex, 0.82), bag], [umbrella(grip, apex, 0.82, True), bag], shift)

    # 3. Mother and child holding hands; she carries the umbrella over both.
    mother = Person(ar, phenotype(0.0, 34, 0.5, 0.48), young_f,
                    [clothes("female_casualsuit01", 1.0), clothes("shoes05", 0.7), hair("ponytail01"), EYES])
    pose, offset = walk(mother.info, 0.2)
    arm(pose, mother.info, "r", 26.0, 0.0, 100.0)
    arm(pose, mother.info, "l", 4.0, 22.0, 8.0)
    ch._compose(pose, "head", ch.qaxis((0, 1, 0), 24.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 12.0))
    raw, heads, tails = mother.posed(pose, offset)
    raw, shift = grounded(raw)
    target = grip_point(heads, tails, "l") + shift
    child = Person(ar, phenotype(1.0, 7, 0.5, 0.5), young_m,
                   [clothes("male_casualsuit02", 1.1, 0.1), clothes("shoes01", 0.8), MALE_HAIR, EYES])
    best: tuple[float, Raw] | None = None
    for raise_deg in range(60, 170, 6):
        cpose, coffset = walk(child.info, 0.7)
        arm(cpose, child.info, "r", 0.0, float(raise_deg), 10.0)
        ch._compose(cpose, "head", ch.qaxis((0, 1, 0), -30.0))
        ch._compose(cpose, "head", ch.qaxis((1, 0, 0), -18.0))
        craw, cheads, ctails = child.posed(cpose, coffset)
        craw, cshift = grounded(craw)
        hand = grip_point(cheads, ctails, "r") + cshift
        miss = abs(hand[2] - target[2])
        if best is None or miss < best[0]:
            move_by = np.array([target[0] - hand[0], target[1] - hand[1], 0.0])
            best = (miss, craw.moved(move_by))
    assert best is not None
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip) + np.array([0.14, 0.0, 0.0])
    pair_lods: list[Raw] = []
    for level, triangles in enumerate(LOD_TRIANGLES):
        mesh = decimate(raw, triangles).append(decimate(best[1], int(triangles * 0.7)))
        pair_lods.append(mesh.append(umbrella(grip, apex, 0.42, level == 2).moved(shift)))
    out["fig_mother_child"] = pair_lods
    print("  fig_mother_child: " + ", ".join(str(len(m.tris)) for m in pair_lods) + " tris")

    # 4. Runner with a newspaper over his head.
    person = Person(ar, phenotype(1.0, 25, 0.42, 0.6), young_m,
                    [clothes("male_casualsuit03", 1.0), clothes("shoes03", 0.7), hair("short02"), EYES])
    pose, offset = run(person.info, 0.2)
    arm(pose, person.info, "l", 150.0, 18.0, 70.0)
    arm(pose, person.info, "r", 150.0, 18.0, 70.0)
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw, 0.05)
    paper = newspaper(grip_point(heads, tails, "l"), grip_point(heads, tails, "r"), tails["head"])
    finish("fig_runner", raw, [paper], [paper], shift)

    # 5. Old man in a hat, the closed umbrella used as a cane.
    person = Person(ar, phenotype(1.0, 74, 0.45, 0.42), old_m,
                    [clothes("male_casualsuit06", 0.9), clothes("shoes04", 0.6), clothes("fedora01", 0.7), EYES])
    pose, offset = walk(person.info, 0.04)
    ch._compose(pose, "spine_02", ch.qaxis((1, 0, 0), 12.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), -6.0))
    arm(pose, person.info, "r", 22.0, 6.0, 26.0)
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    cane = closed_umbrella(grip + np.array([0, 0, 0.04]), np.array([grip[0] + 0.03, grip[1] - 0.16, -shift[2]]))
    finish("fig_old_man", raw, [cane], [cane], shift)

    # 6. Student running, satchel held over the head.
    person = Person(ar, phenotype(0.0, 15, 0.42, 0.45), young_f,
                    [clothes("female_casualsuit02", 1.1, 0.05), clothes("shoes01", 0.8), hair("ponytail01"), EYES])
    pose, offset = run(person.info, 0.72)
    arm(pose, person.info, "r", 158.0, 10.0, 58.0)
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw, 0.04)
    satchel = box_prop(grip_point(heads, tails, "r") + np.array([0.08, 0.0, 0.1]), (0.34, 0.26, 0.07), 0.22, pitch=8.0)
    finish("fig_student", raw, [satchel], [satchel], shift)

    # 7. Worker without an umbrella, hunched, hand shielding his eyes.
    person = Person(ar, phenotype(1.0, 47, 0.68, 0.45, 0.6), young_m,
                    [clothes("male_worksuit01", 1.0), clothes("shoes06", 0.6), hair("short01"), EYES])
    pose, offset = walk(person.info, 0.38)
    ch._compose(pose, "spine_02", ch.qaxis((1, 0, 0), 14.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 10.0))
    arm(pose, person.info, "r", 118.0, 24.0, 118.0)
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    finish("fig_worker", raw, [], [], shift)

    # 8. Woman waiting at the kerb under an umbrella.
    person = Person(ar, phenotype(0.0, 52, 0.6, 0.42), young_f,
                    [clothes("female_casualsuit02", 0.75), clothes("shoes05", 0.6), hair("bob01"), EYES])
    pose, offset = stand(person.info, 0.3)
    arm(pose, person.info, "l", 24.0, 0.0, 112.0)
    ch._compose(pose, "head", ch.qaxis((0, 1, 0), -28.0))
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "l")
    apex = umbrella_apex(heads, tails, grip)
    bag = box_prop(heads["hand_r"] + np.array([0.0, 0.0, -0.22]), (0.12, 0.34, 0.26), 0.3)
    finish("fig_waiting_woman", raw, [umbrella(grip, apex, 0.6), bag], [umbrella(grip, apex, 0.6, True), bag], shift)

    # 9. Man checking his watch, umbrella in the other hand.
    person = Person(ar, phenotype(1.0, 33, 0.5, 0.62), young_m,
                    [clothes("male_casualsuit05", 0.9), clothes("shoes04", 0.6), hair("short03"), EYES])
    pose, offset = stand(person.info, 0.7)
    arm(pose, person.info, "l", 46.0, -18.0, 96.0)
    arm(pose, person.info, "r", 26.0, 2.0, 106.0)
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 22.0))
    ch._compose(pose, "head", ch.qaxis((0, 1, 0), 12.0))
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip)
    finish("fig_watch_man", raw, [umbrella(grip, apex, 0.14)], [umbrella(grip, apex, 0.14, True)], shift)

    # 10. Man leaning into the rain behind a tilted umbrella.
    person = Person(ar, phenotype(1.0, 29, 0.5, 0.5), young_m,
                    [clothes("male_casualsuit01", 0.9), clothes("shoes03", 0.6), MALE_HAIR, EYES])
    pose, offset = walk(person.info, 0.86)
    ch._compose(pose, "spine_02", ch.qaxis((1, 0, 0), 9.0))
    ch._compose(pose, "head", ch.qaxis((1, 0, 0), 12.0))
    arm(pose, person.info, "r", 40.0, -8.0, 92.0)
    arm(pose, person.info, "l", 44.0, -14.0, 96.0)
    raw, heads, tails = person.posed(pose, offset)
    raw, shift = grounded(raw)
    grip = grip_point(heads, tails, "r")
    apex = umbrella_apex(heads, tails, grip, 0.34) + np.array([0.0, 0.0, -0.08])
    finish("fig_umbrella_man", raw, [umbrella(grip, apex, 0.3)], [umbrella(grip, apex, 0.3, True)], shift)
    return out


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) != 2:
        raise SystemExit("usage: blender -b --python build_figures.py -- <mpfb.zip> <system_assets.zip>")
    reset_scene()
    ar = ch.Archives([__import__("pathlib").Path(argv[0]), __import__("pathlib").Path(argv[1])])
    try:
        figures = build_all(ar)
    finally:
        ar.close()
    objects = []
    for name, meshes in figures.items():
        for level, raw in enumerate(meshes):
            objects.append(raw_to_object(raw, name if level == 0 else f"{name}_lod{level}"))
    export_glb(OUT, objects)


main()
