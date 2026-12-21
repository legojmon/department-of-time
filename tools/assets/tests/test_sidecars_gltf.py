"""Godot sidecar presets/merging and the glTF patch."""

from __future__ import annotations

import pytest

from conftest import minimal_gltf
from dot_assets import gltf, sidecars


@pytest.mark.parametrize("role, normal_map", [("albedo", "2"), ("orm", "2"), ("roughness", "2"), ("normal", "1")])
def test_texture_presets_match_the_verified_settings(role: str, normal_map: str) -> None:
    params = sidecars.texture_params(role)
    assert params["compress/mode"] == "2"            # VRAM compressed
    assert params["mipmaps/generate"] == "true"
    assert params["detect_3d/compress_to"] == "0"   # never re-decided by the editor
    assert params["compress/normal_map"] == normal_map
    assert "compress/channel_pack" not in params    # Optimized would turn red-only maps into RGTC_R


def test_hdri_preset_is_bc6h() -> None:
    params = sidecars.texture_params("hdri")
    assert params["compress/mode"] == "2" and params["compress/high_quality"] == "true"


def test_unknown_role_raises() -> None:
    with pytest.raises(KeyError):
        sidecars.texture_params("diffuse")


def test_rendered_sidecar_parses_back() -> None:
    text = sidecars.texture_sidecar("normal")
    assert text.startswith("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n")
    parsed = sidecars.parse(text)
    assert parsed["remap"]["importer"] == '"texture"'
    assert parsed["params"]["compress/normal_map"] == "1"


def test_scene_params_mapping() -> None:
    p = sidecars.scene_params({"light_baking": "dynamic", "import_animation": True, "animation_fps": 30})
    assert p["meshes/light_baking"] == "3"
    assert p["meshes/lightmap_texel_size"] == "0.05"
    assert p["animation/import"] == "true"
    assert sidecars.scene_params()["meshes/light_baking"] == "2"   # static lightmaps by default -> UV2


GODOT_COMPLETED = """[remap]

importer="texture"
type="CompressedTexture2D"
uid="uid://c4oh0tpkogr6d"
path.s3tc="res://.godot/imported/x.jpg-af0.s3tc.ctex"
metadata={
"imported_formats": ["s3tc_bptc"],
"vram_texture": true
}

[deps]

source_file="res://assets/x.jpg"

[params]

compress/mode=2
compress/high_quality=false
compress/normal_map=1
mipmaps/generate=true
detect_3d/compress_to=0
_subresources={
"a": {"b": [1, 2]}
}
"""


def test_parse_joins_multiline_values() -> None:
    parsed = sidecars.parse(GODOT_COMPLETED)
    assert parsed["remap"]["metadata"].startswith("{") and parsed["remap"]["metadata"].endswith("}")
    assert '"b": [1, 2]' in parsed["params"]["_subresources"]
    assert parsed["deps"]["source_file"] == '"res://assets/x.jpg"'


def test_merge_keeps_a_completed_sidecar_that_already_matches() -> None:
    assert sidecars.merge_sidecar(GODOT_COMPLETED, "texture", "CompressedTexture2D",
                                  sidecars.texture_params("normal")) is None


def test_merge_rewrites_but_preserves_uid_when_params_change() -> None:
    text = sidecars.merge_sidecar(GODOT_COMPLETED, "texture", "CompressedTexture2D",
                                  sidecars.texture_params("albedo"))
    assert text is not None
    assert 'uid="uid://c4oh0tpkogr6d"' in text
    assert "compress/normal_map=2" in text
    assert "[deps]" not in text     # Godot regenerates the rest on import


def test_merge_writes_fresh_sidecar_without_uid() -> None:
    text = sidecars.merge_sidecar(None, "scene", "PackedScene", sidecars.scene_params(), importer_version=1)
    assert text is not None and "uid=" not in text and "importer_version=1" in text


# --------------------------------------------------------------------------------------------- glTF


def _doc() -> dict:
    materials = [
        {"name": "desk_metal", "doubleSided": True,
         "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1}}},
        {"name": "potted_plant_leaves", "doubleSided": True, "alphaMode": "MASK"},
        {"name": "book_paper", "doubleSided": True,
         "pbrMetallicRoughness": {"metallicRoughnessTexture": {"index": 2}}},
        {"name": "SchoolChair_01", "doubleSided": True},
        {"name": "alarm_clock_01_Glass", "doubleSided": True,
         "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1]}, "extensions": {"KHR_materials_transmission": {}}},
        {"name": "lamp_glass", "alphaMode": "BLEND", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 0.4]}},
    ]
    images = ["textures/desk_diff_2k.jpg", "textures/desk_arm_2k.jpg", "textures/book_paper_rough_2k.jpg"]
    return minimal_gltf(materials, images)


