"""review.py helpers that decide pass/fail and what is copied back (no Godot needed)."""

from __future__ import annotations

from pathlib import Path

import review

GODOT_LOG = """Godot Engine v4.8.stable.official.6b1d9928d - https://godotengine.org
[   0% ] first_scan_filesystem | Started Project initialization (5 steps)
WARNING: Ignoring unsupported header information in HDR: GAMMA=1.
   at: load_image (modules/hdr/image_loader_hdr.cpp:72)
ERROR: Failed loading resource: res://assets/x.png.
     at: _load (core/io/resource_loader.cpp:300)
SCRIPT ERROR: Parse Error: Identifier "foo" not declared in the current scope.
USER WARNING: something the project printed
some line mentioning WARNING: in the middle is not an engine message
"""


def test_issues_finds_every_engine_warning_and_error_with_location() -> None:
    found = review.issues(GODOT_LOG)
    assert len(found) == 4
    assert found[0] == ("WARNING: Ignoring unsupported header information in HDR: GAMMA=1. "
                        "at: load_image (modules/hdr/image_loader_hdr.cpp:72)")
    assert found[1].startswith("ERROR: Failed loading resource") and found[1].endswith("resource_loader.cpp:300)")
    assert found[2].startswith("SCRIPT ERROR: Parse Error")
    assert found[3] == "USER WARNING: something the project printed"
    assert review.issues("Godot Engine v4.8\nImport done\n") == []


def _tree(root: Path, files: dict[str, bytes]) -> None:
    for rel, data in files.items():
        p = root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)


def test_write_back_copies_sidecars_and_unwrap_caches_of_existing_sources(tmp_path: Path) -> None:
    game = tmp_path / "game_assets"
    project = tmp_path / "proj"
    _tree(game, {"models/desk/desk.gltf": b"{}", "models/desk/desk.gltf.import": b"[remap]\n",
                 "materials/wall/wall_albedo.jpg": b"jpg"})
    _tree(project / "assets", {
        "models/desk/desk.gltf.import": b"[remap]\nuid=\"uid://x\"\n",
        "models/desk/desk.gltf.unwrap_cache": b"\x00uv2",
        "materials/wall/wall_albedo.jpg.import": b"[remap]\nuid=\"uid://y\"\n",
        "models/gone/gone.gltf.unwrap_cache": b"\x00stale",      # source no longer in game/assets
        "models/desk/desk.gltf": b"{}",
    })
    assert review.write_back(project, game) == 3
    assert (game / "models/desk/desk.gltf.unwrap_cache").read_bytes() == b"\x00uv2"
    assert b"uid://y" in (game / "materials/wall/wall_albedo.jpg.import").read_bytes()
    assert not (game / "models/gone").exists()
    assert review.write_back(project, game) == 0              # idempotent


def test_mirror_skips_review_captures_and_keeps_godot_companions(tmp_path: Path) -> None:
    src = tmp_path / "src"
    dst = tmp_path / "dst"
    _tree(src, {"models/desk/desk.gltf": b"{}", "_review/sheet.png": b"png"})
    _tree(dst, {"models/desk/desk.gltf.unwrap_cache": b"uv2", "models/old/old.gltf": b"{}"})
    copied, removed = review.mirror(src, dst)
    assert (copied, removed) == (1, 1)
    assert (dst / "models/desk/desk.gltf.unwrap_cache").exists()
    assert not (dst / "_review").exists() and not (dst / "models/old").exists()
