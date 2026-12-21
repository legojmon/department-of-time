"""Manifest validation: every mistake is reported, valid entries get defaults."""

from __future__ import annotations

import copy
from pathlib import Path
from typing import Any

import pytest
import yaml

from dot_assets.manifest import ManifestError, load_manifest, parse_manifest

PH_FILES = [{"select": "Diffuse", "role": "albedo"}, {"select": "nor_gl", "role": "normal"},
            {"select": "arm", "role": "orm"}]


def base() -> dict[str, Any]:
    return {
        "schema": 1,
        "defaults": {"license": "CC0-1.0", "texture_policy": "world"},
        "assets": [
            {"id": "concrete_cast", "source": "polyhaven", "api_id": "concrete_wall_008", "kind": "material",
             "variant": {"resolution": "2k", "format": "jpg"}, "files": PH_FILES,
             "process": ["resize", "sidecars", "material_tres"]},
            {"id": "ceiling", "source": "ambientcg", "api_id": "OfficeCeiling001", "kind": "material",
             "variant": {"attribute": "2K-JPG"},
             "files": [{"select": "Color", "role": "albedo"}, {"select": "Roughness", "role": "roughness"}],
             "process": ["extract_zip", "pack_orm", "resize", "sidecars"]},
            {"id": "desk", "source": "polyhaven", "api_id": "metal_office_desk", "kind": "model",
             "variant": {"resolution": "2k", "format": "gltf"},
             "files": [{"select": "*_diff_*", "role": "albedo"}],
             "process": ["resize", "gltf_patch", "sidecars", "scene_sidecar"], "registered": True},
            {"id": "hdri_x", "source": "polyhaven", "api_id": "empty_warehouse_01", "kind": "hdri",
             "variant": {"resolution": "2k", "format": "hdr"}, "process": ["clean_header", "sidecars"]},
        ],
    }


def errors_of(data: dict[str, Any]) -> list[str]:
    with pytest.raises(ManifestError) as exc:
        parse_manifest(data)
    return exc.value.errors


def test_valid_manifest_gets_defaults() -> None:
    m = parse_manifest(base())
    by_id = m.by_id()
    assert by_id["concrete_cast"].target == "materials/concrete_cast"
    assert by_id["concrete_cast"].license == "CC0-1.0"
    assert by_id["concrete_cast"].texture_policy == "world"
    assert by_id["concrete_cast"].max_sizes["albedo"] == 1024
    assert by_id["desk"].texture_policy == "registered"      # registered implies the registered policy
    assert by_id["desk"].max_sizes["albedo"] == 2048
    assert by_id["hdri_x"].target == "hdri/hdri_x"


def test_x_prefixed_anchor_keys_are_allowed() -> None:
    data = base()
    data["x-anchors"] = {"files": PH_FILES}
    assert len(parse_manifest(data).assets) == 4


@pytest.mark.parametrize("mutate, needle", [
    (lambda d: d["assets"][0].update(license="CC-BY-4.0"), "allow-list"),
    (lambda d: d["assets"][0].update(id="Bad-Id"), "id must match"),
    (lambda d: d["assets"][0].update(source="sketchfab"), "source must be one of"),
    (lambda d: d["assets"][0].update(kind="texture"), "kind must be one of"),
    (lambda d: d["assets"][0].update(process=["resize", "scene_sidecar"]), "not allowed for kind material"),
    (lambda d: d["assets"][0].update(process=["resize", "resize"]), "lists a step twice"),
    (lambda d: d["assets"][0].update(files=[]), "role per file"),
    (lambda d: d["assets"][0].update(files=[{"select": "Diffuse", "role": "colour"}]), "is not one of"),
    (lambda d: d["assets"][0].update(unexpected=1), "unknown keys"),
    (lambda d: d["assets"][0].update(target="../escape"), "relative path under game/assets"),
    (lambda d: d["assets"][0].update(target="models/concrete"), "must start with materials/"),
    (lambda d: d["assets"][0]["variant"].update(resolution="2048"), "resolution must look like"),
    (lambda d: d["assets"][1].update(process=["pack_orm", "sidecars"]), "need the extract_zip step"),
    (lambda d: d["assets"][1]["variant"].update(attribute="2K"), None),
    (lambda d: d["assets"][2].update(texture_policy="world"), "cannot use the world texture policy"),
    (lambda d: d["assets"][2].update({"import": {"light_baking": "baked"}}), "light_baking must be"),
    (lambda d: d["assets"][2].update({"import": {"colour": 1}}), "import keys must be"),
    (lambda d: d["assets"].append(copy.deepcopy(d["assets"][0])), "duplicate id"),
    (lambda d: d.update(schema=2), "schema must be 1"),
])
def test_invalid_entries_are_reported(mutate: Any, needle: str | None) -> None:
    data = base()
    mutate(data)
    if needle is None:          # mutation that is still valid
        parse_manifest(data)
        return
    errors = errors_of(data)
    assert any(needle in e for e in errors), errors


def test_url_source_rules() -> None:
    data = base()
    data["assets"].append({"id": "body", "source": "url", "kind": "character", "authors": ["Team"],
                           "urls": [{"url": "http://example.invalid/a.zip", "path": "a.zip", "sha256": "xyz"}],
                           "process": ["resize"]})
    errors = errors_of(data)
    assert any("must be https" in e for e in errors)
    assert any("64 lowercase hex" in e for e in errors)


def test_all_errors_are_collected_at_once() -> None:
    data = base()
    data["assets"][0]["license"] = "proprietary"
    data["assets"][3]["kind"] = "sky"
    errors = errors_of(data)
    assert len(errors) >= 2


def test_select_and_digests(tmp_path: Path) -> None:
    path = tmp_path / "manifest.yaml"
    path.write_text(yaml.safe_dump(base()), encoding="utf-8")
    m = load_manifest(path)
    assert [a.id for a in m.select(["c*"])] == ["concrete_cast", "ceiling"]
    with pytest.raises(ManifestError):
        m.select(["nothing_*"])
    desk = m.by_id()["desk"]
    digest = desk.fetch_digest()
    assert digest == parse_manifest(base()).by_id()["desk"].fetch_digest()     # stable
    changed = base()
    changed["assets"][2]["variant"]["resolution"] = "4k"
    assert parse_manifest(changed).by_id()["desk"].fetch_digest() != digest    # fetch-relevant change
    changed = base()
    changed["assets"][2]["use"] = "different text"
    assert parse_manifest(changed).by_id()["desk"].fetch_digest() == digest    # not fetch-relevant


def test_repository_manifest_is_valid() -> None:
    manifest = Path(__file__).resolve().parents[1] / "manifest.yaml"
    m = load_manifest(manifest)
    assert len(m.assets) >= 30
    assert all(a.license == "CC0-1.0" for a in m.assets)
