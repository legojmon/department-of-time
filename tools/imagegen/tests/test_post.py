"""post.py on synthetic images: tiling, PBR maps, grading, alpha report, and real Hangul type."""

from __future__ import annotations

from pathlib import Path

import numpy as np
import pytest
from PIL import Image, ImageFont
from scipy import ndimage as ndi

import post
from conftest import HANGUL_SAMPLE


@pytest.fixture(scope="module")
def noisy_texture() -> np.ndarray:
    """Band-limited colour noise with a baked lighting gradient, like a raw generator texture."""
    rng = np.random.default_rng(1)
    lum = ndi.gaussian_filter(rng.normal(size=(512, 512)), 3)
    col = ndi.gaussian_filter(rng.normal(size=(512, 512, 3)), (6, 6, 0))
    img = 128 + (lum / lum.std() * 20)[..., None] + col / col.std() * 4
    img += np.linspace(-35, 35, 512)[None, :, None] + np.linspace(-15, 15, 512)[:, None, None]
    img[..., 0] += 6  # slightly warm, like concrete
    img[..., 2] -= 6
    return np.clip(img, 0, 255).astype(np.uint8)


# ------------------------------------------------------------------------------------- tiling
def test_make_tileable_brings_seam_below_threshold(noisy_texture: np.ndarray) -> None:
    raw = post.seam_error(noisy_texture)
    tiled = post.make_tileable(post.flatten_lighting(noisy_texture))
    assert raw > 3.0, "the synthetic input must start with a visible seam"
    assert post.seam_error(tiled) < post.SEAM_THRESHOLD
    assert post.seam_error(np.tile(tiled, (2, 2, 1))[256:768, 256:768]) < post.SEAM_THRESHOLD


def test_make_tileable_leaves_the_centre_untouched(noisy_texture: np.ndarray) -> None:
    tiled = post.make_tileable(noisy_texture, band=0.2)
    c = slice(int(512 * 0.2) + 1, int(512 * 0.8) - 1)
    assert np.abs(tiled[c, c].astype(int) - noisy_texture[c, c].astype(int)).max() <= 1


def test_cross_fade_preserves_detail_variance(noisy_texture: np.ndarray) -> None:
    flat = post.flatten_lighting(noisy_texture)
    tiled = post.make_tileable(flat).astype(np.float32)
    high = tiled - ndi.gaussian_filter(tiled, (6, 6, 0), mode="wrap")
    edge_band = np.concatenate([high[:, :40], high[:, -40:]], axis=1).std()
    centre = high[:, 200:312].std()
    assert edge_band / centre > 0.8, "the blend band must not go soft"


def test_flatten_and_tile_remove_the_lighting_gradient(noisy_texture: np.ndarray) -> None:
    # Research L5: 0.578 -> 0.083 after texture_set; flattening alone leaves edge bias that tiling removes.
    raw = post.lighting_gradient(noisy_texture)
    flat = post.lighting_gradient(post.flatten_lighting(noisy_texture))
    assert raw > 0.5 and flat < raw / 3
    assert post.lighting_gradient(post.make_tileable(post.flatten_lighting(noisy_texture))) < post.GRADIENT_THRESHOLD


def test_make_tileable_validates_band(noisy_texture: np.ndarray) -> None:
    with pytest.raises(ValueError):
        post.make_tileable(noisy_texture, band=0.7)


# ------------------------------------------------------------------------------------ PBR maps
def test_derived_maps_are_tileable_and_well_formed(noisy_texture: np.ndarray) -> None:
    albedo = post.make_tileable(post.flatten_lighting(noisy_texture))
    maps = post.derive_maps(albedo, metallic=0.0)
    normal, orm = maps["normal"], maps["orm"]
    assert normal.shape == orm.shape == albedo.shape
    assert post.seam_error(normal) < post.SEAM_THRESHOLD and post.seam_error(orm) < post.SEAM_THRESHOLD
    mean = normal.reshape(-1, 3).mean(axis=0)
    assert abs(mean[0] - 127.5) < 3 and abs(mean[1] - 127.5) < 3 and mean[2] > 240, "OpenGL normal map, mostly +Z"
    assert 0.6 * 255 - 1 <= orm[..., 0].min() and orm[..., 0].max() <= 255, "R = AO in [floor, 1]"
    assert 0.55 * 255 - 1 <= orm[..., 1].min() and orm[..., 1].max() <= 0.95 * 255 + 1, "G = roughness"
    assert (orm[..., 2] == 0).all(), "B = metallic"


def test_texture_set_writes_three_maps(noisy_texture: np.ndarray, tmp_path: Path) -> None:
    src = tmp_path / "master.png"
    Image.fromarray(noisy_texture).save(src)
    out = post.texture_set(src, tmp_path / "out" / "wall", size=256)
    assert sorted(p.name for p in out.values()) == ["wall_albedo.png", "wall_normal.png", "wall_orm.png"]
    assert Image.open(out["albedo"]).size == (256, 256)


