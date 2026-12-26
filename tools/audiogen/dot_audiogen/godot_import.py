"""Godot 4.8 ``.import`` sidecars for shipped voice files.

A partial ``.import`` (``[remap]`` plus the ``[params]`` that matter) is enough: Godot keeps the
parameters and fills in the uid and the imported path on the first import (verified for textures in
``docs/tech/research/assets.md`` 4.4; the Ogg Vorbis importer follows the same rule). Voice lines
never loop, and the pipeline says so explicitly instead of relying on the importer's default.
"""

from __future__ import annotations

import re
from pathlib import Path

IMPORTER = "oggvorbisstr"
RESOURCE_TYPE = "AudioStreamOggVorbis"
PARAMS: tuple[tuple[str, str], ...] = (
    ("loop", "false"),
    ("loop_offset", "0"),
    ("bpm", "0"),
    ("beat_count", "0"),
    ("bar_beats", "4"),
)
_LOOP = re.compile(r"^loop\s*=\s*(\S+)\s*$", re.MULTILINE)
_IMPORTER = re.compile(r'^importer\s*=\s*"([^"]*)"\s*$', re.MULTILINE)


def render_import() -> str:
    lines = ["[remap]", "", f'importer="{IMPORTER}"', f'type="{RESOURCE_TYPE}"', "", "[params]", ""]
    lines += [f"{key}={value}" for key, value in PARAMS]
    return "\n".join(lines) + "\n"


def import_path(audio: Path) -> Path:
    return audio.with_name(audio.name + ".import")


def write_import(audio: Path) -> Path:
    """Write the sidecar unless Godot has already completed one that still says ``loop=false``."""
    target = import_path(audio)
    if target.is_file() and not import_problems(target.read_text(encoding="utf-8")):
        return target
    target.write_text(render_import(), encoding="utf-8", newline="\n")
    return target


def import_problems(text: str) -> list[str]:
    """What is wrong with an existing ``.import`` of a voice file (empty when fine)."""
    problems = []
    importer = _IMPORTER.search(text)
    if not importer or importer[1] != IMPORTER:
        problems.append(f'importer must be "{IMPORTER}"')
    loop = _LOOP.search(text)
    if not loop or loop[1] != "false":
        problems.append("loop must be false (voice lines never loop)")
    return problems
