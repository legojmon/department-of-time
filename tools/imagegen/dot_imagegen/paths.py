"""Repository layout the pipeline reads and writes.

Paths follow ``docs/tech/CONTRACTS.md`` section 1 and ``docs/tech/research/imagegen.md`` section 5.1,
with request manifests in ``art/requests/`` and the review queue in ``art/review/``.

The repository root is found by walking up from this file, or taken from the ``DOT_REPO_ROOT``
environment variable, or from the ``--root`` option of the command-line tools. Nothing here
hard-codes a user path.
"""

from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent.parent
ENV_ROOT = "DOT_REPO_ROOT"
ENV_FONT_DIRS = "DOT_FONT_DIRS"


class LayoutError(RuntimeError):
    """The repository layout is not what the pipeline expects."""


def discover_root(start: Path | None = None) -> Path:
    """Return the repository root: ``$DOT_REPO_ROOT`` or the first ancestor holding ``tools/imagegen``."""
    env = os.environ.get(ENV_ROOT)
    if env:
        return Path(env).resolve()
    here = (start or TOOL_DIR).resolve()
    for candidate in (here, *here.parents):
        if (candidate / "tools" / "imagegen").is_dir() and (
            (candidate / ".git").exists() or (candidate / "docs").is_dir()
        ):
            return candidate
    raise LayoutError(f"cannot find the repository root above {here}; set {ENV_ROOT}")


@dataclass(frozen=True)
class RepoPaths:
    """Every location the pipeline touches, derived from one root.

    ``tool_dir`` (templates, style blocks) is separate from ``root`` so tests can run the real
    templates against a temporary repository tree.
    """

    root: Path
    tool_dir: Path = field(default=TOOL_DIR)

    @classmethod
    def discover(cls, root: Path | str | None = None) -> RepoPaths:
        return cls(root=Path(root).resolve() if root else discover_root())

    # --- art/ (outside the Godot project, never exported) -----------------------------------
    @property
    def art(self) -> Path:
        return self.root / "art"

    @property
    def requests_dir(self) -> Path:
        return self.art / "requests"

    @property
    def review_dir(self) -> Path:
        return self.art / "review"

    @property
    def review_rejected_dir(self) -> Path:
        return self.review_dir / "rejected"

    @property
    def sheets_dir(self) -> Path:
        return self.art / "_sheets"

    @property
    def inbox_dir(self) -> Path:
        return self.art / "_inbox"

    # --- game/ (the Godot project, res://) ------------------------------------------------
    @property
    def game(self) -> Path:
        return self.root / "game"

    @property
    def ship_root(self) -> Path:
        return self.game / "assets" / "generated"

    @property
    def export_presets(self) -> Path:
        return self.game / "export_presets.cfg"

    # --- tool data ----------------------------------------------------------------------------
    @property
    def templates_dir(self) -> Path:
        return self.tool_dir / "templates"

    @property
    def style_dir(self) -> Path:
        return self.tool_dir / "style"

    @property
    def style_bible(self) -> Path:
        return self.root / "docs" / "art" / "style-bible.md"

    @property
    def disclosure(self) -> Path:
        """Shipped-asset list for the Steam AI disclosure (rule R11), written by ``imagegen.py disclosure``."""
        return self.root / "docs" / "legal" / "ai-disclosure.md"

    def font_dirs(self, extra: list[Path] | None = None) -> list[Path]:
        """Font search order: explicit dirs, ``$DOT_FONT_DIRS`` (os.pathsep list), ``game/ui/fonts``."""
        dirs = list(extra or [])
        env = os.environ.get(ENV_FONT_DIRS)
        if env:
            dirs += [Path(p) for p in env.split(os.pathsep) if p]
        dirs.append(self.game / "ui" / "fonts")
        return dirs

    # --- conversions --------------------------------------------------------------------------
    def rel(self, path: Path) -> str:
        """Repository-relative POSIX path. Raises ``LayoutError`` for paths outside the root."""
        resolved = path.resolve()
        try:
            return resolved.relative_to(self.root.resolve()).as_posix()
        except ValueError as exc:
            raise LayoutError(f"{path} is outside the repository root {self.root}") from exc

    def abs(self, rel_path: str) -> Path:
        return (self.root / rel_path).resolve()

    def res_path(self, path: Path) -> str:
        """``res://`` path of a file inside ``game/``."""
        resolved = path.resolve()
        try:
            return "res://" + resolved.relative_to(self.game.resolve()).as_posix()
        except ValueError as exc:
            raise LayoutError(f"{path} is not inside the Godot project {self.game}") from exc

    def is_under(self, path: Path, parent: Path) -> bool:
        resolved, base = path.resolve(), parent.resolve()
        return resolved == base or base in resolved.parents
