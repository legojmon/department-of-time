"""The subtitle table ``game/loc/vo.csv`` (``keys,ko,en``): one row per voice line.

A line id is its translation key, so the audit can hold the spoken text and the subtitle together:
the ``<language>`` column of a row must equal the manifest's ``text`` exactly.
"""

from __future__ import annotations

import csv
import io
from collections.abc import Mapping
from pathlib import Path

KEY_COLUMN = "keys"


class LocError(ValueError):
    """The table cannot be read."""


def parse_table(text: str) -> tuple[list[str], dict[str, dict[str, str]], list[str]]:
    """(language columns, key -> {language: text}, problems) of a Godot translation CSV."""
    rows = list(csv.reader(io.StringIO(text.lstrip("\ufeff"))))
    if not rows or not rows[0] or rows[0][0] != KEY_COLUMN:
        raise LocError(f"the first column of the header must be {KEY_COLUMN!r}")
    languages = [name.strip() for name in rows[0][1:]]
    table: dict[str, dict[str, str]] = {}
    problems: list[str] = []
    for number, row in enumerate(rows[1:], start=2):
        if not row or not any(cell.strip() for cell in row):
            continue
        key = row[0]
        if len(row) != len(rows[0]):
            problems.append(f"row {number} {key!r}: {len(row)} column(s), the header has {len(rows[0])}")
            continue
        if key in table:
            problems.append(f"row {number}: duplicate key {key!r}")
            continue
        table[key] = dict(zip(languages, row[1:], strict=True))
    return languages, table, problems


def read_table(path: Path) -> tuple[list[str], dict[str, dict[str, str]], list[str]]:
    return parse_table(path.read_text(encoding="utf-8"))


def render_table(languages: list[str], rows: Mapping[str, Mapping[str, str]]) -> str:
    """CSV text for the table, keys in the given order, LF line ends."""
    out = io.StringIO()
    writer = csv.writer(out, lineterminator="\n")
    writer.writerow([KEY_COLUMN, *languages])
    for key, cells in rows.items():
        writer.writerow([key, *(cells.get(language, "") for language in languages)])
    return out.getvalue()
