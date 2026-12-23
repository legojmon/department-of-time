#!/usr/bin/env python3
"""Department of Time asset fetcher: manifest -> lock -> verified raw cache.

    python tools/assets/fetch.py --check                 validate manifest and lock (no network)
    python tools/assets/fetch.py --resolve [--only ID]   query the source APIs and (re)write manifest.lock.json
    python tools/assets/fetch.py --sync [--jobs 8]       download every locked file into the cache, verified
    python tools/assets/fetch.py --verify                re-hash the cache against the lock

`--sync` only reads the lock, so it reproduces exactly the bytes that were reviewed. It refuses to run when the
lock is stale (manifest changed, or ids added/removed) unless the change is resolved first.
The cache is `<repo>/.cache/assets` (git-ignored) or $DOT_ASSET_CACHE.
"""

from __future__ import annotations

import argparse
import concurrent.futures as cf
import logging
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from dot_assets import download  # noqa: E402
from dot_assets.config import default_paths, setup_logging  # noqa: E402
from dot_assets.lock import Lock, LockError, check_against_manifest, load_lock, merge_resolved  # noqa: E402
from dot_assets.manifest import ManifestError, load_manifest  # noqa: E402
from dot_assets.sources import resolve  # noqa: E402

log = logging.getLogger("fetch")


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    action = p.add_mutually_exclusive_group(required=True)
    action.add_argument("--check", action="store_true", help="validate manifest and lock without network access")
    action.add_argument("--resolve", action="store_true", help="query source APIs and write the lock file")
    action.add_argument("--sync", action="store_true", help="download all locked files into the cache")
    action.add_argument("--verify", action="store_true", help="re-hash cached files against the lock")
    p.add_argument("--only", nargs="+", metavar="ID", help="limit to asset ids (fnmatch patterns)")
    p.add_argument("--force", action="store_true", help="with --resolve: re-resolve entries that look current")
    p.add_argument("--jobs", type=int, default=8, help="parallel downloads / API calls (default 8)")
    p.add_argument("--manifest", type=Path, help="manifest path (default tools/assets/manifest.yaml)")
    p.add_argument("--cache", type=Path, help="cache directory (default .cache/assets or $DOT_ASSET_CACHE)")
    p.add_argument("-v", "--verbose", action="count", default=0, help="debug logging")
    return p


def cmd_check(manifest_ids: dict[str, str], lock: Lock) -> int:
    problems = check_against_manifest(lock, manifest_ids)
    for p in problems:
        log.error(p)
    if not problems:
        log.info("manifest and lock agree (%d assets)", len(manifest_ids))
    return 1 if problems else 0


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    setup_logging(args.verbose)
    paths = default_paths(manifest=args.manifest, cache=args.cache)
    try:
        manifest = load_manifest(paths.manifest)
        lock = load_lock(paths.lock)
        selected = manifest.select(args.only)
    except (ManifestError, LockError) as exc:
        log.error("%s", exc)
        return 2
    digests = {e.id: e.fetch_digest() for e in manifest.assets}

    if args.check:
        return cmd_check(digests, lock)

    if args.resolve:
        todo = [e for e in selected if args.force or e.id not in lock.assets
                or lock.assets[e.id].fetch_digest != e.fetch_digest()]
        failed = 0
        with cf.ThreadPoolExecutor(max_workers=max(1, min(args.jobs, 4))) as pool:
            futures = {pool.submit(resolve, e): e for e in todo}
            for fut in cf.as_completed(futures):
                e = futures[fut]
                try:
                    lock.assets[e.id] = merge_resolved(lock.assets.get(e.id), fut.result())
                except Exception as exc:  # noqa: BLE001 - every failure is reported, the rest is still saved
                    failed += 1
                    log.error("%s: resolve failed: %s", e.id, exc)
        if not args.only:
            for stale in sorted(set(lock.assets) - set(digests)):
                log.info("removing %s from the lock (no longer in the manifest)", stale)
                del lock.assets[stale]
        lock.save(paths.lock)
        log.info("resolved %d of %d selected assets (%d already current), lock: %s",
                 len(todo) - failed, len(selected), len(selected) - len(todo), paths.lock)
        return 1 if failed else 0

    problems = check_against_manifest(lock, {e.id: digests[e.id] for e in selected}, orphans=not args.only)
    if problems:
        for p in problems:
            log.error(p)
        return 2
    ids = [e.id for e in selected]

    if args.sync:
        result = download.sync(lock, paths.cache, ids, jobs=args.jobs)
        lock.save(paths.lock)   # records sha256 for files downloaded for the first time
        log.info("sync: %d cached, %d downloaded (%.1f MB), %d failed in %.1f s; cache: %s", result.cached,
                 result.downloaded, result.bytes_downloaded / 1e6, result.failed, result.seconds, paths.cache)
        return 1 if result.failed else 0

    problems = download.verify(lock, paths.cache, ids)
    for p in problems:
        log.error(p)
    log.info("verify: %s", "OK" if not problems else f"{len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
