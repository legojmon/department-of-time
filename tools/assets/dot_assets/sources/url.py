"""Direct-URL resolver for inputs that have no catalogue API (MPFB add-on, MakeHuman asset packs).

The manifest supplies the URL, the cache path and, where the publisher states one, the sha256. Sizes not given in
the manifest are read with a HEAD request.
"""

from __future__ import annotations

import logging

from ..http import head_size
from ..lock import LockedAsset, LockedFile
from ..manifest import AssetEntry

log = logging.getLogger(__name__)


def resolve(entry: AssetEntry) -> LockedAsset:
    files: list[LockedFile] = []
    for spec in entry.urls:
        size = spec.size if spec.size else head_size(spec.url)
        files.append(LockedFile(path=spec.path, url=spec.url, size=int(size), sha256=spec.sha256, role=spec.role))
    log.info("resolved %s (url): %d files, %.2f MB", entry.id, len(files), sum(f.size for f in files) / 1e6)
    return LockedAsset(
        source="url", api_id=None, kind=entry.kind, title=entry.title or entry.id, authors=list(entry.authors),
        page=entry.page or entry.urls[0].url, license=entry.license, fetch_digest=entry.fetch_digest(),
        files=files, meta={},
    )
