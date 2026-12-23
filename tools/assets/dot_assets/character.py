"""Player body built from MakeHuman CC0 data with our own code (numpy), written as a skinned glTF.

Inputs (both pinned in the lock):
    add-on-mpfb-v2.0.18.zip          read as a data archive only: `data/3dobjs/base.obj` (hm08 base mesh),
                                     `data/targets/macrodetails/*.target.gz`, `data/rigs/standard/{rig,weights}.game_engine.json`.
                                     These files are CC0 (MPFB LICENSE.md: assets CC0, code GPL). No MPFB code is run.
    makehuman_system_assets_cc0.zip  CC0 skins, clothes, hair, eyes, eyebrows, eyelashes (.mhclo/.obj/.mhmat/.png)

Steps:
    1. Phenotype: base mesh + MakeHuman macro targets (gender, age, race; muscle and weight average) with the
       MakeHuman macro weighting.
    2. Proxies (suit, shoes, hair, eyes, brows, lashes): fitted with the .mhclo bindings
       (barycentric reference vertices + scaled offsets); body faces listed in `delete_verts` are removed.
    3. Skeleton: the 53-bone "game_engine" rig (Unreal-style names), joints at the mean of the base mesh joint
       cubes; skin weights from weights.game_engine.json, transferred to proxies through the same bindings.
    4. Animations: `idle` (4 s) and `walk` (1 s, in place) authored procedurally as rotations about world axes.
    5. Output: glTF 2.0 (separate .gltf/.bin/textures), Y-up metres, facing +Z, feet on the ground.
"""

from __future__ import annotations

import gzip
import io
import json
import logging
import math
import re
import zipfile
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

log = logging.getLogger(__name__)

SCALE = 0.1                           # MakeHuman units (decimetres) -> metres
FPS = 30

DEFAULT_SPEC: dict[str, Any] = {
    "phenotype": {"gender": 1.0, "age_years": 31, "muscle": 0.5, "weight": 0.5, "height": 0.56,
                  "race": {"asian": 1.0, "caucasian": 0.0, "african": 0.0}},
    "skin": "skins/young_asian_male/young_asian_male.mhmat",
    "proxies": [
        {"name": "suit", "mhclo": "clothes/male_elegantsuit01/male_elegantsuit01.mhclo", "roughness": 0.82},
        {"name": "shoes", "mhclo": "clothes/shoes04/shoes04.mhclo", "roughness": 0.38},
        {"name": "hair", "mhclo": "hair/short04/short04.mhclo", "roughness": 0.72, "alpha": "MASK", "push_mm": 1.5},
        {"name": "eyebrows", "mhclo": "eyebrows/eyebrow001/eyebrow001.mhclo", "roughness": 0.8, "alpha": "MASK",
         "alpha_cutoff": 0.2, "push_mm": 1.2},
        {"name": "eyelashes", "mhclo": "eyelashes/eyelashes01/eyelashes01.mhclo", "roughness": 0.8,
         "alpha": "BLEND", "push_mm": 0.4},
        {"name": "eyes", "mhclo": "eyes/high-poly/high-poly.mhclo", "roughness": 0.08, "alpha": "MASK",
         "double_sided": False, "material": "eyes/materials/brown.mhmat"},
    ],
    "skin_roughness": 0.55,
}


# --------------------------------------------------------------------------------------------- archives

class Archives:
    """Read-only access to files inside the input zips (nothing is extracted or executed)."""

    def __init__(self, zips: list[Path]) -> None:
        self._zips = [zipfile.ZipFile(z) for z in zips]
        self._index: dict[str, zipfile.ZipFile] = {}
        for zf in self._zips:
            for name in zf.namelist():
                self._index.setdefault(name, zf)

    def read(self, name: str) -> bytes:
        name = name.replace("\\", "/")
        if name not in self._index:
            raise FileNotFoundError(name)
        return self._index[name].read(name)

    def text(self, name: str) -> str:
        data = self.read(name)
        if name.endswith(".gz"):
            data = gzip.decompress(data)
        return data.decode("utf-8", errors="replace")

    def close(self) -> None:
        for zf in self._zips:
            zf.close()


def resolve(base: str, rel: str) -> str:
    """Resolve `rel` relative to the folder of archive member `base` (handles '../')."""
    parts = base.split("/")[:-1]
    for p in rel.replace("\\", "/").split("/"):
        if p == "..":
            parts.pop()
        elif p and p != ".":
            parts.append(p)
    return "/".join(parts)


# --------------------------------------------------------------------------------------------- OBJ / targets

@dataclass
class ObjMesh:
    verts: np.ndarray                 # (N, 3) float64
    uvs: np.ndarray                   # (M, 2)
    faces_v: list[list[int]]          # per face, vertex indices
    faces_t: list[list[int]]          # per face, uv indices
    face_group: list[str]


def parse_obj(text: str) -> ObjMesh:
    verts: list[list[float]] = []
    uvs: list[list[float]] = []
    fv: list[list[int]] = []
    ft: list[list[int]] = []
    fg: list[str] = []
    group = ""
    for line in text.splitlines():
        if line.startswith("v "):
            verts.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("vt "):
            uvs.append([float(x) for x in line.split()[1:3]])
        elif line.startswith("g "):
            group = line[2:].strip()
        elif line.startswith("f "):
            vi, ti = [], []
            for tok in line.split()[1:]:
                parts = tok.split("/")
                vi.append(int(parts[0]) - 1)
                ti.append(int(parts[1]) - 1 if len(parts) > 1 and parts[1] else -1)
            fv.append(vi)
            ft.append(ti)
            fg.append(group)
    return ObjMesh(np.array(verts, dtype=np.float64), np.array(uvs, dtype=np.float64), fv, ft, fg)


