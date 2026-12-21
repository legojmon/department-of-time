"""Review queue, approval, rejection, human edits, promotion, texture sets and compose."""

from __future__ import annotations

from pathlib import Path

import numpy as np
import pytest
import yaml
from PIL import Image

import post
from conftest import QueueFn, poster_request, texture_request
from dot_imagegen.paths import RepoPaths
from dot_imagegen.promote import PromoteError, compose, promote, texture
from dot_imagegen.provenance import CHECKLIST, file_sha256, find_sidecar, read_sidecar, validate
from dot_imagegen.review import ReviewError, approve, human_edit, list_queue, reject


def _aid(image: Path) -> str:
    return image.stem


def test_queue_lists_pending(repo: RepoPaths, queue_api: QueueFn) -> None:
    written = queue_api([texture_request(params={"n": 2})])
    assert [side["asset_id"] for _, side in list_queue(repo)] == [_aid(p) for p in written]


def test_approve_moves_to_out_dir_and_records_review(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img, _] = queue_api([texture_request(params={"n": 2})])
    sp = approve(repo, _aid(img), by="art-lead", checks=["matches_style_bible", "no_baked_text"], note="good grain")
    assert sp.parent == repo.root / "art" / "source" / "textures" / "concrete-test"
    assert (sp.parent / img.name).is_file() and not img.exists()
    side = read_sidecar(sp)
    assert validate(side) == []
    assert side["review"]["status"] == "approved" and side["review"]["by"] == "art-lead"
    assert side["review"]["checklist"]["no_baked_text"] is True and side["review"]["checklist"]["tileable_or_na"] is False
    assert side["license"]["contains_generated_text"] is False
    assert len(list_queue(repo)) == 1


