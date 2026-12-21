"""Shared fixtures: tiny synthetic images, glTF documents and manifests. No test touches the network."""

from __future__ import annotations

import json
import socket
import sys
from pathlib import Path
from typing import Any

import pytest
from PIL import Image

TOOLS_ASSETS = Path(__file__).resolve().parents[1]
if str(TOOLS_ASSETS) not in sys.path:
    sys.path.insert(0, str(TOOLS_ASSETS))

from dot_assets.config import Paths  # noqa: E402


@pytest.fixture(autouse=True)
def _no_network(monkeypatch: pytest.MonkeyPatch) -> None:
    """Fail any test that tries to open a network connection (the suite must run offline)."""

    def refuse(*args: object, **kwargs: object) -> None:
        raise RuntimeError(f"tests must not use the network: {args[1:] if len(args) > 1 else args}")

    monkeypatch.setattr(socket.socket, "connect", refuse)
    monkeypatch.setattr(socket.socket, "connect_ex", refuse)
    monkeypatch.setattr(socket, "create_connection", refuse)
    monkeypatch.setattr(socket, "getaddrinfo", refuse)


def make_image(path: Path, size: tuple[int, int], color: tuple[int, ...] | int, mode: str = "RGB") -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.new(mode, size, color).save(path, quality=95)
    return path


@pytest.fixture
def paths(tmp_path: Path) -> Paths:
    root = tmp_path / "repo"
    (root / "tools" / "assets" / "licenses").mkdir(parents=True)
    return Paths(
        repo_root=root,
        manifest=root / "tools" / "assets" / "manifest.yaml",
        lock=root / "tools" / "assets" / "manifest.lock.json",
        cache=tmp_path / "cache",
        game_assets=root / "game" / "assets",
        credits=root / "game" / "assets" / "CREDITS.md",
        licenses=root / "tools" / "assets" / "licenses",
    )


def minimal_gltf(materials: list[dict[str, Any]], images: list[str], *, buffer_uri: str = "m.bin") -> dict[str, Any]:
    """A structurally valid glTF JSON with one triangle mesh per material."""
    textures = [{"source": i} for i in range(len(images))]
    meshes = [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1, "material": i}]}
              for i in range(len(materials))]
    return {
        "asset": {"version": "2.0", "generator": "test"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(meshes)))}],
        "nodes": [{"mesh": i, "name": f"node{i}"} for i in range(len(meshes))],
        "meshes": meshes,
        "materials": materials,
        "textures": textures,
        "images": [{"uri": u} for u in images],
        "accessors": [{"count": 3, "type": "VEC3", "componentType": 5126},
                      {"count": 3, "type": "SCALAR", "componentType": 5123}],
        "buffers": [{"uri": buffer_uri, "byteLength": 42}],
    }


def write_json(path: Path, data: Any) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")
    return path