def parse_target(text: str) -> tuple[np.ndarray, np.ndarray]:
    idx: list[int] = []
    off: list[list[float]] = []
    for line in text.splitlines():
        parts = line.split()
        if len(parts) == 4 and not line.startswith("#"):
            idx.append(int(parts[0]))
            off.append([float(x) for x in parts[1:]])
    return np.array(idx, dtype=np.int64), np.array(off, dtype=np.float64).reshape(-1, 3)


def _interp(value: float, stops: list[tuple[float, str]]) -> dict[str, float]:
    """Piecewise-linear weights between named stops (MakeHuman macro modifier semantics)."""
    for (lo, lo_name), (hi, hi_name) in zip(stops, stops[1:]):
        if value <= hi or (hi_name == stops[-1][1]):
            t = min(max((value - lo) / (hi - lo), 0.0), 1.0)
            out = {lo_name: 1.0 - t}
            out[hi_name] = out.get(hi_name, 0.0) + t
            return out
    return {stops[-1][1]: 1.0}


def age_value(years: float) -> float:
    """MakeHuman age slider: 0 -> 1 y, 0.1875 -> 11 y, 0.5 -> 25 y, 1 -> 90 y."""
    if years <= 11:
        return (years - 1) / 10 * 0.1875
    if years <= 25:
        return 0.1875 + (years - 11) / 14 * 0.3125
    return 0.5 + (years - 25) / 65 * 0.5


def macro_target_weights(phenotype: dict[str, Any]) -> dict[str, float]:
    """Weights of macrodetails targets for a phenotype (height and proportions left neutral)."""
    gender = {"female": 1.0 - phenotype["gender"], "male": phenotype["gender"]}
    age = _interp(age_value(phenotype["age_years"]), [(0.0, "baby"), (0.1875, "child"), (0.5, "young"), (1.0, "old")])
    muscle = _interp(phenotype["muscle"], [(0.0, "minmuscle"), (0.5, "averagemuscle"), (1.0, "maxmuscle")])
    weight = _interp(phenotype["weight"], [(0.0, "minweight"), (0.5, "averageweight"), (1.0, "maxweight")])
    race_raw = phenotype["race"]
    total = sum(race_raw.values()) or 1.0
    race = {k: v / total for k, v in race_raw.items()}
    out: dict[str, float] = {}
    for g, gw in gender.items():
        for a, aw in age.items():
            for m, mw in muscle.items():
                for w, ww in weight.items():
                    v = gw * aw * mw * ww
                    if v > 1e-6:
                        out[f"universal-{g}-{a}-{m}-{w}"] = v
                    hv = float(phenotype.get("height", 0.5))
                    hw = v * abs(hv - 0.5) * 2
                    if hw > 1e-6:
                        out[f"height/{g}-{a}-{m}-{w}-{'maxheight' if hv > 0.5 else 'minheight'}"] = hw
            for r, rw in race.items():
                v = rw * gw * aw
                if v > 1e-6:
                    out[f"{r}-{g}-{a}"] = v
    return out


# --------------------------------------------------------------------------------------------- MHCLO proxies

@dataclass
class Proxy:
    name: str
    obj_file: str
    material: str
    refs: np.ndarray                  # (K, 3) int
    weights: np.ndarray               # (K, 3)
    offsets: np.ndarray               # (K, 3)
    scales: dict[str, tuple[int, int, float]]
    delete_verts: np.ndarray          # body vertex indices hidden under this proxy


def parse_mhclo(text: str) -> Proxy:
    header: dict[str, str] = {}
    scales: dict[str, tuple[int, int, float]] = {}
    refs: list[list[int]] = []
    wts: list[list[float]] = []
    offs: list[list[float]] = []
    deletes: list[int] = []
    section = "header"
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        parts = line.split()
        key = parts[0]
        if key == "verts":
            section = "verts"
            continue
        if key == "delete_verts":
            section = "delete"
            continue
        if section == "verts" and re.match(r"^-?\d", key):
            if len(parts) >= 9:
                refs.append([int(p) for p in parts[0:3]])
                wts.append([float(p) for p in parts[3:6]])
                offs.append([float(p) for p in parts[6:9]])
            elif len(parts) == 1:
                refs.append([int(parts[0])] * 3)
                wts.append([1.0, 0.0, 0.0])
                offs.append([0.0, 0.0, 0.0])
            continue
        if section == "delete" and re.match(r"^\d", key):
            i = 0
            while i < len(parts):
                if i + 2 < len(parts) and parts[i + 1] == "-":
                    deletes.extend(range(int(parts[i]), int(parts[i + 2]) + 1))
                    i += 3
                else:
                    deletes.append(int(parts[i]))
                    i += 1
            continue
        if key in ("weights", "shapekeys", "material_weights"):
            section = "ignored"
            continue
        if key in ("x_scale", "y_scale", "z_scale"):
            scales[key[0]] = (int(parts[1]), int(parts[2]), float(parts[3]))
        else:
            header[key] = " ".join(parts[1:])
    return Proxy(name=header.get("name", ""), obj_file=header.get("obj_file", ""), material=header.get("material", ""),
                 refs=np.array(refs, dtype=np.int64).reshape(-1, 3), weights=np.array(wts).reshape(-1, 3),
                 offsets=np.array(offs).reshape(-1, 3), scales=scales,
                 delete_verts=np.array(sorted(set(deletes)), dtype=np.int64))


