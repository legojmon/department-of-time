"""Optional: import promoted files with the real Godot binary and read back their GPU formats.

Runs only when ``DOT_GODOT`` points to a Godot 4.8 console binary (skipped in CI, which has no Godot).
The temporary repository's ``game/`` is a throwaway Godot project, never the real one.
"""

from __future__ import annotations

import os
import subprocess
from pathlib import Path

import pytest

from conftest import QueueFn, poster_request, texture_request
from dot_imagegen.paths import RepoPaths
from dot_imagegen.promote import promote, texture
from dot_imagegen.review import approve, human_edit

pytestmark = pytest.mark.godot

GODOT = os.environ.get("DOT_GODOT")

CHECK = '''extends SceneTree

const FILES := {
	"res://assets/generated/textures/t/t_albedo.png": Image.FORMAT_DXT1,
	"res://assets/generated/textures/t/t_normal.png": Image.FORMAT_RGTC_RG,
	"res://assets/generated/textures/t/t_orm.png": Image.FORMAT_DXT1,
	"res://assets/generated/decals/d.png": Image.FORMAT_DXT5,
	"res://assets/generated/paper/p.png": Image.FORMAT_DXT1,
}

func _init() -> void:
	var failures := 0
	for path: String in FILES:
		var tex := load(path) as Texture2D
		var expected: int = FILES[path]
		var ok: bool = tex != null and tex.get_image().get_format() == expected and tex.get_image().has_mipmaps()
		print("%s %s" % ["OK" if ok else "FAIL", path])
		if not ok:
			failures += 1
	print("RESULT failures=", failures)
	quit(1 if failures else 0)
'''


@pytest.mark.skipif(not GODOT, reason="set DOT_GODOT to a Godot 4.8 console binary to run")
def test_promoted_files_import_with_expected_formats(repo: RepoPaths, queue_api: QueueFn) -> None:
    (repo.game / "project.godot").write_text(
        'config_version=5\n\n[application]\n\nconfig/name="imagegen import test"\n\n'
        '[rendering]\n\nrendering_device/driver.windows="vulkan"\n', encoding="utf-8")
    [tex] = queue_api([texture_request(params={"n": 1})], name="tex")
    [dec] = queue_api([{"id": "dc001", "use": "decal", "subject": "stain", "template": "T08_grime_decal",
                        "ship_intent": "candidate", "params": {"n": 1},
                        "slots": {"decal_type": "water stain", "shape": "round", "story": "a leak"}}],
                      name="dec", alpha=True)
    [pst] = queue_api([poster_request(params={"n": 1})], name="pst")
    for img in (tex, dec, pst):
        approve(repo, img.stem, by="test", all_checks=True)
    human_edit(repo, pst.stem, by="test", what="plate quad with Label3D text")
    texture(repo, tex.stem, "game/assets/generated/textures/t/t", size=512)
    promote(repo, dec.stem, "game/assets/generated/decals/d.png")
    promote(repo, pst.stem, "game/assets/generated/paper/p.png")
    (repo.game / "check.gd").write_text(CHECK, encoding="utf-8")
    godot = Path(str(GODOT))
    imp = subprocess.run([str(godot), "--headless", "--path", str(repo.game), "--import"],
                         capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    assert imp.returncode == 0, imp.stdout + imp.stderr
    run = subprocess.run([str(godot), "--headless", "--path", str(repo.game), "-s", "res://check.gd"],
                         capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    assert "RESULT failures=0" in run.stdout, run.stdout + run.stderr
    assert "uid=" in (repo.ship_root / "paper" / "p.png.import").read_text(encoding="utf-8"), "Godot completed the partial .import"
