"""Engine registry, checkpoint verification and the worker adapter (subprocess mocked)."""

from __future__ import annotations

import hashlib
import json
import subprocess
from pathlib import Path
from typing import Any

import pytest
from conftest import TOOL_DIR, Repo, registry_data

from dot_audiogen.engines import worker as worker_module
from dot_audiogen.engines.base import EngineError, SegmentJob, load_registry, parse_registry, verify_checkpoint
from dot_audiogen.engines.fake import FakeEngine
from dot_audiogen.engines.worker import WorkerEngine


def test_the_real_registry_is_pinned_and_licensed() -> None:
    registry = load_registry(TOOL_DIR / "engines.yaml")
    assert "supertonic3" in registry.ids
    for spec in registry.engines.values():
        assert spec.package_version and spec.checkpoint_revision and spec.checkpoint_files
        assert spec.licence_code.url.startswith("https://") and spec.licence_weights.url.startswith("https://")
        assert all(voice.kind in ("builtin", "designed-from-text") for voice in spec.voices.values())
        if spec.cleared:
            assert spec.licence_code.evidence and spec.licence_weights.evidence and spec.obligations
            assert (TOOL_DIR.parent.parent / spec.licence_weights.evidence).is_file()
            assert (TOOL_DIR / "workers" / f"{spec.id}_worker.py").is_file()
            assert (TOOL_DIR / "envs" / f"{spec.id}.txt").is_file(), "pinned requirements of the engine environment"


@pytest.mark.parametrize(
    ("mutate", "expected"),
    [
        (lambda e: e["voices"]["A"].update(kind="cloned"), "no cloned voices"),
        (lambda e: e["checkpoint"]["files"].update({"model.bin": "abc"}), "sha256 must be 64 hex digits"),
        (lambda e: e["checkpoint"].update(files={}), "list every file"),
        (lambda e: e.update(cleared="yes"), "cleared: must be true or false"),
        (lambda e: e["licence"]["weights"].update(url="http://example.org"), "must be an https URL"),
        (lambda e: e["licence"].update(reviewed="last week"), "licence.reviewed"),
        (lambda e: e["package"].update(version=""), "package.version"),
        (lambda e: e.update(voices={}), "at least one voice"),
    ],
)
def test_registry_problems(mutate: Any, expected: str) -> None:
    data = registry_data()
    mutate(data["engines"]["fake1"])
    with pytest.raises(EngineError, match=expected):
        parse_registry(data)


def _checkpoint(repo: Repo, tmp_path: Path) -> Path:
    model = tmp_path / "model"
    (model / "voices").mkdir(parents=True)
    (model / "model.bin").write_bytes(b"weights")
    (model / "voices" / "A.json").write_bytes(b"voice")
    data = registry_data()
    data["engines"]["fake1"]["checkpoint"]["files"]["model.bin"] = hashlib.sha256(b"weights").hexdigest()
    data["engines"]["fake1"]["voices"]["A"]["sha256"] = hashlib.sha256(b"voice").hexdigest()
    repo.write_registry(data)
    return model


def test_verify_checkpoint_detects_changed_weights_and_voice(repo: Repo, tmp_path: Path) -> None:
    model = _checkpoint(repo, tmp_path)
    spec = repo.registry.get("fake1")
    assert verify_checkpoint(spec, model, "A") == {"model.bin": hashlib.sha256(b"weights").hexdigest()}
    (model / "voices" / "A.json").write_bytes(b"another voice")
    with pytest.raises(EngineError, match="voice A has sha256"):
        verify_checkpoint(spec, model, "A")
    (model / "model.bin").write_bytes(b"other weights")
    with pytest.raises(EngineError, match="the registry pins"):
        verify_checkpoint(spec, model, "B")
    (model / "model.bin").unlink()
    with pytest.raises(EngineError, match="is missing"):
        verify_checkpoint(spec, model, "B")
    with pytest.raises(EngineError, match="does not exist"):
        verify_checkpoint(spec, tmp_path / "nowhere", "B")