def fit_proxy(proxy: Proxy, base: np.ndarray) -> np.ndarray:
    """MakeHuman proxy fitting: barycentric sum of reference vertices plus offsets scaled by body measures."""
    scale = np.ones(3)
    for axis, i in (("x", 0), ("y", 1), ("z", 2)):
        if axis in proxy.scales:
            a, b, den = proxy.scales[axis]
            scale[i] = abs(base[a, i] - base[b, i]) / den
    return (np.einsum("kj,kjd->kd", proxy.weights, base[proxy.refs]) + proxy.offsets * scale)


def parse_mhmat(text: str) -> dict[str, str]:
    out: dict[str, str] = {}
    for line in text.splitlines():
        line = line.strip()
        if line and not line.startswith("#") and " " in line:
            k, v = line.split(None, 1)
            out.setdefault(k, v.strip())
    return out


# --------------------------------------------------------------------------------------------- geometry helpers

def triangulate(faces_v: list[list[int]], faces_t: list[list[int]]) -> tuple[np.ndarray, np.ndarray]:
    tv: list[list[int]] = []
    tt: list[list[int]] = []
    for fv, ft in zip(faces_v, faces_t):
        for k in range(1, len(fv) - 1):
            tv.append([fv[0], fv[k], fv[k + 1]])
            tt.append([ft[0], ft[k], ft[k + 1]])
    return np.array(tv, dtype=np.int64).reshape(-1, 3), np.array(tt, dtype=np.int64).reshape(-1, 3)


def push_out(points: np.ndarray, surface: np.ndarray, normals: np.ndarray, distance: float,
             chunk: int = 256) -> np.ndarray:
    """Move points along the normal of their nearest surface vertex (keeps thin proxies above the skin)."""
    out = points.copy()
    for i in range(0, len(points), chunk):
        block = points[i:i + chunk]
        d2 = ((block[:, None, :] - surface[None, :, :]) ** 2).sum(-1)
        out[i:i + chunk] += normals[d2.argmin(axis=1)] * distance
    return out


def smooth_normals(positions: np.ndarray, tris: np.ndarray) -> np.ndarray:
    """Area-weighted vertex normals over position indices (smooth across UV seams)."""
    p0, p1, p2 = positions[tris[:, 0]], positions[tris[:, 1]], positions[tris[:, 2]]
    fn = np.cross(p1 - p0, p2 - p0)
    n = np.zeros_like(positions)
    for c in range(3):
        np.add.at(n, tris[:, c], fn)
    length = np.linalg.norm(n, axis=1, keepdims=True)
    n = np.where(length > 1e-12, n / np.maximum(length, 1e-12), np.array([0.0, 1.0, 0.0]))
    return n


@dataclass
class Part:
    name: str
    positions: np.ndarray             # (V, 3) metres, glTF space
    normals: np.ndarray
    uvs: np.ndarray                   # (V, 2), glTF convention (v down)
    indices: np.ndarray               # (T*3,)
    joints: np.ndarray                # (V, 4) uint8
    weights: np.ndarray               # (V, 4) float32
    material: dict[str, Any]


def build_part(name: str, pos: np.ndarray, uvs: np.ndarray, tv: np.ndarray, tt: np.ndarray,
               vert_weights: list[list[tuple[int, float]]], material: dict[str, Any]) -> Part:
    """Split (position, uv) pairs into glTF vertices and pack the top-4 skin weights."""
    normals = smooth_normals(pos, tv)
    pairs = np.stack([tv.reshape(-1), tt.reshape(-1)], axis=1)
    unique, inverse = np.unique(pairs, axis=0, return_inverse=True)
    vi, ti = unique[:, 0], unique[:, 1]
    joints = np.zeros((len(unique), 4), dtype=np.uint8)
    weights = np.zeros((len(unique), 4), dtype=np.float32)
    for k, v in enumerate(vi):
        w = sorted(vert_weights[v], key=lambda x: -x[1])[:4]
        total = sum(x[1] for x in w)
        if total <= 0:
            w, total = [(0, 1.0)], 1.0
        for j, (bone, wt) in enumerate(w):
            joints[k, j] = bone
            weights[k, j] = wt / total
    uv = uvs[ti].copy()
    uv[:, 1] = 1.0 - uv[:, 1]
    return Part(name=name, positions=pos[vi].astype(np.float32), normals=normals[vi].astype(np.float32),
                uvs=uv.astype(np.float32), indices=inverse.reshape(-1).astype(np.uint32), joints=joints,
                weights=weights, material=material)


# --------------------------------------------------------------------------------------------- quaternions

