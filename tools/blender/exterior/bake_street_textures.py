"""Bakes the photographic surfaces and the painted signs of the frozen street.

    python tools/blender/exterior/bake_street_textures.py [surfaces] [signs]

Input: the CC0 photo scans under game/assets/materials, the OFL fonts under game/ui/fonts and, when they
exist, the shop interiors rendered by render_shop_windows.py (build/shop_windows/*.png).
Output, under game/stages/exterior/kit/textures:
    street_surfaces.webp  a 4 x 2 sheet of tiling surfaces. R: brightness relative to the mean (0.5 = as the
                          vertex colour says), G and B: tangent normal, A: roughness factor (0.5 = 1).
    street_signs.webp     every sign, poster and shop window, in grey.
    street_signs.json     where each picture is in the sheet, for the mesh builder.
All shop names are invented; there are no real brands.
"""

from __future__ import annotations

import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
MATERIALS = os.path.join(REPO, "game", "assets", "materials")
FONTS = os.path.join(REPO, "game", "ui", "fonts")
WINDOWS = os.path.join(REPO, "build", "shop_windows")
OUT = os.path.join(REPO, "game", "stages", "exterior", "kit", "textures")
SIZE = 1024

# Order of the surfaces in the sheet; common.py and exterior_mono.gdshaderinc use the same order.
LAYERS = ["concrete", "plaster", "tile", "brick", "metal", "asphalt", "wood", "shutter"]


# ------------------------------------------------------------------------------------------ surfaces

def photo(name: str, kind: str) -> np.ndarray:
    path = os.path.join(MATERIALS, name, f"{name}_{kind}.jpg")
    image = Image.open(path).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    return np.asarray(image, dtype=np.float32) / 255.0


def grey_of(name: str) -> np.ndarray:
    """Linear luminance of a scan, divided by its mean."""
    rgb = photo(name, "albedo") ** 2.2
    grey = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    return grey / grey.mean()


def normal_of(name: str) -> np.ndarray:
    return photo(name, "normal")[..., :2] * 2.0 - 1.0


def rough_of(name: str) -> np.ndarray:
    rough = photo(name, "orm")[..., 1]
    return rough / rough.mean()


