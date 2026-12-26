"""Repository layout the pipeline reads and writes.

``audio/`` sits outside the Godot project and is never exported: script manifests, dry masters and
licence notes live there. Only processed Ogg files go into ``game/assets/audio/vo/<language>/``.

The repository root is ``$DOT_REPO_ROOT``, the ``--root`` option, or the first ancestor of this
file that holds ``tools/audiogen``. Nothing here hard-codes a user path.
"""

from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent.parent
ENV_ROOT = "DOT_REPO_ROOT"


class LayoutError(RuntimeError):
    """The repository layout is not what the pipeline expects."""


def discover_root(start: Path | None = None) -> Path:
    env = os.environ.get(ENV_ROOT)
    if env:
        return Path(env).resolve()
    here = (start or TOOL_DIR).resolve()
    for candidate in (here, *here.parents):
        if (candidate / "tools" / "audiogen").is_dir() and (
            (candidate / ".git").exists() or (candidate / "docs").is_dir()
        ):
            return candidate
    raise LayoutError(f"cannot find the repository root above {here}; set {ENV_ROOT}")


@dataclass(frozen=True)
class RepoPaths:
    """Every location the pipeline touches, derived from one root.

    ``tool_dir`` (engine registry, workers) is separate from ``root`` so tests can run the real
    registry against a temporary repository tree.
    """

    root: Path
    tool_dir: Path = field(default=TOOL_DIR)

    @classmethod
    def discover(cls, root: Path | str | None = None) -> RepoPaths:
        return cls(root=Path(root).resolve() if root else discover_root())

    # --- audio/ (outside the Godot project, never exported) ---------------------------------
    @property
    def audio(self) -> Path:
        return self.root / "audio"

    @property
    def scripts_dir(self) -> Path:
        return self.audio / "vo" / "scripts"

    @property
    def dry_root(self) -> Path:
        return self.audio / "vo" / "dry"

    @property
    def licences_dir(self) -> Path:
        return self.audio / "licences"

    # --- game/ (the Godot project, res://) --------------------------------------------------
    @property
    def game(self) -> Path:
        return self.root / "game"

    @property
    def ship_root(self) -> Path:
        return self.game / "assets" / "audio" / "vo"

    @property
    def loc_csv(self) -> Path:
        return self.game / "loc" / "vo.csv"

    @property
    def export_presets(self) -> Path:
        return self.game / "export_presets.cfg"

    # --- docs and scratch -------------------------------------------------------------------
    @property
    def disclosure(self) -> Path:
        """Shipped voice list for the Steam AI disclosure, written by ``audiogen.py disclosure --write``."""
        return self.root / "docs" / "legal" / "ai-disclosure-audio.md"

    @property
    def work_dir(self) -> Path:
        """Scratch space for engine output and logs (``build/`` is ignored by git)."""
        return self.root / "build" / "audiogen"

    @property
    def tools_dir(self) -> Path:
        """Engine environments and checkpoints (``.tools/`` is ignored by git)."""
        return self.root / ".tools" / "audiogen"

    # --- tool data --------------------------------------------------------------------------
    @property
    def engines_file(self) -> Path:
        return self.tool_dir / "engines.yaml"

    @property
    def workers_dir(self) -> Path:
        return self.tool_dir / "workers"

    # --- conversions ------------------------------------------------------------------------
    def rel(self, path: Path) -> str:
        """Repository-relative POSIX path. Raises ``LayoutError`` for paths outside the root."""
        resolved = path.resolve()
        try:
            return resolved.relative_to(self.root.resolve()).as_posix()
        except ValueError as exc:
            raise LayoutError(f"{path} is outside the repository root {self.root}") from exc

    @property
    def engines_name(self) -> str:
        """Name of the registry in reports, also when ``--root`` points at another tree."""
        try:
            return self.rel(self.engines_file)
        except LayoutError:
            return "tools/audiogen/engines.yaml"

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