def quat_from_matrix(m: np.ndarray) -> np.ndarray:
    """(x, y, z, w) from a 3x3 rotation matrix."""
    t = np.trace(m)
    if t > 0:
        s = math.sqrt(t + 1.0) * 2
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, 0.25 * s]
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = math.sqrt(1.0 + m[0, 0] - m[1, 1] - m[2, 2]) * 2
        q = [0.25 * s, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s, (m[2, 1] - m[1, 2]) / s]
    elif m[1, 1] > m[2, 2]:
        s = math.sqrt(1.0 + m[1, 1] - m[0, 0] - m[2, 2]) * 2
        q = [(m[0, 1] + m[1, 0]) / s, 0.25 * s, (m[1, 2] + m[2, 1]) / s, (m[0, 2] - m[2, 0]) / s]
    else:
        s = math.sqrt(1.0 + m[2, 2] - m[0, 0] - m[1, 1]) * 2
        q = [(m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, 0.25 * s, (m[1, 0] - m[0, 1]) / s]
    out = np.array(q)
    return out / np.linalg.norm(out)


def qmul(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array([aw * bx + ax * bw + ay * bz - az * by,
                     aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw,
                     aw * bw - ax * bx - ay * by - az * bz])


def qinv(q: np.ndarray) -> np.ndarray:
    return np.array([-q[0], -q[1], -q[2], q[3]])


def qaxis(axis: tuple[float, float, float], degrees: float) -> np.ndarray:
    a = np.array(axis, dtype=np.float64)
    a = a / np.linalg.norm(a)
    h = math.radians(degrees) / 2
    return np.array([*(a * math.sin(h)), math.cos(h)])


def qrotate(q: np.ndarray, v: np.ndarray) -> np.ndarray:
    p = np.array([v[0], v[1], v[2], 0.0])
    return qmul(qmul(q, p), qinv(q))[:3]


# --------------------------------------------------------------------------------------------- skeleton

@dataclass
class Bone:
    name: str
    parent: str
    head: np.ndarray
    tail: np.ndarray
    rot: np.ndarray = field(default_factory=lambda: np.array([0.0, 0.0, 0.0, 1.0]))   # global rest rotation


def bone_frame(head: np.ndarray, tail: np.ndarray) -> np.ndarray:
    """Rest rotation: Y along the bone, Z towards the character's front (+Z) or up for forward-pointing bones."""
    y = tail - head
    y = y / max(np.linalg.norm(y), 1e-9)
    ref = np.array([0.0, 0.0, 1.0]) if abs(y[2]) < 0.9 else np.array([0.0, 1.0, 0.0])
    z = ref - np.dot(ref, y) * y
    z /= np.linalg.norm(z)
    x = np.cross(y, z)
    return quat_from_matrix(np.stack([x, y, z], axis=1))


def build_skeleton(rig: dict[str, Any], verts: np.ndarray, groups: dict[str, np.ndarray]) -> list[Bone]:
    def point(spec: dict[str, Any]) -> np.ndarray:
        strategy = spec.get("strategy")
        if strategy == "CUBE":
            return verts[groups[spec["cube_name"]]].mean(axis=0)
        if strategy == "MEAN":
            return verts[np.array(spec["vertex_indices"])].mean(axis=0)
        if strategy == "VERTEX":
            return verts[int(spec["vertex_index"])]
        raise ValueError(f"unsupported joint strategy {strategy}")

    bones: dict[str, Bone] = {}
    for name, spec in rig.items():
        bones[name] = Bone(name, spec.get("parent", ""), point(spec["head"]), point(spec["tail"]))
    ordered: list[Bone] = []
    seen: set[str] = set()

    def visit(b: Bone) -> None:
        if b.name in seen:
            return
        if b.parent:
            visit(bones[b.parent])
        seen.add(b.name)
        ordered.append(b)

    for b in bones.values():
        visit(b)
    for b in ordered:
        b.rot = bone_frame(b.head, b.tail)
    return ordered


# --------------------------------------------------------------------------------------------- animation

Pose = dict[str, np.ndarray]          # bone -> global-axis delta rotation (x, y, z, w)
IDENTITY = np.array([0.0, 0.0, 0.0, 1.0])
FINGERS = ("index", "middle", "ring", "pinky")


def _unit(v: np.ndarray) -> np.ndarray:
    return v / max(float(np.linalg.norm(v)), 1e-9)


def _qaxis_vec(axis: np.ndarray, degrees: float) -> np.ndarray:
    return qaxis((float(axis[0]), float(axis[1]), float(axis[2])), degrees)


@dataclass
class RestInfo:
    """Axes derived from the rest skeleton (A-pose), so poses do not depend on hand-tuned constants."""

    elbow_axis: dict[str, np.ndarray]     # side -> axis that bends the forearm forward (rest space)
    elbow_bend: dict[str, float]          # side -> rest elbow bend in degrees
    arm_down: dict[str, np.ndarray]       # side -> axis lowering the upper arm to the side
    arm_angle: dict[str, float]           # side -> degrees needed to hang the upper arm vertically
    curl_axis: dict[str, np.ndarray]      # finger bone -> axis that curls it towards the palm


def rest_info(bones: list[Bone]) -> RestInfo:
    by = {b.name: b for b in bones}
    elbow_axis, elbow_bend, arm_down, arm_angle, curl = {}, {}, {}, {}, {}
    for s in ("l", "r"):
        upper = _unit(by[f"lowerarm_{s}"].head - by[f"upperarm_{s}"].head)
        fore = _unit(by[f"hand_{s}"].head - by[f"lowerarm_{s}"].head)
        elbow_axis[s] = _unit(np.cross(upper, fore))          # +angle moves upper -> fore (more bend)
        elbow_bend[s] = math.degrees(math.acos(float(np.clip(np.dot(upper, fore), -1, 1))))
        target = _unit(np.array([0.06 if s == "l" else -0.06, -1.0, 0.0]))
        arm_down[s] = _unit(np.cross(upper, target))
        arm_angle[s] = math.degrees(math.acos(float(np.clip(np.dot(upper, target), -1, 1))))
        along = _unit(by[f"middle_01_{s}"].head - by[f"hand_{s}"].head)
        across = _unit(by[f"index_01_{s}"].head - by[f"pinky_01_{s}"].head)
        palm = _unit(np.cross(across, along) if s == "l" else np.cross(along, across))
        for f in FINGERS + ("thumb",):
            for k in (1, 2, 3):
                name = f"{f}_0{k}_{s}"
                d = _unit(by[name].tail - by[name].head)
                curl[name] = _unit(np.cross(d, palm))
    return RestInfo(elbow_axis, elbow_bend, arm_down, arm_angle, curl)


def _base_pose(info: RestInfo) -> Pose:
    """Relaxed stance from the A-pose: upper arms hanging, elbows nearly straight, fingers curled."""
    pose: Pose = {}
    for s, sign in (("l", 1.0), ("r", -1.0)):
        pose[f"upperarm_{s}"] = _qaxis_vec(info.arm_down[s], info.arm_angle[s])
        pose[f"lowerarm_{s}"] = _qaxis_vec(info.elbow_axis[s], 14.0 - info.elbow_bend[s])
        pose[f"thigh_{s}"] = qaxis((0, 0, 1), -2.5 * sign)
        for f, amounts in (("index", (10, 16, 10)), ("middle", (14, 20, 12)), ("ring", (18, 22, 12)),
                           ("pinky", (22, 24, 12)), ("thumb", (4, 8, 10))):
            for k, deg in zip((1, 2, 3), amounts):
                name = f"{f}_0{k}_{s}"
                pose[name] = _qaxis_vec(info.curl_axis[name], deg)
    return pose


def _compose(pose: Pose, bone: str, q: np.ndarray) -> None:
    pose[bone] = qmul(q, pose.get(bone, IDENTITY))


def idle_pose(t: float, length: float, info: RestInfo) -> tuple[Pose, np.ndarray]:
    ph = 2 * math.pi * t / length
    pose = _base_pose(info)
    breath = math.sin(ph * 2)                 # two breaths per loop
    _compose(pose, "spine_02", qaxis((1, 0, 0), -0.8 * breath))
    _compose(pose, "spine_03", qaxis((1, 0, 0), -1.0 * breath))
    _compose(pose, "clavicle_l", qaxis((0, 0, 1), 0.7 * breath))
    _compose(pose, "clavicle_r", qaxis((0, 0, 1), -0.7 * breath))
    _compose(pose, "neck_01", qaxis((1, 0, 0), 0.6 * breath))
    _compose(pose, "head", qaxis((0, 1, 0), 2.0 * math.sin(ph)))
    _compose(pose, "pelvis", qaxis((0, 0, 1), 0.8 * math.sin(ph)))
    _compose(pose, "spine_01", qaxis((0, 0, 1), -0.8 * math.sin(ph)))
    _compose(pose, "calf_l", qaxis((1, 0, 0), 2.0 + 1.0 * math.sin(ph)))
    _compose(pose, "calf_r", qaxis((1, 0, 0), 2.0 - 1.0 * math.sin(ph)))
    _compose(pose, "upperarm_l", qaxis((1, 0, 0), 1.2 * breath))
    _compose(pose, "upperarm_r", qaxis((1, 0, 0), 1.2 * breath))
    offset = np.array([0.006 * math.sin(ph), -0.003 + 0.002 * breath, 0.0])
    return pose, offset


def walk_pose(t: float, length: float, info: RestInfo) -> tuple[Pose, np.ndarray]:
    """In-place walk cycle; left leg leads at phase 0. Rotations about world axes (X = lateral)."""
    pose = _base_pose(info)
    for side, shift in (("l", 0.0), ("r", math.pi)):
        ph = 2 * math.pi * t / length + shift
        s, c = math.sin(ph), math.cos(ph)
        _compose(pose, f"thigh_{side}", qaxis((1, 0, 0), -24.0 * s + 4.0))
        knee = 4.0 + 58.0 * max(0.0, math.cos(ph - 0.35)) ** 2 + 10.0 * max(0.0, math.sin(ph - math.pi * 0.6)) ** 2
        _compose(pose, f"calf_{side}", qaxis((1, 0, 0), knee))
        ankle = -12.0 * max(0.0, c) + 16.0 * max(0.0, -s) ** 3 - 6.0 * max(0.0, s) ** 4
        _compose(pose, f"foot_{side}", qaxis((1, 0, 0), ankle))
        _compose(pose, f"ball_{side}", qaxis((1, 0, 0), -22.0 * max(0.0, -s) ** 4))
        _compose(pose, f"upperarm_{side}", qaxis((1, 0, 0), 16.0 * s))
        _compose(pose, f"lowerarm_{side}", _qaxis_vec(info.elbow_axis[side], 6.0 + 14.0 * max(0.0, -s)))
    ph = 2 * math.pi * t / length
    _compose(pose, "pelvis", qaxis((0, 1, 0), -5.0 * math.sin(ph)))
    _compose(pose, "pelvis", qaxis((0, 0, 1), 2.5 * math.sin(2 * ph + 0.6)))
    for bone, amount in (("spine_01", 2.5), ("spine_02", 2.5), ("spine_03", 2.0)):
        _compose(pose, bone, qaxis((0, 1, 0), amount * math.sin(ph)))
    _compose(pose, "spine_01", qaxis((1, 0, 0), 3.0))          # slight forward lean
    _compose(pose, "head", qaxis((0, 1, 0), -2.0 * math.sin(ph)))
    _compose(pose, "head", qaxis((1, 0, 0), -2.0))
    offset = np.array([0.0, 0.018 * math.cos(2 * ph) - 0.012, 0.0])
    return pose, offset


ANIMATIONS: dict[str, tuple[float, Callable[[float, float, RestInfo], tuple[Pose, np.ndarray]]]] = {
    "idle": (4.0, idle_pose),
    "walk": (1.0, walk_pose),
}


# --------------------------------------------------------------------------------------------- glTF writer

class GltfWriter:
    def __init__(self) -> None:
        self.doc: dict[str, Any] = {"asset": {"version": "2.0", "generator": "department-of-time tools/assets"},
                                    "scene": 0, "scenes": [{"name": "player_body", "nodes": []}], "nodes": [],
                                    "meshes": [], "materials": [], "textures": [], "images": [], "samplers": [{}],
                                    "accessors": [], "bufferViews": [], "skins": [], "animations": [], "buffers": []}
        self.blob = bytearray()

    def _view(self, data: bytes, target: int | None = None) -> int:
        while len(self.blob) % 4:
            self.blob.append(0)
        view: dict[str, Any] = {"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(data)}
        if target:
            view["target"] = target
        self.blob.extend(data)
        self.doc["bufferViews"].append(view)
        return len(self.doc["bufferViews"]) - 1

    def accessor(self, array: np.ndarray, type_: str, *, target: int | None = None, minmax: bool = False,
                 normalized: bool = False) -> int:
        component = {np.dtype(np.float32): 5126, np.dtype(np.uint32): 5125, np.dtype(np.uint16): 5123,
                     np.dtype(np.uint8): 5121}[array.dtype]
        acc: dict[str, Any] = {"bufferView": self._view(np.ascontiguousarray(array).tobytes(), target),
                               "componentType": component, "count": int(array.shape[0]), "type": type_}
        if normalized:
            acc["normalized"] = True
        if minmax:
            flat = array.reshape(array.shape[0], -1)
            acc["min"] = [float(x) for x in flat.min(axis=0)]
            acc["max"] = [float(x) for x in flat.max(axis=0)]
        self.doc["accessors"].append(acc)
        return len(self.doc["accessors"]) - 1

    def image(self, uri: str) -> int:
        self.doc["images"].append({"uri": uri})
        self.doc["textures"].append({"sampler": 0, "source": len(self.doc["images"]) - 1})
        return len(self.doc["textures"]) - 1


def write_gltf(out_dir: Path, name: str, bones: list[Bone], parts: list[Part],
               animations: dict[str, dict[str, Any]]) -> Path:
    w = GltfWriter()
    doc = w.doc
    index = {b.name: i for i, b in enumerate(bones)}
    by_name = {b.name: b for b in bones}
    # Bone nodes come first so node index == joint index.
    for b in bones:
        parent = by_name.get(b.parent)
        prot = parent.rot if parent else np.array([0.0, 0.0, 0.0, 1.0])
        phead = parent.head if parent else np.zeros(3)
        local_t = qrotate(qinv(prot), b.head - phead)
        local_r = qmul(qinv(prot), b.rot)
        doc["nodes"].append({"name": b.name, "translation": [float(x) for x in local_t],
                             "rotation": [float(x) for x in local_r]})
    for b in bones:
        children = [index[c.name] for c in bones if c.parent == b.name]
        if children:
            doc["nodes"][index[b.name]]["children"] = children
    roots = [index[b.name] for b in bones if not b.parent]
    ibm = []
    for b in bones:
        m = np.eye(4)
        x, y, z, wq = b.rot
        m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * wq), 2 * (x * z + y * wq)],
                              [2 * (x * y + z * wq), 1 - 2 * (x * x + z * z), 2 * (y * z - x * wq)],
                              [2 * (x * z - y * wq), 2 * (y * z + x * wq), 1 - 2 * (x * x + y * y)]])
        m[:3, 3] = b.head
        ibm.append(np.linalg.inv(m).T.reshape(-1))      # column-major
    skin_acc = w.accessor(np.array(ibm, dtype=np.float32), "MAT4")
    doc["skins"].append({"name": "player_skin", "joints": list(range(len(bones))), "skeleton": roots[0],
                         "inverseBindMatrices": skin_acc})
    rig_node = {"name": "Skeleton", "children": roots}
    doc["nodes"].append(rig_node)
    scene_children = [len(doc["nodes"]) - 1]
    for part in parts:
        mat = part.material
        material: dict[str, Any] = {"name": f"{name}_{part.name}",
                                    "pbrMetallicRoughness": {"metallicFactor": 0.0,
                                                             "roughnessFactor": mat.get("roughness", 0.6)}}
        if mat.get("albedo"):
            material["pbrMetallicRoughness"]["baseColorTexture"] = {"index": w.image(mat["albedo"])}
        if mat.get("normal"):
            material["normalTexture"] = {"index": w.image(mat["normal"])}
        if mat.get("alpha"):
            material["alphaMode"] = mat["alpha"]
            if mat["alpha"] == "MASK":
                material["alphaCutoff"] = mat.get("alpha_cutoff", 0.5)
            material["doubleSided"] = mat.get("double_sided", True)
        doc["materials"].append(material)
        attrs = {
            "POSITION": w.accessor(part.positions, "VEC3", target=34962, minmax=True),
            "NORMAL": w.accessor(part.normals, "VEC3", target=34962),
            "TEXCOORD_0": w.accessor(part.uvs, "VEC2", target=34962),
            "JOINTS_0": w.accessor(part.joints, "VEC4", target=34962),
            "WEIGHTS_0": w.accessor(part.weights, "VEC4", target=34962),
        }
        indices = part.indices.astype(np.uint16) if part.positions.shape[0] < 65536 else part.indices
        prim = {"attributes": attrs, "indices": w.accessor(indices, "SCALAR", target=34963),
                "material": len(doc["materials"]) - 1}
        doc["meshes"].append({"name": part.name, "primitives": [prim]})
        doc["nodes"].append({"name": part.name, "mesh": len(doc["meshes"]) - 1, "skin": 0})
        scene_children.append(len(doc["nodes"]) - 1)
    doc["nodes"].append({"name": name, "children": scene_children})
    doc["scenes"][0]["nodes"] = [len(doc["nodes"]) - 1]

    for anim_name, anim in animations.items():
        samplers: list[dict[str, Any]] = []
        channels: list[dict[str, Any]] = []
        times = w.accessor(anim["times"].astype(np.float32), "SCALAR", minmax=True)
        for bone, quats in anim["rotations"].items():
            samplers.append({"input": times, "output": w.accessor(quats.astype(np.float32), "VEC4"),
                             "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": index[bone], "path": "rotation"}})
        for bone, trans in anim["translations"].items():
            samplers.append({"input": times, "output": w.accessor(trans.astype(np.float32), "VEC3"),
                             "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": index[bone], "path": "translation"}})
        doc["animations"].append({"name": anim_name, "samplers": samplers, "channels": channels})

    bin_name = f"{name}.bin"
    (out_dir / bin_name).write_bytes(bytes(w.blob))
    doc["buffers"].append({"uri": bin_name, "byteLength": len(w.blob)})
    for key in [k for k, v in doc.items() if v == []]:
        del doc[key]
    path = out_dir / f"{name}.gltf"
    path.write_text(json.dumps(doc, indent=1) + "\n", encoding="utf-8", newline="\n")
    return path


