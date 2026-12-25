"""Draws DOT Beam, the lettering of every screen in the bureau, and writes it as TrueType.

Each letter is a set of centre lines on a grid, as a vector scope would trace them: one stroke
width, corners rounded like the face of a picture tube, square ends. Hangul syllables are put
together from the same parts by the shape of their vowel and whether they close with a final.

    python tools/fonts/build_beam_font.py game/ui/fonts/dot_beam [--proof build/font/proof.png]
"""

import argparse
import math
import pathlib

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely.geometry import LineString, MultiPolygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

EM = 1000
WEIGHTS = {"Light": 46, "Regular": 80, "Bold": 112}
TOP, FOOT = 790.0, -70.0  # centre lines of a syllable
CAP = 720.0

INITIALS = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
VOWELS = "ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ"
FINALS = ["", *"ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ"]
PAIRS = {
    "ㄲ": "ㄱㄱ", "ㄸ": "ㄷㄷ", "ㅃ": "ㅂㅂ", "ㅆ": "ㅅㅅ", "ㅉ": "ㅈㅈ", "ㄳ": "ㄱㅅ", "ㄵ": "ㄴㅈ",
    "ㄶ": "ㄴㅎ", "ㄺ": "ㄹㄱ", "ㄻ": "ㄹㅁ", "ㄼ": "ㄹㅂ", "ㄽ": "ㄹㅅ", "ㄾ": "ㄹㅌ", "ㄿ": "ㄹㅍ",
    "ㅀ": "ㄹㅎ", "ㅄ": "ㅂㅅ",
}
RING = "ring"
# Centre lines in a unit box, y up; a closed line repeats its first point.
PARTS = {
    "ㄱ": [[(0, 1), (1, 1), (1, 0)]],
    "ㄴ": [[(0, 1), (0, 0), (1, 0)]],
    "ㄷ": [[(1, 1), (0, 1), (0, 0), (1, 0)]],
    "ㄹ": [[(0, 1), (1, 1), (1, 0.5), (0, 0.5), (0, 0), (1, 0)]],
    "ㅁ": [[(0, 1), (1, 1), (1, 0), (0, 0), (0, 1)]],
    "ㅂ": [[(0, 1), (0, 0), (1, 0), (1, 1)], [(0, 0.54), (1, 0.54)]],
    "ㅅ": [[(0.5, 1), (0.5, 0.72), (0, 0)], [(0.5, 0.72), (1, 0)]],
    "ㅇ": [[RING, 0, 0, 1, 1]],
    "ㅈ": [[(0, 1), (1, 1)], [(0.5, 1), (0.5, 0.68), (0, 0)], [(0.5, 0.68), (1, 0)]],
    "ㅊ": [[(0.3, 1), (0.7, 1)], [(0, 0.7), (1, 0.7)], [(0.5, 0.7), (0.5, 0.42), (0, 0)],
          [(0.5, 0.42), (1, 0)]],
    "ㅋ": [[(0, 1), (1, 1), (1, 0)], [(0, 0.52), (1, 0.52)]],
    "ㅌ": [[(1, 1), (0, 1), (0, 0), (1, 0)], [(0, 0.5), (1, 0.5)]],
    "ㅍ": [[(0, 1), (1, 1)], [(0, 0), (1, 0)], [(0.27, 1), (0.27, 0)], [(0.73, 1), (0.73, 0)]],
    "ㅎ": [[(0.3, 1), (0.7, 1)], [(0, 0.74), (1, 0.74)], [RING, 0.1, 0, 0.9, 0.48]],
}
# Level bars stacked in a part: what its height has to hold.
STACK = {"ㄹ": 3, "ㅌ": 3, "ㅊ": 3.4, "ㅎ": 4.2, "ㅂ": 2.6, "ㅋ": 2.6}
UPRIGHT = {
    "ㅏ": [[(0.12, 1), (0.12, 0)], [(0.12, 0.5), (1, 0.5)]],
    "ㅑ": [[(0.12, 1), (0.12, 0)], [(0.12, 0.65), (1, 0.65)], [(0.12, 0.35), (1, 0.35)]],
    "ㅓ": [[(1, 1), (1, 0)], [(0, 0.5), (1, 0.5)]],
    "ㅕ": [[(1, 1), (1, 0)], [(0, 0.65), (1, 0.65)], [(0, 0.35), (1, 0.35)]],
    "ㅐ": [[(0.1, 1), (0.1, 0)], [(1, 1), (1, 0)], [(0.1, 0.5), (1, 0.5)]],
    "ㅒ": [[(0.1, 1), (0.1, 0)], [(1, 1), (1, 0)], [(0.1, 0.65), (1, 0.65)],
          [(0.1, 0.35), (1, 0.35)]],
    "ㅔ": [[(0.5, 1), (0.5, 0)], [(1, 1), (1, 0)], [(0, 0.5), (0.5, 0.5)]],
    "ㅖ": [[(0.5, 1), (0.5, 0)], [(1, 1), (1, 0)], [(0, 0.65), (0.5, 0.65)],
          [(0, 0.35), (0.5, 0.35)]],
    "ㅣ": [[(1, 1), (1, 0)]],
}
# Left edge of the initial's room and of the vowel's, by vowel.
ROOM = {"ㅏ": (505, 650), "ㅑ": (505, 650), "ㅓ": (430, 560), "ㅕ": (430, 560), "ㅐ": (450, 610),
        "ㅒ": (450, 610), "ㅔ": (400, 510), "ㅖ": (400, 510), "ㅣ": (655, 800)}
