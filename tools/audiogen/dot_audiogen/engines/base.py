"""Engine interface, the pinned engine registry and checkpoint verification."""

from __future__ import annotations

import hashlib
import re
from collections.abc import Mapping, Sequence
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Protocol

import yaml

from .. import ENGINES_SCHEMA

VOICE_KINDS = ("builtin", "designed-from-text")
_HEX64 = re.compile(r"^[0-9a-f]{64}$")
_DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


class EngineError(RuntimeError):
    """An engine cannot run or produced something the pipeline will not accept."""


@dataclass(frozen=True)
class SegmentJob:
    """One piece of text to speak. ``speed`` is relative to the engine's natural pace (1.0)."""

    text: str
    seed: int
    speed: float
    out_path: Path


@dataclass(frozen=True)
class SegmentResult:
    path: Path
    sample_rate: int
    seconds: float


@dataclass(frozen=True)
class Licence:
    id: str
    url: str
    evidence: str = ""  # file under audio/licences/ that quotes the decisive text


@dataclass(frozen=True)
class Voice:
    id: str
    kind: str
    sha256: str | None = None  # of the voice file, when the voice is a file of the checkpoint
    file: str | None = None
    description: str = ""


@dataclass(frozen=True)
class EngineSpec:
    """One registry entry: everything provenance records about an engine."""

    id: str
    adapter: str
    display: str
    cleared: bool
    cleared_note: str
    package: str
    package_version: str
    runtime: Mapping[str, str]
    checkpoint_repo: str
    checkpoint_revision: str
    checkpoint_files: Mapping[str, str]
    sample_rate: int
    languages: Mapping[str, str]
    voices: Mapping[str, Voice]
    licence_code: Licence
    licence_weights: Licence
    obligations: tuple[str, ...]
    reviewed: str
    defaults: Mapping[str, Any] = field(default_factory=dict)

    def voice(self, voice_id: str) -> Voice:
        try:
            return self.voices[voice_id]
        except KeyError as exc:
            raise EngineError(f"engine {self.id!r} has no voice {voice_id!r}; one of {', '.join(sorted(self.voices))}") from exc

    def language_code(self, language: str) -> str:
        try:
            return self.languages[language]
        except KeyError as exc:
            raise EngineError(f"engine {self.id!r} does not speak {language!r}") from exc


@dataclass(frozen=True)
class Registry:
    reviewed: str
    engines: Mapping[str, EngineSpec]

    def get(self, engine_id: str) -> EngineSpec:
        try:
            return self.engines[engine_id]
        except KeyError as exc:
            raise EngineError(f"unknown engine {engine_id!r}; registry has {', '.join(sorted(self.engines))}") from exc

    @property
    def ids(self) -> frozenset[str]:
        return frozenset(self.engines)


@dataclass(frozen=True)
class EngineStamp:
    """What actually ran, as reported by the worker and checked against the registry."""

    engine: str
    package: str
    package_version: str
    runtime: Mapping[str, str]
    checkpoint_repo: str
    checkpoint_revision: str
    checkpoint_sha256: Mapping[str, str]
    voice: str
    voice_kind: str
    voice_sha256: str | None
    params: Mapping[str, Any]
    threads: int

    def to_json(self) -> dict[str, Any]:
        return {
            "name": self.engine,
            "package": self.package,
            "package_version": self.package_version,
            "runtime": dict(self.runtime),
            "checkpoint": {
                "repo": self.checkpoint_repo,
                "revision": self.checkpoint_revision,
                "sha256": dict(self.checkpoint_sha256),
            },
            "voice": {"id": self.voice, "kind": self.voice_kind, "sha256": self.voice_sha256},
            "params": dict(self.params),
            "threads": self.threads,
        }


class Engine(Protocol):
    """What the pipeline needs from an engine adapter."""

    spec: EngineSpec

    def synthesize(
        self, jobs: Sequence[SegmentJob], *, voice: str, language: str, params: Mapping[str, Any]
    ) -> tuple[list[SegmentResult], EngineStamp]:
        """Write one WAV per job (any sample rate, mono) and say what produced them."""
        ...


# ------------------------------------------------------------------------------------ registry
def _licence(raw: Any, where: str, problems: list[str]) -> Licence:
    if not isinstance(raw, dict) or not isinstance(raw.get("id"), str) or not isinstance(raw.get("url"), str):
        problems.append(f"{where}: needs id and url")
        return Licence(id="", url="")
    if not raw["url"].startswith("https://"):
        problems.append(f"{where}.url: must be an https URL of the licensor's own page")
    return Licence(id=raw["id"], url=raw["url"], evidence=str(raw.get("evidence", "")))