def slopes(height: np.ndarray, strength: float) -> np.ndarray:
    """Tangent normal xy (y up) of a tiling height field in pixels."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    return np.stack([-dx, dy], axis=-1) * strength


def noise(seed: int, sigma: float) -> np.ndarray:
    field = np.random.default_rng(seed).standard_normal((SIZE, SIZE)).astype(np.float32)
    field = ndimage.gaussian_filter(field, sigma, mode="wrap")
    return field / field.std()


def masonry(columns: int, rows: int, joint_x: float, joint_y: float, stagger: bool, seed: int):
    """Height (0 in the joint, 1 on the face) and a per-unit random value of bricks or tiles."""
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    wobble = noise(seed + 9, 14) * 0.0007
    row = np.floor((y + wobble) * rows)
    shift = (row % 2) * 0.5 if stagger else 0.0
    u = (x + wobble) * columns + shift
    column = np.floor(u) % columns
    fu, fv = u - np.floor(u), (y + wobble) * rows - row
    edge = np.minimum(np.minimum(fu, 1 - fu) / joint_x, np.minimum(fv, 1 - fv) / joint_y)
    table = np.random.default_rng(seed).random((rows + 1, columns + 1)).astype(np.float32)
    unit = table[row.astype(int) % rows, column.astype(int)]
    return np.clip(edge - 0.6, 0, 1), unit


def surface(name: str):
    """(brightness, normal xy, roughness) of one surface; brightness and roughness have mean 1."""
    if name == "concrete":
        return grey_of("concrete_cast") ** 1.15, normal_of("concrete_cast") * 1.2, rough_of("concrete_cast")
    if name == "plaster":
        peeling = grey_of("wall_paint_cracked")
        base = grey_of("plaster_painted")
        patch = np.clip((noise(3, 60) - 0.75) * 1.6, 0, 1)
        grey = base * (1 - patch) + peeling * 0.86 * patch
        normal = normal_of("plaster_painted") * (1 - patch[..., None]) + normal_of("wall_paint_cracked") * patch[..., None]
        return grey, normal * 1.3, rough_of("plaster_painted")
    if name == "tile":
        face, unit = masonry(8, 20, 0.022, 0.05, False, 21)
        glaze = 0.84 + 0.3 * unit + 0.05 * noise(5, 30)
        lost = (unit > 0.985).astype(np.float32)
        mortar = grey_of("concrete_cast") * 0.42
        grey = mortar * (1 - face) + glaze * (0.9 + 0.1 * grey_of("plaster_painted")) * face
        grey = grey * (1 - lost) + grey_of("concrete_cast") * 0.5 * lost
        pillow = ndimage.gaussian_filter(face, 2.0, mode="wrap")
        return grey, slopes(pillow, 2.2), np.where(face > 0.5, 0.75, 1.9)
    if name == "brick":
        face, unit = masonry(8, 24, 0.05, 0.14, True, 31)
        body = grey_of("concrete_cast") * (0.62 + 0.75 * unit) * (1 + 0.1 * noise(8, 2.0))
        mortar = grey_of("plaster_painted") * 1.32
        soot = 1 - 0.12 * np.clip(noise(12, 40), -1, 1.5)
        grey = (mortar * (1 - face) + body * face) * soot
        height = ndimage.gaussian_filter(face, 1.6, mode="wrap") + 0.08 * noise(9, 2.2) * face
        return grey, slopes(height, 2.6), np.ones((SIZE, SIZE), np.float32)
    if name == "metal":
        grey = grey_of("metal_enamel_green")
        return grey, normal_of("metal_enamel_green"), rough_of("metal_enamel_green")
    if name == "asphalt":
        # Bitumen with its aggregate showing: stones of three sizes, worn flat on top.
        stones = np.zeros((SIZE, SIZE), np.float32)
        for seed, sigma, weight in ((41, 1.3, 0.5), (42, 2.4, 0.8), (43, 4.0, 0.5)):
            stones += np.clip(noise(seed, sigma) - 0.35, 0, 1.2) * weight
        cracks = np.exp(-np.abs(noise(44, 46)) * 60) * np.clip(noise(45, 70), 0, 1)
        grey = (0.62 + 0.55 * stones) * (0.8 + 0.2 * grey_of("concrete_cast")) * (1 - 0.7 * cracks)
        grey *= 1 + 0.1 * noise(46, 60)
        return grey, slopes(ndimage.gaussian_filter(stones, 0.8, mode="wrap") - 2 * cracks, 1.1), 1.1 - 0.25 * stones
    if name == "wood":
        return grey_of("wood_dark_varnished"), normal_of("wood_dark_varnished"), rough_of("wood_dark_varnished")
    if name == "shutter":
        # Rolling shutter: 8 cm slats across, over rusting painted steel.
        y = np.mgrid[0:SIZE, 0:SIZE][0].astype(np.float32) / SIZE * 16
        fold = np.abs(np.sin(y * math.pi)) ** 0.55
        run = ndimage.gaussian_filter1d(noise(51, 9), 70, axis=0, mode="wrap")  # rust runs down from the rivets
        rust = np.clip(run / run.std() * 0.1 + 0.04, 0, 0.3)
        paint = ndimage.gaussian_filter(grey_of("metal_enamel_green"), 1.2, mode="wrap")
        grey = np.clip(paint / paint.mean(), 0.75, 1.2) * (0.6 + 0.45 * fold) * (1 - rust)
        return grey, slopes(fold * 9, 0.7) + normal_of("steel_rusty") * 0.15, 0.9 + 0.5 * rust
    raise ValueError(name)


def bake_surfaces() -> None:
    sheet = np.zeros((SIZE * 2, SIZE * 4, 4), np.float32)
    for index, name in enumerate(LAYERS):
        grey, normal, rough = surface(name)
        grey = grey / grey.mean()
        rough = rough / rough.mean()
        # Take out what is broader than a metre: it would show the repeat along a facade.
        grey = grey / np.clip(ndimage.gaussian_filter(grey, 220, mode="wrap"), 0.3, None)
        cell = np.stack([np.clip(grey * 0.5, 0, 1), np.clip(normal[..., 0], -1, 1) * 0.5 + 0.5,
                         np.clip(normal[..., 1], -1, 1) * 0.5 + 0.5, np.clip(rough * 0.5, 0.05, 1)], axis=-1)
        row, column = divmod(index, 4)
        sheet[row * SIZE:(row + 1) * SIZE, column * SIZE:(column + 1) * SIZE] = cell
    image = Image.fromarray((sheet * 255 + 0.5).astype(np.uint8), "RGBA")
    image.save(os.path.join(OUT, "street_surfaces.webp"), quality=93, method=6, exact=True)
    print("street_surfaces.webp", image.size)


# ------------------------------------------------------------------------------------------ signs

SHEET = (4096, 3072)
GOTHIC = "pretendard/Pretendard-Bold.otf"
PLEX = "ibm_plex_sans_kr/IBMPlexSansKR-Medium.otf"
SERIF = "maruburi/MaruBuri-Bold.otf"
PEN = "nanum_pen_script/NanumPenScript-Regular.ttf"

# name: (what they sell, telephone, face, style)
SHOPS = {
    "새봄약국": ("양약 · 한약 조제", "2-3417", GOTHIC, "badge:약"),
    "은하수다방": ("커피 · 쌍화차", "3-0882", SERIF, "tubes"),
    "솔밭이발관": ("조발 · 면도 · 염색", "2-5106", GOTHIC, "pole"),
    "달빛사진관": ("증명 · 가족 · 돌사진", "2-1935", SERIF, "camera"),
    "샛별전파사": ("라디오 · 텔레비전 수리", "4-2270", GOTHIC, "panels"),
    "우리복덕방": ("가옥 · 토지 · 전세", "3-6641", PEN, "cloth"),
    "동백양복점": ("신사복 맞춤 전문", "2-7718", SERIF, "band"),
    "글벗서점": ("새 책 · 헌 책 · 교환", "3-4029", SERIF, "wood"),
    "맛나분식": ("만두 · 우동 · 떡볶이", "4-1153", GOTHIC, "split"),
    "청운당구장": ("이층", "2-9340", GOTHIC, "balls"),
    "꽃샘미용실": ("파마 · 고데 · 신부화장", "4-6085", PEN, "tubes"),
    "오복식당": ("백반 · 설렁탕 · 냉면", "2-2861", GOTHIC, "split"),
    "별밭문구": ("학용품 · 사무용품", "3-7552", GOTHIC, "panels"),
    "늘봄제과": ("생과자 · 생일 케이크", "2-4498", PEN, "band"),
    "한마음의원": ("내과 · 소아과", "3-1207", GOTHIC, "badge:+"),
    "고운세탁소": ("드라이크리닝 · 다림질", "4-3366", GOTHIC, "band"),
    "참맛정육점": ("쇠고기 · 돼지고기", "2-6013", GOTHIC, "split"),
    "새한철물": ("건재 · 공구 · 페인트", "4-5574", GOTHIC, "tin"),
    "반달안경": ("시력검사 · 안경 수리", "3-9921", SERIF, "glasses"),
    "온누리여행사": ("국내 · 국외 안내", "2-8230", PLEX, "panels"),
    "초원다방": ("커피 · 홍차 · 음악", "3-3745", PEN, "tubes"),
    "금잔디꽃집": ("생화 · 화환 · 화분", "4-7809", SERIF, "cloth"),
}
VERTICAL = ["약", "다방", "당구장", "이발", "사진", "분식", "의원", "여관", "서점", "세탁", "전파사", "안경"]
BILLBOARDS = {"새한철물": "tubes", "초원다방": "tubes", "글벗서점": "panels", "오복식당": "split"}
POSTERS = [
    ("시간은\n기록됩니다", "시간 관리국"),
    ("남은 시간\n신고 기간", "가까운 창구로"),
    ("주인 잃은\n시간을\n찾습니다", "분실 시간 보관소"),
    ("오후 다섯 시\n정시 퇴근", "지키면 모두가 편합니다"),
    ("극장\n마지막 회", "오늘 밤 일곱 시"),
    ("방을\n놓습니다", "볕 잘 듦 · 복덕방 문의"),
]
SMALL = {"버스": ("버스", 1.0), "공중전화": ("공중전화", 5.4), "택시": ("택시", 3.3), "행선": ("32  시청 · 역전", 6.4),
         "전차": ("7  종점", 5.4), "신문": ("신문 · 잡지 · 담배", 8.0), "중앙역": ("중앙역", 5.6)}


def font_at(face: str, size: float) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(os.path.join(FONTS, face), max(int(size), 6))


def lettering(text: str, face: str, box: tuple[int, int], weight: float = 0.0, spacing: float = 0.0,
              brush: float = 0.0, seed: int = 0) -> Image.Image:
    """A mask of [text] fitted to a box, stretched like sign painters did, thickened and with a worn edge."""
    width, height = box
    size = 300
    font = font_at(face, size)
    advance = [font.getlength(ch) + spacing * size for ch in text]
    canvas = Image.new("L", (int(sum(advance)) + size, size * 2), 0)
    draw = ImageDraw.Draw(canvas)
    x = size * 0.3
    for ch, step in zip(text, advance):
        draw.text((x, size * 0.3), ch, 255, font=font)
        x += step
    canvas = canvas.crop(canvas.getbbox())
    if weight > 0:
        reach = max(1, int(weight * size)) | 1
        padded = Image.new("L", (canvas.width + reach * 2, canvas.height + reach * 2), 0)
        padded.paste(canvas, (reach, reach))
        # Alternate square and round growth: heavy strokes with corners a brush could leave.
        canvas = Image.fromarray(ndimage.grey_dilation(np.asarray(padded), footprint=_disc(reach)))
    fit = min(width / canvas.width, height / canvas.height * 1.0)
    w = min(width, int(canvas.width * fit * 1.18))
    canvas = canvas.resize((max(w, 1), max(int(canvas.height * fit), 1)), Image.LANCZOS)
    if brush > 0:
        canvas = roughen(canvas, brush, seed)
    out = Image.new("L", box, 0)
    out.paste(canvas, ((width - canvas.width) // 2, (height - canvas.height) // 2))
    return out


def _disc(diameter: int) -> np.ndarray:
    r = diameter / 2
    y, x = np.mgrid[0:diameter, 0:diameter] - (diameter - 1) / 2
    return (np.abs(x) ** 2.6 + np.abs(y) ** 2.6) <= r ** 2.6


def roughen(mask: Image.Image, amount: float, seed: int) -> Image.Image:
    data = np.asarray(mask, np.float32)
    rng = np.random.default_rng(seed)
    dx = ndimage.gaussian_filter(rng.standard_normal(data.shape), 5) * amount * 30
    dy = ndimage.gaussian_filter(rng.standard_normal(data.shape), 5) * amount * 30
    y, x = np.mgrid[0:data.shape[0], 0:data.shape[1]]
    return Image.fromarray(ndimage.map_coordinates(data, [y + dy, x + dx], order=1).clip(0, 255).astype(np.uint8))


class Board:
    """One sign, painted at twice its size in the sheet."""

    def __init__(self, width: int, height: int, ground: float, seed: int) -> None:
        self.w, self.h = width * 2, height * 2
        self.seed = seed
        self.rng = np.random.default_rng(seed)
        self.image = Image.new("L", (self.w, self.h), int(ground * 255))
        self.draw = ImageDraw.Draw(self.image)

    def ink(self, mask: Image.Image, at: tuple[int, int], value: float, shadow: float = 0.0, drop: int = 5) -> None:
        if shadow > 0:
            dark = Image.new("L", self.image.size, 0)
            for step in range(1, drop + 1):
                dark.paste(255, (at[0] + step, at[1] + step), mask)
            soft = dark.filter(ImageFilter.GaussianBlur(1.2))
            self.image = Image.composite(self.image.point(lambda v: int(v * (1 - shadow))), self.image, soft)
        self.image.paste(int(value * 255), at, mask)
        self.draw = ImageDraw.Draw(self.image)

    def write(self, text: str, face: str, rect: tuple[float, float, float, float], value: float, weight: float = 0.0,
              spacing: float = 0.0, brush: float = 0.0, shadow: float = 0.0, drop: int = 5) -> None:
        x0, y0, x1, y1 = (int(rect[0] * self.w), int(rect[1] * self.h), int(rect[2] * self.w), int(rect[3] * self.h))
        mask = lettering(text, face, (x1 - x0, y1 - y0), weight, spacing, brush, self.seed)
        self.ink(mask, (x0, y0), value, shadow, drop)

    def box(self, rect: tuple[float, float, float, float], value: float, outline: float | None = None, line: int = 4) -> None:
        shape = [rect[0] * self.w, rect[1] * self.h, rect[2] * self.w - 1, rect[3] * self.h - 1]
        self.draw.rectangle(shape, fill=None if value < 0 else int(value * 255),
                            outline=None if outline is None else int(outline * 255), width=line)

    def finish(self, age: float = 1.0, frame: bool = True) -> Image.Image:
        """Weather: sun-bleached paint, flakes down to rust, runs under the screws, soot along the top."""
        grey = np.asarray(self.image, np.float32) / 255.0
        h, w = grey.shape
        oy, ox = int(self.rng.integers(0, 400)), int(self.rng.integers(0, 400))
        reps = (h // SIZE + 2, w // SIZE + 2)
        paint = np.tile(grey_of("plaster_painted"), reps)[oy:oy + h, ox:ox + w]
        flakes = np.tile(grey_of("wall_paint_cracked"), reps)[ox:ox + h, oy:oy + w]
        rust = np.tile(grey_of("steel_rusty"), reps)[oy:oy + h, ox:ox + w]
        y, x = np.mgrid[0:h, 0:w].astype(np.float32)
        grey = grey * (1 + (paint - 1) * 0.55 * age)
        blotch = ndimage.gaussian_filter(self.rng.standard_normal((h // 8 + 2, w // 8 + 2)), 7)
        blotch = ndimage.zoom(blotch / blotch.std(), 8, order=1)[:h, :w]
        grey *= 1 + 0.05 * age * blotch
        # Flaking grows from the edges.
        edge = np.minimum(np.minimum(x, w - x), np.minimum(y, h - y)) / h
        loss = np.clip((flakes - 1.0) * -2.4 + 0.75 * np.exp(-edge * 16) + 0.22 * blotch - 1.18 / max(age, 0.05), 0, 1)
        loss = np.clip(loss * 5, 0, 1)
        grey = grey * (1 - loss) + 0.17 * rust * loss
        # Runs of rust and soot from the top edge and the screws.
        runs = np.zeros((h, w), np.float32)
        for _ in range(int(9 * age * w / h / 3) + 3):
            cx, start, length = self.rng.integers(0, w), self.rng.choice([0, 0, int(h * 0.1)]), self.rng.uniform(0.25, 0.95) * h
            wide = self.rng.uniform(1.5, 7.0)
            drift = np.cumsum(self.rng.normal(0, 0.12, h))
            fade = np.clip(1 - (y - start) / length, 0, 1) * (y >= start)
            runs = np.maximum(runs, np.exp(-((x - cx - drift[:, None]) / wide) ** 2) * fade * self.rng.uniform(0.2, 0.6))
        grey *= 1 - runs * age * 0.8
        grey *= 1 - 0.32 * age * np.exp(-y / (h * 0.09)) - 0.22 * age * np.exp(-(h - y) / (h * 0.07))
        image = Image.fromarray((np.clip(grey, 0, 1) * 255).astype(np.uint8))
        if frame:
            image = self._frame(image)
        return image.resize((self.w // 2, self.h // 2), Image.LANCZOS)

    def _frame(self, image: Image.Image) -> Image.Image:
        draw = ImageDraw.Draw(image)
        t = 9
        for i in range(t):
            lit = 120 if i < 2 else (74 if i < t - 2 else 26)
            draw.line([(i, i), (self.w - 1 - i, i)], fill=lit)
            draw.line([(i, i), (i, self.h - 1 - i)], fill=int(lit * 0.8))
            draw.line([(i, self.h - 1 - i), (self.w - 1 - i, self.h - 1 - i)], fill=int(lit * 0.45))
            draw.line([(self.w - 1 - i, i), (self.w - 1 - i, self.h - 1 - i)], fill=int(lit * 0.55))
        for x in np.linspace(26, self.w - 26, max(3, self.w // 420)):
            for y in (20, self.h - 20):
                draw.ellipse([x - 5, y - 5, x + 5, y + 5], fill=44)
                draw.ellipse([x - 4, y - 5, x + 2, y + 1], fill=150)
        return image


def _side_text(board: Board, sells: str, phone: str, rect, ink: float, face: str = GOTHIC) -> None:
    x0, y0, x1, y1 = rect
    middle = (y0 + y1) / 2
    board.write(sells, face, (x0, y0, x1, middle - 0.03), ink, 0.006)
    board.write("전화 " + phone, PLEX, (x0, middle + 0.05, x1, y1), ink, 0.01)


def shop_board(name: str, width: int, height: int, seed: int, style: str | None = None) -> Image.Image:
    sells, phone, face, own = SHOPS[name]
    style = style or own
    kind, _, mark = style.partition(":")
    rng = np.random.default_rng(seed)
    if kind == "badge":
        board = Board(width, height, 0.9, seed)
        board.box((0, 0.84, 1, 1), 0.22)
        r = 0.32 * board.h
        for cx in (0.075 * board.w, 0.925 * board.w):
            board.draw.ellipse([cx - r, 0.42 * board.h - r, cx + r, 0.42 * board.h + r], fill=40)
            half = r / board.w * 0.72
            if mark == "+":
                board.box((cx / board.w - half, 0.35, cx / board.w + half, 0.49), 0.93)
                board.box((cx / board.w - half * 0.3, 0.19, cx / board.w + half * 0.3, 0.65), 0.93)
            else:
                board.write(mark, GOTHIC, (cx / board.w - half, 0.2, cx / board.w + half, 0.64), 0.93, 0.03)
        board.write(name, face, (0.16, 0.12, 0.62, 0.74), 0.1, 0.045, 0.1, 0.4)
        _side_text(board, sells, phone, (0.65, 0.17, 0.84, 0.7), 0.2)
    elif kind == "tubes":
        # Neon, switched off by day: glass tubes on standoffs over a dark tin box.
        board = Board(width, height, 0.13, seed)
        x0, y0, x1, y1 = int(0.05 * board.w), int(0.15 * board.h), int(0.66 * board.w), int(0.85 * board.h)
        mask = lettering(name, face, (x1 - x0, y1 - y0), 0.035, 0.12, 0.2, seed)
        solid = np.asarray(mask) > 128
        rim = solid & ~ndimage.binary_erosion(solid, iterations=6)
        inner = ndimage.binary_erosion(solid, iterations=13) & ~ndimage.binary_erosion(solid, iterations=17)
        face_mask = Image.fromarray((solid * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
        board.ink(face_mask, (x0, y0), 0.3, 0.6, 9)
        board.ink(Image.fromarray(((rim | inner) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1)), (x0, y0), 0.92)
        board.box((0.69, 0.2, 0.96, 0.8), -1, 0.75, 5)
        _side_text(board, sells, phone, (0.71, 0.27, 0.94, 0.74), 0.8)
    elif kind == "pole":
        board = Board(width, height, 0.88, seed)
        for left in (0.02, 0.91):
            board.box((left, 0.1, left + 0.07, 0.9), 0.95, 0.3, 5)
            clip = Image.new("L", board.image.size, 0)
            ImageDraw.Draw(clip).rectangle([(left + 0.006) * board.w, 0.14 * board.h, (left + 0.064) * board.w, 0.86 * board.h], fill=255)
            stripes = Image.new("L", board.image.size, 0)
            pen = ImageDraw.Draw(stripes)
            for k in range(-6, 14):
                y = k * board.h * 0.2
                pen.line([(left * board.w, y + board.h * 0.17), ((left + 0.07) * board.w, y)], fill=255, width=int(board.h * 0.07))
            board.ink(ImageChops.multiply(clip, stripes), (0, 0), 0.2)
        board.write(name, face, (0.13, 0.13, 0.63, 0.84), 0.12, 0.05, 0.08, 0.5, 0.35, 7)
        _side_text(board, sells, phone, (0.66, 0.22, 0.88, 0.78), 0.2)
    elif kind == "camera":
        board = Board(width, height, 0.2, seed)
        cx, cy, r = 0.075 * board.w, 0.53 * board.h, 0.2 * board.h
        board.draw.rounded_rectangle([cx - r * 1.9, cy - r * 1.35, cx + r * 1.9, cy + r * 1.35], 18, fill=222)
        board.draw.rectangle([cx - r * 0.8, cy - r * 1.8, cx + r * 0.5, cy - r * 1.3], fill=222)
        board.draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=48)
        board.draw.ellipse([cx - r * 0.6, cy - r * 0.6, cx + r * 0.6, cy + r * 0.6], fill=205)
        board.draw.ellipse([cx - r * 0.3, cy - r * 0.3, cx + r * 0.3, cy + r * 0.3], fill=30)
        board.write(name, face, (0.15, 0.12, 0.67, 0.86), 0.93, 0.02, 0.1, 0.3, 0.6, 8)
        _side_text(board, sells, phone, (0.7, 0.2, 0.96, 0.78), 0.82)
    elif kind == "panels":
        # One acrylic pane for every letter, each yellowed by its own tube.
        board = Board(width, height, 0.16, seed)
        count = len(name)
        span = min(0.72, count * 0.155)
        for k, ch in enumerate(name):
            x0 = 0.012 + k * span / count
            x1 = x0 + span / count - 0.008
            ground = 0.8 + rng.uniform(-0.1, 0.13)
            board.box((x0, 0.07, x1, 0.93), ground)
            for tube in (0.32, 0.68):
                glow = Image.new("L", board.image.size, 0)
                ImageDraw.Draw(glow).rectangle([x0 * board.w + 8, (tube - 0.05) * board.h, x1 * board.w - 8, (tube + 0.05) * board.h], fill=70)
                board.image = ImageChops.add(board.image, glow.filter(ImageFilter.GaussianBlur(16)))
                board.draw = ImageDraw.Draw(board.image)
            board.write(ch, face, (x0 + 0.012, 0.16, x1 - 0.012, 0.84), 0.1, 0.05)
        board.box((span + 0.02, 0.07, 0.988, 0.93), 0.3)
        _side_text(board, sells, phone, (span + 0.04, 0.2, 0.97, 0.8), 0.9)
    elif kind == "cloth":
        # Brush on white-painted board, the ink running dry.
        board = Board(width, height, 0.86, seed)
        board.box((0.012, 0.07, 0.988, 0.93), -1, 0.3, 4)
        board.write(name, face, (0.05, 0.1, 0.63, 0.92), 0.09, 0.03, 0.06, 1.0)
        _side_text(board, sells, phone, (0.67, 0.22, 0.95, 0.8), 0.16, PEN)
    elif kind == "band":
        board = Board(width, height, 0.3, seed)
        board.box((0, 0.7, 1, 1), 0.88)
        board.box((0, 0.66, 1, 0.69), 0.88)
        board.write(name, face, (0.2, 0.07, 0.8, 0.62), 0.95, 0.035, 0.22, 0.4, 0.5, 7)
        board.write(f"{sells}      전화 {phone}", GOTHIC, (0.12, 0.75, 0.88, 0.92), 0.16, 0.008)
    elif kind == "wood":
        board = Board(width, height, 0.3, seed)
        reps = np.tile(grey_of("wood_dark_varnished"), (2, 4))[: board.h, : board.w]
        board.image = Image.fromarray((np.clip(0.26 * reps, 0, 1) * 255).astype(np.uint8))
        board.draw = ImageDraw.Draw(board.image)
        board.write(name, face, (0.14, 0.13, 0.86, 0.87), 0.86, 0.006, 0.4, 0.2, 0.7, 6)
        return board.finish(0.55)
    elif kind == "split":
        board = Board(width, height, 0.92, seed)
        board.box((0, 0, 0.6, 1), 0.24)
        board.write(name, face, (0.03, 0.12, 0.57, 0.88), 0.95, 0.055, 0.05, 0.5, 0.5, 7)
        items = [part.strip() for part in sells.split("·")]
        for k, item in enumerate(items):
            x0 = 0.62 + k * 0.37 / len(items)
            board.write(item, GOTHIC, (x0 + 0.005, 0.18, x0 + 0.37 / len(items) - 0.008, 0.6), 0.13, 0.035)
        board.write("전화 " + phone, PLEX, (0.68, 0.7, 0.94, 0.88), 0.2, 0.01)
    elif kind == "balls":
        board = Board(width, height, 0.18, seed)
        for k, shade in enumerate((235, 90, 235, 150)):
            cx, cy, r = (0.05 + (k % 2) * 0.05) * board.w, (0.31 + (k // 2) * 0.38) * board.h, 0.165 * board.h
            board.draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=shade)
            board.draw.ellipse([cx - r * 0.55, cy - r * 0.6, cx - r * 0.1, cy - r * 0.2], fill=252)
        board.write(name, face, (0.15, 0.13, 0.76, 0.86), 0.94, 0.05, 0.06, 0.3, 0.5, 7)
        board.write(sells, GOTHIC, (0.79, 0.18, 0.96, 0.58), 0.9, 0.03)
        board.write("전화 " + phone, PLEX, (0.79, 0.67, 0.96, 0.84), 0.85, 0.01)
    elif kind == "tin":
        board = Board(width, height, 0.62, seed)
        board.write(name, face, (0.04, 0.1, 0.55, 0.9), 0.08, 0.06, 0.05, 0.9)
        _side_text(board, sells, phone, (0.6, 0.2, 0.95, 0.8), 0.1)
        return board.finish(1.5)
    else:  # glasses
        board = Board(width, height, 0.9, seed)
        r = 0.27 * board.h
        for cx in (0.07 * board.w, 0.07 * board.w + r * 2.3):
            board.draw.ellipse([cx - r, 0.5 * board.h - r, cx + r, 0.5 * board.h + r], outline=30, width=13)
        board.draw.line([(0.07 * board.w + r, 0.46 * board.h), (0.07 * board.w + r * 1.3, 0.46 * board.h)], fill=30, width=11)
        board.write(name, face, (0.2, 0.13, 0.64, 0.87), 0.12, 0.02, 0.12, 0.3, 0.3, 6)
        _side_text(board, sells, phone, (0.68, 0.22, 0.95, 0.78), 0.2)
    return board.finish(rng.uniform(0.75, 1.15))


def vertical_board(word: str, width: int, height: int, seed: int) -> Image.Image:
    dark = seed % 3 == 0
    ground, ink = (0.17, 0.93) if dark else (0.88, 0.1)
    board = Board(width, height, ground, seed)
    cell = (1.0 - 0.1) / len(word)
    face = SERIF if seed % 4 == 1 else GOTHIC
    for k, ch in enumerate(word):
        y0 = 0.05 + k * cell
        if seed % 2 == 0:
            board.box((0.09, y0 + 0.006, 0.91, y0 + cell - 0.006), min(ground + 0.05, 1.0), abs(ground - 0.45), 4)
        board.write(ch, face, (0.17, y0 + cell * 0.12, 0.83, y0 + cell * 0.88), ink, 0.05, 0, 0.3, 0.35, 5)
    return board.finish(1.0)


def poster(title: str, foot: str, width: int, height: int, seed: int) -> Image.Image:
    dark = seed % 2 == 0
    ground, ink = (0.2, 0.92) if dark else (0.84, 0.13)
    board = Board(width, height, ground, seed)
    lines = title.split("\n")
    # A picture of plain shapes over the words: a clock, a sun, a row of windows.
    cx, cy, r = board.w * 0.5, board.h * 0.27, board.w * 0.27
    if seed % 3 != 2:
        board.draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=int(ink * 235), outline=int(ground * 200), width=6)
        for angle, length in ((143.5, 0.52), (282.0, 0.8)):
            a = math.radians(angle)
            board.draw.line([(cx, cy), (cx + math.sin(a) * r * length, cy - math.cos(a) * r * length)], fill=int(ground * 255), width=12)
    else:
        for k in range(12):
            x, y = 0.2 + (k % 4) * 0.155, 0.1 + (k // 4) * 0.12
            board.box((x, y, x + 0.12, y + 0.09), ink if k in (1, 6, 8, 11) else ink * 0.45)
    step = 0.36 / len(lines)
    for k, line in enumerate(lines):
        board.write(line, SERIF if seed % 3 == 0 else GOTHIC, (0.08, 0.5 + k * step, 0.92, 0.5 + (k + 1) * step - 0.02), ink, 0.03, 0.02, 0.2)
    board.box((0, 0.9, 1, 1), ink)
    board.write(foot, GOTHIC, (0.1, 0.92, 0.9, 0.975), ground, 0.01)
    return board.finish(0.8, frame=False)


def small_board(text: str, width: int, height: int, seed: int, dark: bool) -> Image.Image:
    board = Board(width, height, 0.14 if dark else 0.9, seed)
    board.write(text, GOTHIC, (0.06, 0.14, 0.94, 0.86), 0.93 if dark else 0.1, 0.03, 0.03)
    return board.finish(0.45, frame=False)


def bake_signs() -> None:
    sheet = Image.new("L", SHEET, 40)
    places: dict[str, list[float]] = {}

    def put(key: str, image: Image.Image, x: int, y: int) -> None:
        sheet.paste(image, (x, y))
        # Half a pixel in from the edge, so a mip never reads the neighbour first.
        places[key] = [round((x + 1.5) / SHEET[0], 6), round((y + 1.5) / SHEET[1], 6),
                       round((x + image.width - 1.5) / SHEET[0], 6), round((y + image.height - 1.5) / SHEET[1], 6)]

    for k, name in enumerate(SHOPS):
        put("shop:" + name, shop_board(name, 1016, 146, 100 + k), (k % 4) * 1024 + 4, (k // 4) * 150 + 2)
    x = 4
    for k, word in enumerate(VERTICAL):
        height = int(240 * (len(word) * 0.84 + 0.3) / 0.86)
        put("vertical:" + word, vertical_board(word, 240, height, 300 + k), x, 904)
        x += 248
    for k, (title, foot) in enumerate(POSTERS):
        put(f"poster:{k}", poster(title, foot, 260, 380, 400 + k), 3000 + (k % 3) * 268, 904 + (k // 3) * 388)
    for k, (name, style) in enumerate(BILLBOARDS.items()):
        put("billboard:" + name, shop_board(name, 1016, 294, 500 + k, style), k * 1024 + 4, 1692)
    for k in range(8):
        path = os.path.join(WINDOWS, f"window_{k}.png")
        if os.path.exists(path):
            image = Image.open(path).convert("L").resize((1016, 474), Image.LANCZOS)
        else:
            image = Image.new("L", (1016, 474), 22)
        put(f"window:{k}", image, (k % 4) * 1024 + 4, 1992 + (k // 4) * 480)
    # Number plates, in the gap under the shortest sign.
    for k, (district, number) in enumerate((("중앙 1", "가 1647"), ("중앙 7", "바 3208"), ("중앙 2", "나 5519"), ("중앙 6", "사 8034"))):
        board = Board(236, 112, 0.3, 700 + k)
        board.write(district, GOTHIC, (0.25, 0.08, 0.75, 0.36), 0.9)
        board.write(number, GOTHIC, (0.06, 0.4, 0.94, 0.94), 0.92, 0.02)
        put(f"plate:{k}", board.finish(0.35, frame=False), 6, 1228 + k * 115)
    # The upper windows go under the short vertical signs.
    free = [k for k, word in enumerate(VERTICAL) if len(word) == 2]
    for k, column in enumerate(free[:9]):
        path = os.path.join(WINDOWS, f"sash_{k}.png")
        image = Image.open(path).convert("L").resize((236, 228), Image.LANCZOS) if os.path.exists(path) else Image.new("L", (236, 228), 22)
        put(f"sash:{k}", image, 6 + 248 * column, 1460)
    x = 4
    for k, (key, (text, ratio)) in enumerate(SMALL.items()):
        width = int(108 * ratio)
        put("small:" + key, small_board(text, width, 108, 600 + k, key in ("행선", "전차")), x, 2956)
        x += width + 8
    sheet.save(os.path.join(OUT, "street_signs.webp"), quality=92, method=6)
    with open(os.path.join(OUT, "street_signs.json"), "w", encoding="utf-8", newline="\n") as handle:
        json.dump(places, handle, ensure_ascii=False, indent="\t")
        handle.write("\n")
    print("street_signs.webp", sheet.size, len(places), "pictures, last x", x)


if __name__ == "__main__":
    wanted = set(sys.argv[1:]) or {"surfaces", "signs"}
    if "surfaces" in wanted:
        bake_surfaces()
    if "signs" in wanted:
        bake_signs()
