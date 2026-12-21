"""Paths, environment variables and external tool discovery.

Nothing here hard-codes a user directory. Every location is either derived from the repository layout or taken
from an environment variable:

    DOT_ASSET_CACHE   raw download cache (default: <repo>/.cache/assets, git-ignored)
    DOT_GODOT         Godot 4.8 console binary (default: <repo>/.tools/godot/Godot_v4.8-stable_win64_console.exe,
                      also looked up in the main checkout when running from a git worktree)
    DOT_BLENDER       Blender 5.3 binary (default: `blender` on PATH, then the standard install location)
"""

from __future__ import annotations

import logging
import os
import platform
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path

from . import __version__

log = logging.getLogger(__name__)

PACKAGE_DIR = Path(__file__).resolve().parent
TOOLS_ASSETS_DIR = PACKAGE_DIR.parent
REPO_ROOT = TOOLS_ASSETS_DIR.parent.parent

USER_AGENT = f"department-of-time-asset-fetcher/{__version__}"

ENV_CACHE = "DOT_ASSET_CACHE"
ENV_GODOT = "DOT_GODOT"
ENV_BLENDER = "DOT_BLENDER"

GODOT_RELATIVE = Path(".tools/godot/Godot_v4.8-stable_win64_console.exe")


@dataclass(frozen=True)
class Paths:
    """All locations the pipeline reads or writes."""

    repo_root: Path
    manifest: Path
    lock: Path
    cache: Path
    game_assets: Path
    credits: Path
    licenses: Path

    @property
    def staging(self) -> Path:
        return self.cache / ".staging"

    @property
    def stamps(self) -> Path:
        return self.cache / ".stamps"


def default_paths(
    repo_root: Path | None = None,
    *,
    manifest: Path | None = None,
    lock: Path | None = None,
    cache: Path | None = None,
    game_assets: Path | None = None,
) -> Paths:
    """Return the default paths, applying explicit overrides and the DOT_ASSET_CACHE environment variable."""
    root = (repo_root or REPO_ROOT).resolve()
    tools = root / "tools" / "assets"
    manifest_path = manifest or tools / "manifest.yaml"
    lock_path = lock or manifest_path.with_name("manifest.lock.json")
    env_cache = os.environ.get(ENV_CACHE)
    cache_path = cache or (Path(env_cache) if env_cache else root / ".cache" / "assets")
    assets_path = game_assets or root / "game" / "assets"
    return Paths(
        repo_root=root,
        manifest=manifest_path.resolve(),
        lock=lock_path.resolve(),
        cache=cache_path.resolve(),
        game_assets=assets_path.resolve(),
        credits=assets_path.resolve() / "CREDITS.md",
        licenses=tools.resolve() / "licenses",
    )


def _git_common_root(start: Path) -> Path | None:
    """Return the main checkout when `start` is inside a git worktree, else None."""
    try:
        out = subprocess.run(
            ["git", "-C", str(start), "rev-parse", "--path-format=absolute", "--git-common-dir"],
            check=True,
            capture_output=True,
            text=True,
            timeout=20,
        ).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return None
    common = Path(out)
    return common.parent if common.name == ".git" else None


def find_godot(repo_root: Path | None = None) -> Path | None:
    """Locate the Godot console binary (DOT_GODOT, then .tools/godot in this checkout or the main checkout)."""
    env = os.environ.get(ENV_GODOT)
    if env:
        return Path(env) if Path(env).exists() else None
    root = repo_root or REPO_ROOT
    candidates = [root / GODOT_RELATIVE]
    main = _git_common_root(root)
    if main is not None:
        candidates.append(main / GODOT_RELATIVE)
    for candidate in candidates:
        if candidate.exists():
            return candidate
    found = shutil.which("godot")
    return Path(found) if found else None


def find_blender() -> Path | None:
    """Locate Blender (DOT_BLENDER, then PATH, then the standard Windows install location)."""
    env = os.environ.get(ENV_BLENDER)
    if env:
        return Path(env) if Path(env).exists() else None
    found = shutil.which("blender")
    if found:
        return Path(found)
    if platform.system() == "Windows":
        program_files = Path(os.environ.get("ProgramFiles", "C:/Program Files"))
        base = program_files / "Blender Foundation"
        if base.exists():
            versions = sorted(base.glob("Blender */blender.exe"), reverse=True)
            if versions:
                return versions[0]
    return None


def setup_logging(verbose: int = 0) -> None:
    """Configure root logging for the CLIs (-v for debug)."""
    level = logging.DEBUG if verbose > 0 else logging.INFO
    logging.basicConfig(level=level, format="%(asctime)s %(levelname)-7s %(name)s: %(message)s", datefmt="%H:%M:%S")
    logging.getLogger("urllib3").setLevel(logging.WARNING)
    logging.getLogger("PIL").setLevel(logging.WARNING)