MIXED = {"ㅘ": "ㅗㅏ", "ㅙ": "ㅗㅐ", "ㅚ": "ㅗㅣ", "ㅝ": "ㅜㅓ", "ㅞ": "ㅜㅔ", "ㅟ": "ㅜㅣ", "ㅢ": "ㅡㅣ"}


def corner_round(points, radius):
    """The line with its corners turned on an arc instead of a point."""
    closed = points[0] == points[-1]
    core = points[:-1] if closed else points
    out = []
    count = len(core)
    for i, p in enumerate(core):
        if not closed and i in (0, count - 1):
            out.append(p)
            continue
        a, b = core[i - 1], core[(i + 1) % count]
        la, lb = math.dist(p, a), math.dist(p, b)
        ua = ((a[0] - p[0]) / la, (a[1] - p[1]) / la)
        ub = ((b[0] - p[0]) / lb, (b[1] - p[1]) / lb)
        turn = math.acos(max(-1.0, min(1.0, ua[0] * ub[0] + ua[1] * ub[1])))
        cut = min(radius / math.tan(turn / 2), la * 0.5, lb * 0.5)
        s, e = (p[0] + ua[0] * cut, p[1] + ua[1] * cut), (p[0] + ub[0] * cut, p[1] + ub[1] * cut)
        for k in range(7):
            t = k / 6
            # A rational curve that is a true arc for a right angle.
            w = math.sin(turn / 2)
            d = (1 - t) ** 2 + 2 * w * t * (1 - t) + t * t
            out.append(tuple(((1 - t) ** 2 * s[n] + 2 * w * t * (1 - t) * p[n] + t * t * e[n]) / d
                             for n in (0, 1)))
    if closed:
        out.append(out[0])
    return out


def trace(lines, box, weight, radius=None):
    """Strokes of [lines] stretched into [box] (x0, y0, x1, y1) of centre lines."""
    x0, y0, x1, y1 = box
    out = []
    for line in lines:
        if line[0] == RING:
            _, a, b, c, d = line
            corners = [(a, d), (c, d), (c, b), (a, b), (a, d)]
            place = [(x0 + (x1 - x0) * x, y0 + (y1 - y0) * y) for x, y in corners]
            wide, high = place[1][0] - place[0][0], place[0][1] - place[2][1]
            bend = min(wide, high) * 0.46
        else:
            place = [(x0 + (x1 - x0) * x, y0 + (y1 - y0) * y) for x, y in line]
            bend = radius if radius is not None else weight * 0.5 + 34
        out.append(LineString(corner_round(place, bend)).buffer(
            weight / 2, cap_style="flat", join_style="mitre", mitre_limit=2.0))
    return out


