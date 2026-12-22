"""Render a script manifest: engine segments -> dry masters -> processed Ogg files with sidecars.

For every line the pipeline

1. splits the reading into segments (pause and emphasis markers) and derives one seed per segment;
2. asks the speaker's engine for one WAV per segment (one engine call per speaker, model loaded once);
3. splices the segments, normalises loudness and writes the dry master (48 kHz, 24-bit) with a sidecar;
4. runs the speaker-character preset, normalises to the shipping loudness and encodes Ogg Vorbis;
5. writes the Godot ``.import`` and the provenance sidecar next to the shipped file.

A line whose request digest (text, reading, seeds, speeds, engine pins, preset, constants) equals
the one in its sidecar, and whose files still match their hashes, is skipped.
"""

from __future__ import annotations

import shutil
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from . import PROVENANCE_SCHEMA, __version__
from . import ffmpeg as ff
from .engines.base import Engine, EngineError, EngineSpec, EngineStamp, Registry, SegmentJob, SegmentResult
from .godot_import import write_import
from .manifest import Line, Script, Speaker
from .naming import master_path, segment_seed, ship_path
from .paths import RepoPaths
from .provenance import file_sha256, read_sidecar, request_digest, sidecar_path, today, write_sidecar
from .reading import Segment

EngineFactory = Callable[[EngineSpec], Engine]
MAX_LOUDNESS_PASSES = 3
LOUDNESS_STEP_LU = 0.3


class PipelineError(RuntimeError):
    """A line could not be rendered."""


@dataclass(frozen=True)
class SegmentPlan:
    index: int
    text: str
    emphasis: bool
    seed: int
    speed: float
    pause_after_ms: int
    raw_path: Path


@dataclass(frozen=True)
class LinePlan:
    line: Line
    speaker: Speaker
    segments: tuple[SegmentPlan, ...]
    master: Path
    shipped: Path
    digest: str


@dataclass(frozen=True)
class RenderedLine:
    line_id: str
    master: Path
    shipped: Path
    seconds: float
    integrated_lufs: float
    skipped: bool = False


def effective_pause(segment: Segment, following: Segment | None, speaker: Speaker) -> int:
    """Silence after ``segment``: its explicit pause, the emphasis gap at an emphasis joint, else 0."""
    if following is None:
        return 0
    if segment.pause_after_ms is not None:
        return segment.pause_after_ms
    return speaker.emphasis_gap_ms if segment.emphasis or following.emphasis else 0