def _worker(
    repo: Repo, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, report: dict[str, Any], seen: list[Any]
) -> WorkerEngine:
    model = _checkpoint(repo, tmp_path)
    python = tmp_path / "python.exe"
    python.touch()
    script = repo.paths.workers_dir / "fake1_worker.py"
    script.parent.mkdir(parents=True)
    script.touch()
    monkeypatch.setenv("DOT_AUDIOGEN_PYTHON_FAKE1", str(python))
    monkeypatch.setenv("DOT_AUDIOGEN_MODEL_FAKE1", str(model))
    monkeypatch.setenv("DOT_AUDIOGEN_THREADS", "2")
    spec = repo.registry.get("fake1")

    def fake_run(argv: list[str], **kwargs: Any) -> subprocess.CompletedProcess[str]:
        job = json.loads(Path(argv[-2]).read_text(encoding="utf-8"))
        seen.append((argv, job, kwargs["env"]))
        FakeEngine(spec).synthesize(
            [SegmentJob(s["text"], s["seed"], s["speed"], Path(s["out"])) for s in job["segments"]],
            voice="A",
            language="ko",
            params={},
        )
        Path(argv[-1]).write_text(json.dumps(report), encoding="utf-8")
        return subprocess.CompletedProcess(argv, 0, "", "")

    monkeypatch.setattr(worker_module.subprocess, "run", fake_run)
    return WorkerEngine(
        spec, workers_dir=repo.paths.workers_dir, tools_dir=repo.paths.tools_dir, work_dir=tmp_path / "work"
    )


def test_worker_adapter_passes_the_job_and_checks_the_stamp(
    repo: Repo, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    seen: list[Any] = []
    report = {"package": "fakepkg", "package_version": "1.0.0", "runtime": {"fakert": "2.0"}, "sample_rate": 22050}
    engine = _worker(repo, tmp_path, monkeypatch, report, seen)
    jobs = [SegmentJob(text="반출 결재.", seed=7, speed=0.9, out_path=tmp_path / "work" / "seg.wav")]
    results, stamp = engine.synthesize(jobs, voice="A", language="ko", params={"steps": 12})
    argv, job, env = seen[0]
    assert argv[1:4] == ["-I", "-X", "utf8"] and argv[4].endswith("fake1_worker.py")
    assert job["voice_file"] == "voices/A.json" and job["language"] == "ko" and job["threads"] == 2
    assert job["params"] == {"steps": 12}
    assert job["segments"][0]["text"] == "반출 결재." and job["segments"][0]["seed"] == 7
    assert env["OMP_NUM_THREADS"] == "2" and env["HF_HUB_OFFLINE"] == "1", "capped threads, no network"
    assert results[0].sample_rate == 22050 and results[0].seconds > 0.2
    assert stamp.to_json()["voice"]["kind"] == "builtin" and stamp.threads == 2 and stamp.params == {"steps": 12}


def test_worker_adapter_refuses_a_different_package_or_runtime(
    repo: Repo, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    report = {"package": "fakepkg", "package_version": "1.0.1", "runtime": {"fakert": "2.0"}}
    engine = _worker(repo, tmp_path, monkeypatch, report, [])
    job = [SegmentJob("가.", 1, 1.0, tmp_path / "work" / "s.wav")]
    with pytest.raises(EngineError, match="registry pins fakepkg 1.0.0"):
        engine.synthesize(job, voice="A", language="ko", params={})
    report.update(package_version="1.0.0", runtime={"fakert": "2.1"})
    with pytest.raises(EngineError, match="fakert is 2.1"):
        engine.synthesize(job, voice="A", language="ko", params={})


def test_worker_adapter_needs_an_environment(repo: Repo, tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("DOT_AUDIOGEN_PYTHON_FAKE1", raising=False)
    engine = WorkerEngine(
        repo.registry.get("fake1"), workers_dir=repo.paths.workers_dir, tools_dir=repo.paths.tools_dir, work_dir=tmp_path
    )
    with pytest.raises(EngineError, match="no engine environment"):
        engine.synthesize([SegmentJob("가.", 1, 1.0, tmp_path / "s.wav")], voice="A", language="ko", params={})
