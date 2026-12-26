"""Godot import sidecars, the subtitle table, provenance helpers and repository paths."""

from __future__ import annotations

from pathlib import Path

import pytest
from conftest import Repo

from dot_audiogen.godot_import import import_problems, render_import, write_import
from dot_audiogen.loc import LocError, parse_table, render_table
from dot_audiogen.paths import LayoutError
from dot_audiogen.provenance import file_sha256, lfs_pointer_oid, request_digest, validate, write_sidecar
from dot_audiogen.wavinfo import WavError, wav_info


def test_import_sidecar_is_ogg_vorbis_without_loop(tmp_path: Path) -> None:
    text = render_import()
    assert text.startswith(
        '[remap]\n\nimporter="oggvorbisstr"\ntype="AudioStreamOggVorbis"\n\n[params]\n\nloop=false\n'
    )
    assert import_problems(text) == []
    assert import_problems(text.replace("oggvorbisstr", "wav")) == ['importer must be "oggvorbisstr"']
    audio = tmp_path / "enter.ogg"
    audio.touch()
    target = write_import(audio)
    assert target.name == "enter.ogg.import"
    completed = text.replace(
        'type="AudioStreamOggVorbis"\n',
        'type="AudioStreamOggVorbis"\nuid="uid://abc"\npath="res://.godot/imported/x.oggvorbisstr"\n',
    )
    target.write_text(completed, encoding="utf-8")
    write_import(audio)
    assert target.read_text(encoding="utf-8") == completed, "an import that Godot completed is kept"
    target.write_text(completed.replace("loop=false", "loop=true"), encoding="utf-8")
    write_import(audio)
    assert target.read_text(encoding="utf-8") == text, "a looping import is replaced"


def test_subtitle_table_round_trip_and_problems() -> None:
    rows = {"pa.a": {"ko": "첫 과제입니다, 맞습니까?", "en": 'He said "go".'}, "pa.b": {"ko": "둘.", "en": "Two."}}
    text = render_table(["ko", "en"], rows)
    assert text.splitlines()[0] == "keys,ko,en" and "\r" not in text
    languages, table, problems = parse_table(text)
    assert (languages, table, problems) == (["ko", "en"], rows, [])
    _, table, problems = parse_table("keys,ko,en\npa.a,하나.,One.\npa.a,둘.,Two.\npa.c,셋.\n")
    assert list(table) == ["pa.a"] and len(problems) == 2
    with pytest.raises(LocError):
        parse_table("key,ko\n")


def test_lfs_pointer_hash_is_read_from_the_pointer(tmp_path: Path) -> None:
    oid = "ab" * 32
    pointer = tmp_path / "enter.ogg"
    pointer.write_text(f"version https://git-lfs.github.com/spec/v1\noid sha256:{oid}\nsize 52990\n", encoding="utf-8")
    assert lfs_pointer_oid(pointer) == oid and file_sha256(pointer) == oid
    real = tmp_path / "real.ogg"
    real.write_bytes(b"OggS" * 10)
    assert lfs_pointer_oid(real) is None and len(file_sha256(real)) == 64


def test_request_digest_ignores_key_order_only() -> None:
    assert request_digest({"a": 1, "b": {"c": 2, "d": 3}}) == request_digest({"b": {"d": 3, "c": 2}, "a": 1})
    assert request_digest({"a": 1}) != request_digest({"a": 2})


def test_invalid_sidecar_is_listed_and_never_written(tmp_path: Path) -> None:
    problems = validate({"schema": "x", "role": "draft", "ai_generated": False})
    assert any(p.startswith("schema") for p in problems) and any(p.startswith("role") for p in problems)
    assert any("ai_generated" in p for p in problems) and any(p.startswith("engine") for p in problems)
    with pytest.raises(ValueError, match="invalid sidecar"):
        write_sidecar(tmp_path / "x.ogg", {"schema": "x"})
    assert not (tmp_path / "x.ogg.prov.json").exists()


def test_paths_are_repository_relative(repo: Repo, tmp_path: Path) -> None:
    paths = repo.paths
    assert paths.rel(paths.ship_root / "ko" / "a.ogg") == "game/assets/audio/vo/ko/a.ogg"
    assert paths.res_path(paths.ship_root / "ko" / "a.ogg") == "res://assets/audio/vo/ko/a.ogg"
    assert paths.rel(paths.dry_root) == "audio/vo/dry" and paths.rel(paths.loc_csv) == "game/loc/vo.csv"
    assert paths.rel(paths.disclosure) == "docs/legal/ai-disclosure-audio.md"
    with pytest.raises(LayoutError):
        paths.rel(tmp_path / "elsewhere.ogg")
    with pytest.raises(LayoutError):
        paths.res_path(paths.dry_root / "x.wav")


def test_wav_info_reads_pcm_and_rejects_other_files(repo: Repo, tmp_path: Path) -> None:
    script = repo.load(repo.write_script())
    repo.pipeline().render(script, only=["pa.demo.short"])
    info = wav_info(repo.paths.dry_root / "ko" / "pa" / "demo" / "short.wav")
    assert (info.sample_rate, info.channels, info.bits, info.frames) == (48000, 1, 16, 4800)
    assert info.seconds == 0.1
    bad = tmp_path / "bad.wav"
    bad.write_bytes(b"OggS not a wav")
    with pytest.raises(WavError):
        wav_info(bad)


def test_listening_check_scores_text_without_punctuation() -> None:
    """The optional ASR check imports its heavy packages lazily, so its scoring is testable here."""
    import importlib.util

    from conftest import TOOL_DIR

    spec = importlib.util.spec_from_file_location("listen", TOOL_DIR / "qa" / "listen.py")
    assert spec and spec.loader
    listen = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(listen)
    assert listen.normalise("반출 결재.") == "반출결재"
    assert listen.edit_distance("반출결재", "반출결제") == 1
    assert listen.cer("반출 결재.", "반출결제") == 0.25
    assert listen.cer("잘하셨습니다. 케이크는 귀하의 것이었습니다.", "잘하셨습니다 케이크는 귀하의 것이었습니다") == 0.0
    assert listen.cer("", "아무 말") == 3.0, "an empty reference counts every heard character once"