def consonant(jamo, box, weight):
    x0, y0, x1, y1 = box
    if jamo in PAIRS:
        gap = weight * 0.5 + 46
        half = (x1 - x0 - gap) / 2
        a, b = PAIRS[jamo]
        thin = min(weight, half * 0.47)
        return (consonant(a, (x0, y0, x0 + half, y1), thin)
                + consonant(b, (x1 - half, y0, x1, y1), thin))
    # Strokes thin out rather than close up when bars are stacked in a low room.
    fit = min(weight, (y1 - y0) / (STACK.get(jamo, 2) - 1) * 0.62)
    return trace(PARTS[jamo], box, fit)


def level_vowel(jamo, x0, x1, bar, tick, weight):
    if jamo == "ㅡ":
        return trace([[(0, 0), (1, 0)]], (x0, bar, x1, bar), weight)
    spots = [0.5] if jamo in "ㅗㅜ" else [0.31, 0.69]
    lines = [[(0, 0), (1, 0)]] + [[(s, 0), (s, 1)] for s in spots]
    return trace(lines, (x0, bar, x1, tick), weight)


def syllable(first, vowel, last, weight):
    left, right = 88.0, 868.0
    shut = last != ""
    out = []
    if vowel in UPRIGHT:
        edge, start = ROOM[vowel]
        low = 372.0 if shut else FOOT
        out += consonant(first, (left, 430.0 if shut else 70.0, edge, TOP - (0 if shut else 70)),
                         weight)
        out += trace(UPRIGHT[vowel], (start, low, right, TOP), weight)
        if shut:
            out += consonant(last, (190.0, FOOT, right, 222.0), weight)
    elif vowel in MIXED:
        flat, tall = MIXED[vowel]
        start = {"ㅏ": 690, "ㅐ": 680, "ㅣ": 820, "ㅓ": 700, "ㅔ": 640}[tall]
        edge = {"ㅣ": 610, "ㅏ": 560, "ㅐ": 540, "ㅓ": 580, "ㅔ": 520}[tall]
        if shut:
            bar, tick, floor = {"ㅗ": (356, 480, 560), "ㅜ": (452, 330, 560),
                                "ㅡ": (400, 400, 520)}[flat]
        else:
            bar, tick, floor = {"ㅗ": (60, 268, 370), "ㅜ": (252, -30, 390),
                                "ㅡ": (90, 90, 290)}[flat]
        if shut and flat == "ㅜ" and tall in "ㅓㅔ":  # room for the tick under the level bar
            bar, tick, floor = 492, 330, 604
        out += consonant(first, (left + 20, floor, edge - 30, TOP), weight)
        out += level_vowel(flat, left - 25, edge + 25, bar, tick, weight)
        low = 330.0 if shut else FOOT
        if tall in "ㅓㅔ":  # the tick passes under the level bar
            reach = (start, right)
            at = (bar - 118 - low) / (TOP - low) if not shut else 0.5
            stem = 1.0 if tall == "ㅓ" else 0.52
            lines = [[(1, 1), (1, 0)], [(0.0, at), (stem, at)]]
            if tall == "ㅔ":
                lines.append([(stem, 1), (stem, 0)])
            if shut:
                lines = [line for line in lines if line[0][1] != at]
                lines.append([(-0.1, 0.08), (stem, 0.08)])
            out += trace(lines, (reach[0], low, reach[1], TOP), weight)
        else:
            out += trace(UPRIGHT[tall], (start, low, right, TOP), weight)
        if shut:
            out += consonant(last, (190.0, FOOT, right, 196.0), weight)
    else:
        wide = (left - 30, right + 30)
        if shut:
            bar, tick, floor = {"ㅗ": (362, 486, 566), "ㅛ": (362, 486, 566), "ㅜ": (444, 312, 548),
                                "ㅠ": (444, 312, 548), "ㅡ": (380, 380, 510)}[vowel]
            out += consonant(last, (150.0, FOOT, 770.0, 196.0), weight)
        else:
            bar, tick, floor = {"ㅗ": (20, 232, 350), "ㅛ": (20, 232, 350), "ㅜ": (226, FOOT, 372),
                                "ㅠ": (226, FOOT, 372), "ㅡ": (30, 30, 250)}[vowel]
        out += consonant(first, (140.0, floor, 780.0, TOP), weight)
        out += level_vowel(vowel, *wide, bar, tick, weight)
    return unary_union(out)


