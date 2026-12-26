"""Script manifest validation."""

from __future__ import annotations

from typing import Any

import pytest
from conftest import REPO_ROOT, TOOL_DIR, Repo, script_data

from dot_audiogen import ffmpeg as ff
from dot_audiogen.engines.base import load_registry
from dot_audiogen.loc import read_table
from dot_audiogen.manifest import ManifestError, load_script, parse_script


def _problems(data: dict[str, Any], **kwargs: Any) -> list[str]:
    with pytest.raises(ManifestError) as caught:
        parse_script(data, engines=frozenset({"fake1"}), presets=frozenset(ff.PRESETS), **kwargs)
    return caught.value.problems


def test_valid_manifest_loads(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    assert script.id == "demo_ko" and script.language == "ko" and script.seed == 1848
    assert [line.id for line in script.lines] == ["pa.demo.enter", "pa.demo.time", "pa.demo.short"]
    short = script.line("pa.demo.short")
    assert short.reading == short.text and short.speaker == "pa" and short.preset == "ceiling_pa"
    assert script.speakers["pa"].speed == 0.9


def test_file_name_must_equal_id(repo: Repo) -> None:
    path = repo.write_script()
    renamed = path.with_name("other_ko.yaml")
    path.rename(renamed)
    with pytest.raises(ManifestError, match="must equal the file name"):
        repo.load(renamed)


def test_unknown_engine_preset_and_speaker_are_reported_together() -> None:
    data = script_data()
    data["speakers"]["pa"]["engine"] = "elevenlabs"
    data["lines"][0]["preset"] = "cathedral"
    data["lines"][2]["speaker"] = "director"
    problems = _problems(data)
    assert any("not in the engine registry" in p for p in problems)
    assert any("preset 'cathedral'" in p for p in problems)
    assert any("speaker 'director'" in p for p in problems)


def test_digits_without_reading_fail() -> None:
    data = script_data()
    del data["lines"][1]["reading"]
    assert any("R3" in p and "pa.demo.time" in p for p in _problems(data))


def test_reading_that_changes_the_text_fails_unless_declared() -> None:
    data = script_data()
    data["lines"][0]["reading"] = "첫 과제입니다. 입구로 나가십시오."
    assert any("R4" in p for p in _problems(data))
    data["lines"][0]["reading_free"] = True
    assert any("reading_free needs a note" in p for p in _problems(data))
    data["lines"][0]["note"] = "the old tape says entrance"
    assert parse_script(data, engines=frozenset({"fake1"}), presets=frozenset(ff.PRESETS)).line("pa.demo.enter").reading_free


@pytest.mark.parametrize(
    ("mutate", "expected"),
    [
        (lambda d: d.update(schema="dot.audiogen.script/0"), "schema must be"),
        (lambda d: d.update(seed=-1), "seed must be"),
        (lambda d: d.update(language="korean"), "language must be"),
        (lambda d: d.update(voice="M2"), "unknown top-level key"),
        (lambda d: d["lines"].append(dict(d["lines"][2])), "duplicate id"),
        (lambda d: d["lines"][2].update(id="Enter"), "dotted translation key"),
        (lambda d: d["lines"][2].update(text=" 반출 결재. "), "without surrounding whitespace"),
        (lambda d: d["lines"][2].update(pitch=2), "unknown key(s) pitch"),
        (lambda d: d["lines"][2].update(speed=3.0), "speed must be between"),
        (lambda d: d["speakers"]["pa"].update(speed=2.5), "speakers.pa.speed"),
        (lambda d: d["speakers"]["pa"].update(steps=0), "speakers.pa.steps"),
        (lambda d: d["speakers"]["pa"].update(clone_from="boss.wav"), "unknown key(s) clone_from"),
        (lambda d: d.update(lines=[]), "lines must be a non-empty list"),
    ],
)
def test_invalid_manifests(mutate: Any, expected: str) -> None:
    data = script_data()
    mutate(data)
    assert any(expected in p for p in _problems(data)), expected


def test_the_committed_manifests_validate_against_the_real_registry() -> None:
    registry = load_registry(TOOL_DIR / "engines.yaml")
    scripts = sorted((REPO_ROOT / "audio" / "vo" / "scripts").glob("*.yaml"))
    assert scripts, "audio/vo/scripts holds no manifest"
    _, table, problems = read_table(REPO_ROOT / "game" / "loc" / "vo.csv")
    assert problems == []
    for path in scripts:
        script = load_script(path, engines=registry.ids, presets=frozenset(ff.PRESETS))
        for speaker in script.speakers.values():
            spec = registry.get(speaker.engine)
            assert spec.cleared, f"{speaker.id} uses an engine that is not cleared"
            assert spec.voice(speaker.voice).kind in ("builtin", "designed-from-text")
        for line in script.lines:
            assert table[line.id][script.language] == line.text
            assert table[line.id]["en"].strip()
