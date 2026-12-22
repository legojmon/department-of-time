"""Script manifests: ``audio/vo/scripts/<id>.yaml``.

A manifest lists the lines one voice session produces. A line id is the translation key the game
uses for the subtitle (``pa.edu01.enter``), so the subtitle text in ``game/loc/vo.csv`` and the
spoken file can never drift apart unnoticed: the audit compares them.

Shape::

    schema: dot.audiogen.script/1
    id: prologue_ko              # equals the file stem
    language: ko
    seed: 1848                   # base seed; every segment derives its own (naming.segment_seed)
    defaults: {speaker: pa, preset: ceiling_pa}
    speakers:
      pa: {engine: supertonic3, voice: M2, speed: 0.92, steps: 12}
    lines:
      - id: pa.time.check
        text: "현재 시각은 16시 47분입니다."
        reading: "현재 시각은 십육 시 사십칠 분입니다."
        note: "always the same time"

Optional line keys: ``speaker``, ``preset``, ``speed`` (multiplies the speaker's speed), ``reading_free``,
``source`` (where the line comes from in the design documents) and ``note``.
"""

from __future__ import annotations

import re
from collections.abc import Mapping
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import yaml

from . import SCRIPT_SCHEMA
from .reading import Segment, parse_reading, reading_problems

_ID = re.compile(r"^[a-z][a-z0-9_]*$")
_LINE_ID = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z0-9][a-z0-9_]*)+$")
_LANGUAGE = re.compile(r"^[a-z]{2}$")
MAX_SEED = 2**31 - 1
SPEED_RANGE = (0.7, 1.3)
LINE_SPEED_RANGE = (0.8, 1.25)
EMPHASIS_SPEED_RANGE = (0.7, 1.0)
GAP_RANGE_MS = (0, 400)

_TOP_KEYS = frozenset({"schema", "id", "language", "seed", "defaults", "speakers", "lines", "notes"})
_SPEAKER_KEYS = frozenset({"engine", "voice", "speed", "steps", "emphasis_speed", "emphasis_gap_ms", "description"})
_LINE_KEYS = frozenset({"id", "text", "reading", "speaker", "preset", "speed", "reading_free", "source", "note"})


class ManifestError(ValueError):
    """A manifest is invalid; ``problems`` lists every finding with its location."""

    def __init__(self, path: Path | str, problems: list[str]) -> None:
        super().__init__(f"{path}: " + "; ".join(problems))
        self.path = str(path)
        self.problems = problems


@dataclass(frozen=True)
class Speaker:
    id: str
    engine: str
    voice: str
    speed: float = 1.0
    steps: int | None = None
    emphasis_speed: float = 0.9
    emphasis_gap_ms: int = 90
    description: str = ""


@dataclass(frozen=True)
class Line:
    id: str
    text: str
    reading: str
    speaker: str
    preset: str
    speed: float = 1.0
    reading_free: bool = False
    source: str = ""
    note: str = ""

    @property
    def segments(self) -> tuple[Segment, ...]:
        return parse_reading(self.reading)


@dataclass(frozen=True)
class Script:
    id: str
    language: str
    seed: int
    speakers: Mapping[str, Speaker]
    lines: tuple[Line, ...]
    path: Path | None = field(default=None, compare=False)

    def line(self, line_id: str) -> Line:
        for candidate in self.lines:
            if candidate.id == line_id:
                return candidate
        raise KeyError(line_id)


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _in_range(value: Any, bounds: tuple[float, float]) -> bool:
    return _is_number(value) and bounds[0] <= float(value) <= bounds[1]


