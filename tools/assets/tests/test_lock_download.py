"""Lock file logic and the resumable, checksum-verified downloader (with a fake HTTP session)."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
from typing import Any

import pytest

from dot_assets import download
from dot_assets.lock import (Lock, LockedAsset, LockedFile, check_against_manifest, load_lock, merge_resolved,
                             validate_lock_data)

PAYLOAD = bytes(range(256)) * 400          # 102,400 bytes


def md5(b: bytes) -> str:
    return hashlib.md5(b).hexdigest()


def sha(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


class FakeResponse:
    def __init__(self, status: int, body: bytes) -> None:
        self.status_code = status
        self.body = body

    def raise_for_status(self) -> None:
        if self.status_code >= 400:
            import requests
            raise requests.HTTPError(f"HTTP {self.status_code}")

    def iter_content(self, chunk: int) -> Any:
        for i in range(0, len(self.body), chunk):
            yield self.body[i:i + chunk]

    def __enter__(self) -> "FakeResponse":
        return self

    def __exit__(self, *exc: object) -> None:
        return None


class FakeSession:
    """Serves PAYLOAD; honours Range unless told not to; can truncate the first response."""

    def __init__(self, body: bytes = PAYLOAD, *, honour_range: bool = True, truncate_first: int | None = None) -> None:
        self.body = body
        self.honour_range = honour_range
        self.truncate_first = truncate_first
        self.calls: list[dict[str, str]] = []

    def get(self, url: str, **kwargs: Any) -> FakeResponse:
        headers = kwargs.get("headers") or {}
        self.calls.append(dict(headers))
        body = self.body
        status = 200
        if "Range" in headers and self.honour_range:
            start = int(headers["Range"].split("=")[1].rstrip("-"))
            body, status = body[start:], 206
        if self.truncate_first is not None and len(self.calls) == 1:
            body = body[: self.truncate_first]
        return FakeResponse(status, body)


def locked_file(**kw: Any) -> LockedFile:
    base = {"path": "a/file.bin", "url": "https://cdn.invalid/file.bin", "size": len(PAYLOAD)}
    base.update(kw)
    return LockedFile(**base)


def test_fresh_download_fills_sha256(tmp_path: Path) -> None:
    f = locked_file(md5=md5(PAYLOAD))
    dest = tmp_path / "file.bin"
    assert download.download_file(f, dest, session_factory=FakeSession) == "downloaded"
    assert dest.read_bytes() == PAYLOAD
    assert f.sha256 == sha(PAYLOAD)
    assert not dest.with_name("file.bin.part").exists()


def test_cached_file_is_rehashed_and_reused(tmp_path: Path) -> None:
    dest = tmp_path / "file.bin"
    dest.write_bytes(PAYLOAD)
    session = FakeSession()
    f = locked_file(sha256=sha(PAYLOAD))
    assert download.download_file(f, dest, session_factory=lambda: session) == "cached"
    assert session.calls == []


def test_corrupt_cached_file_is_downloaded_again(tmp_path: Path) -> None:
    dest = tmp_path / "file.bin"
    dest.write_bytes(b"x" * len(PAYLOAD))
    f = locked_file(sha256=sha(PAYLOAD))
    assert download.download_file(f, dest, session_factory=FakeSession) == "downloaded"
    assert dest.read_bytes() == PAYLOAD


def test_interrupted_download_resumes_with_range(tmp_path: Path) -> None:
    dest = tmp_path / "file.bin"
    session = FakeSession(truncate_first=30_000)
    f = locked_file(md5=md5(PAYLOAD))
    assert download.download_file(f, dest, session_factory=lambda: session, backoff=0) == "downloaded"
    assert dest.read_bytes() == PAYLOAD
    assert session.calls[0] == {}
    assert session.calls[1] == {"Range": "bytes=30000-"}


def test_existing_part_file_resumes(tmp_path: Path) -> None:
    dest = tmp_path / "file.bin"
    dest.with_name("file.bin.part").write_bytes(PAYLOAD[:5000])
    session = FakeSession()
    download.download_file(locked_file(), dest, session_factory=lambda: session)
    assert session.calls == [{"Range": "bytes=5000-"}]
    assert dest.read_bytes() == PAYLOAD


def test_server_ignoring_range_restarts_cleanly(tmp_path: Path) -> None:
    dest = tmp_path / "file.bin"
    dest.with_name("file.bin.part").write_bytes(PAYLOAD[:5000])
    session = FakeSession(honour_range=False)
    download.download_file(locked_file(sha256=sha(PAYLOAD)), dest, session_factory=lambda: session)
    assert dest.read_bytes() == PAYLOAD


def test_md5_mismatch_fails_and_keeps_nothing(tmp_path: Path) -> None:
    dest = tmp_path / "file.bin"
    with pytest.raises(IOError):
        download.download_file(locked_file(md5="0" * 32), dest, session_factory=FakeSession, attempts=2, backoff=0)
    assert not dest.exists()
    assert not dest.with_name("file.bin.part").exists()


def test_sha256_pin_is_enforced(tmp_path: Path) -> None:
    dest = tmp_path / "file.bin"
    with pytest.raises(IOError):
        download.download_file(locked_file(sha256="f" * 64), dest, session_factory=FakeSession, attempts=1)
    assert not dest.exists()


def _lock_with_two_files() -> Lock:
    files = [locked_file(path="x/one.bin", md5=md5(PAYLOAD)), locked_file(path="two.bin")]
    asset = LockedAsset(source="polyhaven", api_id="thing", kind="model", title="Thing", authors=["A"],
                        page="https://polyhaven.com/a/thing", license="CC0-1.0", fetch_digest="d", files=files)
    return Lock({"thing": asset})


def test_sync_and_verify_over_a_lock(tmp_path: Path) -> None:
    lock = _lock_with_two_files()
    result = download.sync(lock, tmp_path, ["thing"], jobs=2, session_factory=FakeSession)
    assert (result.downloaded, result.cached, result.failed) == (2, 0, 0)
    assert all(f.sha256 == sha(PAYLOAD) for f in lock.assets["thing"].files)
    assert (tmp_path / "polyhaven" / "thing" / "x" / "one.bin").exists()
    assert download.verify(lock, tmp_path, ["thing"]) == []
    (tmp_path / "polyhaven" / "thing" / "two.bin").write_bytes(b"tampered")
    assert len(download.verify(lock, tmp_path, ["thing"])) == 1
    again = download.sync(lock, tmp_path, ["thing"], session_factory=FakeSession)
    assert (again.downloaded, again.cached) == (1, 1)


def test_lock_round_trip_is_deterministic(tmp_path: Path) -> None:
    lock = _lock_with_two_files()
    path = tmp_path / "manifest.lock.json"
    lock.save(path)
    text = path.read_text(encoding="utf-8")
    assert text.endswith("\n") and "\r" not in text
    loaded = load_lock(path)
    loaded.save(path)
    assert path.read_text(encoding="utf-8") == text
    assert [f.path for f in loaded.assets["thing"].files] == ["two.bin", "x/one.bin"]   # sorted


def test_validate_lock_data_rejects_unsafe_entries() -> None:
    data = json.loads(_lock_with_two_files().dumps())
    files = data["assets"]["thing"]["files"]
    files[0]["path"] = "../../etc/passwd"
    files[1]["md5"] = "nothex"
    files[1]["url"] = "http://insecure.invalid/x"
    errors = validate_lock_data(data)
    assert any("unsafe file path" in e for e in errors)
    assert any("md5" in e for e in errors)
    assert any("https" in e for e in errors)


def test_merge_resolved_keeps_sha_only_for_unchanged_files() -> None:
    old = _lock_with_two_files().assets["thing"]
    for f in old.files:
        f.sha256 = "a" * 64
    new = _lock_with_two_files().assets["thing"]
    new.files[1].url = "https://cdn.invalid/changed.bin"
    merged = merge_resolved(old, new)
    by_path = {f.path: f for f in merged.files}
    assert by_path["x/one.bin"].sha256 == "a" * 64
    assert by_path["two.bin"].sha256 is None


def test_check_against_manifest() -> None:
    lock = _lock_with_two_files()
    assert check_against_manifest(lock, {"thing": "d"}) == []
    problems = check_against_manifest(lock, {"thing": "changed", "new_one": "x"})
    assert any("manifest changed" in p for p in problems)
    assert any("new_one: not in the lock" in p for p in problems)
    assert any("not in the manifest" in p for p in check_against_manifest(lock, {}))
    assert check_against_manifest(lock, {}, orphans=False) == []