def bake_animation(bones: list[Bone], length: float,
                   fn: Callable[[float, float, RestInfo], tuple[Pose, np.ndarray]]) -> dict[str, Any]:
    """Sample a pose function into glTF node-local rotation/translation keys (loop: last key == first)."""
    by_name = {b.name: b for b in bones}
    frames = int(round(length * FPS))
    times = np.arange(frames + 1) / FPS
    rot: dict[str, list[np.ndarray]] = {}
    trans: list[np.ndarray] = []
    info = rest_info(bones)
    pelvis = by_name["pelvis"]
    root = by_name[pelvis.parent] if pelvis.parent else None
    for f in range(frames + 1):
        pose, offset = fn((f % frames) / FPS, length, info)
        for b in bones:
            parent = by_name.get(b.parent)
            prot = parent.rot if parent else np.array([0.0, 0.0, 0.0, 1.0])
            rest_local = qmul(qinv(prot), b.rot)
            delta_g = pose.get(b.name, np.array([0.0, 0.0, 0.0, 1.0]))
            delta_local = qmul(qmul(qinv(b.rot), delta_g), b.rot)
            q = qmul(rest_local, delta_local)
            if rot.get(b.name) and np.dot(rot[b.name][-1], q) < 0:
                q = -q
            rot.setdefault(b.name, []).append(q)
        rrot = root.rot if root else np.array([0.0, 0.0, 0.0, 1.0])
        rhead = root.head if root else np.zeros(3)
        trans.append(qrotate(qinv(rrot), pelvis.head + offset - rhead))
    # Keep every bone that moves or is held away from its rest rotation (static base-pose offsets included).
    rest = {b.name: qmul(qinv(by_name[b.parent].rot), b.rot) if b.parent else b.rot for b in bones}
    animated = {k: np.array(v) for k, v in rot.items()
                if min(np.abs(np.array(v) @ rest[k]).min(), 1.0) < 1.0 - 1e-9 or k == "pelvis"}
    return {"times": times, "rotations": animated, "translations": {"pelvis": np.array(trans)}}