class Pipeline:
    def __init__(
        self,
        paths: RepoPaths,
        registry: Registry,
        engine_factory: EngineFactory,
        *,
        runner: ff.Runner = ff.run_ffmpeg,
        date: Callable[[], str] = today,
        log: Callable[[str], None] = print,
    ) -> None:
        self.paths = paths
        self.registry = registry
        self.engine_factory = engine_factory
        self.runner = runner
        self.date = date
        self.log = log
        self._ffmpeg_version: str | None = None

    # ------------------------------------------------------------------------------ planning
    def _request(self, script: Script, line: Line, speaker: Speaker, spec: EngineSpec) -> dict[str, Any]:
        chain = ff.preset(line.preset)
        steps = speaker.steps if speaker.steps is not None else spec.defaults.get("steps")
        return {
            "audiogen": __version__,
            "language": script.language,
            "seed": script.seed,
            "line": {"id": line.id, "text": line.text, "reading": line.reading, "speed": line.speed},
            "speaker": {
                "id": speaker.id, "engine": speaker.engine, "voice": speaker.voice, "speed": speaker.speed,
                "steps": steps, "emphasis_speed": speaker.emphasis_speed, "emphasis_gap_ms": speaker.emphasis_gap_ms,
            },
            "engine": {
                "package": spec.package, "version": spec.package_version, "runtime": dict(spec.runtime),
                "revision": spec.checkpoint_revision, "files": dict(spec.checkpoint_files),
                "voice_sha256": spec.voice(speaker.voice).sha256, "defaults": dict(spec.defaults),
            },
            "master": {
                "rate": ff.MASTER_RATE, "bits": ff.MASTER_BITS, "lufs": ff.MASTER_LUFS,
                "head_ms": ff.HEAD_MS, "tail_ms": ff.TAIL_MS, "trim_db": ff.TRIM_THRESHOLD_DB,
            },
            "ship": {
                "preset": chain.id, "preset_digest": chain.digest, "lufs": ff.SHIP_LUFS,
                "ceiling": ff.PEAK_CEILING_DBTP, "limiter_margin": ff.LIMITER_MARGIN_DB, "vorbis_quality": ff.VORBIS_QUALITY,
            },
        }

    def plan(self, script: Script, line: Line) -> LinePlan:
        speaker = script.speakers[line.speaker]
        spec = self.registry.get(speaker.engine)
        spec.voice(speaker.voice)
        spec.language_code(script.language)
        work = self.paths.work_dir / script.id / line.id
        parsed = line.segments
        segments = []
        for index, segment in enumerate(parsed):
            following = parsed[index + 1] if index + 1 < len(parsed) else None
            speed = speaker.speed * line.speed * (speaker.emphasis_speed if segment.emphasis else 1.0)
            segments.append(
                SegmentPlan(
                    index=index,
                    text=segment.text,
                    emphasis=segment.emphasis,
                    seed=segment_seed(script.seed, line.id, index),
                    speed=round(speed, 4),
                    pause_after_ms=effective_pause(segment, following, speaker),
                    raw_path=work / f"seg_{index:02d}.wav",
                )
            )
        return LinePlan(
            line=line,
            speaker=speaker,
            segments=tuple(segments),
            master=master_path(self.paths.dry_root, script.language, line.id),
            shipped=ship_path(self.paths.ship_root, script.language, line.id),
            digest=request_digest(self._request(script, line, speaker, spec)),
        )

    def is_current(self, plan: LinePlan) -> bool:
        """True when the shipped file, its master and both sidecars already answer this request."""
        for path in (plan.master, plan.shipped):
            side = sidecar_path(path)
            if not path.is_file() or not side.is_file():
                return False
            try:
                record = read_sidecar(side)
            except (OSError, ValueError):
                return False
            if record.get("request_digest") != plan.digest or record.get("sha256") != file_sha256(path):
                return False
        return True

    # ----------------------------------------------------------------------------- rendering
    def render(
        self,
        script: Script,
        *,
        only: Sequence[str] | None = None,
        force: bool = False,
        allow_uncleared: bool = False,
    ) -> list[RenderedLine]:
        wanted = set(only) if only else None
        if wanted:
            unknown = sorted(wanted - {line.id for line in script.lines})
            if unknown:
                raise PipelineError(f"{script.id}: no such line(s): {', '.join(unknown)}")
        plans = [self.plan(script, line) for line in script.lines if wanted is None or line.id in wanted]
        results: dict[str, RenderedLine] = {}
        todo: list[LinePlan] = []
        for plan in plans:
            if not force and self.is_current(plan):
                record = read_sidecar(sidecar_path(plan.shipped))
                results[plan.line.id] = RenderedLine(
                    line_id=plan.line.id, master=plan.master, shipped=plan.shipped,
                    seconds=float(record["master"].get("seconds", 0.0)),
                    integrated_lufs=float(record["processing"]["measured"]["integrated_lufs"]), skipped=True,
                )
                self.log(f"  current  {plan.line.id}")
            else:
                todo.append(plan)
        by_speaker: dict[str, list[LinePlan]] = {}
        for plan in todo:
            by_speaker.setdefault(plan.speaker.id, []).append(plan)
        for speaker_id, speaker_plans in by_speaker.items():
            speaker = script.speakers[speaker_id]
            spec = self.registry.get(speaker.engine)
            if not spec.cleared and not allow_uncleared:
                raise PipelineError(
                    f"engine {spec.id!r} is not cleared for shipped files ({spec.cleared_note or 'no licence review'})"
                )
            stamp, seconds = self._synthesize(script, speaker, spec, speaker_plans)
            for plan in speaker_plans:
                results[plan.line.id] = self._finish(script, plan, spec, stamp, seconds)
        return [results[plan.line.id] for plan in plans]

    def _synthesize(
        self, script: Script, speaker: Speaker, spec: EngineSpec, plans: Sequence[LinePlan]
    ) -> tuple[EngineStamp, dict[Path, float]]:
        jobs = [
            SegmentJob(text=seg.text, seed=seg.seed, speed=seg.speed, out_path=seg.raw_path)
            for plan in plans
            for seg in plan.segments
        ]
        for job in jobs:
            job.out_path.parent.mkdir(parents=True, exist_ok=True)
            job.out_path.unlink(missing_ok=True)
        self.log(f"  engine   {spec.id} voice {speaker.voice}: {len(jobs)} segment(s) of {len(plans)} line(s)")
        engine = self.engine_factory(spec)
        outcome: tuple[list[SegmentResult], EngineStamp] = engine.synthesize(
            jobs, voice=speaker.voice, language=script.language, params={"steps": speaker.steps}
        )
        done, stamp = outcome
        if len(done) != len(jobs):
            raise EngineError(f"{spec.id}: {len(done)} result(s) for {len(jobs)} segment(s)")
        if stamp.voice_kind not in ("builtin", "designed-from-text"):
            raise EngineError(f"{spec.id}: voice kind {stamp.voice_kind!r} may not be used")
        return stamp, {result.path: result.seconds for result in done}

    def _run(self, args: Sequence[str]) -> ff.RunResult:
        return ff.checked(self.runner, args)

    def _version(self) -> str:
        if self._ffmpeg_version is None:
            self._ffmpeg_version = ff.ffmpeg_version(self.runner)
        return self._ffmpeg_version

    def _finish(
        self, script: Script, plan: LinePlan, spec: EngineSpec, stamp: EngineStamp, seconds: Mapping[Path, float]
    ) -> RenderedLine:
        paths = self.paths
        line = plan.line
        work = plan.segments[0].raw_path.parent
        names: dict[str, str] = {str(seg.raw_path): f"<work>/{seg.raw_path.name}" for seg in plan.segments}
        assembled, chained = work / "assembled.wav", work / "chained.wav"
        names.update({str(assembled): "<work>/assembled.wav", str(chained): "<work>/chained.wav"})
        names.update({str(plan.master): paths.rel(plan.master), str(plan.shipped): paths.rel(plan.shipped)})

        # --- dry master -------------------------------------------------------------------
        master_log: list[str] = []
        parts = [ff.Part(path=seg.raw_path, pause_after_ms=seg.pause_after_ms) for seg in plan.segments]
        command = ff.assemble_command(parts, assembled)
        self._run(command)
        master_log.append(ff.display(command, names))
        raw_loudness = ff.measure(self.runner, assembled)
        gain, _ = ff.gain_to(raw_loudness, ff.MASTER_LUFS)
        plan.master.parent.mkdir(parents=True, exist_ok=True)
        command = ff.master_command(assembled, plan.master, gain)
        self._run(command)
        master_log.append(ff.display(command, names))
        master_loudness = ff.measure(self.runner, plan.master)
        if master_loudness.true_peak_dbtp > -0.1:
            raise PipelineError(f"{line.id}: the dry master clips ({master_loudness.true_peak_dbtp:.2f} dBTP)")
        master_seconds = ff.wav_duration(plan.master)

        # --- shipped file -----------------------------------------------------------------
        chain = ff.preset(line.preset)
        ship_log: list[str] = []
        command = ff.chain_command(plan.master, chained, chain)
        self._run(command)
        ship_log.append(ff.display(command, names))
        chain_loudness = ff.measure(self.runner, chained)
        gain, limit = ff.gain_to(chain_loudness, ff.SHIP_LUFS)
        plan.shipped.parent.mkdir(parents=True, exist_ok=True)
        shipped_loudness = chain_loudness
        for _ in range(MAX_LOUDNESS_PASSES):
            command = ff.encode_command(chained, plan.shipped, gain, limit=limit)
            self._run(command)
            shipped_loudness = ff.measure(self.runner, plan.shipped)
            error = ff.SHIP_LUFS - shipped_loudness.integrated_lufs
            if abs(error) <= LOUDNESS_STEP_LU or not limit:
                break
            gain = round(gain + error, 2)  # the limiter took some loudness away: push into it and re-encode
        ship_log.append(ff.display(command, names))
        if abs(ff.SHIP_LUFS - shipped_loudness.integrated_lufs) > ff.LOUDNESS_TOLERANCE_LU:
            raise PipelineError(
                f"{line.id}: shipped loudness {shipped_loudness.integrated_lufs:.2f} LUFS misses {ff.SHIP_LUFS} LUFS"
            )
        write_import(plan.shipped)

        # --- sidecars ---------------------------------------------------------------------
        script_rel = paths.rel(script.path) if script.path is not None else f"<{script.id}>"
        common: dict[str, Any] = {
            "schema": PROVENANCE_SCHEMA,
            "ai_generated": True,
            "created": self.date(),
            "request_digest": plan.digest,
            "line": {
                "id": line.id, "language": script.language, "script": script_rel, "text": line.text,
                "reading": line.reading, "speaker": line.speaker, "source": line.source,
            },
            "seed": script.seed,
            "segments": [
                {
                    "index": seg.index, "text": seg.text, "seed": seg.seed, "speed": seg.speed, "emphasis": seg.emphasis,
                    "pause_after_ms": seg.pause_after_ms, "engine_seconds": round(seconds.get(seg.raw_path, 0.0), 3),
                }
                for seg in plan.segments
            ],
            "engine": stamp.to_json(),
            "licence": {
                "code": {"id": spec.licence_code.id, "url": spec.licence_code.url},
                "weights": {"id": spec.licence_weights.id, "url": spec.licence_weights.url},
                "reviewed": spec.reviewed,
                "obligations": list(spec.obligations),
            },
            "tools": {"audiogen": __version__, "ffmpeg": self._version()},
        }
        master_block = {
            "path": paths.rel(plan.master),
            "sha256": file_sha256(plan.master),
            "sample_rate": ff.MASTER_RATE,
            "bit_depth": ff.MASTER_BITS,
            "channels": 1,
            "seconds": round(master_seconds, 3),
            "target_lufs": ff.MASTER_LUFS,
            "measured": master_loudness.to_json(),
            "commands": master_log,
        }
        write_sidecar(
            plan.master,
            {**common, "role": "master", "file": plan.master.name, "sha256": master_block["sha256"],
             "bytes": plan.master.stat().st_size, "master": master_block},
        )
        write_sidecar(
            plan.shipped,
            {
                **common,
                "role": "shipped",
                "file": plan.shipped.name,
                "sha256": file_sha256(plan.shipped),
                "bytes": plan.shipped.stat().st_size,
                "master": master_block,
                "processing": {
                    "preset": chain.id,
                    "preset_version": chain.version,
                    "preset_digest": chain.digest,
                    "summary": chain.summary,
                    "graph": chain.graph,
                    "target_lufs": ff.SHIP_LUFS,
                    "peak_ceiling_dbtp": ff.PEAK_CEILING_DBTP,
                    "limiter": limit,
                    "measured": shipped_loudness.to_json(),
                    "codec": f"libvorbis -q:a {ff.VORBIS_QUALITY}, {ff.MASTER_RATE} Hz mono",
                    "commands": ship_log,
                },
            },
        )
        shutil.rmtree(work, ignore_errors=True)
        self.log(
            f"  rendered {line.id}  {master_seconds:.2f} s  {shipped_loudness.integrated_lufs:.1f} LUFS  "
            f"{shipped_loudness.true_peak_dbtp:.1f} dBTP"
        )
        return RenderedLine(
            line_id=line.id, master=plan.master, shipped=plan.shipped, seconds=master_seconds,
            integrated_lufs=shipped_loudness.integrated_lufs,
        )
