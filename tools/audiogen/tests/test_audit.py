"""The offline gate: a clean tree passes, and each rule fails when it should."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from conftest import REPO_ROOT, TOOL_DIR, Repo, registry_data, script_data

from dot_audiogen.audit import audit_export_presets, parse_godot_cfg, run_audit
from dot_audiogen.cli import main
from dot_audiogen.paths import RepoPaths
from dot_audiogen.provenance import read_sidecar, sidecar_path


def _rules(repo: Repo) -> set[str]:
    return {finding.rule for finding in run_audit(repo.paths)[0]}


def _problems(repo: Repo) -> str:
    return "\n".join(f"[{f.rule}] {f.path}: {f.problem}" for f in run_audit(repo.paths)[0])


def _ship(repo: Repo, name: str = "short.ogg") -> Path:
    return repo.paths.ship_root / "ko" / "pa" / "demo" / name


def _edit_sidecar(repo: Repo, edit: Any) -> None:
    side_path = sidecar_path(_ship(repo))
    side = json.loads(side_path.read_text(encoding="utf-8"))
    edit(side)
    side_path.write_text(json.dumps(side, ensure_ascii=False), encoding="utf-8")


def test_clean_tree_passes(repo: Repo) -> None:
    repo.render_all()
    findings, counts = run_audit(repo.paths)
    assert findings == []
    assert counts == {"scripts": 1, "lines": 3, "shipped_files": 3, "export_presets": 0}


def test_empty_repository_passes(repo: Repo) -> None:
    assert run_audit(repo.paths)[0] == []


def test_unrendered_line_fails(repo: Repo) -> None:
    repo.load(repo.write_script())
    text = _problems(repo)
    assert "[A2]" in text and "no shipped file" in text and "no master file" in text and "[A9]" in text


def test_missing_or_broken_sidecar_fails(repo: Repo) -> None:
    repo.render_all()
    sidecar_path(_ship(repo)).unlink()
    assert "no provenance sidecar" in _problems(repo)
    sidecar_path(_ship(repo)).write_text("{not json", encoding="utf-8")
    assert "not valid JSON" in _problems(repo)


def test_changed_bytes_fail(repo: Repo) -> None:
    repo.render_all()
    _ship(repo).write_bytes(b"re-encoded by hand")
    assert _rules(repo) == {"A3"}
    (repo.paths.dry_root / "ko" / "pa" / "demo" / "enter.wav").write_bytes(b"RIFFedited")
    assert "dry master no longer matches" in _problems(repo)


def test_lfs_pointers_are_audited_without_the_audio(repo: Repo) -> None:
    repo.render_all()
    for path in [*repo.paths.ship_root.rglob("*.ogg"), *repo.paths.dry_root.rglob("*.wav")]:
        oid = read_sidecar(sidecar_path(path))["sha256"]
        path.write_text(f"version https://git-lfs.github.com/spec/v1\noid sha256:{oid}\nsize 1234\n", encoding="utf-8")
    assert run_audit(repo.paths)[0] == []


def test_manifest_edit_after_render_is_stale(repo: Repo) -> None:
    repo.render_all()
    data = script_data()
    data["lines"][2]["text"] = "반입 결재."
    script = repo.load(repo.write_script(data))
    repo.write_loc(script)
    text = _problems(repo)
    assert _rules(repo) == {"A4"} and "pa.demo.short" in text and "pa.demo.enter" not in text


def test_changed_voice_is_stale(repo: Repo) -> None:
    repo.render_all()
    data = script_data()
    data["speakers"]["pa"]["voice"] = "B"
    repo.write_script(data)
    assert "A4" in _rules(repo)


def test_engine_that_lost_clearance_or_changed_pins_fails(repo: Repo) -> None:
    repo.render_all()
    data = registry_data()
    data["engines"]["fake1"]["cleared"] = False
    repo.write_registry(data)
    assert "not cleared" in _problems(repo)
    data = registry_data()
    data["engines"]["fake1"]["licence"]["weights"]["id"] = "CC-BY-NC-4.0"
    repo.write_registry(data)
    assert "licence ids or URLs differ" in _problems(repo)
    data = registry_data()
    data["engines"]["fake1"]["checkpoint"]["revision"] = "def456"
    repo.write_registry(data)
    assert "checkpoint repo or revision differs" in _problems(repo)


def test_a_cloned_voice_can_never_pass(repo: Repo) -> None:
    repo.render_all()
    _edit_sidecar(repo, lambda side: side["engine"]["voice"].update(kind="cloned"))
    assert "cloned voices never ship" in _problems(repo)


def test_loudness_off_target_fails(repo: Repo) -> None:
    repo.render_all()
    _edit_sidecar(repo, lambda side: side["processing"]["measured"].update(integrated_lufs=-12.0))
    assert _rules(repo) == {"A6"}


def test_import_sidecar_must_exist_and_not_loop(repo: Repo) -> None:
    repo.render_all()
    imported = _ship(repo, "short.ogg.import")
    imported.write_text(imported.read_text(encoding="utf-8").replace("loop=false", "loop=true"), encoding="utf-8")
    assert "loop must be false" in _problems(repo)
    imported.unlink()
    assert "no Godot .import sidecar" in _problems(repo)


def test_orphans_fail(repo: Repo) -> None:
    repo.render_all()
    _ship(repo, "extra.ogg").write_bytes(b"OggS")
    (repo.paths.dry_root / "ko" / "old.wav").write_bytes(b"RIFF")
    (repo.paths.ship_root / "ko" / "notes.txt").write_text("x", encoding="utf-8")
    text = _problems(repo)
    assert text.count("[A8]") == 3 and "extra.ogg" in text and "old.wav" in text and "stray file" in text


def test_subtitle_table_must_match(repo: Repo) -> None:
    script = repo.render_all()
    repo.paths.loc_csv.unlink()
    assert "missing while 3 voice line(s) need subtitles" in _problems(repo)
    repo.write_loc(script, english="")
    assert _problems(repo).count("column 'en' is empty") == 3
    repo.write_loc(script)
    text = repo.paths.loc_csv.read_text(encoding="utf-8")
    repo.paths.loc_csv.write_text(
        text.replace("반출 결재.", "반출 결제.") + "pa.demo.gone,없는 줄.,Gone.\n", encoding="utf-8"
    )
    problems = _problems(repo)
    assert "pa.demo.short: column 'ko' differs from the manifest text" in problems
    assert "pa.demo.gone: subtitle row without a voice line" in problems
    assert _rules(repo) == {"A9"}


def test_disclosure_must_list_every_shipped_file(repo: Repo) -> None:
    repo.render_all()
    doc = repo.paths.disclosure
    text = doc.read_text(encoding="utf-8")
    assert "`game/assets/audio/vo/ko/pa/demo/short.ogg`" in text and "Pre-Generated" in text
    assert "fakepkg 1.0.0" in text and "MIT / OpenRAIL-M" in text and "A (builtin)" in text
    doc.write_text("\n".join(line for line in text.splitlines() if "short.ogg" not in line), encoding="utf-8")
    assert _rules(repo) == {"A10"}
    doc.unlink()
    assert "missing while 3 synthetic voice file(s) ship" in _problems(repo)


def test_licence_evidence_must_exist(repo: Repo) -> None:
    repo.render_all()
    (repo.paths.licences_dir / "weights.txt").unlink()
    assert _rules(repo) == {"A11"}


def test_export_presets_must_exclude_sidecars(repo: Repo) -> None:
    repo.render_all()
    cfg = repo.paths.export_presets
    cfg.parent.mkdir(parents=True, exist_ok=True)
    cfg.write_text(
        '[preset.0]\n\nname="Windows Desktop"\nexclude_filter="*.prov.json, *.md"\n\n[preset.0.options]\n\nx=1\n\n'
        '[preset.1]\n\nname="Linux"\nexclude_filter="*.md"\n',
        encoding="utf-8",
    )
    findings, count = audit_export_presets(repo.paths)
    assert count == 2 and len(findings) == 1 and findings[0].rule == "A12" and "Linux" in findings[0].path
    assert parse_godot_cfg(cfg.read_text(encoding="utf-8"))["preset.0"]["name"] == "Windows Desktop"
    assert _rules(repo) == {"A12"}


def test_invalid_manifest_and_registry_are_findings(repo: Repo) -> None:
    data = script_data()
    del data["lines"][1]["reading"]
    repo.write_script(data)
    assert _rules(repo) == {"A1"}
    repo.paths.engines_file.write_text("schema: nope\n", encoding="utf-8")
    assert _rules(repo) == {"A1"}


def test_cli_audit_prints_json_and_fails_on_findings(repo: Repo, capsys: Any) -> None:
    repo.load(repo.write_script())  # a manifest without rendered files: the real registry also lacks fake1
    assert main(["--root", str(repo.root), "audit", "--json"]) == 1
    report = json.loads(capsys.readouterr().out)
    assert set(report) == {"ok", "scripts", "lines", "shipped_files", "export_presets", "findings"}
    assert report["ok"] is False and report["findings"]


def test_the_committed_voice_files_pass_the_audit() -> None:
    """The repository itself is clean (reads LFS pointers when the audio is not checked out)."""
    findings, counts = run_audit(RepoPaths(root=REPO_ROOT, tool_dir=TOOL_DIR))
    assert [f"[{f.rule}] {f.path}: {f.problem}" for f in findings] == []
    assert counts["lines"] >= 14 and counts["shipped_files"] == counts["lines"]