def _parse_speakers(raw: Any, engines: frozenset[str] | None, problems: list[str]) -> dict[str, Speaker]:
    speakers: dict[str, Speaker] = {}
    if not isinstance(raw, dict) or not raw:
        problems.append("speakers must be a non-empty mapping")
        return speakers
    for sid, body in raw.items():
        where = f"speakers.{sid}"
        if not isinstance(sid, str) or not _ID.match(sid):
            problems.append(f"{where}: id must match {_ID.pattern}")
            continue
        if not isinstance(body, dict):
            problems.append(f"{where}: must be a mapping")
            continue
        unknown = sorted(set(body) - _SPEAKER_KEYS)
        if unknown:
            problems.append(f"{where}: unknown key(s) {', '.join(unknown)}")
        engine, voice = body.get("engine"), body.get("voice")
        if not isinstance(engine, str) or not engine:
            problems.append(f"{where}.engine: required")
        elif engines is not None and engine not in engines:
            problems.append(f"{where}.engine: {engine!r} is not in the engine registry ({', '.join(sorted(engines))})")
        if not isinstance(voice, str) or not voice:
            problems.append(f"{where}.voice: required")
        speed = body.get("speed", 1.0)
        if not _in_range(speed, SPEED_RANGE):
            problems.append(f"{where}.speed: must be between {SPEED_RANGE[0]} and {SPEED_RANGE[1]}")
        steps = body.get("steps")
        if steps is not None and (not isinstance(steps, int) or isinstance(steps, bool) or not 1 <= steps <= 64):
            problems.append(f"{where}.steps: must be an integer between 1 and 64")
        emphasis_speed = body.get("emphasis_speed", 0.9)
        if not _in_range(emphasis_speed, EMPHASIS_SPEED_RANGE):
            problems.append(f"{where}.emphasis_speed: must be between {EMPHASIS_SPEED_RANGE[0]} and {EMPHASIS_SPEED_RANGE[1]}")
        gap = body.get("emphasis_gap_ms", 90)
        if not isinstance(gap, int) or isinstance(gap, bool) or not GAP_RANGE_MS[0] <= gap <= GAP_RANGE_MS[1]:
            problems.append(f"{where}.emphasis_gap_ms: must be an integer between {GAP_RANGE_MS[0]} and {GAP_RANGE_MS[1]}")
        if isinstance(engine, str) and isinstance(voice, str) and _in_range(speed, SPEED_RANGE):
            speakers[sid] = Speaker(
                id=sid,
                engine=engine,
                voice=voice,
                speed=float(speed),
                steps=steps if isinstance(steps, int) and not isinstance(steps, bool) else None,
                emphasis_speed=float(emphasis_speed) if _in_range(emphasis_speed, EMPHASIS_SPEED_RANGE) else 0.9,
                emphasis_gap_ms=gap if isinstance(gap, int) and not isinstance(gap, bool) else 90,
                description=str(body.get("description", "")),
            )
    return speakers


def _parse_lines(
    raw: Any,
    speakers: Mapping[str, Speaker],
    defaults: Mapping[str, Any],
    presets: frozenset[str] | None,
    problems: list[str],
) -> list[Line]:
    lines: list[Line] = []
    if not isinstance(raw, list) or not raw:
        problems.append("lines must be a non-empty list")
        return lines
    seen: set[str] = set()
    for index, body in enumerate(raw):
        if not isinstance(body, dict):
            problems.append(f"lines[{index}]: must be a mapping")
            continue
        lid = body.get("id")
        where = f"lines[{index}] {lid!r}"
        if not isinstance(lid, str) or not _LINE_ID.match(lid):
            problems.append(f"{where}: id must be a dotted translation key matching {_LINE_ID.pattern}")
            continue
        if lid in seen:
            problems.append(f"{where}: duplicate id")
            continue
        seen.add(lid)
        unknown = sorted(set(body) - _LINE_KEYS)
        if unknown:
            problems.append(f"{where}: unknown key(s) {', '.join(unknown)}")
        text = body.get("text")
        if not isinstance(text, str) or not text or text != text.strip() or "\n" in text:
            problems.append(f"{where}: text must be one line without surrounding whitespace")
            continue
        reading = body.get("reading")
        if reading is not None and not isinstance(reading, str):
            problems.append(f"{where}: reading must be a string")
            continue
        free = body.get("reading_free", False)
        if not isinstance(free, bool):
            problems.append(f"{where}: reading_free must be true or false")
            free = False
        note = body.get("note", "")
        if free and not (isinstance(note, str) and note.strip()):
            problems.append(f"{where}: reading_free needs a note that says why the reading respells the text")
        found = reading_problems(text, reading, free=free)
        problems.extend(f"{where}: {p}" for p in found)
        speaker = body.get("speaker", defaults.get("speaker"))
        if not isinstance(speaker, str) or speaker not in speakers:
            problems.append(f"{where}: speaker {speaker!r} is not defined under speakers")
        preset = body.get("preset", defaults.get("preset"))
        if not isinstance(preset, str) or not preset:
            problems.append(f"{where}: no preset (set defaults.preset or the line's preset)")
        elif presets is not None and preset not in presets:
            problems.append(f"{where}: preset {preset!r} is not one of {', '.join(sorted(presets))}")
        speed = body.get("speed", 1.0)
        if not _in_range(speed, LINE_SPEED_RANGE):
            problems.append(f"{where}: speed must be between {LINE_SPEED_RANGE[0]} and {LINE_SPEED_RANGE[1]}")
            speed = 1.0
        if found or not isinstance(speaker, str) or not isinstance(preset, str):
            continue
        lines.append(
            Line(
                id=lid,
                text=text,
                reading=reading if reading is not None else text,
                speaker=speaker,
                preset=preset,
                speed=float(speed),
                reading_free=free,
                source=str(body.get("source", "")),
                note=str(note) if isinstance(note, str) else "",
            )
        )
    return lines


