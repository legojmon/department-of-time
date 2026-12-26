"""audit.py: the CI gate for game/assets/generated and export presets."""

from __future__ import annotations

import json
from pathlib import Path

import pytest

import audit
from conftest import QueueFn, png_bytes, poster_request
from dot_imagegen.disclosure import render_markdown
from dot_imagegen.paths import RepoPaths
from dot_imagegen.promote import promote
from dot_imagegen.provenance import read_sidecar, write_sidecar
from dot_imagegen.review import approve, human_edit

GOOD_PRESETS = """[preset.0]

name="Windows Desktop"
platform="Windows Desktop"
export_filter="all_resources"
include_filter=""
exclude_filter="tests/*,tools/*,*.prov.json"

[preset.0.options]

binary_format/embed_pck=false
"""


def write_disclosure(repo: RepoPaths) -> None:
    repo.disclosure.parent.mkdir(parents=True, exist_ok=True)
    repo.disclosure.write_text(render_markdown(repo), encoding="utf-8")


@pytest.fixture
def shipped(repo: RepoPaths, queue_api: QueueFn) -> Path:
    [img] = queue_api([poster_request(params={"n": 1})])
    approve(repo, img.stem, by="lead", all_checks=True)
    human_edit(repo, img.stem, by="lead", what="placed in the dress-check prop scene with Label3D text")
    [target] = promote(repo, img.stem, "game/assets/generated/paper/poster.png")
    write_disclosure(repo)
    return target


def _problems(repo: RepoPaths) -> list[str]:
    findings, _ = audit.run_audit(repo)
    return [f"{f.path}: {f.problem}" for f in findings]


def _edit_sidecar(target: Path, **changes) -> None:  # type: ignore[no-untyped-def]
    sp = target.with_name(target.name + ".prov.json")
    side = read_sidecar(sp)
    for dotted, value in changes.items():
        node = side
        *parents, leaf = dotted.split("__")
        for key in parents:
            node = node[key]
        node[leaf] = value
    write_sidecar(sp, side)


def test_clean_tree_passes(repo: RepoPaths, shipped: Path) -> None:
    (repo.game / "export_presets.cfg").write_text(GOOD_PRESETS, encoding="utf-8")
    findings, counts = audit.run_audit(repo)
    assert findings == [] and counts == {"shipped_files": 1, "export_presets": 1}


def test_empty_or_missing_game_folder_passes(tmp_path: Path) -> None:
    findings, counts = audit.run_audit(RepoPaths(root=tmp_path))
    assert findings == [] and counts["shipped_files"] == 0


def test_file_without_sidecar_fails(repo: RepoPaths) -> None:
    stray = repo.ship_root / "textures" / "stray.png"
    stray.parent.mkdir(parents=True)
    stray.write_bytes(png_bytes(64, 64))
    assert any("stray.png: no provenance sidecar" in p for p in _problems(repo))


def test_any_file_type_needs_a_sidecar(repo: RepoPaths) -> None:
    (repo.ship_root / "notes.txt").write_text("hello", encoding="utf-8")
    assert any("notes.txt: no provenance sidecar" in p for p in _problems(repo))


def test_changed_file_fails(repo: RepoPaths, shipped: Path) -> None:
    shipped.write_bytes(png_bytes(1024, 1456, seed=99))
    assert any("changed after it was cleared" in p for p in _problems(repo))


@pytest.mark.parametrize("changes, message", [
    ({"review__status": "pending"}, "not approved"),
    ({"ship__clearance": "not-cleared"}, "not cleared"),
    ({"ship__intent": "concept-only"}, "concept-only"),
    ({"license__contains_generated_text": None}, "generated text not ruled out"),
    ({"license__contains_generated_text": True}, "generated text not ruled out"),
    ({"license__contains_real_person": True}, "IP flag"),
    ({"license__contains_third_party_ip": True}, "IP flag"),
    ({"license__terms_reviewed": False}, "terms not reviewed"),
    ({"review__checklist": {"matches_style_bible": True}}, "checklist incomplete"),
    ({"human_edits": [], "post": []}, "no human pass logged (R5)"),
    ({"ai_generated": "yes"}, "invalid sidecar: ai_generated"),
    ({"schema": "x/0"}, "invalid sidecar: schema"),
    ({"role": "master"}, "expected 'shipped'"),
    ({"file": "other.png"}, "describes 'other.png'"),
])
def test_policy_and_schema_failures(repo: RepoPaths, shipped: Path, changes: dict, message: str) -> None:  # type: ignore[type-arg]
    _edit_sidecar(shipped, **changes)
    problems = _problems(repo)
    assert any(message in p for p in problems), problems


