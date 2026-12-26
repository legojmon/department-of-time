"""Manifest validation: use types, fixed sizes, slots, ship intent, ids."""

from __future__ import annotations

from pathlib import Path

import pytest

from conftest import poster_request, texture_request, write_manifest
from dot_imagegen.manifest import ManifestError, load_all, load_batch
from dot_imagegen.paths import RepoPaths
from dot_imagegen.style import Style


def _problems(repo: RepoPaths, style: Style, requests: list[dict], **top) -> str:  # type: ignore[type-arg]
    path = write_manifest(repo, requests, **top)
    with pytest.raises(ManifestError) as info:
        load_batch(path, repo, style)
    return "\n".join(info.value.problems)


def test_defaults_come_from_the_use_and_tier(repo: RepoPaths, style: Style) -> None:
    batch = load_batch(write_manifest(repo, [texture_request(), texture_request("tx002", tier="final")]), repo, style)
    explore, final = batch.requests
    assert (explore.size, explore.quality, explore.n, explore.model) == ("1024x1024", "medium", 4, "gpt-image-2.6-flare")
    assert (final.size, final.quality, final.n, final.model) == ("2048x2048", "high", 2, "gpt-image-2.6-sunburst")
    assert explore.params["background"] == "opaque" and explore.params["output_format"] == "png"
    assert explore.out_dir == "art/source/textures/concrete-test"
    assert explore.prompt is not None and "cast-in-place concrete" in explore.prompt.final_text


def test_transparent_use_sets_background(repo: RepoPaths, style: Style) -> None:
    req = {"id": "dc001", "use": "decal", "subject": "stain", "template": "T08_grime_decal", "tier": "tall",
           "ship_intent": "candidate", "slots": {"decal_type": "water stain", "shape": "tall", "story": "a leak"}}
    r = load_batch(write_manifest(repo, [req]), repo, style).requests[0]
    assert (r.size, r.params["background"]) == ("1024x2048", "transparent")


@pytest.mark.parametrize("override, message", [
    ({"params": {"size": "1536x1536"}}, "not a fixed size of use 'texture'"),
    ({"params": {"size": "4096x4096"}}, "no edge may exceed"),
    ({"params": {"n": 11}}, "n must be an integer 1..10"),
    ({"params": {"quality": "ultra"}}, "quality must be one of"),
    ({"params": {"background": "transparent"}}, "requires background 'opaque'"),
    ({"params": {"output_format": "gif"}}, "output_format must be one of"),
    ({"params": {"seed": 3}}, "unknown params"),
    ({"tier": "key"}, "has no tier 'key'"),
    ({"model": "gpt-image-2"}, "deprecated"),
    ({"model": "dall-e-3"}, "shut down"),
    ({"ship_intent": "maybe"}, "ship_intent must be one of"),
    ({"subject": "Concrete Wall"}, "kebab-case"),
    ({"id": "X1"}, "id must match"),
    ({"out_dir": "game/assets/generated/x"}, "out_dir must be a folder under art/"),
    ({"out_dir": "art/review/x"}, "may not be inside art/review"),
    ({"references": [{"path": "art/style/anchors/v1/missing.png", "role": "tone"}]}, "reference not found"),
    ({"slots": {"color": "아주 회색"}}, "Hangul"),
    ({"slots": {"colour": "gray"}}, "unknown slots"),
    ({"variant": "marble"}, "unknown variant"),
    ({"template": "T03_poster_plate"}, "is for use 'poster_plate'"),
    ({"use": "texture2"}, "unknown use"),
    ({"typo_key": 1}, "unknown keys"),
])
def test_invalid_requests_are_refused(repo: RepoPaths, style: Style, override: dict, message: str) -> None:  # type: ignore[type-arg]
    assert message in _problems(repo, style, [texture_request(**override)])


def test_concept_only_uses_cannot_be_candidates(repo: RepoPaths, style: Style) -> None:
    req = {"id": "co001", "use": "concept", "subject": "room", "template": "T01_location_concept",
           "ship_intent": "candidate", "slots": {"location": "a room", "contents": "a desk"}}
    assert "never ships" in _problems(repo, style, [req])


def test_missing_required_slot(repo: RepoPaths, style: Style) -> None:
    req = poster_request(slots={"subject": "a scale"})
    assert "missing required slot 'message'" in _problems(repo, style, [req])