# ------------------------------------------------------------------------------------- grading
@pytest.fixture(scope="module")
def colour_frame() -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(3)
    img = rng.integers(0, 256, size=(128, 128, 3), dtype=np.uint8)
    mask = np.zeros((128, 128), np.float32)
    mask[:, :64] = 1.0
    return img, mask


def test_grade_outside_mask_is_exactly_gray(colour_frame: tuple[np.ndarray, np.ndarray]) -> None:
    img, mask = colour_frame
    for grain in (0.0, 0.012):
        out = post.grade_selective(img, mask, chroma_amount=1.0, grain=grain)
        assert post.chroma(out)[:, 64:].max() == 0
        assert post.chroma_outside(out, mask) == 0


@pytest.mark.parametrize("amount", [0.25, 0.66, 1.0])
def test_grade_inside_mask_scales_chroma(colour_frame: tuple[np.ndarray, np.ndarray], amount: float) -> None:
    img, mask = colour_frame
    out = post.grade_selective(img, mask, chroma_amount=amount, grain=0.0)
    ratio = post.chroma(out)[:, :64].mean() / post.chroma(img)[:, :64].mean()
    assert ratio == pytest.approx(amount, abs=0.02)


def test_chroma_curve_follows_the_contract() -> None:
    assert post.chroma_for_level(0.0) == 0.0
    assert post.chroma_for_level(0.1) == pytest.approx(0.15 + 0.85 * 0.1 ** 0.6)
    assert post.chroma_for_level(0.5) == pytest.approx(0.15 + 0.85 * 0.5 ** 0.6)
    assert post.chroma_for_level(1.0) == pytest.approx(1.0)
    with pytest.raises(ValueError):
        post.chroma_for_level(1.2)


def test_grade_level_uses_the_curve(colour_frame: tuple[np.ndarray, np.ndarray]) -> None:
    img, mask = colour_frame
    a = post.grade_selective(img, mask, level=0.5, grain=0.0)
    b = post.grade_selective(img, mask, chroma_amount=post.chroma_for_level(0.5), grain=0.0)
    assert np.array_equal(a, b)
    with pytest.raises(ValueError):
        post.grade_selective(img, mask, level=0.5, chroma_amount=0.5)


def test_warm_and_cool_tones_touch_only_the_gray() -> None:
    gray = np.full((4, 4, 3), 148, np.uint8)
    assert tuple(post.grade_selective(gray, None, tone="warm", grain=0.0)[0, 0]) == (151, 148, 144)
    assert tuple(post.grade_selective(gray, None, tone="cool", grain=0.0)[0, 0]) == (144, 148, 152)
    assert tuple(post.grade_selective(gray, None, tone="neutral", grain=0.0)[0, 0]) == (148, 148, 148)


def test_mono_without_mask(colour_frame: tuple[np.ndarray, np.ndarray]) -> None:
    out = post.grade_selective(colour_frame[0], None, grain=0.0)
    assert post.chroma(out).max() == 0


def test_bake_luminance_keeps_alpha_and_removes_all_colour(colour_frame: tuple[np.ndarray, np.ndarray]) -> None:
    rgb = colour_frame[0]
    rgba = np.dstack([rgb, np.linspace(0, 255, rgb.shape[1], dtype=np.uint8)[None, :].repeat(rgb.shape[0], 0)])
    out = post.bake_luminance(rgba)
    assert out.shape == rgba.shape and np.array_equal(out[..., 3], rgba[..., 3])
    assert post.chroma(out).max() == 0
    expected = np.clip(np.rint(rgb.astype(np.float32) @ post.REC709), 0, 255).astype(np.uint8)
    assert np.array_equal(out[..., 0], expected)
    assert post.bake_luminance(rgb).shape == rgb.shape
    with pytest.raises(ValueError):
        post.bake_luminance(rgb[..., 0])


def test_alpha_report_tells_real_cutouts_from_fakes() -> None:
    real = np.zeros((64, 64, 4), np.uint8)
    real[16:48, 16:48] = (90, 80, 70, 255)
    real[14:50, 14:50, 3] = np.maximum(real[14:50, 14:50, 3], 120)
    fake = np.full((64, 64, 4), 255, np.uint8)
    r, f = post.alpha_report(real), post.alpha_report(fake)
    assert r["corners_transparent"] and not r["touches_frame"] and r["soft_pixels"] > 0
    assert not f["corners_transparent"] and f["touches_frame"]
    assert post.alpha_report(real[..., :3]) == {"has_alpha": False}