def parse_registry(data: Any) -> Registry:
    problems: list[str] = []
    if not isinstance(data, dict) or data.get("schema") != ENGINES_SCHEMA:
        raise EngineError(f"engine registry: schema must be {ENGINES_SCHEMA!r}")
    reviewed = str(data.get("reviewed", ""))
    if not _DATE.match(reviewed):
        problems.append("reviewed: must be YYYY-MM-DD")
    engines: dict[str, EngineSpec] = {}
    raw_engines = data.get("engines")
    if not isinstance(raw_engines, dict) or not raw_engines:
        raise EngineError("engine registry: engines must be a non-empty mapping")
    for eid, body in raw_engines.items():
        where = f"engines.{eid}"
        if not isinstance(body, dict):
            problems.append(f"{where}: must be a mapping")
            continue
        package = body.get("package", {})
        checkpoint = body.get("checkpoint", {})
        licence = body.get("licence", {})
        if not isinstance(package, dict) or not isinstance(checkpoint, dict) or not isinstance(licence, dict):
            problems.append(f"{where}: package, checkpoint and licence must be mappings")
            continue
        files = checkpoint.get("files", {})
        if not isinstance(files, dict) or not files:
            problems.append(f"{where}.checkpoint.files: list every file with its sha256")
            files = {}
        for name, digest in files.items():
            if not isinstance(digest, str) or not _HEX64.match(digest):
                problems.append(f"{where}.checkpoint.files[{name}]: sha256 must be 64 hex digits")
        voices: dict[str, Voice] = {}
        raw_voices = body.get("voices", {})
        if not isinstance(raw_voices, dict) or not raw_voices:
            problems.append(f"{where}.voices: at least one voice")
            raw_voices = {}
        for vid, vbody in raw_voices.items():
            vbody = vbody if isinstance(vbody, dict) else {}
            kind = vbody.get("kind")
            if kind not in VOICE_KINDS:
                problems.append(f"{where}.voices.{vid}.kind: must be one of {VOICE_KINDS} (no cloned voices)")
            digest = vbody.get("sha256")
            if digest is not None and (not isinstance(digest, str) or not _HEX64.match(digest)):
                problems.append(f"{where}.voices.{vid}.sha256: must be 64 hex digits")
            voices[str(vid)] = Voice(
                id=str(vid), kind=str(kind), sha256=digest if isinstance(digest, str) else None,
                file=vbody.get("file") if isinstance(vbody.get("file"), str) else None,
                description=str(vbody.get("description", "")),
            )
        cleared = body.get("cleared")
        if not isinstance(cleared, bool):
            problems.append(f"{where}.cleared: must be true or false")
        for key in ("adapter", "display"):
            if not isinstance(body.get(key), str) or not body.get(key):
                problems.append(f"{where}.{key}: required")
        for key in ("name", "version"):
            if not isinstance(package.get(key), str) or not package.get(key):
                problems.append(f"{where}.package.{key}: required")
        for key in ("repo", "revision"):
            if not isinstance(checkpoint.get(key), str) or not checkpoint.get(key):
                problems.append(f"{where}.checkpoint.{key}: required")
        if not isinstance(body.get("sample_rate"), int):
            problems.append(f"{where}.sample_rate: required integer")
        languages = body.get("languages", {})
        if not isinstance(languages, dict) or not languages:
            problems.append(f"{where}.languages: map our language codes to the engine's")
            languages = {}
        if not _DATE.match(str(licence.get("reviewed", ""))):
            problems.append(f"{where}.licence.reviewed: must be YYYY-MM-DD")
        obligations = licence.get("obligations", [])
        if not isinstance(obligations, list):
            problems.append(f"{where}.licence.obligations: must be a list")
            obligations = []
        engines[str(eid)] = EngineSpec(
            id=str(eid),
            adapter=str(body.get("adapter", "")),
            display=str(body.get("display", "")),
            cleared=bool(cleared),
            cleared_note=str(body.get("cleared_note", "")),
            package=str(package.get("name", "")),
            package_version=str(package.get("version", "")),
            runtime={str(k): str(v) for k, v in (package.get("runtime") or {}).items()},
            checkpoint_repo=str(checkpoint.get("repo", "")),
            checkpoint_revision=str(checkpoint.get("revision", "")),
            checkpoint_files={str(k): str(v) for k, v in files.items()},
            sample_rate=int(body.get("sample_rate", 0)) if isinstance(body.get("sample_rate"), int) else 0,
            languages={str(k): str(v) for k, v in languages.items()},
            voices=voices,
            licence_code=_licence(licence.get("code"), f"{where}.licence.code", problems),
            licence_weights=_licence(licence.get("weights"), f"{where}.licence.weights", problems),
            obligations=tuple(str(o) for o in obligations),
            reviewed=str(licence.get("reviewed", "")),
            defaults=dict(body.get("defaults") or {}),
        )
    if problems:
        raise EngineError("engine registry: " + "; ".join(problems))
    return Registry(reviewed=reviewed, engines=engines)


def load_registry(path: Path) -> Registry:
    return parse_registry(yaml.safe_load(path.read_text(encoding="utf-8")))


# ------------------------------------------------------------------------- checkpoint checks
def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify_checkpoint(spec: EngineSpec, model_dir: Path, voice: str) -> dict[str, str]:
    """Hash every pinned checkpoint file and the voice file; raise when anything differs."""
    if not model_dir.is_dir():
        raise EngineError(f"{spec.id}: model directory {model_dir} does not exist")
    found: dict[str, str] = {}
    for name, expected in spec.checkpoint_files.items():
        target = model_dir / name
        if not target.is_file():
            raise EngineError(f"{spec.id}: checkpoint file {name} is missing from {model_dir}")
        actual = sha256_file(target)
        if actual != expected:
            raise EngineError(f"{spec.id}: {name} has sha256 {actual}, the registry pins {expected}")
        found[name] = actual
    entry = spec.voice(voice)
    if entry.file and entry.sha256:
        target = model_dir / entry.file
        if not target.is_file():
            raise EngineError(f"{spec.id}: voice file {entry.file} is missing from {model_dir}")
        actual = sha256_file(target)
        if actual != entry.sha256:
            raise EngineError(f"{spec.id}: voice {voice} has sha256 {actual}, the registry pins {entry.sha256}")
    return found