def test_patch_adds_ao_only_from_arm_maps() -> None:
    doc = _doc()
    report = gltf.patch_document(doc)
    mats = {m["name"]: m for m in doc["materials"]}
    assert mats["desk_metal"]["occlusionTexture"] == {"index": 1}
    assert "occlusionTexture" not in mats["book_paper"]           # roughness-only map: R is not AO
    assert report.ao_added == ["desk_metal"]


def test_patch_culling_rules() -> None:
    doc = _doc()
    gltf.patch_document(doc)
    mats = {m["name"]: m for m in doc["materials"]}
    assert mats["desk_metal"]["doubleSided"] is False
    assert mats["SchoolChair_01"]["doubleSided"] is False         # "hair" inside "SchoolChair" is not a word
    assert mats["book_paper"]["doubleSided"] is True              # thin paper stays double-sided
    assert mats["potted_plant_leaves"]["doubleSided"] is True     # alpha-masked: untouched


def test_patch_marks_glass_and_makes_opaque_glass_transparent() -> None:
    doc = _doc()
    report = gltf.patch_document(doc)
    mats = {m["name"]: m for m in doc["materials"]}
    clock = mats["alarm_clock_01_Glass"]
    assert clock["extras"]["dot_material"] == "glass"
    assert clock["alphaMode"] == "BLEND"
    assert clock["pbrMetallicRoughness"]["baseColorFactor"][3] == pytest.approx(gltf.GLASS_FALLBACK_ALPHA)
    assert mats["lamp_glass"]["pbrMetallicRoughness"]["baseColorFactor"][3] == pytest.approx(0.4)  # BLEND kept
    assert sorted(report.glass) == ["alarm_clock_01_Glass", "lamp_glass"]
    assert report.glass_made_transparent == ["alarm_clock_01_Glass"]


def test_patch_remaps_uris_and_renames_buffer() -> None:
    doc = _doc()
    gltf.patch_document(doc, uri_map={"textures/desk_diff_2k.jpg": "textures/desk_diff_1k.jpg"},
                        buffer_uri="office_desk.bin")
    assert doc["images"][0]["uri"] == "textures/desk_diff_1k.jpg"
    assert doc["buffers"][0]["uri"] == "office_desk.bin"
    assert doc["asset"]["extras"]["dot_patched"] == gltf.PATCH_VERSION


def test_patch_is_idempotent() -> None:
    doc = _doc()
    gltf.patch_document(doc)
    once = repr(doc)
    gltf.patch_document(doc)
    assert repr(doc) == once


@pytest.mark.parametrize("name, words, expected", [
    ("SchoolChair_01", ("hair",), False),
    ("short_hair_02", ("hair",), True),
    ("cardboard_box_01", ("card",), False),
    ("office_notepads", ("notepad",), True),
    ("Fiberglass", ("glass",), False),
    ("wall_clock_glass", ("glass",), True),
    ("lampGlass", ("glass",), True),
])
def test_has_word(name: str, words: tuple[str, ...], expected: bool) -> None:
    assert gltf.has_word(name, words) is expected


def test_loop_animations_become_subresources_and_match_godot_expansion() -> None:
    params = sidecars.scene_params({"light_baking": "dynamic", "loop_animations": ["walk", "idle"]})
    assert params["_subresources"] == ('{"animations": {"idle": {"settings/loop_mode": 1}, '
                                       '"walk": {"settings/loop_mode": 1}}}')
    expanded = sidecars.render("scene", "PackedScene", {**params, "_subresources": (
        '{\n"animations": {\n"idle": {\n"save_to_file/enabled": false,\n"settings/loop_mode": 1\n},\n'
        '"walk": {\n"settings/loop_mode": 1\n}\n}\n}')}, uid="uid://abc", importer_version=1)
    assert sidecars.merge_sidecar(expanded, "scene", "PackedScene", params, 1) is None
    fewer = sidecars.render("scene", "PackedScene", {**params, "_subresources": '{"animations": {"idle": {}}}'})
    assert sidecars.merge_sidecar(fewer, "scene", "PackedScene", params, 1) is not None