# Figures and Latin: (width of the centre lines, lines). Heights in parts of the capital.
X = 0.72
LATIN = {
    "0": (400, [[(0, 1), (1, 1), (1, 0), (0, 0), (0, 1)]]),
    "1": (400, [[(0.12, 0.8), (0.12, 1), (0.56, 1), (0.56, 0)], [(0.12, 0), (1, 0)]]),
    "2": (400, [[(0, 1), (1, 1), (1, 0.53), (0, 0.53), (0, 0), (1, 0)]]),
    "3": (400, [[(0, 1), (1, 1), (1, 0), (0, 0)], [(0.22, 0.53), (1, 0.53)]]),
    "4": (400, [[(0, 1), (0, 0.3), (1.06, 0.3)], [(0.78, 0.66), (0.78, 0)]]),
    "5": (400, [[(1, 1), (0, 1), (0, 0.55), (1, 0.55), (1, 0), (0, 0)]]),
    "6": (400, [[(0.94, 1), (0, 1), (0, 0), (1, 0), (1, 0.55), (0, 0.55)]]),
    "7": (400, [[(0, 1), (1, 1), (1, 0.62), (0.44, 0)]]),
    "8": (400, [[(0, 1), (1, 1), (1, 0), (0, 0), (0, 1)], [(0, 0.53), (1, 0.53)]]),
    "9": (400, [[(1, 0.45), (0, 0.45), (0, 1), (1, 1), (1, 0), (0.06, 0)]]),
    "A": (440, [[(0, 0), (0, 1), (1, 1), (1, 0)], [(0, 0.42), (1, 0.42)]]),
    "B": (420, [[(0, 0), (0, 1)], [(-0.09, 1), (0.9, 1), (0.9, 0.53)],
                [(0, 0.53), (1, 0.53), (1, 0), (-0.09, 0)]]),
    "C": (410, [[(1, 1), (0, 1), (0, 0), (1, 0)]]),
    "D": (430, [[(0, 0), (0, 1)], [(-0.09, 1), (1, 1), (1, 0), (-0.09, 0)]]),
    "E": (380, [[(1, 1), (0, 1), (0, 0), (1, 0)], [(0, 0.52), (0.88, 0.52)]]),
    "F": (380, [[(1, 1), (0, 1), (0, 0)], [(0, 0.5), (0.88, 0.5)]]),
    "G": (430, [[(1, 1), (0, 1), (0, 0), (1, 0), (1, 0.48), (0.5, 0.48)]]),
    "H": (440, [[(0, 1), (0, 0)], [(1, 1), (1, 0)], [(0, 0.52), (1, 0.52)]]),
    "I": (0, [[(0, 1), (0, 0)]]),
    "J": (360, [[(1, 1), (1, 0), (0, 0), (0, 0.26)]]),
    "K": (420, [[(0, 1), (0, 0)], [(1, 1), (0.32, 0.52), (1, 0)], [(0, 0.52), (0.34, 0.52)]]),
    "L": (360, [[(0, 1), (0, 0), (1, 0)]]),
    "M": (580, [[(0, 0), (0, 1), (1, 1), (1, 0)], [(0.5, 1), (0.5, 0.2)]]),
    "N": (440, [[(0, 0), (0, 1), (1, 0), (1, 1)]]),
    "O": (440, [[(0, 1), (1, 1), (1, 0), (0, 0), (0, 1)]]),
    "P": (410, [[(0, 0), (0, 1), (1, 1), (1, 0.44), (0, 0.44)]]),
    "Q": (440, [[(0, 1), (1, 1), (1, 0), (0, 0), (0, 1)], [(0.62, 0.24), (0.62, -0.14)]]),
    "R": (420, [[(0, 0), (0, 1), (1, 1), (1, 0.46), (0, 0.46)], [(0.56, 0.46), (1, 0)]]),
    "S": (410, [[(1, 1), (0, 1), (0, 0.53), (1, 0.53), (1, 0), (0, 0)]]),
    "T": (420, [[(0, 1), (1, 1)], [(0.5, 1), (0.5, 0)]]),
    "U": (430, [[(0, 1), (0, 0), (1, 0), (1, 1)]]),
    "V": (460, [[(0, 1), (0.5, 0), (1, 1)]]),
    "W": (600, [[(0, 1), (0, 0), (1, 0), (1, 1)], [(0.5, 0), (0.5, 0.8)]]),
    "X": (440, [[(0, 1), (1, 0)], [(0, 0), (1, 1)]]),
    "Y": (440, [[(0, 1), (0, 0.5), (1, 0.5), (1, 1)], [(0.5, 0.5), (0.5, 0)]]),
    "Z": (420, [[(0, 1), (1, 1), (0, 0), (1, 0)]]),
    "a": (340, [[(0.05, X), (1, X), (1, 0), (0, 0), (0, 0.4), (1, 0.4)]]),
    "b": (340, [[(0, 1), (0, 0), (1, 0), (1, X), (0, X)]]),
    "c": (320, [[(1, X), (0, X), (0, 0), (1, 0)]]),
    "d": (340, [[(1, 1), (1, 0), (0, 0), (0, X), (1, X)]]),
    "e": (340, [[(0, 0.36), (1, 0.36), (1, X), (0, X), (0, 0), (0.94, 0)]]),
    "f": (230, [[(1, 1), (0.3, 1), (0.3, 0)], [(-0.1, X), (1, X)]]),
    "g": (340, [[(1, 0), (0, 0), (0, X), (1, X), (1, -0.27), (0.06, -0.27)]]),
    "h": (340, [[(0, 1), (0, 0)], [(0, X), (1, X), (1, 0)]]),
    "i": (0, [[(0, X), (0, 0)], [(0, 1.02), (0, 0.9)]]),
    "j": (120, [[(1, X), (1, -0.27), (0, -0.27)], [(1, 1.02), (1, 0.9)]]),
    "k": (330, [[(0, 1), (0, 0)], [(1, X), (0.3, 0.38), (1, 0)], [(0, 0.38), (0.32, 0.38)]]),
    "l": (110, [[(0, 1), (0, 0), (1, 0)]]),
    "m": (520, [[(0, 0), (0, X), (1, X), (1, 0)], [(0.5, X), (0.5, 0)]]),
    "n": (340, [[(0, 0), (0, X), (1, X), (1, 0)]]),
    "o": (340, [[(0, X), (1, X), (1, 0), (0, 0), (0, X)]]),
    "p": (340, [[(0, -0.27), (0, X), (1, X), (1, 0), (0, 0)]]),
    "q": (340, [[(1, -0.27), (1, X), (0, X), (0, 0), (1, 0)]]),
    "r": (240, [[(0, 0), (0, X), (1, X)]]),
    "s": (320, [[(1, X), (0, X), (0, 0.37), (1, 0.37), (1, 0), (0, 0)]]),
    "t": (240, [[(0.25, 1), (0.25, 0), (1, 0)], [(-0.1, X), (1, X)]]),
    "u": (340, [[(0, X), (0, 0), (1, 0), (1, X)]]),
    "v": (350, [[(0, X), (0.5, 0), (1, X)]]),
    "w": (520, [[(0, X), (0, 0), (1, 0), (1, X)], [(0.5, 0), (0.5, X)]]),
    "x": (340, [[(0, X), (1, 0)], [(0, 0), (1, X)]]),
    "y": (340, [[(0, X), (0, 0), (1, 0)], [(1, X), (1, -0.27), (0.06, -0.27)]]),
    "z": (320, [[(0, X), (1, X), (0, 0), (1, 0)]]),
    "+": (380, [[(0, 0.5), (1, 0.5)], [(0.5, 0.76), (0.5, 0.24)]]),
    "-": (300, [[(0, 0.5), (1, 0.5)]]),
    "−": (380, [[(0, 0.5), (1, 0.5)]]),
    "=": (360, [[(0, 0.64), (1, 0.64)], [(0, 0.36), (1, 0.36)]]),
    "_": (420, [[(0, -0.1), (1, -0.1)]]),
    "/": (300, [[(0, -0.08), (1, 1.08)]]),
    "\\": (300, [[(0, 1.08), (1, -0.08)]]),
    "|": (0, [[(0, 1.1), (0, -0.15)]]),
    "(": (130, [[(1, 1.1), (0, 1.1), (0, -0.12), (1, -0.12)]]),
    ")": (130, [[(0, 1.1), (1, 1.1), (1, -0.12), (0, -0.12)]]),
    "[": (130, [[(1, 1.1), (0, 1.1), (0, -0.12), (1, -0.12)]]),
    "]": (130, [[(0, 1.1), (1, 1.1), (1, -0.12), (0, -0.12)]]),
    "<": (280, [[(1, 0.86), (0, 0.5), (1, 0.14)]]),
    ">": (280, [[(0, 0.86), (1, 0.5), (0, 0.14)]]),
    "→": (520, [[(0, 0.5), (1, 0.5)], [(0.62, 0.78), (1, 0.5), (0.62, 0.22)]]),
    "←": (520, [[(1, 0.5), (0, 0.5)], [(0.38, 0.78), (0, 0.5), (0.38, 0.22)]]),
    "×": (300, [[(0, 0.7), (1, 0.28)], [(0, 0.28), (1, 0.7)]]),
    "!": (0, [[(0, 1), (0, 0.3)], [(0, 0.1), (0, -0.04)]]),
    "?": (340, [[(0, 0.86), (0, 1), (1, 1), (1, 0.54), (0.46, 0.54), (0.46, 0.28)],
                [(0.46, 0.1), (0.46, -0.04)]]),
    ".": (0, [[(0, 0.1), (0, -0.05)]]),
    ",": (0, [[(0, 0.1), (0, -0.18)]]),
    ":": (0, [[(0, 0.7), (0, 0.55)], [(0, 0.2), (0, 0.05)]]),
    ";": (0, [[(0, 0.7), (0, 0.55)], [(0, 0.2), (0, -0.1)]]),
    "·": (0, [[(0, 0.57), (0, 0.42)]]),
    "…": (460, [[(p, 0.1), (p, -0.05)] for p in (0, 0.5, 1)]),
    "'": (0, [[(0, 1.02), (0, 0.74)]]),
    '"': (120, [[(0, 1.02), (0, 0.74)], [(1, 1.02), (1, 0.74)]]),
    "%": (560, [[RING, 0, 0.56, 0.36, 1.0], [RING, 0.64, 0.0, 1.0, 0.44], [(0.12, 0), (0.88, 1)]]),
    "#": (460, [[(0.3, 1), (0.3, 0)], [(0.74, 1), (0.74, 0)], [(0, 0.7), (1, 0.7)],
                [(0, 0.3), (1, 0.3)]]),
    "*": (260, [[(0, 0.86), (1, 0.56)], [(0, 0.56), (1, 0.86)]]),
    "&": (440, [[(1, 0), (0.2, 0.62), (0.2, 1), (0.74, 1), (0.74, 0.66), (0, 0.4), (0, 0), (0.7, 0),
                 (1, 0.42)]]),
    "@": (560, [[(0.7, 0.3), (0.7, 0.72), (0.32, 0.72), (0.32, 0.3), (1, 0.3), (1, 1), (0, 1), (0, 0),
                 (0.9, 0)]]),
    "°": (170, [[RING, 0, 0.76, 1, 1.0]]),
}
ALIASES = {"‘": "'", "’": "'", "“": '"', "”": '"', "–": "-", "—": "−", "~": "-", "`": "'"}


