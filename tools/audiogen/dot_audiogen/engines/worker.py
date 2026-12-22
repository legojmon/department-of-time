"""Adapter that runs an engine as a worker process in the engine's own virtual environment.

The pipeline process never imports a machine-learning package. For engine ``<id>`` the adapter needs:

* the Python of the engine's environment: ``$DOT_AUDIOGEN_PYTHON_<ID>`` or
  ``.tools/audiogen/<id>/venv`` (``Scripts/python.exe`` on Windows, ``bin/python`` elsewhere);
* the checkpoint directory: ``$DOT_AUDIOGEN_MODEL_<ID>`` or ``.tools/audiogen/<id>/model``.

``.tools/`` is ignored by git; neither environments nor weights are ever committed. Before any
synthesis the adapter hashes every checkpoint file and the voice file against ``engines.yaml``;
after it, the worker's own report of package and runtime versions is compared with the pins.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
from collections.abc import Mapping, Sequence
from pathlib import Path
from typing import Any

from ..wavinfo import WavError, wav_info
from .base import EngineError, EngineSpec, EngineStamp, SegmentJob, SegmentResult, verify_checkpoint

DEFAULT_THREADS = 3
ENV_THREADS = "DOT_AUDIOGEN_THREADS"


def thread_count() -> int:
    raw = os.environ.get(ENV_THREADS, "")
    return max(1, int(raw)) if raw.isdigit() else DEFAULT_THREADS


def _env_key(prefix: str, engine_id: str) -> str:
    return f"DOT_AUDIOGEN_{prefix}_{engine_id.upper()}"


def engine_python(spec: EngineSpec, tools_dir: Path) -> Path:
    override = os.environ.get(_env_key("PYTHON", spec.id))
    if override:
        return Path(override)
    venv = tools_dir / spec.id / "venv"
    return venv / ("Scripts/python.exe" if sys.platform == "win32" else "bin/python")


def engine_model_dir(spec: EngineSpec, tools_dir: Path) -> Path:
    override = os.environ.get(_env_key("MODEL", spec.id))
    return Path(override) if override else tools_dir / spec.id / "model"


def wav_seconds(path: Path) -> tuple[int, float]:
    """(sample rate, seconds) of a WAV the worker wrote."""
    try:
        info = wav_info(path)
    except WavError as exc:
        raise EngineError(str(exc)) from exc
    return info.sample_rate, info.seconds


class WorkerEngine:
    """Runs ``workers/<id>_worker.py`` with the engine's Python."""

    def __init__(self, spec: EngineSpec, *, workers_dir: Path, tools_dir: Path, work_dir: Path) -> None:
        self.spec = spec
        self.workers_dir = workers_dir
        self.tools_dir = tools_dir
        self.work_dir = work_dir

    def synthesize(
        self, jobs: Sequence[SegmentJob], *, voice: str, language: str, params: Mapping[str, Any]
    ) -> tuple[list[SegmentResult], EngineStamp]:
        spec = self.spec
        python = engine_python(spec, self.tools_dir)
        model_dir = engine_model_dir(spec, self.tools_dir)
        script = self.workers_dir / f"{spec.id}_worker.py"
        if not python.is_file():
            raise EngineError(
                f"{spec.id}: no engine environment at {python}; see docs/tech/audiogen-pipeline.md (setup) "
                f"or set {_env_key('PYTHON', spec.id)}"
            )
        if not script.is_file():
            raise EngineError(f"{spec.id}: worker script {script} is missing")
        checkpoint = verify_checkpoint(spec, model_dir, voice)
        entry = spec.voice(voice)
        threads = thread_count()
        merged = {**spec.defaults, **{k: v for k, v in params.items() if v is not None}}
        self.work_dir.mkdir(parents=True, exist_ok=True)
        job_file = self.work_dir / "job.json"
        stamp_file = self.work_dir / "stamp.json"
        stamp_file.unlink(missing_ok=True)
        job_file.write_text(
            json.dumps(
                {
                    "model_dir": str(model_dir),
                    "voice": voice,
                    "voice_file": entry.file,
                    "language": spec.language_code(language),
                    "threads": threads,
                    "params": merged,
                    "segments": [
                        {"text": j.text, "seed": j.seed, "speed": j.speed, "out": str(j.out_path)} for j in jobs
                    ],
                },
                ensure_ascii=False,
                indent=2,
            ),
            encoding="utf-8",
        )
        env = {
            **os.environ,
            "OMP_NUM_THREADS": str(threads),
            "MKL_NUM_THREADS": str(threads),
            "PYTHONUTF8": "1",
            "PYTHONIOENCODING": "utf-8",
            "HF_HUB_OFFLINE": "1",
        }
        proc = subprocess.run(
            [str(python), "-I", "-X", "utf8", str(script), str(job_file), str(stamp_file)],
            env=env,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
        if proc.returncode != 0 or not stamp_file.is_file():
            tail = "\n".join((proc.stderr or proc.stdout or "").strip().splitlines()[-12:])
            raise EngineError(f"{spec.id}: worker failed with exit code {proc.returncode}\n{tail}")
        report = json.loads(stamp_file.read_text(encoding="utf-8"))
        return self._check(jobs, report, checkpoint, voice, merged, threads)

    def _check(
        self,
        jobs: Sequence[SegmentJob],
        report: Mapping[str, Any],
        checkpoint: Mapping[str, str],
        voice: str,
        params: Mapping[str, Any],
        threads: int,
    ) -> tuple[list[SegmentResult], EngineStamp]:
        spec = self.spec
        if report.get("package") != spec.package or report.get("package_version") != spec.package_version:
            raise EngineError(
                f"{spec.id}: the environment runs {report.get('package')} {report.get('package_version')}, "
                f"the registry pins {spec.package} {spec.package_version}"
            )
        runtime = {str(k): str(v) for k, v in (report.get("runtime") or {}).items()}
        for name, pinned in spec.runtime.items():
            if runtime.get(name) != pinned:
                raise EngineError(f"{spec.id}: {name} is {runtime.get(name)}, the registry pins {pinned}")
        results = []
        for job in jobs:
            if not job.out_path.is_file():
                raise EngineError(f"{spec.id}: the worker did not write {job.out_path}")
            rate, seconds = wav_seconds(job.out_path)
            if seconds <= 0.05:
                raise EngineError(f"{spec.id}: {job.out_path.name} is empty ({seconds:.3f} s) for {job.text!r}")
            results.append(SegmentResult(path=job.out_path, sample_rate=rate, seconds=seconds))
        entry = spec.voice(voice)
        stamp = EngineStamp(
            engine=spec.id,
            package=spec.package,
            package_version=spec.package_version,
            runtime=runtime,
            checkpoint_repo=spec.checkpoint_repo,
            checkpoint_revision=spec.checkpoint_revision,
            checkpoint_sha256=dict(checkpoint),
            voice=voice,
            voice_kind=entry.kind,
            voice_sha256=entry.sha256,
            params=dict(params),
            threads=threads,
        )
        return results, stamp