def parse_script(
    data: Any,
    *,
    path: Path | None = None,
    engines: frozenset[str] | None = None,
    presets: frozenset[str] | None = None,
) -> Script:
    """Validate a loaded manifest and return it. Raises ``ManifestError`` listing every problem.

    ``engines`` and ``presets`` are the known names; pass None to skip those two checks.
    """
    label = path if path is not None else "<manifest>"
    problems: list[str] = []
    if not isinstance(data, dict):
        raise ManifestError(label, ["a manifest is a YAML mapping"])
    unknown = sorted(set(data) - _TOP_KEYS)
    if unknown:
        problems.append(f"unknown top-level key(s) {', '.join(str(k) for k in unknown)}")
    if data.get("schema") != SCRIPT_SCHEMA:
        problems.append(f"schema must be {SCRIPT_SCHEMA!r}")
    sid = data.get("id")
    if not isinstance(sid, str) or not _ID.match(sid):
        problems.append(f"id must match {_ID.pattern}")
    elif path is not None and path.stem != sid:
        problems.append(f"id {sid!r} must equal the file name {path.stem!r}")
    language = data.get("language")
    if not isinstance(language, str) or not _LANGUAGE.match(language):
        problems.append("language must be a two-letter code such as ko")
    seed = data.get("seed")
    if not isinstance(seed, int) or isinstance(seed, bool) or not 0 <= seed <= MAX_SEED:
        problems.append(f"seed must be an integer between 0 and {MAX_SEED}")
    defaults = data.get("defaults", {})
    if not isinstance(defaults, dict) or set(defaults) - {"speaker", "preset"}:
        problems.append("defaults may hold speaker and preset only")
        defaults = {}
    speakers = _parse_speakers(data.get("speakers"), engines, problems)
    lines = _parse_lines(data.get("lines"), speakers, defaults, presets, problems)
    if problems:
        raise ManifestError(label, problems)
    assert isinstance(sid, str) and isinstance(language, str) and isinstance(seed, int)
    return Script(id=sid, language=language, seed=seed, speakers=speakers, lines=tuple(lines), path=path)


def load_script(
    path: Path, *, engines: frozenset[str] | None = None, presets: frozenset[str] | None = None
) -> Script:
    try:
        data = yaml.safe_load(path.read_text(encoding="utf-8"))
    except yaml.YAMLError as exc:
        raise ManifestError(path, [f"not valid YAML: {exc}"]) from exc
    return parse_script(data, path=path, engines=engines, presets=presets)


def find_scripts(scripts_dir: Path) -> list[Path]:
    return sorted(scripts_dir.glob("*.yaml")) if scripts_dir.is_dir() else []