def test_shipped_ai_files_must_be_in_the_disclosure(repo: RepoPaths, shipped: Path) -> None:
    """Rule R11: the Steam disclosure list is updated in the same change that ships a generated file."""
    repo.disclosure.write_text("# AI content disclosure\n\nnothing listed\n", encoding="utf-8")
    problems = _problems(repo)
    assert problems == ["game/assets/generated/paper/poster.png: not listed in docs/legal/ai-disclosure.md (R11); "
                        "run `python tools/imagegen/imagegen.py disclosure --write` and commit the result"]
    repo.disclosure.unlink()
    assert any(p.startswith("docs/legal/ai-disclosure.md: missing while 1 AI-generated file(s) ship (R11)")
               for p in _problems(repo))
    write_disclosure(repo)
    assert _problems(repo) == []


def test_human_made_files_need_no_disclosure_entry(repo: RepoPaths, shipped: Path) -> None:
    repo.disclosure.unlink()
    _edit_sidecar(shipped, ai_generated=False, license__status="human-made")
    assert _problems(repo) == []


def test_unparseable_sidecar(repo: RepoPaths, shipped: Path) -> None:
    shipped.with_name(shipped.name + ".prov.json").write_text("{not json", encoding="utf-8")
    assert any("not valid JSON" in p for p in _problems(repo))


def test_missing_master_and_import(repo: RepoPaths, shipped: Path) -> None:
    side = read_sidecar(shipped.with_name(shipped.name + ".prov.json"))
    (repo.root / side["master"]["path"]).unlink()
    shipped.with_name(shipped.name + ".import").unlink()
    problems = _problems(repo)
    assert any("is missing from art/" in p for p in problems)
    assert any("no Godot .import sidecar" in p for p in problems)


def test_orphans(repo: RepoPaths, shipped: Path) -> None:
    shipped.unlink()
    problems = _problems(repo)
    assert any("orphan sidecar" in p for p in problems) and any("orphan .import" in p for p in problems)


def test_lfs_pointer_with_matching_oid_passes(repo: RepoPaths, shipped: Path) -> None:
    sha = read_sidecar(shipped.with_name(shipped.name + ".prov.json"))["sha256"]
    shipped.write_text(f"version https://git-lfs.github.com/spec/v1\noid sha256:{sha}\nsize 1\n", encoding="utf-8")
    assert _problems(repo) == []


@pytest.mark.parametrize("exclude, ok", [
    ('exclude_filter="tests/*,*.prov.json"', True),
    ('exclude_filter="*.prov.json"', True),
    ('exclude_filter="tests/*,tools/*"', False),
    ('exclude_filter=""', False),
    ('exclude_filter="*.json.prov"', False),
    ("", False),  # key missing
])
def test_export_presets_need_the_sidecar_filter(repo: RepoPaths, exclude: str, ok: bool) -> None:
    cfg = f'[preset.0]\n\nname="Windows Desktop"\nexport_filter="all_resources"\n{exclude}\n\n[preset.0.options]\n\nx=1\n'
    (repo.game / "export_presets.cfg").write_text(cfg, encoding="utf-8")
    problems = _problems(repo)
    assert (problems == []) is ok, problems


def test_every_preset_is_checked(repo: RepoPaths) -> None:
    second = GOOD_PRESETS.replace("preset.0", "preset.1").replace("*.prov.json", "*.tmp").replace("Windows", "Linux")
    (repo.game / "export_presets.cfg").write_text(GOOD_PRESETS + "\n" + second, encoding="utf-8")
    problems = _problems(repo)
    assert len(problems) == 1 and "[preset.1]" in problems[0]


def test_main_exit_codes_and_json(repo: RepoPaths, shipped: Path, capsys: pytest.CaptureFixture[str]) -> None:
    assert audit.main(["--root", str(repo.root)]) == 0
    assert "audit: clean (1 shipped file(s)" in capsys.readouterr().out
    shipped.write_bytes(b"tampered")
    assert audit.main(["--root", str(repo.root), "--json"]) == 1
    report = json.loads(capsys.readouterr().out)
    assert report["ok"] is False and report["findings"][0]["path"] == "game/assets/generated/paper/poster.png"


def test_real_repository_passes(real_paths: RepoPaths) -> None:
    """The committed tree itself must pass (the CI job runs the same check)."""
    findings, _ = audit.run_audit(real_paths)
    assert findings == []
