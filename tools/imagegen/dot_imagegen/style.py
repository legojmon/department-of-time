"""Style blocks that every prompt is assembled from.

``style/style_block.txt`` is the paragraph from ``docs/art/style-bible.md`` section 6 with the
amendments below applied. ``tests/test_style.py`` re-derives it from the Markdown file, so the two
cannot drift apart silently. The amendments are the ones proposed in
``docs/tech/research/imagegen.md`` section 4.1; each enforces a pipeline rule (R2: no generated
text, R3: no real people, logos or emblems).
"""

from __future__ import annotations

import hashlib
import re
from dataclasses import dataclass, field
from pathlib import Path

import yaml

STYLE_BLOCK_FILE = "style_block.txt"
BLOCKS_FILE = "blocks.yaml"

# (text in the style bible, replacement, reason). Each "old" string must occur exactly once.
AMENDMENTS: tuple[tuple[str, str, str], ...] = (
    (
        "numbered brass tags on every object",
        "blank brass tags on every object",
        "R2: numbers are text; tags are generated blank and lettered in the engine",
    ),
    (
        "No text unless specified.",
        "No text: no letters, numerals, Hangul or pseudo-writing anywhere.",
        "R2: generated images never contain text; there is no case where it is wanted",
    ),
    (
        "No people unless specified.",
        "No people unless specified, and never real or recognisable people, real logos or emblems.",
        "R3: no real people, logos, flags or emblems",
    ),
)


class StyleError(ValueError):
    """The style files are missing or inconsistent."""


def extract_bible_paragraph(markdown: str) -> str:
    """Return the quoted paragraph of section 6 ("생성 이미지에 주는 문장") of the style bible."""
    match = re.search(r"^## 6\..*?$(.*?)(?=^## |\Z)", markdown, flags=re.M | re.S)
    if not match:
        raise StyleError("style bible has no section 6")
    quoted = [line[2:].strip() for line in match[1].splitlines() if line.startswith("> ")]
    if not quoted:
        raise StyleError("section 6 of the style bible has no quoted paragraph")
    return " ".join(quoted)


def amend(paragraph: str) -> str:
    """Apply ``AMENDMENTS`` to the style-bible paragraph."""
    out = paragraph
    for old, new, _reason in AMENDMENTS:
        count = out.count(old)
        if count != 1:
            raise StyleError(f"amendment target occurs {count} times, expected once: {old!r}")
        out = out.replace(old, new)
    return out


@dataclass(frozen=True)
class Style:
    version: int
    style_block: str
    style_block_sha256: str
    blocks: dict[str, str]
    always: list[str]
    palette: dict[str, str] = field(default_factory=dict)


def load_style(style_dir: Path) -> Style:
    block_path = style_dir / STYLE_BLOCK_FILE
    blocks_path = style_dir / BLOCKS_FILE
    try:
        raw_block = block_path.read_bytes()
        data = yaml.safe_load(blocks_path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise StyleError(f"missing style file: {exc.filename}") from exc
    if not isinstance(data, dict) or not isinstance(data.get("version"), int):
        raise StyleError(f"{blocks_path}: needs an integer `version`")
    blocks = data.get("blocks") or {}
    always = data.get("always") or []
    if not all(isinstance(k, str) and isinstance(v, str) and v.strip() for k, v in blocks.items()):
        raise StyleError(f"{blocks_path}: every block must be a non-empty string")
    if not always or not all(isinstance(s, str) and s.strip() for s in always):
        raise StyleError(f"{blocks_path}: `always` must be a non-empty list of strings")
    text = raw_block.decode("utf-8").strip()
    if not text:
        raise StyleError(f"{block_path} is empty")
    return Style(
        version=data["version"],
        style_block=text,
        style_block_sha256=hashlib.sha256(raw_block).hexdigest(),
        blocks={k: " ".join(v.split()) for k, v in blocks.items()},
        always=[" ".join(s.split()) for s in always],
        palette=dict(data.get("palette") or {}),
    )