def test_reject_keeps_sidecar_and_sets_image_aside(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([texture_request(params={"n": 1})])
    sp = reject(repo, _aid(img), by="art-lead", note="lighting gradient baked in")
    assert sp == repo.root / "art/source/textures/concrete-test/rejected" / f"{_aid(img)}.prov.json"
    assert (repo.review_rejected_dir / img.name).is_file()
    assert read_sidecar(sp)["review"]["notes"] == "lighting gradient baked in"
    with pytest.raises(ReviewError, match="--note"):
        reject(repo, _aid(img), by="x", note=" ")


def test_reapproval_after_rejection_restores_the_image(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([texture_request(params={"n": 1})])
    reject(repo, _aid(img), by="a", note="first look")
    sp = approve(repo, _aid(img), by="b", all_checks=True)
    side = read_sidecar(sp)
    assert (sp.parent / img.name).is_file()
    assert side["review"]["history"][0]["status"] == "rejected"


def test_unknown_checklist_item(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([texture_request(params={"n": 1})])
    with pytest.raises(ReviewError, match="unknown checklist"):
        approve(repo, _aid(img), by="a", checks=["pretty"])


# --------------------------------------------------------------------------------------- promote
def test_promote_refusals(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([poster_request(params={"n": 1})])
    aid = _aid(img)
    dest = "game/assets/generated/paper/poster.png"
    with pytest.raises(PromoteError, match="not approved"):
        promote(repo, aid, dest)
    approve(repo, aid, by="a", checks=["matches_style_bible"])
    with pytest.raises(PromoteError, match="checklist incomplete"):
        promote(repo, aid, dest)
    approve(repo, aid, by="a", all_checks=True)
    with pytest.raises(PromoteError, match="must be a file under game/assets/generated"):
        promote(repo, aid, "game/assets/poster.png")
    with pytest.raises(PromoteError, match="keep the extension"):
        promote(repo, aid, "game/assets/generated/paper/poster.jpg")
    assert not (repo.ship_root / "paper").exists(), "nothing written in any refused case"


def test_concept_only_requests_never_ship(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([poster_request(params={"n": 1}, ship_intent="concept-only")])
    approve(repo, _aid(img), by="a", all_checks=True)
    with pytest.raises(PromoteError, match="concept-only"):
        promote(repo, _aid(img), "game/assets/generated/paper/p.png")


def test_promote_ships_file_sidecar_and_import(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([poster_request(params={"n": 1})])
    aid = _aid(img)
    approve(repo, aid, by="a", all_checks=True)
    [target] = promote(repo, aid, "game/assets/generated/paper/dress_check.png")
    master_sp = find_sidecar(repo, aid)
    master = read_sidecar(master_sp)
    assert target.read_bytes() == (master_sp.parent / master["file"]).read_bytes(), "copied unchanged"
    shipped = read_sidecar(target.with_name(target.name + ".prov.json"))
    assert validate(shipped) == []
    assert shipped["role"] == "shipped" and shipped["file"] == "dress_check.png"
    assert shipped["sha256"] == file_sha256(target)
    assert shipped["master"]["asset_id"] == aid and shipped["ship"]["clearance"] == "cleared"
    assert master["ship"]["clearance"] == "cleared"
    assert master["ship"]["shipped_as"][0]["path"] == "game/assets/generated/paper/dress_check.png"
    imp = target.with_name(target.name + ".import").read_text(encoding="utf-8")
    assert 'importer="texture"' in imp and "compress/mode=2" in imp and "mipmaps/generate=true" in imp
    with pytest.raises(PromoteError, match="--replace"):
        promote(repo, aid, "game/assets/generated/paper/dress_check.png")
    with pytest.raises(ReviewError, match="already shipped"):
        approve(repo, aid, by="a", all_checks=True)


def test_connector_output_needs_terms_note(repo: RepoPaths, style, tmp_path: Path) -> None:  # type: ignore[no-untyped-def]
    from conftest import png_bytes, write_manifest
    from dot_imagegen.manifest import load_batch
    from dot_imagegen.pipeline import record_files

    batch = load_batch(write_manifest(repo, [poster_request(provider="record")]), repo, style)
    f = tmp_path / "c.png"
    f.write_bytes(png_bytes(1024, 1456))
    [img] = record_files(repo, batch, batch.requests[0], [f], source_key="higgsfield", model="gpt_image_2_6")
    approve(repo, _aid(img), by="a", all_checks=True)
    with pytest.raises(PromoteError, match="terms not reviewed"):
        promote(repo, _aid(img), "game/assets/generated/paper/c.png")
    approve(repo, _aid(img), by="a", all_checks=True, terms_note="read Higgsfield ToS: commercial use allowed")
    assert promote(repo, _aid(img), "game/assets/generated/paper/c.png")


def test_texture_ships_tileable_set_with_imports(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([texture_request(params={"n": 1})])
    approve(repo, _aid(img), by="a", all_checks=True)
    outs = texture(repo, _aid(img), "game/assets/generated/textures/concrete_a/concrete_a", size=512, mono=True)
    assert [p.name for p in outs] == ["concrete_a_albedo.png", "concrete_a_normal.png", "concrete_a_orm.png"]
    albedo = np.asarray(Image.open(outs[0]))
    assert post.seam_error(albedo) < post.SEAM_THRESHOLD
    assert post.chroma(albedo).max() == 0, "--mono bakes luminance"
    normal_imp = outs[1].with_name(outs[1].name + ".import").read_text(encoding="utf-8")
    orm_imp = outs[2].with_name(outs[2].name + ".import").read_text(encoding="utf-8")
    assert "compress/normal_map=1" in normal_imp
    assert 'roughness/src_normal="res://assets/generated/textures/concrete_a/concrete_a_normal.png"' in orm_imp
    assert "roughness/mode=3" in orm_imp
    master = read_sidecar(find_sidecar(repo, _aid(img)))
    assert master["post"][0]["step"] == "texture_set" and len(master["ship"]["shipped_as"]) == 3
    for p in outs:
        assert validate(read_sidecar(p.with_name(p.name + ".prov.json"))) == []


def test_texture_refuses_non_texture(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([poster_request(params={"n": 1})])
    approve(repo, _aid(img), by="a", all_checks=True)
    with pytest.raises(PromoteError, match="needs a texture master"):
        texture(repo, _aid(img), "game/assets/generated/textures/x/x")


# ------------------------------------------------------------------------------- derived assets
def test_human_edit_log_and_derived_file(repo: RepoPaths, queue_api: QueueFn, tmp_path: Path) -> None:
    [img] = queue_api([poster_request(params={"n": 1})])
    aid = _aid(img)
    sp = human_edit(repo, aid, by="painter", what="cleaned a smudge", tool="Krita")
    side = read_sidecar(sp)
    assert side["human_edits"][0]["what"] == "cleaned a smudge"
    assert side["license"]["status"] == "ai-generated+human-edited"
    approve(repo, aid, by="lead", all_checks=True)
    edited = tmp_path / "edited.png"
    Image.new("RGB", (1024, 1456), (200, 190, 180)).save(edited)
    derived = human_edit(repo, aid, by="painter", what="repainted the lower margin", file=edited)
    assert derived.name == f"{aid}.e1.png" and derived.parent == repo.review_dir
    dside = read_sidecar(derived.with_name(f"{aid}.e1.prov.json"))
    assert validate(dside) == []
    assert dside["role"] == "derived" and dside["derived_from"] == [aid] and dside["review"]["status"] == "pending"
    assert dside["master"]["sha256"] == read_sidecar(find_sidecar(repo, aid))["sha256"]


def test_compose_typesets_onto_an_approved_plate(repo: RepoPaths, queue_api: QueueFn, hangul_font: Path,
                                                 tmp_path: Path) -> None:
    [img] = queue_api([poster_request(params={"n": 1})])
    aid = _aid(img)
    layers = tmp_path / "layers.ko.yaml"
    layers.write_text(yaml.safe_dump({"layers": [
        {"text": "용모 단정", "size": 120, "color": "#08171D", "box": [80, 60, 944, 260], "align": "center"}]},
        allow_unicode=True), encoding="utf-8")
    with pytest.raises(PromoteError, match="not approved"):
        compose(repo, aid, layers, font=hangul_font)
    approve(repo, aid, by="lead", all_checks=True)
    out = compose(repo, aid, layers, font=hangul_font, tag="ko")
    side = read_sidecar(out.with_name(f"{aid}.ko.prov.json"))
    assert side["license"]["typeset_text"] is True
    assert side["license"]["contains_generated_text"] is False, "typeset text is not generated text"
    assert side["post"][-1]["step"] == "compose_text"
    assert side["post"][-1]["params"]["fonts"][0]["file"] == hangul_font.name
    # the derived plate ships like any other asset once reviewed
    approve(repo, f"{aid}.ko", by="lead", all_checks=True)
    [shipped] = promote(repo, f"{aid}.ko", "game/assets/generated/paper/dress_check_ko.png")
    assert read_sidecar(shipped.with_name(shipped.name + ".prov.json"))["license"]["typeset_text"] is True


def test_all_checks_constant_is_used(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([poster_request(params={"n": 1})])
    side = read_sidecar(approve(repo, _aid(img), by="a", all_checks=True))
    assert set(side["review"]["checklist"]) == set(CHECKLIST) and all(side["review"]["checklist"].values())
