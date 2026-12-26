"""The render pipeline with the engine and ffmpeg replaced by fakes."""

from __future__ import annotations

import json

import pytest
from conftest import FIXED_DATE, FakeRunner, Repo, script_data

from dot_audiogen import PROVENANCE_SCHEMA
from dot_audiogen import ffmpeg as ff
from dot_audiogen.naming import segment_seed
from dot_audiogen.pipeline import PipelineError
from dot_audiogen.provenance import file_sha256, read_sidecar, sidecar_path, validate


def test_render_writes_master_shipped_import_and_sidecars(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    done = repo.pipeline().render(script)
    assert [d.line_id for d in done] == ["pa.demo.enter", "pa.demo.time", "pa.demo.short"]
    ship = repo.paths.ship_root / "ko" / "pa" / "demo"
    dry = repo.paths.dry_root / "ko" / "pa" / "demo"
    assert sorted(p.name for p in ship.iterdir()) == sorted(
        f"{name}.ogg{suffix}" for name in ("enter", "time", "short") for suffix in ("", ".import", ".prov.json")
    )
    assert sorted(p.name for p in dry.iterdir()) == sorted(
        f"{name}.wav{suffix}" for name in ("enter", "time", "short") for suffix in ("", ".prov.json")
    )
    assert "loop=false" in (ship / "enter.ogg.import").read_text(encoding="utf-8")
    side = read_sidecar(ship / "time.ogg.prov.json")
    assert validate(side) == []
    assert side["schema"] == PROVENANCE_SCHEMA and side["role"] == "shipped" and side["created"] == FIXED_DATE
    assert side["sha256"] == file_sha256(ship / "time.ogg")
    assert side["line"] == {
        "id": "pa.demo.time", "language": "ko", "script": "audio/vo/scripts/demo_ko.yaml",
        "text": "현재 시각은 16시 47분입니다.", "reading": "현재 시각은 *십육 시 사십칠 분*입니다.", "speaker": "pa", "source": "",
    }  # fmt: skip
    assert side["engine"]["name"] == "fake1" and side["engine"]["package_version"] == "1.0.0"
    assert side["engine"]["voice"]["id"] == "A" and side["engine"]["voice"]["kind"] == "builtin"
    assert side["engine"]["checkpoint"]["revision"] == "abc123" and side["engine"]["checkpoint"]["sha256"]
    assert side["licence"]["weights"] == {"id": "OpenRAIL-M", "url": "https://example.org/weights"}
    assert side["seed"] == 1848
    assert side["master"]["path"] == "audio/vo/dry/ko/pa/demo/time.wav"
    assert side["master"]["sha256"] == file_sha256(dry / "time.wav")
    assert (side["master"]["sample_rate"], side["master"]["bit_depth"]) == (48000, 24)
    processing = side["processing"]
    assert processing["preset"] == "ceiling_pa" and processing["graph"] == ff.preset("ceiling_pa").graph
    assert processing["target_lufs"] == ff.SHIP_LUFS and processing["measured"]["integrated_lufs"] == -18.1
    assert processing["commands"][0].startswith("ffmpeg ")
    assert "audio/vo/dry/ko/pa/demo/time.wav" in processing["commands"][0]
    assert processing["commands"][-1].endswith("game/assets/audio/vo/ko/pa/demo/time.ogg")
    assert repo.root.parent.name not in json.dumps(side), "sidecars hold repository-relative paths only"
    master_side = read_sidecar(dry / "time.wav.prov.json")
    assert validate(master_side) == [] and master_side["role"] == "master" and "processing" not in master_side
    assert master_side["request_digest"] == side["request_digest"]
    assert not (repo.paths.work_dir / "demo_ko" / "pa.demo.time").exists(), "scratch segments are removed"


def test_segments_seeds_speeds_and_pauses(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    repo.pipeline().render(script)
    assert len(repo.engines) == 1 and len(repo.engines[0].calls) == 1, "one engine call per speaker"
    jobs = repo.engines[0].calls[0]
    assert [job.text for job in jobs] == [
        "첫 과제입니다.", "출구로 나가십시오.", "현재 시각은", "십육 시 사십칠 분", "입니다.", "반출 결재.",
    ]  # fmt: skip
    assert jobs[0].seed == segment_seed(1848, "pa.demo.enter", 0)
    assert jobs[1].seed == segment_seed(1848, "pa.demo.enter", 1)
    assert jobs[3].seed == segment_seed(1848, "pa.demo.time", 1)
    assert [job.speed for job in jobs] == [0.9, 0.9, 0.9, 0.81, 0.9, 0.9]  # emphasis is spoken slower
    side = read_sidecar(sidecar_path(repo.paths.ship_root / "ko" / "pa" / "demo" / "time.ogg"))
    assert [(s["text"], s["emphasis"], s["pause_after_ms"]) for s in side["segments"]] == [
        ("현재 시각은", False, 100),
        ("십육 시 사십칠 분", True, 100),
        ("입니다.", False, 0),
    ]
    enter = read_sidecar(sidecar_path(repo.paths.ship_root / "ko" / "pa" / "demo" / "enter.ogg"))
    assert [s["pause_after_ms"] for s in enter["segments"]] == [400, 0]
    graphs = [call[call.index("-filter_complex") + 1] for call in repo.runner.calls if "-filter_complex" in call]
    assert len(graphs) == 3 and "apad=pad_dur=0.400[s0]" in graphs[0] and "apad=pad_dur=0.100[s0]" in graphs[1]


def test_rendering_twice_gives_the_same_bytes_and_skips_current_lines(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    repo.pipeline().render(script)
    files = sorted(p for p in repo.root.rglob("*") if p.suffix in (".ogg", ".wav"))
    before = {p: p.read_bytes() for p in files}
    again = repo.pipeline().render(script)
    assert all(line.skipped for line in again) and len(repo.engines) == 1, "nothing to do the second time"
    forced = repo.pipeline().render(script, force=True)
    assert not any(line.skipped for line in forced)
    assert {p: p.read_bytes() for p in files} == before, "same request, same bytes"


def test_editing_one_line_renders_only_that_line(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    repo.pipeline().render(script)
    data = script_data()
    data["lines"][2]["text"] = "반입 결재."
    data["lines"].insert(0, {"id": "pa.demo.new", "text": "새 직원이 배정되었습니다."})
    changed = repo.load(repo.write_script(data))
    result = {line.line_id: line.skipped for line in repo.pipeline().render(changed)}
    assert result == {"pa.demo.new": False, "pa.demo.enter": True, "pa.demo.time": True, "pa.demo.short": False}
    assert [job.text for job in repo.engines[-1].calls[0]] == ["새 직원이 배정되었습니다.", "반입 결재."]


def test_only_selects_lines_and_rejects_unknown_ids(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    done = repo.pipeline().render(script, only=["pa.demo.short"])
    assert [d.line_id for d in done] == ["pa.demo.short"]
    assert not (repo.paths.ship_root / "ko" / "pa" / "demo" / "enter.ogg").exists()
    with pytest.raises(PipelineError, match="no such line"):
        repo.pipeline().render(script, only=["pa.demo.missing"])


def test_uncleared_engine_is_refused(repo: Repo) -> None:
    data = script_data()
    data["speakers"]["pa"]["engine"] = "unclear1"
    script = repo.load(repo.write_script(data))
    with pytest.raises(PipelineError, match="not cleared"):
        repo.pipeline().render(script)
    assert not repo.paths.ship_root.exists()


def test_a_tampered_file_is_rendered_again(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    repo.pipeline().render(script)
    target = repo.paths.ship_root / "ko" / "pa" / "demo" / "short.ogg"
    original = target.read_bytes()
    target.write_bytes(b"edited by hand")
    result = {line.line_id: line.skipped for line in repo.pipeline().render(script)}
    assert result["pa.demo.short"] is False and result["pa.demo.enter"] is True
    assert target.read_bytes() == original


def test_loudness_miss_is_an_error_and_limiter_loss_is_corrected(repo: Repo) -> None:
    script = repo.load(repo.write_script())
    repo.runner = FakeRunner(ship_lufs=-21.0)
    with pytest.raises(PipelineError, match="misses"):
        repo.pipeline().render(script, only=["pa.demo.short"])
    encodes = [call for call in repo.runner.calls if "libvorbis" in call]
    gains = [call[call.index("-af") + 1].split(",")[0] for call in encodes]
    assert gains == ["volume=11.50dB", "volume=14.50dB", "volume=17.50dB"], "each pass pushes further into the limiter"