# ---------------------------------------------------------------------------------- real type
def test_compose_text_renders_hangul_with_a_real_font(hangul_font: Path) -> None:
    plate = Image.new("RGB", (1024, 512), (245, 244, 233))
    layers = [
        {"text": "시간 관리국", "size": 96, "color": "#08171D", "box": [40, 40, 984, 200], "align": "center"},
        {"text": "주머니는 횡령의\n시작입니다", "size": 48, "color": [178, 58, 46], "box": [40, 240, 984, 400],
         "align": "left", "tracking": 2},
        {"text": "DEPARTMENT OF TIME", "size": 32, "color": "#286064", "box": [40, 420, 984, 470],
         "align": "right", "tracking": 6},
    ]
    out = post.compose_text(plate, layers, default_font=hangul_font)
    arr = np.asarray(out.convert("RGB")).astype(int)
    ink = np.abs(arr - np.array([245, 244, 233])).sum(axis=2) > 60
    assert ink[40:200].sum() > 2000, "the headline was drawn"
    assert ink[240:400, :500].sum() > 1000, "left-aligned body lines were drawn"
    assert ink[420:470, 512:].sum() > ink[420:470, :512].sum(), "right alignment"
    assert not ink[:30].any() and not ink[480:].any(), "nothing outside the boxes"
    font = ImageFont.truetype(str(hangul_font), 64)
    masks = {bytes(font.getmask(ch)) for ch in "시간관리국"}
    assert len(masks) == 5, "five different syllables give five different glyphs (no tofu)"
    assert post.missing_glyphs(font, HANGUL_SAMPLE) == []


def test_compose_text_overflow_and_height(hangul_font: Path) -> None:
    plate = Image.new("RGB", (400, 200), "white")
    with pytest.raises(post.TextLayoutError, match="does not fit"):
        post.compose_text(plate, [{"text": "시간은 만들 수도 없앨 수도 없습니다", "size": 64, "box": [0, 0, 400, 100]}],
                          default_font=hangul_font)
    with pytest.raises(post.TextLayoutError, match="taller"):
        post.compose_text(plate, [{"text": "가\n나\n다", "size": 64, "box": [0, 0, 400, 120]}], default_font=hangul_font)


@pytest.mark.parametrize("text, size, gap", [
    ("시간 관리국", 120, 1.3),
    ("시간 관리국\n용모 단정", 96, 1.15),
    ("Jgpq 국 jy", 100, 1.0),
    ("DEPARTMENT OF TIME", 64, 1.3),
])
def test_compose_text_never_draws_outside_its_box(hangul_font: Path, text: str, size: int, gap: float) -> None:
    """The overflow guard measures real glyph ink (descenders, accents), not the nominal font size.

    A box exactly ``size`` tall per line used to pass the old check while the ink spilled below it.
    """
    plate = Image.new("RGB", (1600, 900), "white")
    lines = text.split("\n")
    nominal = [200, 200, 1500, 200 + size + int(size * gap) * (len(lines) - 1)]
    layer = {"text": text, "size": size, "line_gap": gap, "color": "#000000"}
    font = ImageFont.truetype(str(hangul_font), size)
    ink_bottom = max(font.getbbox(ch)[3] for ch in text if not ch.isspace()) + int(size * gap) * (len(lines) - 1)
    if ink_bottom > nominal[3] - nominal[1]:
        with pytest.raises(post.TextLayoutError, match="taller than its box"):
            post.compose_text(plate, [{**layer, "box": nominal}], default_font=hangul_font)
    roomy = [200, 150, 1500, 200 + ink_bottom + 1]
    out = post.compose_text(plate, [{**layer, "box": roomy}], default_font=hangul_font)
    ys, xs = np.nonzero(np.asarray(out.convert("L")) < 250)
    assert ys.size > 0
    assert roomy[1] <= ys.min() and ys.max() < roomy[3] and roomy[0] <= xs.min() and xs.max() < roomy[2]


def test_compose_text_refuses_missing_glyphs(latin_only_font: Path) -> None:
    with pytest.raises(post.TextLayoutError, match="no glyph"):
        post.compose_text(Image.new("RGB", (800, 200)), [{"text": "관리국", "size": 48, "box": [0, 0, 800, 200]}],
                          default_font=latin_only_font)


def test_missing_glyphs_with_pillow_default_font() -> None:
    font = ImageFont.load_default(size=32)
    assert post.missing_glyphs(font, "OK 시간") == ["간", "시"]
    assert post.missing_glyphs(font, "Department") == []


def test_find_font_searches_dirs(hangul_font: Path, tmp_path: Path) -> None:
    assert post.find_font(hangul_font) == hangul_font
    assert post.find_font(hangul_font.name, [hangul_font.parent]) == hangul_font
    with pytest.raises(FileNotFoundError, match="--font"):
        post.find_font("NoSuchFont-Regular.ttf", [tmp_path])


def test_post_cli_tile_and_measure(noisy_texture: np.ndarray, tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    src = tmp_path / "raw.png"
    Image.fromarray(noisy_texture).save(src)
    assert post.main(["tile", str(src), "--out", str(tmp_path / "t.png"), "--flatten", "--preview"]) == 0
    assert (tmp_path / "t_2x2.png").is_file()
    assert post.main(["measure", str(tmp_path / "t.png")]) == 0
    out = capsys.readouterr().out
    seam = float(next(line for line in out.splitlines() if line.startswith("seam_error")).split(": ")[1])
    assert seam < post.SEAM_THRESHOLD
