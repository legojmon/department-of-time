"""HTTP helpers: per-thread sessions with our User-Agent, retries with backoff, and a polite API rate limit.

Poly Haven's API terms ask every client to identify itself with a User-Agent naming the software; ambientCG is a
one-person service that asks for gentle use. API calls are therefore throttled globally; file downloads go to the
CDNs and are only limited by the worker count.
"""

from __future__ import annotations

import logging
import threading
import time
from typing import Any

import requests

from .config import USER_AGENT

log = logging.getLogger(__name__)

_tls = threading.local()


def session() -> requests.Session:
    """Return this thread's session (requests.Session is not thread-safe)."""
    s = getattr(_tls, "session", None)
    if s is None:
        s = requests.Session()
        s.headers["User-Agent"] = USER_AGENT
        _tls.session = s
    return s


class RateLimiter:
    """Minimum interval between calls, shared by all threads."""

    def __init__(self, per_second: float) -> None:
        self.interval = 1.0 / per_second
        self._lock = threading.Lock()
        self._next = 0.0

    def wait(self) -> None:
        with self._lock:
            now = time.monotonic()
            delay = self._next - now
            self._next = max(now, self._next) + self.interval
        if delay > 0:
            time.sleep(delay)


API_LIMIT = RateLimiter(per_second=3.0)


def get_json(url: str, params: dict[str, Any] | None = None, *, attempts: int = 5, timeout: float = 60.0) -> Any:
    """GET a JSON document with retries (exponential backoff) under the global API rate limit."""
    last: Exception | None = None
    for attempt in range(attempts):
        API_LIMIT.wait()
        try:
            r = session().get(url, params=params, timeout=timeout)
            r.raise_for_status()
            return r.json()
        except (requests.RequestException, ValueError) as exc:
            last = exc
            log.warning("GET %s failed (%s), attempt %d/%d", url, exc, attempt + 1, attempts)
            time.sleep(min(2 ** attempt, 30))
    raise RuntimeError(f"giving up on {url}: {last}")


def head_size(url: str, *, timeout: float = 60.0) -> int:
    """Return Content-Length of a URL after redirects."""
    API_LIMIT.wait()
    r = session().head(url, allow_redirects=True, timeout=timeout)
    r.raise_for_status()
    size = int(r.headers.get("content-length", "0"))
    if size <= 0:
        raise RuntimeError(f"{url}: server did not report a size")
    return size
