"""Character builder: MakeHuman macro weights, MHCLO fitting, quaternion helpers and the skinned glTF writer."""

from __future__ import annotations

import hashlib
import json
import math
import os
from pathlib import Path

import numpy as np
import pytest

from dot_assets import character as ch


def test_age_slider_matches_makehuman() -> None:
    assert ch.age_value(1) == pytest.approx(0.0)
    assert ch.age_value(11) == pytest.approx(0.1875)
    assert ch.age_value(25) == pytest.approx(0.5)
    assert ch.age_value(90) == pytest.approx(1.0)


def test_macro_weights_for_the_protagonist() -> None:
    w = ch.macro_target_weights({"gender": 1.0, "age_years": 31, "muscle": 0.5, "weight": 0.5,
                                 "race": {"asian": 1.0, "caucasian": 0.0, "african": 0.0}})
    assert set(w) == {"universal-male-young-averagemuscle-averageweight",
                      "universal-male-old-averagemuscle-averageweight", "asian-male-young", "asian-male-old"}
    young = w["universal-male-young-averagemuscle-averageweight"]
    assert young + w["universal-male-old-averagemuscle-averageweight"] == pytest.approx(1.0)
    assert young == pytest.approx(1 - (31 - 25) / 65)
    assert w["asian-male-young"] == pytest.approx(young)


def test_macro_weights_height_and_mixtures() -> None:
    w = ch.macro_target_weights({"gender": 0.5, "age_years": 25, "muscle": 0.25, "weight": 0.5, "height": 0.75,
                                 "race": {"asian": 1.0, "caucasian": 1.0, "african": 0.0}})
    assert w["universal-female-young-minmuscle-averageweight"] == pytest.approx(0.25)
    assert w["universal-male-young-averagemuscle-averageweight"] == pytest.approx(0.25)
    assert w["height/male-young-averagemuscle-averageweight-maxheight"] == pytest.approx(0.25 * 0.5)
    assert w["asian-female-young"] == pytest.approx(0.25)
    assert sum(v for k, v in w.items() if k.startswith("universal-")) == pytest.approx(1.0)
    assert not any("minheight" in k for k in w)


MHCLO = """# comment
name test_suit
obj_file test.obj
x_scale 0 1 2.0
y_scale 0 2 1.0
z_scale 0 3 4.0
verts 0
material test.mhmat
1 2 3 0.5 0.25 0.25 0.1 0.2 0.3
4
delete_verts
5 - 7 9
weights
bone_a 0 1.0
"""


def test_parse_mhclo_sections() -> None:
    p = ch.parse_mhclo(MHCLO)
    assert p.name == "test_suit" and p.obj_file == "test.obj" and p.material == "test.mhmat"
    assert p.refs.tolist() == [[1, 2, 3], [4, 4, 4]]
    assert p.weights.tolist() == [[0.5, 0.25, 0.25], [1.0, 0.0, 0.0]]
    assert p.delete_verts.tolist() == [5, 6, 7, 9]
    assert p.scales == {"x": (0, 1, 2.0), "y": (0, 2, 1.0), "z": (0, 3, 4.0)}


def test_fit_proxy_uses_barycentric_refs_and_scaled_offsets() -> None:
    base = np.zeros((5, 3))
    base[1] = [4.0, 0.0, 0.0]          # x measure 4 / 2.0 -> scale 2
    base[2] = [0.0, 3.0, 0.0]          # y measure 3 / 1.0 -> scale 3
    base[3] = [0.0, 0.0, 8.0]          # z measure 8 / 4.0 -> scale 2
    base[4] = [1.0, 1.0, 1.0]
    fitted = ch.fit_proxy(ch.parse_mhclo(MHCLO), base)
    expected0 = 0.5 * base[1] + 0.25 * base[2] + 0.25 * base[3] + np.array([0.1 * 2, 0.2 * 3, 0.3 * 2])
    assert fitted[0] == pytest.approx(expected0)
    assert fitted[1] == pytest.approx(base[4])


def test_push_out_moves_along_nearest_normal() -> None:
    surface = np.array([[0.0, 0.0, 0.0], [10.0, 0.0, 0.0]])
    normals = np.array([[0.0, 1.0, 0.0], [0.0, 0.0, 1.0]])
    pts = np.array([[0.1, 0.0, 0.0], [9.9, 0.0, 0.0]])
    out = ch.push_out(pts, surface, normals, 0.002)
    assert out[0] == pytest.approx([0.1, 0.002, 0.0])
    assert out[1] == pytest.approx([9.9, 0.0, 0.002])


def test_quaternion_helpers() -> None:
    q = ch.qaxis((0, 0, 1), 90)
    assert ch.qrotate(q, np.array([1.0, 0.0, 0.0])) == pytest.approx([0.0, 1.0, 0.0], abs=1e-9)
    m = np.array([[0.0, -1.0, 0.0], [1.0, 0.0, 0.0], [0.0, 0.0, 1.0]])
    assert np.abs(ch.quat_from_matrix(m)) == pytest.approx(np.abs(q))
    assert ch.qmul(q, ch.qinv(q)) == pytest.approx([0, 0, 0, 1], abs=1e-12)


