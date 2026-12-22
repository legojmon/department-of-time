"""A stand-in engine for tests: no model, no network, the same interface.

It writes a short tone per segment whose pitch and length follow the text and the seed, so a test can
tell segments apart and check determinism without any speech model.
"""

from __future__ import annotations

import math
import struct
import wave
from collections.abc import Mapping, Sequence
from typing import Any

from .base import EngineSpec, EngineStamp, SegmentJob, SegmentResult


class FakeEngine:
    def __init__(self, spec: EngineSpec) -> None:
        self.spec = spec
        self.calls: list[list[SegmentJob]] = []

    def synthesize(
        self, jobs: Sequence[SegmentJob], *, voice: str, language: str, params: Mapping[str, Any]
    ) -> tuple[list[SegmentResult], EngineStamp]:
        spec = self.spec
        entry = spec.voice(voice)
        spec.language_code(language)
        self.calls.append(list(jobs))
        rate = spec.sample_rate
        results = []
        for job in jobs:
            seconds = max(0.2, 0.08 * len(job.text) / job.speed)
            frequency = 180.0 + job.seed % 220
            count = int(seconds * rate)
            frames = b"".join(
                struct.pack("<h", int(9000 * math.sin(2 * math.pi * frequency * n / rate))) for n in range(count)
            )
            job.out_path.parent.mkdir(parents=True, exist_ok=True)
            with wave.open(str(job.out_path), "wb") as wf:
                wf.setnchannels(1)
                wf.setsampwidth(2)
                wf.setframerate(rate)
                wf.writeframes(frames)
            results.append(SegmentResult(path=job.out_path, sample_rate=rate, seconds=count / rate))
        stamp = EngineStamp(
            engine=spec.id,
            package=spec.package,
            package_version=spec.package_version,
            runtime=dict(spec.runtime),
            checkpoint_repo=spec.checkpoint_repo,
            checkpoint_revision=spec.checkpoint_revision,
            checkpoint_sha256=dict(spec.checkpoint_files),
            voice=voice,
            voice_kind=entry.kind,
            voice_sha256=entry.sha256,
            params={**spec.defaults, **{k: v for k, v in params.items() if v is not None}},
            threads=1,
        )
        return results, stamp
