"""Speech engines behind one interface.

An engine turns Hangul text into a WAV file and nothing else: number spelling, pauses, splices,
trimming, resampling, loudness and the speaker-character chain all happen outside it. Each engine
runs in its own virtual environment as a worker process (``tools/audiogen/workers``), so the
pipeline needs no machine-learning packages and its tests can swap the engine for a fake.

Only engines listed in ``tools/audiogen/engines.yaml`` exist, and only those marked
``cleared: true`` may produce shipped files. The registry pins the package version and the sha256 of
every checkpoint file; an adapter refuses to synthesise when the local files differ.
"""

from __future__ import annotations

from .base import (
    Engine,
    EngineError,
    EngineSpec,
    EngineStamp,
    Registry,
    SegmentJob,
    SegmentResult,
    load_registry,
)

__all__ = [
    "Engine",
    "EngineError",
    "EngineSpec",
    "EngineStamp",
    "Registry",
    "SegmentJob",
    "SegmentResult",
    "load_registry",
]