# --------------------------------------------------------------------------------------------- build

def _texture(archives: Archives, member: str, out_dir: Path, stem: str, *, keep_alpha: bool) -> str:
    """Copy a pack texture into textures/: opaque maps become JPEG (smaller in LFS), alpha maps stay PNG."""
    im = Image.open(io.BytesIO(archives.read(member)))
    tex_dir = out_dir / "textures"
    tex_dir.mkdir(parents=True, exist_ok=True)
    has_alpha = im.mode in ("RGBA", "LA") and keep_alpha
    if has_alpha:
        rel = f"textures/{stem}.png"
        im.convert("RGBA").save(out_dir / rel, optimize=True)
    else:
        rel = f"textures/{stem}.jpg"
        im.convert("RGB").save(out_dir / rel, quality=92, subsampling=0, optimize=True)
    return rel


def build(mpfb_zip: Path, pack_zip: Path, out_dir: Path, name: str, spec: dict[str, Any] | None = None
          ) -> tuple[Path, dict[str, Any]]:
    spec = {**DEFAULT_SPEC, **(spec or {})}
    out_dir.mkdir(parents=True, exist_ok=True)
    ar = Archives([mpfb_zip, pack_zip])
    try:
        base = parse_obj(ar.text("data/3dobjs/base.obj"))
        verts = base.verts.copy()
        weights = macro_target_weights(spec["phenotype"])
        applied: dict[str, float] = {}
        for target, wt in sorted(weights.items()):
            idx, off = parse_target(ar.text(f"data/targets/macrodetails/{target}.target.gz"))
            if len(idx):
                verts[idx] += wt * off
            applied[target] = round(wt, 4)

        groups: dict[str, set[int]] = {}
        for fv, g in zip(base.faces_v, base.face_group):
            groups.setdefault(g, set()).update(fv)
        group_idx = {g: np.array(sorted(v)) for g, v in groups.items()}
        body_ids = group_idx["body"]
        ground = verts[body_ids, 1].min()
        verts[:, 1] -= ground
        verts *= SCALE                                     # MakeHuman OBJ is Y-up, facing +Z: same as glTF

        rig = json.loads(ar.text("data/rigs/standard/rig.game_engine.json"))
        bones = build_skeleton(rig, verts, group_idx)
        bone_index = {b.name: i for i, b in enumerate(bones)}
        wdata = json.loads(ar.text("data/rigs/standard/weights.game_engine.json"))["weights"]
        body_w: list[list[tuple[int, float]]] = [[] for _ in range(len(verts))]
        for bone, pairs in wdata.items():
            for v, wt in pairs:
                body_w[v].append((bone_index[bone], wt))

        body_tris, _ = triangulate([fv for fv, g in zip(base.faces_v, base.face_group) if g == "body"],
                                   [ft for ft, g in zip(base.faces_t, base.face_group) if g == "body"])
        body_normals = smooth_normals(verts, body_tris)
        head_ids = body_ids[verts[body_ids, 1] > verts[body_ids, 1].max() - 0.35]
        parts: list[Part] = []
        report: dict[str, Any] = {"phenotype": spec["phenotype"], "macro_targets": applied, "parts": {}}
        deleted: set[int] = set()
        for pspec in spec["proxies"]:
            member = pspec["mhclo"]
            proxy = parse_mhclo(ar.text(member))
            pobj = parse_obj(ar.text(resolve(member, proxy.obj_file)))
            if len(pobj.verts) != len(proxy.refs):
                raise ValueError(f"{member}: {len(pobj.verts)} obj vertices but {len(proxy.refs)} bindings")
            fitted = fit_proxy(proxy, verts / SCALE) * SCALE
            if pspec.get("push_mm"):
                fitted = push_out(fitted, verts[head_ids], body_normals[head_ids], pspec["push_mm"] / 1000.0)
            pw: list[list[tuple[int, float]]] = []
            for refs, bw in zip(proxy.refs, proxy.weights):
                acc: dict[int, float] = {}
                for r, b in zip(refs, bw):
                    for j, wt in body_w[r]:
                        acc[j] = acc.get(j, 0.0) + wt * b
                pw.append(list(acc.items()))
            mat_member = pspec["material"] if pspec.get("material") else resolve(member, proxy.material)
            mhmat = parse_mhmat(ar.text(mat_member))
            material: dict[str, Any] = {"roughness": pspec.get("roughness", 0.6), "alpha": pspec.get("alpha"),
                                        "alpha_cutoff": pspec.get("alpha_cutoff", 0.5),
                                        "double_sided": pspec.get("double_sided", True)}
            if "diffuseTexture" in mhmat:
                material["albedo"] = _texture(ar, resolve(mat_member, mhmat["diffuseTexture"]), out_dir,
                                              f"{pspec['name']}_albedo", keep_alpha=bool(pspec.get("alpha")))
            if "normalmapTexture" in mhmat:
                material["normal"] = _texture(ar, resolve(mat_member, mhmat["normalmapTexture"]), out_dir,
                                              f"{pspec['name']}_normal", keep_alpha=False)
            tv, tt = triangulate(pobj.faces_v, pobj.faces_t)
            parts.append(build_part(pspec["name"], fitted, pobj.uvs, tv, tt, pw, material))
            deleted.update(int(v) for v in proxy.delete_verts)
            report["parts"][pspec["name"]] = {"source": member, "triangles": int(len(tv)),
                                              "hides_body_vertices": int(len(proxy.delete_verts))}

        body_faces = [(fv, ft) for fv, ft, g in zip(base.faces_v, base.faces_t, base.face_group)
                      if g == "body" and not any(v in deleted for v in fv)]
        tv, tt = triangulate([f[0] for f in body_faces], [f[1] for f in body_faces])
        skin = parse_mhmat(ar.text(spec["skin"]))
        skin_mat = {"roughness": spec["skin_roughness"],
                    "albedo": _texture(ar, resolve(spec["skin"], skin["diffuseTexture"]), out_dir, "skin_albedo",
                                       keep_alpha=False)}
        if "normalmapTexture" in skin:
            skin_mat["normal"] = _texture(ar, resolve(spec["skin"], skin["normalmapTexture"]), out_dir,
                                          "skin_normal", keep_alpha=False)
        parts.insert(0, build_part("body", verts, base.uvs, tv, tt, body_w, skin_mat))
        report["parts"]["body"] = {"source": spec["skin"], "triangles": int(len(tv))}

        animations = {n: bake_animation(bones, length, fn) for n, (length, fn) in ANIMATIONS.items()}
        path = write_gltf(out_dir, name, bones, parts, animations)
        height = float(max(p.positions[:, 1].max() for p in parts))
        report.update({"bones": len(bones), "height_m": round(height, 3),
                       "triangles": int(sum(len(p.indices) // 3 for p in parts)),
                       "animations": {n: {"seconds": ANIMATIONS[n][0], "fps": FPS, "in_place": True}
                                      for n in ANIMATIONS},
                       "rig": "MakeHuman game_engine (Unreal-style bone names)"})
        log.info("built %s: %d bones, %d triangles, %.2f m tall", name, len(bones), report["triangles"], height)
        return path, report
    finally:
        ar.close()


def build_character(entry: Any, inputs: dict[str, Path], build_dir: Path) -> tuple[Path, dict[str, Any]]:
    """Pipeline hook (see pipeline.stage_character): inputs are the locked archives by cache path."""
    mpfb = next(p for k, p in inputs.items() if "mpfb" in k)
    pack = next(p for k, p in inputs.items() if "system_assets" in k)
    spec = entry.params.get("character")
    return build(mpfb, pack, build_dir, entry.id, spec)