def test_duplicate_ids_in_one_and_across_manifests(repo: RepoPaths, style: Style) -> None:
    assert "duplicate id" in _problems(repo, style, [texture_request(), texture_request()])
    write_manifest(repo, [texture_request("tx009")], name="first")
    write_manifest(repo, [texture_request("tx009")], name="second")
    with pytest.raises(ManifestError, match="used in both"):
        load_all(repo, style)


def test_batch_level_checks(repo: RepoPaths, style: Style) -> None:
    path = write_manifest(repo, [texture_request()], name="named_right")
    assert load_batch(path, repo, style).batch == "named_right"
    bad = repo.requests_dir / "other_name.yaml"
    bad.write_text(path.read_text(encoding="utf-8"), encoding="utf-8")
    with pytest.raises(ManifestError, match="must equal the file stem"):
        load_batch(bad, repo, style)
    assert "budget_usd must be a positive number" in _problems(repo, style, [texture_request()], budget_usd=-1)
    assert "keys not allowed in `defaults`" in _problems(repo, style, [texture_request()], defaults={"id": "x"})


def test_too_many_references(repo: RepoPaths, style: Style) -> None:
    refs = []
    for i in range(4):
        p = repo.art / "style" / "anchors" / "v1" / f"a{i}.png"
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b"x")
        refs.append({"path": f"art/style/anchors/v1/a{i}.png", "role": "tone"})
    assert "at most 3 reference images" in _problems(repo, style, [texture_request(references=refs)])


@pytest.mark.parametrize("ref_path, message", [
    ("../secrets/photo.png", "must be inside art/"),
    ("docs/photo.png", "must be inside art/"),
    ("C:/Users/someone/Pictures/photo.png", "repository-relative"),
    ("/etc/photo.png", "repository-relative"),
    ("art/review/pst_x__ps001-01.png", "may not come from art/review"),
    ("art/_inbox/download.png", "may not come from art/_inbox"),
    ("art/style/anchors/v1/board.psd", "must be one of"),
])
def test_references_are_confined_to_committed_art(repo: RepoPaths, style: Style, ref_path: str, message: str) -> None:
    """References are uploaded to the provider: only project art may go (rule R4), never arbitrary files."""
    # Create the file only where it stays inside the temporary repository, so the location check (not a
    # missing file) is what refuses it; nothing is ever written outside tmp_path.
    target = (repo.root / ref_path).resolve()
    if not ref_path.startswith(("/", "\\")) and ":" not in ref_path and repo.is_under(target, repo.root):
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(b"\x89PNG fake")
    problems = _problems(repo, style, [texture_request(references=[{"path": ref_path, "role": "tone"}])])
    assert message in problems, problems


def test_references_switch_default_model_to_sunburst(repo: RepoPaths, style: Style) -> None:
    ref = repo.art / "style" / "anchors" / "v1" / "tone.png"
    ref.parent.mkdir(parents=True)
    ref.write_bytes(b"png")
    r = load_batch(write_manifest(repo, [texture_request(references=[{"path": "art/style/anchors/v1/tone.png",
                                                                        "role": "tonal range to match"}])]),
                   repo, style).requests[0]
    assert r.model == "gpt-image-2.6-sunburst"


def test_vertical_slice_manifest_is_valid(real_paths: RepoPaths, style: Style) -> None:
    batch = load_batch(real_paths.requests_dir / "vertical_slice.yaml", real_paths, style)
    uses = {r.use for r in batch.requests}
    assert {"concept", "texture", "decal", "poster_plate", "paper", "badge", "matte", "turnaround", "ui_icon"} <= uses
    templates = {r.template for r in batch.requests}
    assert len(templates) == 12, "the vertical slice exercises every template"
    blocked = [r.id for r in batch.requests if r.blocked_by]
    assert blocked == ["vs063"]
    assert all(r.provider == "openai" for r in batch.requests)


def test_yaml_errors_are_reported(repo: RepoPaths, style: Style) -> None:
    path: Path = repo.requests_dir / "broken.yaml"
    path.write_text("schema: [unclosed", encoding="utf-8")
    with pytest.raises(ManifestError, match="invalid YAML"):
        load_batch(path, repo, style)
