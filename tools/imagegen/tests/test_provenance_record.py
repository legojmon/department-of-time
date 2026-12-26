"""Provenance sidecar schema and the record adapter (images generated elsewhere)."""

from __future__ import annotations

import copy
from pathlib import Path

import pytest

from conftest import png_bytes, poster_request, write_manifest
from dot_imagegen.manifest import load_batch
from dot_imagegen.paths import RepoPaths
from dot_imagegen.pipeline import RefusedError, record_files
from dot_imagegen.provenance import CHECKLIST, file_sha256, lfs_pointer_oid, read_sidecar, sha256_bytes, validate
from dot_imagegen.style import Style


def _record(repo: RepoPaths, style: Style, tmp_path: Path, source: str, **kw) -> list[Path]:  # type: ignore[no-untyped-def]
    batch = load_batch(write_manifest(repo, [poster_request(provider="record")]), repo, style)
    f = tmp_path / "from_connector.png"
    f.write_bytes(png_bytes(1024, 1456, seed=7))
    return record_files(repo, batch, batch.requests[0], [f], source_key=source, **kw)


def test_record_from_connector(repo: RepoPaths, style: Style, tmp_path: Path) -> None:
    [img] = _record(repo, style, tmp_path, "higgsfield", model="gpt_image_2_6", job_id="job-42", url="https://example.invalid/j/42")
    side = read_sidecar(img.with_name(img.stem + ".prov.json"))
    assert validate(side) == []
    assert side["ai_generated"] is True
    assert side["source"] == {"kind": "connector", "tool": "Higgsfield MCP connector", "terms": "Higgsfield Terms of Use",
                              "original_name": "from_connector.png", "job_id": "job-42", "url": "https://example.invalid/j/42"}
    assert side["generator"]["adapter"] == "record"
    assert side["generator"]["model_requested"] == "gpt_image_2_6"
    assert side["generator"]["params_verified"] is False
    assert side["generator"]["observed_size"] == "1024x1456"
    assert side["license"]["terms_reviewed"] is False, "connector terms must be read before shipping (R8)"
    assert side["sha256"] == sha256_bytes(img.read_bytes())
    assert (tmp_path / "from_connector.png").exists(), "the original file is copied, not moved"


def test_record_prompt_as_typed(repo: RepoPaths, style: Style, tmp_path: Path) -> None:
    [img] = _record(repo, style, tmp_path, "chatgpt", model="gpt-image-2.6", prompt_as_typed="what I really typed")
    prompt = read_sidecar(img.with_name(img.stem + ".prov.json"))["prompt"]
    assert prompt["final_text"] == "what I really typed" and prompt["as_typed"] is True
    assert "Flat scan of a printed institutional poster" in prompt["rendered_text"]


def test_record_by_hand_is_not_ai(repo: RepoPaths, style: Style, tmp_path: Path) -> None:
    [img] = _record(repo, style, tmp_path, "human", model=None)
    side = read_sidecar(img.with_name(img.stem + ".prov.json"))
    assert side["ai_generated"] is False and side["license"]["status"] == "human-made"
    assert side["ship"]["steam_disclosure"] == "none"
    assert validate(side) == []


def test_record_needs_model_and_tool(repo: RepoPaths, style: Style, tmp_path: Path) -> None:
    with pytest.raises(RefusedError, match="--model is required"):
        _record(repo, style, tmp_path, "elevenlabs", model=None)
    with pytest.raises(RefusedError, match="--tool is required"):
        _record(repo, style, tmp_path, "other", model="x")


def test_numbering_continues(repo: RepoPaths, style: Style, tmp_path: Path) -> None:
    first = _record(repo, style, tmp_path, "codex", model="m")
    second = _record(repo, style, tmp_path, "codex", model="m")
    assert first[0].name.endswith("__ps001-01.png") and second[0].name.endswith("__ps001-02.png")


@pytest.fixture
def good_sidecar(repo: RepoPaths, style: Style, tmp_path: Path) -> dict:  # type: ignore[type-arg]
    [img] = _record(repo, style, tmp_path, "codex", model="m")
    return read_sidecar(img.with_name(img.stem + ".prov.json"))


@pytest.mark.parametrize("mutate, message", [
    (lambda s: s.pop("ai_generated"), "ai_generated"),
    (lambda s: s.update(schema="other/1"), "schema"),
    (lambda s: s.update(sha256="abc"), "sha256"),
    (lambda s: s.update(width=-1), "width"),
    (lambda s: s.update(created_utc="yesterday"), "created_utc"),
    (lambda s: s["review"].update(status="draft"), "review.status"),
    (lambda s: s["review"].update(status="approved"), "review.by is required"),
    (lambda s: s["review"]["checklist"].update(looks_cool=True), "checklist"),
    (lambda s: s["license"].update(status="mine"), "license.status"),
    (lambda s: s.update(ai_generated=False), "ai_generated must be false exactly when"),
    (lambda s: s["ship"].update(clearance="maybe"), "ship.clearance"),
    (lambda s: s["source"].update(kind="telepathy"), "source.kind"),
    (lambda s: s["request"].update(use="hologram"), "request.use"),
    (lambda s: s.update(role="shipped"), "master"),
    (lambda s: s.pop("prompt"), "prompt must be an object"),
])
def test_schema_rejects(good_sidecar: dict, mutate, message: str) -> None:  # type: ignore[no-untyped-def,type-arg]
    side = copy.deepcopy(good_sidecar)
    mutate(side)
    assert any(message in p for p in validate(side)), validate(side)


def test_checklist_has_eight_items() -> None:
    assert len(CHECKLIST) == 8


def test_lfs_pointer_hash_is_read_without_content(tmp_path: Path) -> None:
    oid = "a" * 64
    pointer = tmp_path / "big.png"
    pointer.write_text(f"version https://git-lfs.github.com/spec/v1\noid sha256:{oid}\nsize 12345\n", encoding="utf-8")
    assert lfs_pointer_oid(pointer) == oid and file_sha256(pointer) == oid
    real = tmp_path / "real.png"
    real.write_bytes(png_bytes(64, 64))
    assert lfs_pointer_oid(real) is None and file_sha256(real) == sha256_bytes(real.read_bytes())


def test_record_accepts_only_formats_stored_in_lfs(repo: RepoPaths, style: Style, tmp_path: Path) -> None:
    """Provider bytes are kept unmodified (R9), so a GIF or TIFF would enter Git history outside LFS."""
    import io

    from PIL import Image

    batch = load_batch(write_manifest(repo, [poster_request(provider="record")]), repo, style)
    good = tmp_path / "good.png"
    good.write_bytes(png_bytes(1024, 1456))
    gif = tmp_path / "anim.gif"
    buf = io.BytesIO()
    Image.new("RGB", (1024, 1456), (90, 90, 90)).save(buf, format="GIF")
    gif.write_bytes(buf.getvalue())
    junk = tmp_path / "notes.png"
    junk.write_text("not an image", encoding="utf-8")
    for bad, message in ((gif, "gif files are not accepted"), (junk, "not a readable image")):
        with pytest.raises(RefusedError, match=message):
            record_files(repo, batch, batch.requests[0], [good, bad], source_key="chatgpt", model="gpt-image-2.6")
    assert not repo.review_dir.exists() or not any(repo.review_dir.iterdir()), "nothing recorded from a mixed batch"
