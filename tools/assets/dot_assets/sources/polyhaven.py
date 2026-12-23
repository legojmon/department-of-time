"""Poly Haven resolver (https://api.polyhaven.com, no key; CC0 assets).

`/files/<id>` lists every file with url, size and md5; `/info/<id>` gives the display name, authors and the
real-world dimensions used for UV scale.
"""

from __future__ import annotations

import logging
import posixpath
from fnmatch import fnmatchcase
from typing import Any

from ..http import get_json
from ..lock import LockedAsset, LockedFile
from ..manifest import AssetEntry

log = logging.getLogger(__name__)

API = "https://api.polyhaven.com"


class PolyHavenError(RuntimeError):
    pass


def page_url(api_id: str) -> str:
    return f"https://polyhaven.com/a/{api_id}"


def _file(path: str, node: dict[str, Any], role: str | None) -> LockedFile:
    return LockedFile(path=path, url=node["url"], size=int(node["size"]), md5=node.get("md5"), role=role)


def role_for(name: str, entry: AssetEntry) -> str | None:
    """Role of a model file by the entry's fnmatch rules on the file name (first match wins)."""
    base = posixpath.basename(name)
    for rule in entry.files:
        if fnmatchcase(base, rule.select):
            return rule.role
    return None


def build_files(entry: AssetEntry, files_api: dict[str, Any]) -> list[LockedFile]:
    """Turn a /files/<id> response into lock files for the entry's kind and variant (pure; unit-tested)."""
    res = entry.variant["resolution"]
    fmt = entry.variant["format"]
    out: list[LockedFile] = []
    try:
        if entry.kind in ("model", "character"):
            node = files_api["gltf"][res]["gltf"]
            out.append(_file(posixpath.basename(node["url"]), node, "scene"))
            for rel, inc in sorted(node.get("include", {}).items()):
                role = "buffer" if rel.endswith(".bin") else role_for(rel, entry)
                if role is None:
                    raise PolyHavenError(f"{entry.id}: no files rule assigns a role to {rel}")
                out.append(_file(rel, inc, role))
        elif entry.kind == "hdri":
            node = files_api["hdri"][res][fmt]
            out.append(_file(posixpath.basename(node["url"]), node, "hdri"))
        elif entry.kind == "material":
            for rule in entry.files:
                node = files_api[rule.select][res][fmt]
                out.append(_file(posixpath.basename(node["url"]), node, rule.role))
        else:
            raise PolyHavenError(f"{entry.id}: kind {entry.kind} is not supported for polyhaven")
    except KeyError as exc:
        available = sorted(files_api)
        raise PolyHavenError(f"{entry.id}: {exc} not offered by Poly Haven (maps: {available})") from exc
    paths = [f.path for f in out]
    if len(paths) != len(set(paths)):
        raise PolyHavenError(f"{entry.id}: duplicate file names in the selection")
    return out


def resolve(entry: AssetEntry) -> LockedAsset:
    assert entry.api_id
    info = get_json(f"{API}/info/{entry.api_id}")
    if not isinstance(info, dict) or "name" not in info:
        raise PolyHavenError(f"{entry.id}: Poly Haven has no asset {entry.api_id!r}")
    files_api = get_json(f"{API}/files/{entry.api_id}")
    files = build_files(entry, files_api)
    meta = {
        "files_hash": info.get("files_hash"),
        "dimensions_mm": info.get("dimensions"),
        "polycount": info.get("polycount"),
        "max_resolution": info.get("max_resolution"),
        "categories": info.get("categories"),
        "date_published": info.get("date_published"),
    }
    log.info("resolved %s (polyhaven:%s): %d files, %.2f MB", entry.id, entry.api_id, len(files),
             sum(f.size for f in files) / 1e6)
    return LockedAsset(
        source="polyhaven", api_id=entry.api_id, kind=entry.kind, title=entry.title or info["name"],
        authors=sorted(info.get("authors", {})), page=entry.page or page_url(entry.api_id), license=entry.license,
        fetch_digest=entry.fetch_digest(), files=files, meta={k: v for k, v in meta.items() if v is not None},
    )
