"""Offline audit of game/assets: clean pipeline output passes, every kind of drift is reported."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

from dot_assets import audit, credits
from dot_assets.config import default_paths
from dot_assets.lock import load_lock
from dot_assets.manifest import load_manifest
from test_pipeline import _build, world  # noqa: F401 - `world` is a fixture

REPO = Path(__file__).resolve().parents[3]


@pytest.fixture
def built(world):  # noqa: F811 - pytest fixture injection
    m, lock, paths = world
    for asset_id in ("wall", "rubber", "desk", "sky"):
        _build(world, asset_id)
    credits.write(m, lock, paths.credits, paths.licenses)
    return world


def _audit(world) -> list[str]:  # noqa: F811
    m, lock, paths = world
    return audit.audit(m, lock, paths.game_assets, paths.credits, paths.licenses)


def test_clean_pipeline_output_passes(built) -> None:
    assert _audit(built) == []


def test_godot_companions_are_allowed_only_next_to_their_source(built) -> None:
    out = built[2].game_assets / "models" / "desk"
    (out / "desk.gltf.unwrap_cache").write_bytes(b"uv2")
    assert _audit(built) == []
    (out / "ghost.gltf.unwrap_cache").write_bytes(b"uv2")
    assert _audit(built) == ["desk: ghost.gltf.unwrap_cache is not produced by the pipeline"]


def test_stray_files_and_folders_are_reported(built) -> None:
    ga = built[2].game_assets
    (ga / "materials" / "wall" / "downloaded_from_somewhere.png").write_bytes(b"x")
    (ga / "models" / "desk" / "textures" / "desk_extra_2k.jpg").write_bytes(b"x")
    (ga / "models" / "not_in_manifest").mkdir()
    (ga / "props").mkdir()
    (ga / "_review").mkdir()
    (ga / "_review" / ".gdignore").write_text("")
    (ga / "generated").mkdir()
    (ga / ".gitattributes").write_text("*.x binary\n")
    problems = _audit(built)
    assert "wall: downloaded_from_somewhere.png is not produced by the pipeline" in problems
    assert "desk: textures/desk_extra_2k.jpg is not produced by the pipeline" in problems
    assert any(p.startswith("game/assets/models/not_in_manifest is not a manifest target") for p in problems)
    assert "game/assets/props is not produced by the asset pipeline" in problems
    assert len(problems) == 4                       # _review, generated and .gitattributes are allowed


def test_review_captures_must_be_hidden_from_godot(built) -> None:
    review_dir = built[2].game_assets / "_review"
    review_dir.mkdir()
    (review_dir / "sheet.png").write_bytes(b"png")
    assert _audit(built) == [
        "game/assets/_review has no .gdignore (Godot would import and export the review captures)"]
    (review_dir / ".gdignore").write_text("")
    assert _audit(built) == []


def test_sidecar_regressions_are_reported(built) -> None:
    ga = built[2].game_assets
    normal = ga / "materials" / "wall" / "wall_normal.jpg.import"
    normal.write_text(normal.read_text().replace("compress/normal_map=1", "compress/normal_map=0"))
    hdr = ga / "hdri" / "sky" / "sky.hdr.import"
    hdr.write_text(hdr.read_text().replace("compress/mode=2", "compress/mode=0"))
    (ga / "models" / "desk" / "textures" / "desk_diff_1k.jpg.import").unlink()
    scene = ga / "models" / "desk" / "desk.gltf.import"
    scene.write_text(scene.read_text().replace("meshes/light_baking=2", "meshes/light_baking=1"))
    problems = _audit(built)
    assert sorted(problems) == sorted([
        "wall: wall_normal.jpg.import params differ from the pipeline preset",
        "sky: sky.hdr.import params differ from the pipeline preset",
        "desk: textures/desk_diff_1k.jpg.import missing",
        "desk: desk.gltf.import params differ from the pipeline preset",
    ])


def test_completed_godot_sidecars_still_pass(built) -> None:
    """Godot rewrites sidecars with every option and a uid; the audit must accept that form."""
    sidecar = built[2].game_assets / "materials" / "wall" / "wall_normal.jpg.import"
    text = sidecar.read_text().replace('type="CompressedTexture2D"\n',
                                       'type="CompressedTexture2D"\nuid="uid://abc"\npath="res://.godot/x"\n')
    sidecar.write_text(text + "compress/high_quality=false\nroughness/mode=0\n")
    assert _audit(built) == []


def test_licence_drift_and_stale_credits_are_reported(built) -> None:
    m, lock, paths = built
    lock.assets["desk"].license = "CC-BY-4.0"
    problems = _audit(built)
    assert "desk: lock licence 'CC-BY-4.0' is not in ('CC0-1.0',)" in problems
    assert "desk: asset.json source/licence does not match the lock (run process.py --all)" in problems
    assert "CREDITS.md is stale (run process.py --credits)" in problems
    assert "licenses/provenance.json is stale (run process.py --credits)" in problems


def test_asset_json_licence_outside_allow_list(built) -> None:
    info_path = built[2].game_assets / "hdri" / "sky" / "asset.json"
    info = json.loads(info_path.read_text())
    info["license"] = "CC-BY-SA-4.0"
    info_path.write_text(json.dumps(info))
    problems = _audit(built)
    assert any(p.startswith("sky: asset.json licence 'CC-BY-SA-4.0' is not in") for p in problems)


def test_gltf_must_reference_declared_files_only(built) -> None:
    path = built[2].game_assets / "models" / "desk" / "desk.gltf"
    doc = json.loads(path.read_text())
    doc["images"][0]["uri"] = "../../elsewhere/foreign.jpg"
    doc["buffers"][0]["uri"] = "other.bin"
    path.write_text(json.dumps(doc))
    problems = _audit(built)
    assert "desk: desk.gltf references undeclared image ../../elsewhere/foreign.jpg" in problems
    assert "desk: desk.gltf references buffer other.bin instead of desk.bin" in problems


def test_missing_target_and_unpinned_lock_file(built) -> None:
    shutil.rmtree(built[2].game_assets / "materials" / "rubber")
    built[1].assets["wall"].files[0].sha256 = None
    problems = _audit(built)
    assert "rubber: materials/rubber is missing (run process.py --all)" in problems
    assert any(re.match(r"wall: lock has no sha256 for \['wall_", p) for p in problems)


def test_repository_assets_pass_the_audit() -> None:
    """The committed game/assets, CREDITS.md and provenance.json are exactly what the pipeline generates."""
    paths = default_paths()
    manifest = load_manifest(paths.manifest)
    lock = load_lock(paths.lock)
    assert audit.audit(manifest, lock, paths.game_assets, paths.credits, paths.licenses) == []


def test_repository_binaries_are_routed_to_lfs() -> None:
    """Every binary the pipeline or Godot's importer puts under game/assets must be an LFS file, never plain git."""
    if shutil.which("git") is None or not (REPO / ".git").exists():
        pytest.skip("not a git checkout")
    text_suffixes = {".gltf", ".import", ".json", ".md", ".tres"}   # dotfiles (.gitattributes, .gdignore) are text
    game_assets = REPO / "game" / "assets"
    rels = sorted({p.relative_to(REPO).as_posix() for p in game_assets.rglob("*")
                   if p.is_file() and p.suffix not in text_suffixes and not p.name.startswith(".")})
    rels.append("game/assets/models/example/example.gltf.unwrap_cache")   # written by Godot on import
    proc = subprocess.run(["git", "-C", str(REPO), "check-attr", "-z", "filter", "--stdin"],
                          input="\0".join(rels).encode("utf-8") + b"\0", capture_output=True, check=True, timeout=60)
    fields = proc.stdout.decode("utf-8").split("\0")         # -z: path NUL attribute NUL value NUL ...
    values = dict(zip(fields[0::3], fields[2::3], strict=False))
    assert len(values) == len(rels)
    assert {rel: v for rel, v in values.items() if v != "lfs"} == {}
