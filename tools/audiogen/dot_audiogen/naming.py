"""Deterministic names and seeds.

A line id maps to one path and back: every dot becomes a directory separator, so the key
``pa.edu01.enter`` is ``<language>/pa/edu01/enter.ogg`` under the ship root and
``<language>/pa/edu01/enter.wav`` under the dry root. In GDScript::

    "res://assets/audio/vo/%s/%s.ogg" % [locale, key.replace(".", "/")]

Seeds never depend on the order of the manifest: a segment's seed is a hash of the manifest seed,
the line id and the segment index, so adding a line does not change any other line.
"""

from __future__ import annotations

import hashlib
import re
from pathlib import Path, PurePosixPath

_LINE_ID = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z0-9][a-z0-9_]*)+$")
MASTER_EXT = ".wav"
SHIP_EXT = ".ogg"


def relative_stem(language: str, line_id: str) -> PurePosixPath:
    """``ko`` + ``pa.edu01.enter`` -> ``ko/pa/edu01/enter`` (no extension)."""
    if not _LINE_ID.match(line_id):
        raise ValueError(f"not a line id: {line_id!r}")
    if not re.fullmatch(r"[a-z]{2}", language):
        raise ValueError(f"not a language code: {language!r}")
    return PurePosixPath(language, *line_id.split("."))


def master_path(dry_root: Path, language: str, line_id: str) -> Path:
    return dry_root / (str(relative_stem(language, line_id)) + MASTER_EXT)


def ship_path(ship_root: Path, language: str, line_id: str) -> Path:
    return ship_root / (str(relative_stem(language, line_id)) + SHIP_EXT)


def line_id_of(root: Path, path: Path) -> tuple[str, str]:
    """Inverse of ``master_path`` / ``ship_path``: (language, line id) of a file under ``root``."""
    parts = path.resolve().relative_to(root.resolve()).with_suffix("").parts
    if len(parts) < 3:
        raise ValueError(f"{path} is not <language>/<key parts...> under {root}")
    line_id = ".".join(parts[1:])
    relative_stem(parts[0], line_id)  # validates both
    return parts[0], line_id


def segment_seed(script_seed: int, line_id: str, segment_index: int) -> int:
    """31-bit seed for one segment of one line; stable across manifest edits elsewhere."""
    digest = hashlib.sha256(f"{script_seed}\n{line_id}\n{segment_index}".encode()).digest()
    return int.from_bytes(digest[:4], "big") & 0x7FFFFFFF
