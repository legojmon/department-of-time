"""ambientCG resolver (https://ambientcg.com/api/v3/assets, no key; CC0 1.0 assets).

The API reports download sizes but no hash, so the lock's sha256 is recorded on the first download and checked
on every later one. The service is run by one person: small requests only, and every response is pinned.
"""

from __future__ import annotations

import logging
from typing import Any

from ..http import get_json
from ..lock import LockedAsset, LockedFile
from ..manifest import AssetEntry

log = logging.getLogger(__name__)

API = "https://ambientcg.com/api/v3/assets"
AUTHOR = "ambientCG (Lennart Demes)"


class AmbientCGError(RuntimeError):
    pass


def page_url(api_id: str) -> str:
    return f"https://ambientcg.com/a/{api_id}"


def pick_download(entry: AssetEntry, response: dict[str, Any]) -> tuple[dict[str, Any], dict[str, Any]]:
    """Find the asset and the download matching the variant attribute (pure; unit-tested)."""
    assets = [a for a in response.get("assets", []) if a.get("id", "").lower() == (entry.api_id or "").lower()]
    if not assets:
        raise AmbientCGError(f"{entry.id}: ambientCG has no asset {entry.api_id!r}")
    asset = assets[0]
    attr = entry.variant["attribute"]
    for d in asset.get("downloads", []):
        if d.get("attributes") == attr:
            return asset, d
    offered = sorted(d.get("attributes", "?") for d in asset.get("downloads", []))
    raise AmbientCGError(f"{entry.id}: attribute {attr} not offered (have {offered})")


def resolve(entry: AssetEntry) -> LockedAsset:
    assert entry.api_id
    response = get_json(API, {"id": entry.api_id, "include": "title,tags,technique,maps,dimensions,downloads"})
    asset, dl = pick_download(entry, response)
    path = f"{asset['id']}_{entry.variant['attribute']}.{dl.get('extension', 'zip')}"
    files = [LockedFile(path=path, url=dl["url"], size=int(dl["size"]), role="archive")]
    dims = asset.get("dimensions") or {}
    meta = {
        "technique": asset.get("technique"),
        "maps": asset.get("maps"),
        "tags": asset.get("tags"),
        "dimensions_cm": dims if any(dims.values()) else None,
    }
    log.info("resolved %s (ambientcg:%s): %s, %.2f MB", entry.id, entry.api_id, path, files[0].size / 1e6)
    return LockedAsset(
        source="ambientcg", api_id=asset["id"], kind=entry.kind, title=entry.title or asset.get("title", asset["id"]),
        authors=[AUTHOR], page=entry.page or page_url(asset["id"]), license=entry.license,
        fetch_digest=entry.fetch_digest(), files=files, meta={k: v for k, v in meta.items() if v is not None},
    )
