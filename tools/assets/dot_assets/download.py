"""Parallel, resumable, checksum-verified downloads into the raw cache.

A file is written to `<dest>.part` and resumed with an HTTP Range request after an interruption. It only replaces
`<dest>` after its size, upstream md5 (when the source publishes one) and pinned sha256 (when the lock has one)
all match. A cached file is re-hashed before it is trusted.
"""

from __future__ import annotations

import concurrent.futures as cf
import logging
import os
import time
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Protocol

import requests

from .http import session as default_session
from .lock import Lock, LockedFile, hash_file

log = logging.getLogger(__name__)


class ChecksumError(IOError):
    pass


class _Session(Protocol):
    def get(self, url: str, *args: Any, **kwargs: Any) -> Any: ...


def verify_file(path: Path, f: LockedFile) -> tuple[bool, dict[str, str]]:
    """Check size, md5 and sha256 of a file against a lock record. Returns (ok, hashes)."""
    if not path.exists() or path.stat().st_size != f.size:
        return False, {}
    hashes = hash_file(path)
    ok = (not f.md5 or hashes["md5"] == f.md5) and (not f.sha256 or hashes["sha256"] == f.sha256)
    return ok, hashes


def download_file(
    f: LockedFile,
    dest: Path,
    *,
    session_factory: Callable[[], _Session] = default_session,
    attempts: int = 5,
    backoff: float = 1.0,
    chunk: int = 1 << 18,
) -> str:
    """Make `dest` hold the verified bytes of `f`. Returns 'cached' or 'downloaded'; fills f.sha256 on success."""
    ok, hashes = verify_file(dest, f)
    if ok:
        f.sha256 = f.sha256 or hashes["sha256"]
        return "cached"
    if dest.exists():
        log.warning("%s: cached copy does not match the lock, downloading again", dest.name)
        dest.unlink()
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    last: Exception | None = None
    for attempt in range(attempts):
        have = part.stat().st_size if part.exists() else 0
        if have > f.size:
            part.unlink()
            have = 0
        try:
            if have < f.size:
                headers = {"Range": f"bytes={have}-"} if have else {}
                with session_factory().get(f.url, headers=headers, stream=True, timeout=120) as r:
                    r.raise_for_status()
                    if have and r.status_code != 206:
                        log.info("%s: server ignored the Range request, restarting", dest.name)
                        have = 0
                    with part.open("ab" if have else "wb") as out:
                        for block in r.iter_content(chunk):
                            out.write(block)
            size = part.stat().st_size
            if size != f.size:
                raise IOError(f"size {size} != {f.size}")
            hashes = hash_file(part)
            if f.md5 and hashes["md5"] != f.md5:
                part.unlink()
                raise ChecksumError(f"md5 {hashes['md5']} != {f.md5} (source API)")
            if f.sha256 and hashes["sha256"] != f.sha256:
                part.unlink()
                raise ChecksumError(f"sha256 {hashes['sha256']} != {f.sha256} (lock)")
            f.sha256 = hashes["sha256"]
            os.replace(part, dest)
            return "downloaded"
        except (requests.RequestException, IOError) as exc:
            last = exc
            log.warning("%s: attempt %d/%d failed: %s", dest.name, attempt + 1, attempts, exc)
            if attempt + 1 < attempts:
                time.sleep(backoff * 2 ** attempt)
    raise IOError(f"{f.url}: {last}")


@dataclass
class SyncResult:
    cached: int = 0
    downloaded: int = 0
    failed: int = 0
    bytes_downloaded: int = 0
    seconds: float = 0.0


def sync(lock: Lock, cache: Path, asset_ids: list[str], *, jobs: int = 8,
         session_factory: Callable[[], _Session] = default_session) -> SyncResult:
    """Download every file of the given lock entries; fills missing sha256 values in `lock` in place."""
    work: list[tuple[str, LockedFile, Path]] = []
    for asset_id in asset_ids:
        entry = lock.assets[asset_id]
        base = entry.cache_dir(cache, asset_id)
        for f in entry.files:
            work.append((asset_id, f, base / f.path))
    result = SyncResult()
    t0 = time.monotonic()
    with cf.ThreadPoolExecutor(max_workers=max(1, jobs)) as pool:
        futures = {pool.submit(download_file, f, dest, session_factory=session_factory): (aid, f)
                   for aid, f, dest in work}
        for fut in cf.as_completed(futures):
            aid, f = futures[fut]
            try:
                status = fut.result()
            except Exception as exc:  # noqa: BLE001 - reported and counted, partial files are kept for resume
                result.failed += 1
                log.error("%s: %s failed: %s", aid, f.path, exc)
                continue
            if status == "downloaded":
                result.downloaded += 1
                result.bytes_downloaded += f.size
                log.info("%s: downloaded %s (%.2f MB)", aid, f.path, f.size / 1e6)
            else:
                result.cached += 1
    result.seconds = time.monotonic() - t0
    return result


def verify(lock: Lock, cache: Path, asset_ids: list[str]) -> list[str]:
    """Re-hash cached files against the lock; returns a list of problems."""
    problems: list[str] = []
    for asset_id in asset_ids:
        entry = lock.assets[asset_id]
        base = entry.cache_dir(cache, asset_id)
        for f in entry.files:
            if not f.sha256:
                problems.append(f"{asset_id}: {f.path}: no sha256 in the lock yet (run --sync)")
                continue
            ok, _ = verify_file(base / f.path, f)
            if not ok:
                problems.append(f"{asset_id}: {f.path}: missing or checksum mismatch")
    return problems