def latin(char, weight):
    wide, lines = LATIN[char]
    side = 62 + weight * 0.5
    shape = unary_union(trace(lines, (side, 0.0, side + wide, CAP), weight))
    if wide == 0:  # a point without width: trace() still gives its strokes
        shape = unary_union(trace(lines, (side, 0.0, side, CAP), weight))
    return shape, round(side * 2 + wide)


def glyph_of(shape):
    pen = TTGlyphPen(None)
    if shape is None or shape.is_empty:
        return pen.glyph()
    for part in shape.geoms if isinstance(shape, MultiPolygon) else [shape]:
        part = orient(part.simplify(0.6), sign=-1.0)
        for ring in [part.exterior, *part.interiors]:
            points = [(round(x), round(y)) for x, y in ring.coords[:-1]]
            points = [p for i, p in enumerate(points) if p != points[i - 1]]
            if len(points) < 3:
                continue
            pen.moveTo(points[0])
            for point in points[1:]:
                pen.lineTo(point)
            pen.closePath()
    return pen.glyph()


def wanted(root):
    """The 2,350 syllables of KS X 1001 and whatever else the game's own texts use."""
    chars = set()
    for lead in range(0xB0, 0xC9):
        for trail in range(0xA1, 0xFF):
            chars.add(bytes([lead, trail]).decode("euc-kr"))
    for table in (root / "game" / "loc").glob("*.csv"):
        chars |= {c for c in table.read_text(encoding="utf-8") if "가" <= c <= "힣"}
    return sorted(chars)


