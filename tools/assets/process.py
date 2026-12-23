#!/usr/bin/env python3
"""Department of Time asset processor: verified raw cache -> game-ready files in game/assets.

    python tools/assets/process.py --all [--jobs N]      build every manifest asset, then the credits
    python tools/assets/process.py --only 'office_*'     build selected assets (fnmatch on ids)
    python tools/assets/process.py --credits             only regenerate CREDITS.md and provenance.json
    python tools/assets/process.py --all --prune         also delete asset folders no manifest entry produces
    python tools/assets/process.py --audit               offline check of game/assets (CI; no cache needed)

Per asset: texture downscaling by policy, ORM packing, glTF patching (AO slot, culling, glass marker), Godot
.import sidecars written before the first import, an ORMMaterial3D for materials, and asset.json metadata.
Re-runs are incremental (stamps in the cache); --force rebuilds. Run `fetch.py --sync` first.
`--audit` needs no cache or network (CI): stray or hand-added files, non-allow-listed licences, sidecars that lost
their presets, and stale CREDITS.md / provenance.json are reported and the exit status is 1.
"""

from __future__ import annotations

import argparse
import concurrent.futures as cf
import logging
import os
import shutil
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from dot_assets import audit, credits, pipeline  # noqa: E402
from dot_assets.config import default_paths, setup_logging  # noqa: E402
from dot_assets.lock import LockError, check_against_manifest, load_lock  # noqa: E402
from dot_assets.manifest import ManifestError, load_manifest  # noqa: E402

log = logging.getLogger("process")


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sel = p.add_mutually_exclusive_group(required=True)
    sel.add_argument("--all", action="store_true", help="process every asset in the manifest")
    sel.add_argument("--only", nargs="+", metavar="ID", help="process asset ids matching these fnmatch patterns")
    sel.add_argument("--credits", action="store_true", help="only regenerate credits and provenance")
    sel.add_argument("--audit", action="store_true",
                     help="offline check of game/assets against manifest, lock, sidecar presets and credits")
    p.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) - 1),
                   help="worker processes (default: cores - 1)")
    p.add_argument("--force", action="store_true", help="ignore stamps and rebuild")
    p.add_argument("--prune", action="store_true", help="delete asset folders that no manifest entry produces")
    p.add_argument("--manifest", type=Path, help="manifest path (default tools/assets/manifest.yaml)")
    p.add_argument("--cache", type=Path, help="cache directory (default .cache/assets or $DOT_ASSET_CACHE)")
    p.add_argument("--out", type=Path, help="output root instead of game/assets (for server runs and tests)")
    p.add_argument("-v", "--verbose", action="count", default=0, help="debug logging")
    return p


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    setup_logging(args.verbose)
    paths = default_paths(manifest=args.manifest, cache=args.cache, game_assets=args.out)
    try:
        manifest = load_manifest(paths.manifest)
        lock = load_lock(paths.lock)
    except (ManifestError, LockError) as exc:
        log.error("%s", exc)
        return 2
    if args.audit:
        found = audit.audit(manifest, lock, paths.game_assets, paths.credits, paths.licenses)
        for problem in found:
            log.error("audit: %s", problem)
        log.info("audit: %s (%d assets, %s)", "OK" if not found else f"{len(found)} problems", len(manifest.assets),
                 paths.game_assets)
        return 1 if found else 0
    problems = check_against_manifest(lock, {e.id: e.fetch_digest() for e in manifest.assets})
    if problems:
        for p in problems:
            log.error(p)
        return 2

    failed = 0
    if not args.credits:
        entries = manifest.select(None if args.all else args.only)
        heavy = [e for e in entries if e.kind == "character"]
        light = [e for e in entries if e.kind != "character"]
        t0 = time.monotonic()
        total = 0
        with cf.ProcessPoolExecutor(max_workers=max(1, args.jobs)) as pool:
            futures = {pool.submit(pipeline.process_asset, e, lock.assets[e.id], paths, force=args.force): e
                       for e in light}
            done = list(cf.as_completed(futures))
        results = []
        for fut in done:
            e = futures[fut]
            try:
                results.append(fut.result())
            except Exception as exc:  # noqa: BLE001 - report every failing asset, keep the others
                failed += 1
                log.error("%s: %s", e.id, exc)
        for e in heavy:  # character builds run one at a time in this process (numpy, memory-heavy)
            try:
                results.append(pipeline.process_asset(e, lock.assets[e.id], paths, force=args.force))
            except Exception as exc:  # noqa: BLE001
                failed += 1
                log.exception("%s: %s", e.id, exc)
        for r in sorted(results, key=lambda r: r.asset_id):
            total += r.bytes
            log.info("%-24s %-9s %6.2f MB  %4.1f s  written %d, sidecars %d, removed %d", r.asset_id, r.status,
                     r.bytes / 1e6, r.seconds, len(r.written), len(r.sidecars_written), len(r.removed))
        log.info("processed %d assets (%d failed) in %.1f s with %d jobs", len(results), failed,
                 time.monotonic() - t0, args.jobs)
        if args.all:
            stale = pipeline.stale_targets(paths, list(manifest.assets))
            for d in stale:
                if args.prune:
                    shutil.rmtree(d)
                    log.info("pruned %s", d)
                else:
                    log.warning("not produced by the manifest (use --prune to delete): %s", d)

    if not failed and (args.all or args.credits):
        for written in credits.write(manifest, lock, paths.credits, paths.licenses):
            log.info("wrote %s", written)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
