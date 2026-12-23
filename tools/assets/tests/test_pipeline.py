"""End-to-end processing on a synthetic cache: materials (Poly Haven and ambientCG), a glTF model and an HDRI."""

from __future__ import annotations

import json
import zipfile
from pathlib import Path

import pytest
from PIL import Image

from conftest import make_image, minimal_gltf, write_json
from dot_assets import credits, pipeline, textures
from dot_assets.config import Paths
from dot_assets.lock import Lock, LockedAsset, LockedFile, hash_file
from dot_assets.manifest import parse_manifest
from dot_assets.sources import ambientcg, polyhaven

HDR = b"#?RADIANCE\n#?RADIANCE\nGAMMA=1\nPRIMARIES=0 0 0 0 0 0 0 0\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +X 2\n" + bytes(16)


def _manifest():
    return parse_manifest({
        "schema": 1,
        "assets": [
            {"id": "wall", "source": "polyhaven", "api_id": "wall_src", "kind": "material",
             "variant": {"resolution": "2k", "format": "jpg"},
             "files": [{"select": "Diffuse", "role": "albedo"}, {"select": "nor_gl", "role": "normal"},
                       {"select": "arm", "role": "orm"}],
             "process": ["resize", "sidecars", "material_tres"]},
            {"id": "rubber", "source": "ambientcg", "api_id": "Rubber004", "kind": "material",
             "variant": {"attribute": "2K-JPG"}, "params": {"real_size_m": 0.75},
             "files": [{"select": "Color", "role": "albedo"}, {"select": "NormalGL", "role": "normal"},
                       {"select": "Roughness", "role": "roughness"}, {"select": "Metalness", "role": "metallic"}],
             "process": ["extract_zip", "pack_orm", "resize", "sidecars", "material_tres"]},
            {"id": "desk", "source": "polyhaven", "api_id": "desk_src", "kind": "model",
             "variant": {"resolution": "2k", "format": "gltf"},
             "files": [{"select": "*_diff_*", "role": "albedo"}, {"select": "*_arm_*", "role": "orm"}],
             "process": ["resize", "gltf_patch", "sidecars", "scene_sidecar"]},
            {"id": "sky", "source": "polyhaven", "api_id": "sky_src", "kind": "hdri",
             "variant": {"resolution": "1k", "format": "hdr"}, "process": ["clean_header", "sidecars"]},
        ],
    })


def _locked(entry, files: list[LockedFile], meta: dict | None = None) -> LockedAsset:
    return LockedAsset(source=entry.source, api_id=entry.api_id, kind=entry.kind, title=entry.id.title(),
                       authors=["Tester"], page=f"https://example.invalid/{entry.id}", license="CC0-1.0",
                       fetch_digest=entry.fetch_digest(), files=files, meta=meta or {})


def _add(cache_dir: Path, rel: str, role: str, files: list[LockedFile]) -> None:
    p = cache_dir / rel
    files.append(LockedFile(path=rel, url=f"https://cdn.invalid/{rel}", size=p.stat().st_size,
                            sha256=hash_file(p, ("sha256",))["sha256"], role=role))