def build(style, weight, out, syllables):
    glyphs, widths, table = {".notdef": glyph_of(None)}, {".notdef": 500}, {}
    glyphs["space"], widths["space"], table[32] = glyph_of(None), 380, "space"
    for char in LATIN:
        name = f"u{ord(char):04X}"
        shape, wide = latin(char, weight)
        glyphs[name], widths[name], table[ord(char)] = glyph_of(shape), wide, name
    for char, like in ALIASES.items():
        table[ord(char)] = f"u{ord(like):04X}"
    for char in syllables:
        code = ord(char) - 0xAC00
        shape = syllable(INITIALS[code // 588], VOWELS[code % 588 // 28], FINALS[code % 28], weight)
        name = f"u{ord(char):04X}"
        glyphs[name], widths[name], table[ord(char)] = glyph_of(shape), 964, name
    fb = FontBuilder(EM, isTTF=True)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap(table)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({n: (widths[n], fb.font["glyf"][n].xMin if hasattr(
        fb.font["glyf"][n], "xMin") else 0) for n in glyphs})
    fb.setupHorizontalHeader(ascent=930, descent=-230)
    fb.setupNameTable({"familyName": "DOT Beam", "styleName": style, "psName": f"DOTBeam-{style}",
                       "copyright": "Drawn for Department of Time"})
    fb.setupOS2(sTypoAscender=930, sTypoDescender=-230, sTypoLineGap=0, usWinAscent=930,
                usWinDescent=230, sCapHeight=int(CAP), sxHeight=int(CAP * X),
                usWeightClass={"Light": 300, "Regular": 400, "Bold": 700}[style])
    fb.setupPost()
    path = out / f"dot_beam_{style.lower()}.ttf"
    fb.save(path)
    return path


def proof(paths, target):
    from PIL import Image, ImageDraw, ImageFont
    im = Image.new("RGB", (1500, 1180), (8, 9, 9))
    draw = ImageDraw.Draw(im)
    y = 20
    for path in paths:
        for size, text in ((74, "넘어진 서류장 22년 97일"), (44, "생일 케이크 · 착용자 (나) · 녹슨 셔터 · 화분 · 얼음"),
                           (30, "누르고 있으면 옮김  시간 빼기  22시간 넣으면 '크림 꺼짐'  왼쪽 버튼 +9년 265일 Esc WASD Space")):
            draw.text((30, y), text, font=ImageFont.truetype(str(path), size), fill=(240, 176, 100))
            y += int(size * 1.5)
        y += 20
    regular = ImageFont.truetype(str(paths[1]), 40)
    for text in ("0123456789 ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz ?!%()+-×→ 60:42",
                 "괜찮습니다 원래 위원회 의뢰 웬일 쐐기 흙 닭 값 없음 읽기 뺏다 쫓다 핥다 훼손 최재원 관리국",
                 "잠김 인적자원부 결재가 필요합니다 되돌릴 시간이 없습니다 환풍기 톱니 물탱크 문"):
        draw.text((30, y), text, font=regular, fill=(150, 200, 240))
        y += 62
    im.save(target)


def main():
    args = argparse.ArgumentParser()
    args.add_argument("out", type=pathlib.Path)
    args.add_argument("--proof", type=pathlib.Path)
    args = args.parse_args()
    root = pathlib.Path(__file__).resolve().parents[2]
    args.out.mkdir(parents=True, exist_ok=True)
    syllables = wanted(root)
    paths = [build(style, weight, args.out, syllables) for style, weight in WEIGHTS.items()]
    for path in paths:
        print(path.name, path.stat().st_size // 1024, "KiB", len(syllables), "syllables")
    if args.proof:
        proof(paths, args.proof)


if __name__ == "__main__":
    main()