def test_bone_frame_points_y_along_the_bone() -> None:
    for tail in ([0.0, -1.0, 0.1], [1.0, 0.2, 0.0], [0.0, 0.1, 1.0]):
        q = ch.bone_frame(np.zeros(3), np.array(tail))
        y = ch.qrotate(q, np.array([0.0, 1.0, 0.0]))
        assert y == pytest.approx(np.array(tail) / np.linalg.norm(tail), abs=1e-9)


def test_smooth_normals_of_a_flat_quad() -> None:
    pos = np.array([[0, 0, 0], [1, 0, 0], [1, 0, -1], [0, 0, -1]], dtype=float)
    tris = np.array([[0, 1, 2], [0, 2, 3]])
    assert ch.smooth_normals(pos, tris) == pytest.approx(np.tile([0.0, 1.0, 0.0], (4, 1)))


def test_write_gltf_skinned_mesh_and_animation(tmp_path: Path) -> None:
    root = ch.Bone("Root", "", np.zeros(3), np.array([0.0, 0.1, 0.0]))
    pelvis = ch.Bone("pelvis", "Root", np.array([0.0, 1.0, 0.0]), np.array([0.0, 1.2, 0.0]))
    for b in (root, pelvis):
        b.rot = ch.bone_frame(b.head, b.tail)
    tv = np.array([[0, 1, 2]])
    weights = [[(1, 1.0)], [(1, 0.5), (0, 0.5)], [(0, 1.0)]]
    part = ch.build_part("body", np.array([[0, 1, 0], [1, 1, 0], [0, 2, 0]], dtype=float),
                         np.array([[0, 0], [1, 0], [0, 1]], dtype=float), tv, tv, weights,
                         {"roughness": 0.5, "albedo": "textures/a.jpg"})
    times = np.array([0.0, 0.5, 1.0])
    anim = {"times": times, "rotations": {"pelvis": np.tile([0.0, 0.0, 0.0, 1.0], (3, 1))},
            "translations": {"pelvis": np.tile([0.0, 1.0, 0.0], (3, 1))}}
    path = ch.write_gltf(tmp_path, "dummy", [root, pelvis], [part], {"walk": anim})
    doc = json.loads(path.read_text())
    assert doc["skins"][0]["joints"] == [0, 1]
    assert doc["nodes"][0]["children"] == [1]
    prim = doc["meshes"][0]["primitives"][0]
    acc = doc["accessors"]
    assert acc[prim["attributes"]["POSITION"]]["count"] == 3
    assert acc[prim["attributes"]["JOINTS_0"]]["componentType"] == 5121
    ibm = np.frombuffer((tmp_path / "dummy.bin").read_bytes(), dtype=np.float32,
                        count=32, offset=doc["bufferViews"][acc[doc["skins"][0]["inverseBindMatrices"]]
                                                           ["bufferView"]]["byteOffset"]).reshape(2, 4, 4)
    assert ibm[1][3][1] == pytest.approx(-1.0)           # column-major inverse of the pelvis bind at y = 1
    sampler = doc["animations"][0]["samplers"][0]
    assert acc[sampler["input"]]["min"] == [0.0] and acc[sampler["input"]]["max"] == [1.0]
    assert doc["materials"][0]["pbrMetallicRoughness"]["metallicFactor"] == 0.0
    total = sum(acc_i["count"] for acc_i in acc)
    assert total > 0 and doc["buffers"][0]["byteLength"] == (tmp_path / "dummy.bin").stat().st_size


def test_parse_target_and_obj() -> None:
    idx, off = ch.parse_target("# header\n3 0.1 0.2 0.3\n7 -1 0 1\n")
    assert idx.tolist() == [3, 7] and off[1].tolist() == [-1.0, 0.0, 1.0]
    obj = ch.parse_obj("v 0 0 0\nv 1 0 0\nv 1 1 0\nv 0 1 0\nvt 0 0\nvt 1 1\ng body\nf 1/1 2/2 3/2 4/1\n")
    tv, tt = ch.triangulate(obj.faces_v, obj.faces_t)
    assert tv.tolist() == [[0, 1, 2], [0, 2, 3]] and obj.face_group == ["body"]


CACHE = Path(os.environ.get("DOT_ASSET_CACHE", Path(__file__).resolve().parents[3] / ".cache" / "assets"))
INPUTS = CACHE / "url" / "player_body"


@pytest.mark.skipif(not (INPUTS / "add-on-mpfb-v2.0.18.zip").exists(), reason="character inputs not in the cache")
def test_real_character_build_is_deterministic(tmp_path: Path) -> None:
    out = []
    for i in range(2):
        path, report = ch.build(INPUTS / "add-on-mpfb-v2.0.18.zip", INPUTS / "makehuman_system_assets_cc0.zip",
                                tmp_path / str(i), "player_body")
        out.append(hashlib.sha256((path.parent / "player_body.bin").read_bytes()).hexdigest())
        assert report["bones"] == 53
        assert 1.65 < report["height_m"] < 1.80
        assert set(report["animations"]) == {"idle", "walk"}
    assert out[0] == out[1]
    doc = json.loads((tmp_path / "0" / "player_body.gltf").read_text())
    walk = next(a for a in doc["animations"] if a["name"] == "walk")
    assert len(walk["channels"]) > 30
    assert math.isclose(doc["accessors"][walk["samplers"][0]["input"]]["max"][0], 1.0)