@pytest.fixture
def world(paths: Paths):
    m = _manifest()
    e = m.by_id()
    lock = Lock()

    d = paths.cache / "polyhaven" / "wall_src"
    make_image(d / "wall_diff_2k.jpg", (2048, 2048), (120, 110, 100))
    make_image(d / "wall_nor_gl_2k.jpg", (2048, 2048), (128, 128, 255))
    make_image(d / "wall_arm_2k.jpg", (2048, 2048), (230, 160, 0))
    files: list[LockedFile] = []
    for rel, role in (("wall_diff_2k.jpg", "albedo"), ("wall_nor_gl_2k.jpg", "normal"), ("wall_arm_2k.jpg", "orm")):
        _add(d, rel, role, files)
    lock.assets["wall"] = _locked(e["wall"], files, {"dimensions_mm": [2700, 2700]})

    d = paths.cache / "ambientcg" / "Rubber004"
    d.mkdir(parents=True)
    tmp = d / "src"
    make_image(tmp / "Rubber004_2K-JPG_Color.jpg", (2048, 1024), (20, 20, 20))
    make_image(tmp / "Rubber004_2K-JPG_NormalGL.jpg", (2048, 1024), (128, 128, 255))
    make_image(tmp / "Rubber004_2K-JPG_NormalDX.jpg", (2048, 1024), (128, 127, 255))
    make_image(tmp / "Rubber004_2K-JPG_Roughness.jpg", (2048, 1024), 200, mode="L")
    make_image(tmp / "Rubber004_2K-JPG_Metalness.jpg", (2048, 1024), 10, mode="L")
    with zipfile.ZipFile(d / "Rubber004_2K-JPG.zip", "w") as zf:
        for p in sorted(tmp.iterdir()):
            zf.write(p, p.name)
    files = []
    _add(d, "Rubber004_2K-JPG.zip", "archive", files)
    lock.assets["rubber"] = _locked(e["rubber"], files)

    d = paths.cache / "polyhaven" / "desk_src"
    make_image(d / "textures" / "desk_diff_2k.jpg", (2048, 2048), (90, 90, 95))
    make_image(d / "textures" / "desk_arm_2k.jpg", (2048, 2048), (220, 128, 255))
    doc = minimal_gltf([{"name": "desk", "doubleSided": True, "pbrMetallicRoughness": {
        "baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1}}}],
        ["textures/desk_diff_2k.jpg", "textures/desk_arm_2k.jpg"], buffer_uri="desk_src.bin")
    write_json(d / "desk_src_2k.gltf", doc)
    (d / "desk_src.bin").write_bytes(bytes(42))
    files = []
    for rel, role in (("desk_src_2k.gltf", "scene"), ("desk_src.bin", "buffer"),
                      ("textures/desk_diff_2k.jpg", "albedo"), ("textures/desk_arm_2k.jpg", "orm")):
        _add(d, rel, role, files)
    lock.assets["desk"] = _locked(e["desk"], files)

    d = paths.cache / "polyhaven" / "sky_src"
    d.mkdir(parents=True)
    (d / "sky_src_1k.hdr").write_bytes(HDR)
    files = []
    _add(d, "sky_src_1k.hdr", "hdri", files)
    lock.assets["sky"] = _locked(e["sky"], files)
    return m, lock, paths


def _build(world, asset_id: str, **kw):
    m, lock, paths = world
    return pipeline.process_asset(m.by_id()[asset_id], lock.assets[asset_id], paths, **kw)


def test_polyhaven_material(world) -> None:
    r = _build(world, "wall")
    out = world[2].game_assets / "materials" / "wall"
    assert r.status == "built"
    assert Image.open(out / "wall_albedo.jpg").size == (1024, 1024)     # world policy: albedo 1K
    assert Image.open(out / "wall_normal.jpg").size == (2048, 2048)
    assert (out / "wall_orm.jpg").read_bytes() == (world[2].cache / "polyhaven/wall_src/wall_arm_2k.jpg").read_bytes()
    assert "compress/normal_map=1" in (out / "wall_normal.jpg.import").read_text()
    tres = (out / "wall.tres").read_text()
    assert 'path="res://assets/materials/wall/wall_albedo.jpg"' in tres
    assert "uv1_scale = Vector3(0.37037, 0.37037, 0.37037)" in tres          # 2.7 m tile
    info = json.loads((out / "asset.json").read_text())
    assert info["material"]["real_size_m"] == 2.7 and info["license"] == "CC0-1.0"


def test_ambientcg_material_packs_orm_and_drops_unlisted_maps(world) -> None:
    _build(world, "rubber")
    out = world[2].game_assets / "materials" / "rubber"
    names = sorted(p.name for p in out.iterdir())
    assert names == ["asset.json", "rubber.tres", "rubber_albedo.jpg", "rubber_albedo.jpg.import",
                     "rubber_normal.jpg", "rubber_normal.jpg.import", "rubber_orm.jpg", "rubber_orm.jpg.import"]
    orm = Image.open(out / "rubber_orm.jpg")
    assert orm.size == (2048, 1024)
    r, g, b = orm.getpixel((10, 10))
    assert r > 245 and abs(g - 200) <= 3 and b <= 14              # AO white, roughness, metal
    assert Image.open(out / "rubber_albedo.jpg").size == (1024, 512)


def test_model_resizes_albedo_patches_and_writes_sidecars(world) -> None:
    _build(world, "desk")
    out = world[2].game_assets / "models" / "desk"
    doc = json.loads((out / "desk.gltf").read_text())
    assert doc["images"][0]["uri"] == "textures/desk_diff_1k.jpg"
    assert doc["buffers"][0]["uri"] == "desk.bin"
    assert doc["materials"][0]["occlusionTexture"] == {"index": 1}
    assert doc["materials"][0]["doubleSided"] is False
    assert (out / "desk.bin").exists() and (out / "textures/desk_diff_1k.jpg").exists()
    assert not (out / "textures/desk_diff_2k.jpg").exists()
    assert "meshes/light_baking=2" in (out / "desk.gltf.import").read_text()
    assert (out / "textures/desk_arm_2k.jpg.import").exists()


def test_hdri_header_is_cleaned(world) -> None:
    _build(world, "sky")
    data = (world[2].game_assets / "hdri" / "sky" / "sky.hdr").read_bytes()
    assert b"GAMMA" not in data and b"PRIMARIES" not in data
    assert data.endswith(b"\n\n-Y 2 +X 2\n" + bytes(16))
    with pytest.raises(pipeline.ProcessError):
        pipeline.clean_hdr_header(b"not an hdr")


def test_rerun_is_skipped_and_godot_files_survive(world) -> None:
    _build(world, "desk")
    out = world[2].game_assets / "models" / "desk"
    sidecar = out / "textures" / "desk_arm_2k.jpg.import"
    completed = sidecar.read_text().replace('type="CompressedTexture2D"\n',
                                            'type="CompressedTexture2D"\nuid="uid://keepme"\n')
    sidecar.write_text(completed + "\n[deps]\n\nsource_file=\"x\"\n")
    (out / "desk.gltf.unwrap_cache").write_bytes(b"cache")
    assert _build(world, "desk").status == "skipped"
    forced = _build(world, "desk", force=True)
    assert forced.status == "unchanged"
    assert 'uid="uid://keepme"' in sidecar.read_text()           # matching sidecar untouched
    assert (out / "desk.gltf.unwrap_cache").exists()             # Godot companion preserved
    (out / "stale.txt").write_text("old")
    assert "stale.txt" in _build(world, "desk", force=True).removed


def test_tampered_cache_is_refused(world) -> None:
    (world[2].cache / "polyhaven" / "wall_src" / "wall_diff_2k.jpg").write_bytes(b"broken")
    with pytest.raises(pipeline.ProcessError, match="does not match the lock"):
        _build(world, "wall")


def test_missing_sha_in_lock_is_refused(world) -> None:
    world[1].assets["wall"].files[0].sha256 = None
    with pytest.raises(pipeline.ProcessError, match="run fetch.py --sync"):
        _build(world, "wall")


def test_credits_and_provenance(world) -> None:
    m, lock, paths = world
    written = credits.write(m, lock, paths.credits, paths.licenses)
    text = paths.credits.read_text()
    assert "## Materials" in text and "## Models" in text and "## HDRIs" in text
    assert "| [Wall](https://example.invalid/wall) | `wall` |" in text
    prov = json.loads((paths.licenses / "provenance.json").read_text())
    assert prov["assets"]["desk"]["target"] == "game/assets/models/desk"
    assert len(written) == 2


def test_renamed_for_size_and_scaled_size() -> None:
    assert pipeline.renamed_for_size("desk_diff_2k.jpg", 1024) == "desk_diff_1k.jpg"
    assert pipeline.renamed_for_size("skin.png", 2048) == "skin_2k.png"
    assert pipeline.renamed_for_size("a_diff_4k.jpg", 1500) == "a_diff_1500px.jpg"
    assert textures.scaled_size(4096, 2048, 1024) == (1024, 512)
    assert textures.scaled_size(512, 512, 1024) == (512, 512)


def test_polyhaven_build_files_and_role_errors() -> None:
    entry = _manifest().by_id()["desk"]
    api = {"gltf": {"2k": {"gltf": {"url": "https://dl.invalid/gltf/2k/desk_src/desk_src_2k.gltf", "size": 10,
                                    "md5": "a" * 32,
                                    "include": {"desk_src.bin": {"url": "https://dl.invalid/b", "size": 1,
                                                                 "md5": "b" * 32},
                                                "textures/desk_diff_2k.jpg": {"url": "https://dl.invalid/d",
                                                                              "size": 2, "md5": "c" * 32}}}}}}
    files = polyhaven.build_files(entry, api)
    assert [(f.path, f.role) for f in files] == [("desk_src_2k.gltf", "scene"), ("desk_src.bin", "buffer"),
                                                 ("textures/desk_diff_2k.jpg", "albedo")]
    api["gltf"]["2k"]["gltf"]["include"]["textures/desk_sss_2k.jpg"] = {"url": "https://x", "size": 1}
    with pytest.raises(polyhaven.PolyHavenError, match="no files rule"):
        polyhaven.build_files(entry, api)
    with pytest.raises(polyhaven.PolyHavenError, match="not offered"):
        polyhaven.build_files(_manifest().by_id()["wall"], {"Diffuse": {}})


def test_ambientcg_pick_download() -> None:
    entry = _manifest().by_id()["rubber"]
    response = {"assets": [{"id": "Rubber004", "downloads": [
        {"attributes": "1K-JPG", "url": "https://a/1", "size": 1, "extension": "zip"},
        {"attributes": "2K-JPG", "url": "https://a/2", "size": 2, "extension": "zip"}]}]}
    asset, dl = ambientcg.pick_download(entry, response)
    assert dl["url"] == "https://a/2" and asset["id"] == "Rubber004"
    with pytest.raises(ambientcg.AmbientCGError, match="no asset"):
        ambientcg.pick_download(entry, {"assets": []})
