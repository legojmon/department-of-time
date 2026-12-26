"""Provenance sidecars: ``<file>.prov.json`` next to every dry master and every shipped file.

A sidecar says what spoke the line (engine, package version, checkpoint hashes, voice), under
which licence, from which text and reading, with which seeds, and through which ffmpeg commands.
Sidecars are development records: every Godot export preset excludes ``*.prov.json`` (ADR 0008).

Hashes of files tracked by Git LFS are read from the pointer when the object is not checked out,
so the audit runs in CI without downloading audio.
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import re
from collections.abc import Mapping
from pathlib import Path
from typing import Any

from . import PROVENANCE_SCHEMA, SIDECAR_SUFFIX

ROLES = ("master", "shipped")
VOICE_KINDS = ("builtin", "designed-from-text")
_LFS_HEADER = b"version https://git-lfs.github.com/spec/v1"
_HEX64 = re.compile(r"^[0-9a-f]{64}$")
_DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def today() -> str:
    return dt.datetime.now(dt.UTC).strftime("%Y-%m-%d")


def lfs_pointer_oid(path: Path) -> str | None:
    """sha256 recorded in a Git LFS pointer file, or None when ``path`` holds real content."""
    if path.stat().st_size > 1024:
        return None
    head = path.read_bytes()
    if not head.startswith(_LFS_HEADER):
        return None
    match = re.search(rb"^oid sha256:([0-9a-f]{64})\r?$", head, flags=re.MULTILINE)
    return match[1].decode() if match else None


def file_sha256(path: Path) -> str:
    oid = lfs_pointer_oid(path)
    if oid:
        return oid
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def sidecar_path(path: Path) -> Path:
    return path.with_name(path.name + SIDECAR_SUFFIX)


def described_path(sidecar: Path) -> Path:
    return sidecar.with_name(sidecar.name[: -len(SIDECAR_SUFFIX)])


def read_sidecar(path: Path) -> dict[str, Any]:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("a sidecar is a JSON object")
    return data


def write_sidecar(path: Path, record: Mapping[str, Any]) -> Path:
    problems = validate(record)
    if problems:
        raise ValueError(f"refusing to write an invalid sidecar for {path.name}: " + "; ".join(problems))
    target = sidecar_path(path)
    target.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    return target


def request_digest(request: Mapping[str, Any]) -> str:
    """Hash of everything that decides the sound of a line; equal digests mean nothing to redo."""
    canonical = json.dumps(request, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(canonical.encode()).hexdigest()


# --------------------------------------------------------------------------------- validation
def _need(record: Mapping[str, Any], key: str, kind: type | tuple[type, ...], where: str, problems: list[str]) -> Any:
    value = record.get(key)
    if not isinstance(value, kind) or isinstance(value, bool) and kind is not bool:
        problems.append(f"{where}{key}: missing or not {getattr(kind, '__name__', 'the right type')}")
        return None
    return value


def _hash(record: Mapping[str, Any], key: str, where: str, problems: list[str]) -> None:
    value = record.get(key)
    if not isinstance(value, str) or not _HEX64.match(value):
        problems.append(f"{where}{key}: must be a sha256 (64 hex digits)")


def validate(record: Mapping[str, Any]) -> list[str]:
    """Every way ``record`` departs from the provenance schema (empty when valid)."""
    problems: list[str] = []
    if record.get("schema") != PROVENANCE_SCHEMA:
        problems.append(f"schema: must be {PROVENANCE_SCHEMA!r}")
    role = record.get("role")
    if role not in ROLES:
        problems.append(f"role: must be one of {ROLES}")
    _need(record, "file", str, "", problems)
    _hash(record, "sha256", "", problems)
    if record.get("ai_generated") is not True:
        problems.append("ai_generated: must be true (every file of this pipeline is synthetic speech)")
    if not _DATE.match(str(record.get("created", ""))):
        problems.append("created: must be YYYY-MM-DD")
    _hash(record, "request_digest", "", problems)

    line = _need(record, "line", dict, "", problems) or {}
    for key in ("id", "language", "script", "text", "reading", "speaker"):
        _need(line, key, str, "line.", problems)
    if not isinstance(record.get("seed"), int) or isinstance(record.get("seed"), bool):
        problems.append("seed: must be the manifest's integer seed")

    segments = record.get("segments")
    if not isinstance(segments, list) or not segments:
        problems.append("segments: at least one")
    else:
        for index, segment in enumerate(segments):
            where = f"segments[{index}]."
            if not isinstance(segment, dict):
                problems.append(f"segments[{index}]: must be an object")
                continue
            _need(segment, "text", str, where, problems)
            if not isinstance(segment.get("seed"), int) or isinstance(segment.get("seed"), bool):
                problems.append(f"{where}seed: must be an integer")
            if not isinstance(segment.get("speed"), (int, float)) or isinstance(segment.get("speed"), bool):
                problems.append(f"{where}speed: must be a number")

    engine = _need(record, "engine", dict, "", problems) or {}
    for key in ("name", "package", "package_version"):
        _need(engine, key, str, "engine.", problems)
    checkpoint = _need(engine, "checkpoint", dict, "engine.", problems) or {}
    for key in ("repo", "revision"):
        _need(checkpoint, key, str, "engine.checkpoint.", problems)
    hashes = checkpoint.get("sha256")
    if not isinstance(hashes, dict) or not hashes:
        problems.append("engine.checkpoint.sha256: the hash of every checkpoint file")
    else:
        for name, digest in hashes.items():
            if not isinstance(digest, str) or not _HEX64.match(digest):
                problems.append(f"engine.checkpoint.sha256[{name}]: must be 64 hex digits")
    voice = _need(engine, "voice", dict, "engine.", problems) or {}
    _need(voice, "id", str, "engine.voice.", problems)
    if voice.get("kind") not in VOICE_KINDS:
        problems.append(f"engine.voice.kind: must be one of {VOICE_KINDS}; cloned voices never ship")

    licence = _need(record, "licence", dict, "", problems) or {}
    for part in ("code", "weights"):
        body = _need(licence, part, dict, "licence.", problems) or {}
        _need(body, "id", str, f"licence.{part}.", problems)
        url = body.get("url")
        if not isinstance(url, str) or not url.startswith("https://"):
            problems.append(f"licence.{part}.url: must be an https URL")
    if not _DATE.match(str(licence.get("reviewed", ""))):
        problems.append("licence.reviewed: must be YYYY-MM-DD")

    tools = _need(record, "tools", dict, "", problems) or {}
    for key in ("audiogen", "ffmpeg"):
        _need(tools, key, str, "tools.", problems)

    master = _need(record, "master", dict, "", problems) or {}
    _need(master, "path", str, "master.", problems)
    _hash(master, "sha256", "master.", problems)
    for key in ("sample_rate", "bit_depth", "channels"):
        if not isinstance(master.get(key), int):
            problems.append(f"master.{key}: must be an integer")
    commands = master.get("commands")
    if not isinstance(commands, list) or not commands or not all(isinstance(c, str) for c in commands):
        problems.append("master.commands: the ffmpeg commands that built the master")

    if role == "shipped":
        processing = _need(record, "processing", dict, "", problems) or {}
        for key in ("preset", "graph", "codec"):
            _need(processing, key, str, "processing.", problems)
        _hash(processing, "preset_digest", "processing.", problems)
        if not isinstance(processing.get("preset_version"), int):
            problems.append("processing.preset_version: must be an integer")
        for key in ("target_lufs", "peak_ceiling_dbtp"):
            if not isinstance(processing.get(key), (int, float)):
                problems.append(f"processing.{key}: must be a number")
        measured = processing.get("measured")
        if not isinstance(measured, dict) or not isinstance(measured.get("integrated_lufs"), (int, float)):
            problems.append("processing.measured.integrated_lufs: the loudness of the shipped file")
        commands = processing.get("commands")
        if not isinstance(commands, list) or not commands or not all(isinstance(c, str) for c in commands):
            problems.append("processing.commands: the ffmpeg commands that built the shipped file")
    return problems
