"""Resolvers: manifest entry -> LockedAsset, by querying the source's public API."""

from __future__ import annotations

from collections.abc import Callable

from ..lock import LockedAsset
from ..manifest import AssetEntry
from . import ambientcg, polyhaven, url

Resolver = Callable[[AssetEntry], LockedAsset]

RESOLVERS: dict[str, Resolver] = {
    "polyhaven": polyhaven.resolve,
    "ambientcg": ambientcg.resolve,
    "url": url.resolve,
}


def resolve(entry: AssetEntry) -> LockedAsset:
    """Resolve one manifest entry through the resolver registered for its source."""
    return RESOLVERS[entry.source](entry)
