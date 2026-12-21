"""Fixed sizes per use and the cost calculator (docs/tech/research/imagegen.md sections 1.4, 1.5, 4.4)."""

from __future__ import annotations

import pytest

from dot_imagegen.pricing import estimate_usd, output_tokens, prompt_usd
from dot_imagegen.uses import MODELS, RETIRED_MODELS, USES, SizeError, default_model, parse_size


@pytest.mark.parametrize("use", sorted(USES))
def test_every_fixed_size_obeys_the_api_rules(use: str) -> None:
    for tier in USES[use].tiers.values():
        w, h = parse_size(tier.size)
        assert w % 16 == 0 and h % 16 == 0
        assert max(w, h) <= 3840
        assert 655_360 <= w * h <= 8_294_400
        assert max(w, h) / min(w, h) <= 3


@pytest.mark.parametrize("size, reason", [
    ("4096x4096", "exceed"),          # 4K square is impossible
    ("1000x1000", "multiples of 16"),
    ("512x512", "pixel count"),
    ("3840x1024", "aspect ratio"),    # 3.75:1
    ("1024", "WIDTHxHEIGHT"),
    ("auto", "WIDTHxHEIGHT"),
])
def test_invalid_sizes_are_refused(size: str, reason: str) -> None:
    with pytest.raises(SizeError, match=reason):
        parse_size(size)


def test_largest_square_is_2880() -> None:
    assert parse_size("2880x2880") == (2880, 2880)


def test_report_size_table_is_encoded() -> None:
    expected = {
        "concept": {"1536x864", "2560x1440", "3840x2160"},
        "poster_plate": {"1024x1456", "1440x2048"},
        "paper": {"1024x1456", "1440x2048"},
        "emblem": {"1024x1024"},
        "sign_plate": {"1536x512", "2304x768"},
        "texture": {"1024x1024", "2048x2048"},
        "decal": {"1024x1024", "1024x2048"},
        "matte": {"1536x512", "3840x1280", "3840x1920"},
        "ui_icon": {"1024x1024"},
        "ui_illustration": {"1536x1024"},
        "turnaround": {"1536x768", "3072x1536"},
        "badge": {"1024x1632", "1360x2160"},  # added: CR80 card proportions
    }
    assert {u: set(spec.sizes) for u, spec in USES.items()} == expected
    assert USES["matte"].tiers["final"].size == "3840x1280" and USES["matte"].tiers["final"].quality == "xhigh"


def test_never_shipping_uses() -> None:
    assert {u for u, s in USES.items() if not s.ships} == {"concept", "emblem", "ui_icon", "turnaround"}


def test_transparent_uses() -> None:
    assert {u for u, s in USES.items() if s.background == "transparent"} == {
        "badge", "emblem", "sign_plate", "decal", "ui_icon"}


def test_model_defaults_and_retired_models() -> None:
    assert default_model("explore", False) == "gpt-image-2.6-flare"
    assert default_model("final", False) == "gpt-image-2.6-sunburst"
    assert default_model("explore", True) == "gpt-image-2.6-sunburst"  # edits use Sunburst
    assert "gpt-image-2" in RETIRED_MODELS and "gpt-image-2" not in MODELS


# Ten third-party points that OpenAI's calculator formula reproduces (report 1.5, verifier L9).
@pytest.mark.parametrize("size, quality, tokens, usd", [
    ("1024x1024", "low", 824, 0.025),
    ("1024x1024", "medium", 1449, 0.043),
    ("1024x1024", "high", 1756, 0.053),
    ("1024x1024", "xhigh", 3122, 0.094),
    ("1024x1024", "max", 7024, 0.211),
    ("1536x1536", "high", 2511, 0.075),
    ("2048x2048", "low", 1668, 0.050),
    ("2048x2048", "medium", 2944, 0.088),
    ("2048x2048", "high", 3568, 0.107),
    ("2880x2880", "high", 5930, 0.178),
])
def test_calculator_reproduces_verified_price_points(size: str, quality: str, tokens: int, usd: float) -> None:
    assert output_tokens(size, quality, "gpt-image-2.6-sunburst") == tokens
    assert estimate_usd(size, quality, 1) == pytest.approx(usd, abs=0.0006)


# The report's per-use unit costs at the project's fixed sizes (section 1.5 table).
@pytest.mark.parametrize("size, quality, tokens, usd", [
    ("1536x864", "medium", 924, 0.028),
    ("2560x1440", "high", 1843, 0.055),
    ("3840x2160", "xhigh", 5930, 0.178),
    ("3840x2160", "max", 13342, 0.40),
    ("1440x2048", "high", 2020, 0.061),
    ("2048x2048", "high", 3568, 0.107),
    ("1024x1024", "high", 1756, 0.053),
    ("3840x1280", "xhigh", 2324, 0.070),
    ("3072x1536", "high", 1935, 0.058),
])
def test_project_unit_costs(size: str, quality: str, tokens: int, usd: float) -> None:
    assert output_tokens(size, quality) == tokens
    assert estimate_usd(size, quality, 1) == pytest.approx(usd, abs=0.0006)


def test_non_square_costs_less_than_square_with_same_pixels() -> None:
    # The old heuristic overpriced non-square sizes; the formula does not.
    assert output_tokens("3840x1280", "xhigh") < output_tokens("2208x2208", "xhigh")


def test_gpt_image_25_has_no_multiplier() -> None:
    assert output_tokens("1024x1024", "low", "gpt-image-2.5-flare") == 196
    assert output_tokens("1024x1024", "medium", "gpt-image-2.5-sunburst") == 439
    assert output_tokens("1024x1024", "high", "gpt-image-2.5-sunburst") == 1756


def test_estimate_scales_with_n_and_rejects_unknown_quality() -> None:
    assert estimate_usd("1536x864", "medium", 4, "gpt-image-2.6-flare") == pytest.approx(0.111, abs=0.0005)
    with pytest.raises(ValueError):
        output_tokens("1024x1024", "ultra")


def test_prompt_text_estimate_is_small() -> None:
    assert prompt_usd(4000) == pytest.approx(0.005, abs=1e-6)
