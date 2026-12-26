"""Style block provenance and the twelve prompt templates."""

from __future__ import annotations

import pytest

from dot_imagegen.paths import RepoPaths
from dot_imagegen.style import AMENDMENTS, Style, amend, extract_bible_paragraph
from dot_imagegen.templates import TemplateError, lint, load_template, render, template_ids

EXPECTED_TEMPLATES = {
    "T01_location_concept": "concept",
    "T02_prop_concept_selective": "concept",
    "T03_poster_plate": "poster_plate",
    "T04_document_plate": "paper",
    "T05_id_badge_plate": "badge",
    "T06_calendar_plate": "paper",
    "T07_tileable_surface": "texture",
    "T08_grime_decal": "decal",
    "T09_matte_surface_city": "matte",
    "T10_character_turnaround": "turnaround",
    "T11_ui_icon_sheet": "ui_icon",
    "T12_t01_tool_sketch": "concept",
}


def test_style_block_is_the_amended_style_bible_paragraph(real_paths: RepoPaths, style: Style) -> None:
    markdown = real_paths.style_bible.read_text(encoding="utf-8")
    original = extract_bible_paragraph(markdown)
    assert original.startswith("High-fidelity black-and-white photograph look")
    assert style.style_block == amend(original)


def test_amendments_remove_text_and_numbers(style: Style) -> None:
    assert "numbered" not in style.style_block
    assert "unless specified." not in style.style_block.split("No people")[0]  # no "No text unless specified."
    assert "No text" in style.style_block
    for _old, new, reason in AMENDMENTS:
        assert new in style.style_block and reason


def test_twelve_templates_with_expected_uses(real_paths: RepoPaths) -> None:
    ids = template_ids(real_paths.templates_dir)
    assert set(ids) == set(EXPECTED_TEMPLATES)
    for tid, use in EXPECTED_TEMPLATES.items():
        assert load_template(real_paths.templates_dir, tid).use == use


@pytest.mark.parametrize("tid", sorted(EXPECTED_TEMPLATES))
def test_template_lints_clean_and_has_negatives(real_paths: RepoPaths, style: Style, tid: str) -> None:
    t = load_template(real_paths.templates_dir, tid)
    assert lint(t, style) == []
    assert t.negative, "every template carries its own negative constraints"


def _sample_slots(t) -> dict[str, str]:  # type: ignore[no-untyped-def]
    return {name: f"sample {name.replace('_', ' ')}" for name, spec in t.slots.items() if spec.required}


@pytest.mark.parametrize("tid", sorted(EXPECTED_TEMPLATES))
def test_template_renders_with_always_constraints(real_paths: RepoPaths, style: Style, tid: str) -> None:
    t = load_template(real_paths.templates_dir, tid)
    record = render(t, style, _sample_slots(t))
    text = record.final_text
    assert "{" not in text, "no unfilled slot"
    assert text.count("Constraints: ") == 1
    for constraint in style.always:
        assert constraint in text
    assert (style.style_block in text) == (t.family == "look" and t.style_block)
    assert 500 < len(text) < 32_000


def test_only_look_templates_attach_the_style_block(real_paths: RepoPaths) -> None:
    attached = {tid for tid in EXPECTED_TEMPLATES if load_template(real_paths.templates_dir, tid).style_block}
    assert attached == {"T01_location_concept", "T02_prop_concept_selective"}


@pytest.mark.parametrize("variant", ["concrete", "terrazzo", "plaster", "rust"])
def test_surface_variants(real_paths: RepoPaths, style: Style, variant: str) -> None:
    t = load_template(real_paths.templates_dir, "T07_tileable_surface")
    record = render(t, style, {}, variant=variant)
    assert record.variant == variant
    assert t.variants[variant]["material"] in record.final_text
    assert style.blocks["asset_flat_albedo"] in record.final_text


def test_request_slot_overrides_variant(real_paths: RepoPaths, style: Style) -> None:
    t = load_template(real_paths.templates_dir, "T07_tileable_surface")
    record = render(t, style, {"color": "cool blue-gray"}, variant="concrete")
    assert "Color: cool blue-gray." in record.final_text


def test_slot_errors(real_paths: RepoPaths, style: Style) -> None:
    t = load_template(real_paths.templates_dir, "T03_poster_plate")
    with pytest.raises(TemplateError, match="missing required slot 'message'"):
        render(t, style, {"subject": "a scale"})
    with pytest.raises(TemplateError, match="unknown slots"):
        render(t, style, {"subject": "a scale", "message": "x", "slogan": "y"})
    with pytest.raises(TemplateError, match="Hangul"):
        render(t, style, {"subject": "a scale", "message": "시간은 만들 수 없습니다"})
    with pytest.raises(TemplateError, match="unknown variant"):
        render(load_template(real_paths.templates_dir, "T07_tileable_surface"), style, {}, variant="marble")


def test_references_are_numbered_with_roles(real_paths: RepoPaths, style: Style) -> None:
    t = load_template(real_paths.templates_dir, "T01_location_concept")
    record = render(t, style, {"location": "a room", "contents": "a desk"},
                    references=[{"path": "a.png", "role": "gray-box screenshot to preserve"},
                                {"path": "b.png", "role": "tonal range to match"}])
    assert "Image 1 is the gray-box screenshot to preserve. Image 2 is the tonal range to match." in record.final_text


def test_slot_values_with_braces_are_literal(real_paths: RepoPaths, style: Style) -> None:
    t = load_template(real_paths.templates_dir, "T08_grime_decal")
    record = render(t, style, {"decal_type": "soot halo {x}", "shape": "round", "story": "a lamp"})
    assert "soot halo {x}" in record.final_text
