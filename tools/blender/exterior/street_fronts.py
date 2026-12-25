"""House fronts of the avenue: shops with something in them, painted signs, sashes, pipes, roofs.

Everything that is a picture (sign faces, shop interiors, what stands behind an upper window)
comes from the sign sheet of bake_street_textures.py; everything else is geometry. The front of
a building faces -Y, its foot is at z = 0 and its middle at x = 0.
"""

from __future__ import annotations

import math
import random

from common import MeshBuilder, move, picture_aspect, rot_x, rot_y, rot_z

SHOPS = ["새봄약국", "은하수다방", "솔밭이발관", "달빛사진관", "샛별전파사", "우리복덕방", "동백양복점", "글벗서점",
         "맛나분식", "청운당구장", "꽃샘미용실", "오복식당", "별밭문구", "늘봄제과", "한마음의원", "고운세탁소",
         "참맛정육점", "새한철물", "반달안경", "온누리여행사", "초원다방", "금잔디꽃집"]
VERTICAL = ["약", "다방", "당구장", "이발", "사진", "분식", "의원", "여관", "서점", "세탁", "전파사", "안경"]
BILLBOARDS = ["새한철물", "초원다방", "글벗서점", "오복식당"]
# Which interior stands behind the window of which trade (render_shop_windows.py, in its order).
INTERIORS = {"약국": 0, "안경": 0, "의원": 0, "다방": 1, "서점": 2, "문구": 2, "전파사": 3, "철물": 3, "복덕방": 4,
             "여행사": 4, "사진관": 4, "당구장": 4, "제과": 5, "꽃집": 5, "양복점": 6, "세탁소": 6, "미용실": 6, "이발관": 6,
             "분식": 7, "식당": 7, "정육점": 7}

GROUND, FLOOR = 3.9, 3.25  # heights of the ground floor and of the others
FRONT = 0.3  # the wall plane behind the piers
RECESS = 0.95  # how far behind the pavement line the inside of a shop is painted


def interior_of(name: str) -> int:
    return next(k for trade, k in INTERIORS.items() if name.endswith(trade))


# ------------------------------------------------------------------------------------------ signs


def frame(b: MeshBuilder, x0: float, x1: float, z0: float, z1: float, y: float, bar: float, deep: float, mat: str,
          shade: float = 1.0) -> None:
    """Four bars round an opening, their faces at y - deep / 2."""
    with b.fine():
        for z in (z0 + bar / 2, z1 - bar / 2):
            b.box(((x0 + x1) / 2, y, z), (x1 - x0, deep, bar), mat, shade)
        for x in (x0 + bar / 2, x1 - bar / 2):
            b.box((x, y, (z0 + z1) / 2), (bar, deep, z1 - z0 - 2 * bar), mat, shade)


def swan_lamp(b: MeshBuilder, x: float, z: float, lit: bool) -> None:
    """A swan-neck lamp over a painted board."""
    with b.fine():
        b.tube([(x, 0.0, z), (x, -0.32, z + 0.2), (x, -0.58, z + 0.14), (x, -0.62, z + 0.02)], 0.014, "metal_dark", n=5)
        b.push(move(x, -0.62, z - 0.1) @ rot_x(-24))
        b.lathe([(0.03, 0.12), (0.05, 0.1), (0.15, 0.0)], "metal_dark", n=10)
        b.lathe([(0.145, 0.0), (0.045, 0.095), (0.0, 0.1)], "metal_paint", n=10, shade=1.3)
        b.cyl((0, 0, 0.0), (0, 0, 0.05), 0.035, "lamp" if lit else "lamp_dim", n=8)
        b.pop()


def shop_sign(b: MeshBuilder, x0: float, x1: float, z: float, name: str, lit: bool, rng: random.Random) -> None:
    key = "shop:" + name
    width = min(x1 - x0 - 0.12, 6.4)
    height = width / picture_aspect(key)
    middle = (x0 + x1) / 2
    # A tin box standing off the wall, with a raised rim round the painted face.
    b.box((middle, -0.1, z), (width, 0.24, height), "metal_dark", 1.1, skip="y")
    b.picture(key, middle - width / 2 + 0.03, middle + width / 2 - 0.03, z - height / 2 + 0.03, z + height / 2 - 0.03,
              -0.215, "print_lit" if lit else "print")
    frame(b, middle - width / 2, middle + width / 2, z - height / 2, z + height / 2, -0.225, 0.035, 0.05, "aluminium", 0.8)
    if not lit:
        for k in range(3):
            swan_lamp(b, middle + (k - 1) * width * 0.33, z + height / 2, rng.random() < 0.4)


def vertical_sign(b: MeshBuilder, x: float, z0: float, word: str, lit: bool) -> None:
    key = "vertical:" + word
    width = 0.86
    height = width / picture_aspect(key)
    y0, y1 = -1.12, -1.12 + width
    b.box((x, (y0 + y1) / 2, z0 + height / 2), (0.2, width, height), "metal_dark", 1.1, skip="xX")
    for side in (-1, 1):
        b.push(move(x + side * 0.1, (y0 + y1) / 2, z0 + height / 2) @ rot_z(90 * side))
        b.picture(key, -width / 2 + 0.025, width / 2 - 0.025, -height / 2 + 0.025, height / 2 - 0.025, 0.0,
                  "print_lit" if lit else "print")
        frame(b, -width / 2, width / 2, -height / 2, height / 2, -0.008, 0.03, 0.03, "aluminium", 0.75)
        b.pop()
    for z in (z0 + 0.22, z0 + height - 0.22):  # angle irons, and a stay to the wall above
        b.box((x, (y1 + FRONT) / 2, z), (0.05, FRONT - y1, 0.05), "metal_dark")
    b.cyl((x, y0 + 0.2, z0 + height), (x, 0.0, z0 + height + 0.6), 0.008, "metal_dark", n=4, caps=False)


def painted_wall(b: MeshBuilder, x: float, side: int, y: float, z: float, key: str, width: float) -> None:
    """An advertisement painted straight on a side wall, faded."""
    height = width / picture_aspect(key)
    b.push(move(x + side * 0.012, y, z) @ rot_z(90 * side))
    b.picture(key, -width / 2, width / 2, -height / 2, height / 2, 0.0, "print", 0.72)
    b.pop()


# ------------------------------------------------------------------------------------------ shops


def display_goods(b: MeshBuilder, x0: float, x1: float, kind: int, rng: random.Random) -> None:
    """A few things on the ledge just behind the glass, so the picture behind them has a foreground."""
    with b.fine():
        x = x0 + 0.15
        while x < x1 - 0.3:
            size = rng.uniform(0.14, 0.3)
            y = 0.42 + rng.uniform(0.0, 0.14)
            shade = rng.uniform(0.4, 1.0)
            if kind == 2:
                for k in range(rng.randint(2, 6)):
                    b.box((x + size / 2 + rng.uniform(-0.01, 0.01), y, 0.485 + k * 0.035), (0.2, 0.15, 0.033), "sign_light",
                          rng.uniform(0.25, 0.95))
            elif kind in (0, 5, 7) and rng.random() < 0.6:
                b.push(move(x + size / 2, y, 0.47))
                b.lathe([(size * 0.32, 0.0), (size * 0.36, size * 0.7), (size * 0.2, size * 0.95), (size * 0.2, size * 1.1),
                         (0.0, size * 1.12)], rng.choice(("chrome", "sign_light", "clay")), n=10, shade=shade)
                b.pop()
            else:
                b.box((x + size / 2, y, 0.47 + size * 0.55), (size, size * 0.6, size * 1.1), "sign_light", shade)
            x += size + rng.uniform(0.12, 0.55)


def shutter(b: MeshBuilder, x0: float, x1: float, z0: float, z1: float) -> None:
    b.poly([(x0, 0.16, z0), (x1, 0.16, z0), (x1, 0.16, z1), (x0, 0.16, z1)], "shutter", 0.92)
    b.box(((x0 + x1) / 2, 0.15, z0 + 0.04), (x1 - x0, 0.05, 0.08), "aluminium", 0.8)
    b.box(((x0 + x1) / 2, 0.1, z1 - 0.02), (x1 - x0, 0.26, 0.3), "metal_paint", 0.85)


def shopfront(b: MeshBuilder, x0: float, x1: float, name: str, wall: str, rng: random.Random) -> None:
    """One shop between two piers. The glass is left out: what is behind it is what matters."""
    kind = interior_of(name)
    state = rng.random()  # most shops are open; some have the shutter down, or half down
    closed, half = state < 0.1, 0.1 <= state < 0.18
    lit = not closed
    xa, xb = x0 + 0.17, x1 - 0.17
    bottom, top = 0.46, 2.86
    door_wide = 0.96
    left = rng.random() < 0.5
    da = xa + 0.05 if left else xb - 0.05 - door_wide
    db = da + door_wide
    # The room behind: sides, ledge, soffit, and the picture on the back.
    if not closed:
        for x, order in ((xa, 1), (xb, -1)):
            b.poly([(x, 0.2, 0.05), (x, RECESS, 0.05), (x, RECESS, top), (x, 0.2, top)][::order], "plaster", 0.55)
        b.poly([(xa, 0.2, top), (xa, RECESS, top), (xb, RECESS, top), (xb, 0.2, top)][::-1], "plaster", 0.6)
        b.poly([(xa, 0.2, 0.06), (xb, 0.2, 0.06), (xb, RECESS, 0.06), (xa, RECESS, 0.06)], "tile", 0.5)
        b.box(((xa + xb) / 2, 0.4, top - 0.05), ((xb - xa) * 0.6, 0.07, 0.05), "lamp", 0.95)
        aspect = picture_aspect(f"window:{kind}")
        wide, high = xb - xa, top - 0.06
        share = min(1.0, wide / high / aspect)
        tall = min(1.0, aspect * high / wide)
        b.picture(f"window:{kind}", xa, xb, 0.06, top, RECESS - 0.01, "pane_lit", 1.0,
                  (0.5 - share / 2, 1.0 - tall, 0.5 + share / 2, 1.0))
        ga, gb = (db + 0.06, xb) if left else (xa, da - 0.06)
        b.box(((ga + gb) / 2, 0.45, bottom - 0.02), (gb - ga, 0.5, 0.05), "wood", 1.1)
        display_goods(b, ga + 0.05, gb - 0.05, kind, rng)
    else:
        ga, gb = (db + 0.06, xb) if left else (xa, da - 0.06)
    # Stall riser, in small tiles, with a stone sill.
    b.box(((ga + gb) / 2, 0.16, bottom / 2), (gb - ga, 0.16, bottom), rng.choice(("tile", "tile", "brick", wall)), 0.75)
    b.box(((ga + gb) / 2, 0.13, bottom + 0.015), (gb - ga, 0.24, 0.05), "concrete", 0.95)
    if closed:
        shutter(b, xa, xb, 0.02, top)
    else:
        # Aluminium sashes: the frame, two or three uprights and a transom with a row of small lights.
        frame(b, xa, xb, 0.03, top, 0.19, 0.055, 0.1, "aluminium")
        panes = max(2, round((gb - ga) / 1.5))
        for k in range(1, panes):
            b.box((ga + (gb - ga) * k / panes, 0.19, (bottom + top) / 2), (0.05, 0.08, top - bottom), "aluminium", 0.95)
        b.box(((xa + xb) / 2, 0.19, 2.3), (xb - xa, 0.09, 0.06), "aluminium", 0.95)
        # The door: stiles and rails, a kick plate, a pull handle; one in three stands ajar.
        ajar = rng.uniform(18, 48) if rng.random() < 0.33 else 0.0
        b.push(move(da if left else db, 0.17, 0) @ rot_z(-ajar if left else ajar))
        d0, d1 = (0.0, door_wide) if left else (-door_wide, 0.0)
        frame(b, d0, d1, 0.05, 2.27, 0.0, 0.07, 0.05, "aluminium", 0.9)
        b.box(((d0 + d1) / 2, 0.0, 0.24), (door_wide - 0.14, 0.03, 0.3), "aluminium", 0.75)
        b.box(((d0 + d1) / 2, 0.0, 1.05), (door_wide - 0.14, 0.035, 0.05), "aluminium", 0.9)
        pull = d1 - 0.12 if left else d0 + 0.12
        b.tube([(pull, -0.02, 0.92), (pull, -0.07, 0.95), (pull, -0.07, 1.33), (pull, -0.02, 1.36)], 0.012, "chrome", n=6)
        b.pop()
        if half:
            shutter(b, xa, xb, rng.uniform(1.5, 2.0), top)
        for _ in range(rng.choice((0, 1, 1, 2))):  # bills pasted inside the glass
            x = rng.uniform(ga + 0.1, max(ga + 0.11, gb - 0.55))
            z = rng.uniform(bottom + 0.3, 1.5)
            wide = rng.uniform(0.34, 0.46)
            b.picture(f"poster:{rng.randrange(6)}", x, x + wide, z, z + wide / 0.684, 0.215, "print", 0.9)
    # Threshold.
    b.box(((da + db) / 2, 0.02, 0.03), (door_wide + 0.1, 0.4, 0.06), "concrete", 0.85)
    if rng.random() < 0.5 and not closed:
        awning(b, x0 + 0.12, x1 - 0.12, rng)
    clutter(b, ga, gb, kind, closed, rng)


def awning(b: MeshBuilder, x0: float, x1: float, rng: random.Random) -> None:
    """Striped canvas on a pipe frame, with a scalloped edge."""
    reach, high, low = rng.uniform(0.8, 1.15), 2.84, 2.42
    stripes = max(6, round((x1 - x0) / 0.34))
    light, dark = rng.uniform(1.05, 1.35), rng.uniform(0.28, 0.6)
    step = (x1 - x0) / stripes
    for k in range(stripes):
        a, c = x0 + k * step, x0 + (k + 1) * step
        shade = light if k % 2 else dark
        sag = 0.035
        b.poly([(a, 0.0, high), (a, -reach * 0.5, (high + low) / 2 - sag), (c, -reach * 0.5, (high + low) / 2 - sag), (c, 0.0, high)],
               "awning", shade)
        b.poly([(a, -reach * 0.5, (high + low) / 2 - sag), (a, -reach, low), (c, -reach, low),
                (c, -reach * 0.5, (high + low) / 2 - sag)], "awning", shade)
        middle = (a + c) / 2
        for points in ([(a, low), (a, low - 0.14), (middle, low - 0.21), (c, low - 0.14), (c, low)],):
            b.poly([(x, -reach, z) for x, z in points], "awning", shade * 0.95)
            b.poly([(x, -reach + 0.002, z) for x, z in reversed(points)], "awning", shade * 0.5)
    b.poly([(x1, 0.0, high - 0.01), (x1, -reach, low - 0.01), (x0, -reach, low - 0.01), (x0, 0.0, high - 0.01)], "awning", 0.4)
    for x in (x0 + 0.03, x1 - 0.03):
        b.cyl((x, 0.0, low - 0.05), (x, -reach, low - 0.02), 0.012, "metal_dark", n=5, caps=False)
    b.cyl((x0, -reach, low - 0.01), (x1, -reach, low - 0.01), 0.014, "metal_dark", n=5)


def clutter(b: MeshBuilder, x0: float, x1: float, kind: int, closed: bool, rng: random.Random) -> None:
    """What stands on the pavement under the window: pots, crates, a gas bottle, a folding board."""
    x = x0 + rng.uniform(0.2, 0.7)
    while x < x1 - 0.4:
        pick = rng.random()
        y = -0.32
        if pick < 0.42:
            planter(b, x, y, rng)
            x += 0.5
        elif pick < 0.62:
            for k in range(rng.randint(1, 3)):
                crate(b, x + 0.2 + rng.uniform(-0.03, 0.03), y, 0.02 + k * 0.29, rng.uniform(-8, 8), rng)
            x += 0.62
        elif pick < 0.72:
            b.push(move(x, y, 0.0))
            b.lathe([(0.15, 0.0), (0.17, 0.05), (0.17, 0.72), (0.1, 0.86), (0.05, 0.88)], "metal_paint", n=12, shade=0.8)
            b.lathe([(0.1, 0.86), (0.1, 1.0), (0.09, 1.0), (0.09, 0.86)], "metal_dark", n=12)
            b.pop()
            x += 0.5
        elif pick < 0.88 and not closed:
            folding_board(b, x + 0.3, y - 0.12, rng)
            x += 0.9
        x += rng.uniform(0.4, 1.7)


def planter(b: MeshBuilder, x: float, y: float, rng: random.Random) -> None:
    with b.fine():
        b.push(move(x, y, 0.0) @ rot_z(rng.uniform(0, 360)))
        b.lathe([(0.1, 0.0), (0.15, 0.24), (0.165, 0.24), (0.165, 0.28), (0.14, 0.28), (0.13, 0.25), (0.0, 0.25)], "clay", n=12)
        height = rng.uniform(0.35, 0.85)
        for k in range(rng.randint(13, 20)):
            way, up = rng.uniform(0, math.tau), rng.uniform(0.25, 1.0)
            reach = rng.uniform(0.1, 0.26)
            foot = (0.02 * math.cos(way), 0.02 * math.sin(way), 0.25)
            tip = (reach * math.cos(way), reach * math.sin(way), 0.25 + height * up)
            b.cyl(foot, tip, 0.006, "foliage", n=3, shade=0.7, caps=False)
            side = (-math.sin(way) * 0.05, math.cos(way) * 0.05)
            far = (tip[0] + math.cos(way) * 0.17, tip[1] + math.sin(way) * 0.17, tip[2] - rng.uniform(0.0, 0.1))
            middle = ((tip[0] + far[0]) / 2, (tip[1] + far[1]) / 2, (tip[2] + far[2]) / 2 + 0.035)
            shade = rng.uniform(0.7, 1.5)
            left = (middle[0] + side[0], middle[1] + side[1], middle[2] - 0.015)
            right = (middle[0] - side[0], middle[1] - side[1], middle[2] - 0.015)
            for points in ([tip, right, middle], [right, far, middle], [far, left, middle], [left, tip, middle]):
                b.poly(points, "foliage", shade)
                b.poly(points[::-1], "foliage", shade * 0.6)
        b.pop()


def crate(b: MeshBuilder, x: float, y: float, z: float, turn: float, rng: random.Random) -> None:
    """A slatted bottle crate."""
    with b.fine():
        b.push(move(x, y, z) @ rot_z(turn))
        shade = rng.uniform(0.75, 1.15)
        for sx in (-0.2, 0.2):
            for sy in (-0.14, 0.14):
                b.box((sx, sy, 0.14), (0.03, 0.03, 0.28), "crate", shade * 0.8, skip="z")
        for k in range(3):
            for sy in (-0.155, 0.155):
                b.box((0, sy, 0.05 + k * 0.09), (0.44, 0.012, 0.065), "crate", shade)
            for sx in (-0.215, 0.215):
                b.box((sx, 0, 0.05 + k * 0.09), (0.012, 0.3, 0.065), "crate", shade)
        b.box((0, 0, 0.02), (0.42, 0.3, 0.012), "crate", shade * 0.6)
        for k in range(6):
            if rng.random() < 0.7:
                b.push(move(-0.13 + (k % 3) * 0.13, -0.07 + (k // 3) * 0.14, 0.03))
                b.lathe([(0.032, 0.0), (0.034, 0.16), (0.014, 0.22), (0.014, 0.27), (0.0, 0.272)], "glass", n=6, shade=2.2)
                b.pop()
        b.pop()


def folding_board(b: MeshBuilder, x: float, y: float, rng: random.Random) -> None:
    with b.fine():
        b.push(move(x, y, 0.0) @ rot_z(rng.uniform(-28, 28)))
        key = f"poster:{rng.randrange(6)}"
        for side in (0, 180):
            b.push(rot_z(side) @ move(0, -0.2, 0.05) @ rot_x(-13))
            b.box((0, 0.012, 0.42), (0.6, 0.02, 0.86), "wood", 0.8)
            b.picture(key, -0.27, 0.27, 0.05, 0.05 + 0.54 / 0.684, 0.0, "print", 0.95)
            b.pop()
        b.pop()


# ------------------------------------------------------------------------------------------ upper floors


def sash(b: MeshBuilder, x0: float, x1: float, z0: float, z1: float, rng: random.Random) -> None:
    """A two-leaf sliding window: the room behind in each leaf, set back in the wall."""
    lit = rng.random() < 0.2
    middle = (x0 + x1) / 2
    first = rng.randrange(9)
    for a, c, key in ((x0, middle, first), (middle, x1, first if rng.random() < 0.7 else rng.randrange(9))):
        glow = lit and key in (1, 2, 4, 5, 7, 8)
        b.picture(f"sash:{key}", a, c, z0, z1, 0.27, "pane_lit" if glow else "pane", 1.0 if glow else rng.uniform(0.75, 1.1))
    frame(b, x0, x1, z0, z1, 0.23, 0.045, 0.08, "aluminium", 0.85)
    b.box((middle, 0.22, (z0 + z1) / 2), (0.06, 0.07, z1 - z0 - 0.09), "aluminium", 0.85)
    if rng.random() < 0.5:
        b.box((middle, 0.235, z1 - 0.42), (x1 - x0 - 0.09, 0.05, 0.035), "aluminium", 0.8)
    extra = rng.random()
    if extra < 0.1:  # a tin stovepipe out through one pane
        x = x0 + (x1 - x0) * rng.choice((0.2, 0.8))
        b.tube([(x, 0.24, z1 - 0.2), (x, -0.22, z1 - 0.2), (x, -0.22, z1 + 0.75)], 0.055, "aluminium", n=8, shade=0.8)
        b.cyl((x, -0.22, z1 + 0.75), (x, -0.22, z1 + 0.85), 0.11, "aluminium", n=8, r1=0.02, shade=0.7)
    elif extra < 0.17:  # a box air conditioner on a bracket
        x = x0 + (x1 - x0) * 0.27
        b.box((x, 0.02, z0 + 0.22), (0.62, 0.5, 0.42), "metal_paint", 1.15)
        with b.fine():
            for k in range(6):
                b.box((x, -0.235, z0 + 0.08 + k * 0.055), (0.54, 0.012, 0.018), "metal_dark")
        b.box((x, 0.0, z0 - 0.02), (0.66, 0.5, 0.03), "metal_dark")
    elif extra < 0.27:  # a window box with a rail
        for z in (z0 + 0.03, z0 + 0.38):
            b.box((middle, -0.18, z), (x1 - x0, 0.025, 0.025), "metal_dark")
        with b.fine():
            for k in range(11):
                b.box((x0 + 0.02 + (x1 - x0 - 0.04) * k / 10, -0.18, z0 + 0.2), (0.016, 0.016, 0.36), "metal_dark")
        b.box((middle, -0.04, z0 + 0.01), (x1 - x0, 0.3, 0.025), "metal_dark")
        for k in range(rng.randint(1, 3)):
            b.push(move(0, 0, z0 + 0.02))
            planter(b, x0 + (x1 - x0) * rng.uniform(0.15, 0.85), -0.03, rng)
            b.pop()


def downpipe(b: MeshBuilder, x: float, top: float) -> None:
    b.cyl((x, -0.07, 0.35), (x, -0.07, top), 0.05, "pipe", n=8, caps=False, shade=0.8)
    b.tube([(x, -0.07, 0.36), (x, -0.13, 0.22), (x, -0.26, 0.16)], 0.05, "pipe", n=8, shade=0.8)
    b.box((x, -0.07, top + 0.1), (0.2, 0.16, 0.24), "pipe", 0.75)
    with b.fine():
        z = 1.6
        while z < top:
            b.box((x, -0.04, z), (0.14, 0.12, 0.035), "metal_dark")
            z += 2.6


def building(width: float, floors: int, depth: float, style: str, seed: int, rooftop: str = "tank") -> MeshBuilder:
    rng = random.Random(seed)
    b = MeshBuilder()
    wall = style
    top = GROUND + floors * FLOOR
    hw = width / 2
    b.box((0, depth / 2 + 0.15, top / 2), (width, depth - 0.3, top), wall, 0.92, skip="yz", mats={"Z": "roofing"})
    b.poly([(-hw, FRONT, GROUND - 0.6), (hw, FRONT, GROUND - 0.6), (hw, FRONT, top), (-hw, FRONT, top)], "window_wall", 0.5)
    for cx, cy, sx, sy in ((0, 0.12, width, 0.24), (0, depth - 0.12, width, 0.24), (-hw + 0.12, depth / 2, 0.24, depth),
                           (hw - 0.12, depth / 2, 0.24, depth)):  # parapet
        b.box((cx, cy, top + 0.45), (sx, sy, 0.9), wall, 0.95)
    b.box((0, 0.08, top + 0.93), (width + 0.1, 0.4, 0.08), "concrete", 0.95)
    b.box((0, -0.03, top - 0.04), (width + 0.04, 0.14, 0.14), "concrete", 0.88)
    pier = 0.55
    for side in (-1, 1):
        b.box((side * (hw - pier / 2), 0.15, top / 2), (pier, 0.3, top), wall)
    bays = max(2, round((width - 2 * pier) / (3.4 if style != "plaster" else 2.6)))
    bay = (width - 2 * pier) / bays
    inner = 0.16 if style in ("tile", "concrete") else 0.5
    for i in range(floors):
        z0 = GROUND + i * FLOOR
        b.box((0, 0.15, z0 + 0.5), (width - 2 * pier, 0.3, 1.0), wall, 0.97)
        b.box((0, 0.15, z0 + FLOOR - 0.25), (width - 2 * pier, 0.3, 0.5), wall, 0.97)
        b.box((0, -0.04, z0 + 1.0), (width - 2 * pier, 0.14, 0.07), "concrete", 0.92)
        for k in range(bays):
            xa = -hw + pier + k * bay
            if k > 0:
                b.box((xa, 0.15, z0 + 1.75), (inner, 0.3, 1.5), wall)
            sash(b, xa + inner / 2, xa + bay - inner / 2, z0 + 1.02, z0 + 2.5, rng)
        if style == "concrete":
            for k in range(bays + 1):
                b.box((-hw + pier + k * bay, -0.12, z0 + FLOOR / 2), (0.14, 0.34, FLOOR), "concrete", 0.95)
    # Shops.
    shops = max(1, round(width / 6.0))
    shop_w = (width - 2 * pier) / shops
    b.box((0, 0.15, (GROUND + 2.86) / 2), (width - 2 * pier, 0.3, GROUND - 2.86), wall, 0.9)
    names = rng.sample(SHOPS, shops)
    for s, name in enumerate(names):
        xa = -hw + pier + s * shop_w
        if s > 0:
            b.box((xa, 0.15, 1.45), (0.3, 0.3, 2.9), wall)
        shop_sign(b, xa, xa + shop_w, 3.33, name, rng.random() < 0.55, rng)
        shopfront(b, xa, xa + shop_w, name, wall, rng)
    # Signs that stand out from the front, each on a pier of its own.
    spots = [-hw + 0.3, hw - 0.3] + [-hw + pier + bay * k for k in range(1, bays)]
    rng.shuffle(spots)
    for x in spots[:rng.randint(1, 2 + floors // 3)]:
        word = rng.choice(VERTICAL)
        height = 0.86 / picture_aspect("vertical:" + word)
        z = GROUND + 0.35 + rng.uniform(0, max(0.1, top - GROUND - height - 0.8))
        vertical_sign(b, x, z, word, rng.random() < 0.4)
    # Pipes, a meter board and the cable that feeds it.
    downpipe(b, -hw + 0.12, top - 0.2)
    if width > 13:
        downpipe(b, hw - 0.12, top - 0.2)
    meter = hw - 0.3
    b.box((meter, -0.06, 1.75), (0.34, 0.14, 0.5), "metal_paint", 1.1)
    b.cyl((meter, -0.06, 2.0), (meter, -0.03, GROUND + 0.2), 0.018, "rubber", n=5, caps=False)
    b.tube([(meter, -0.03, GROUND + 0.2), (hw * 0.4, -0.05, GROUND + 0.05), (-hw * 0.3, -0.05, GROUND + 0.1), (-hw + 0.3, -0.03, GROUND + 0.24)],
           0.016, "rubber", n=4)
    # The side walls: only the ends of a row show them.
    for side in (-1, 1):
        if floors >= 3:
            painted_wall(b, side * hw, side, depth * 0.46, top - 2.6, "billboard:" + rng.choice(BILLBOARDS), min(depth - 3.0, 7.5))
        for i in range(1, floors):
            b.push(move(side * hw, depth * 0.8, GROUND + i * FLOOR + 1.6) @ rot_z(90 * side))
            b.picture(f"sash:{rng.randrange(9)}", -0.4, 0.4, -0.45, 0.45, -0.01, "pane", 0.8)
            frame(b, -0.46, 0.46, -0.51, 0.51, -0.03, 0.06, 0.08, "concrete", 0.9)
            b.pop()
        b.cyl((side * (hw + 0.07), depth * 0.92, 0), (side * (hw + 0.07), depth * 0.92, top), 0.05, "pipe", n=6, caps=False, shade=0.8)
    roof(b, rooftop, hw, depth, top, wall, rng)
    return b


def roof(b: MeshBuilder, kind: str, hw: float, depth: float, top: float, wall: str, rng: random.Random) -> None:
    if kind == "tank":
        tx, ty = rng.uniform(-hw + 2, hw - 2), depth * 0.6
        for dx in (-0.7, 0.7):
            for dy in (-0.7, 0.7):
                b.box((tx + dx, ty + dy, top + 0.6), (0.1, 0.1, 1.2), "metal_dark")
        b.push(move(tx, ty, 0))
        b.lathe([(0.0, top + 1.2), (1.1, top + 1.2), (1.12, top + 1.6), (1.15, top + 1.64), (1.12, top + 1.68), (1.15, top + 2.6),
                 (0.9, top + 2.95), (0.3, top + 3.08), (0.28, top + 3.16), (0.0, top + 3.18)], "plaster", n=20, shade=0.85)
        b.pop()
        b.cyl((tx + 1.2, ty, top), (tx + 1.2, ty, top + 2.7), 0.03, "pipe", n=6)
        b.box((-hw + 2.2, depth - 2.4, top + 1.3), (3.2, 3.6, 2.6), wall, 0.9)
        b.box((-hw + 2.2, depth - 2.4, top + 2.66), (3.5, 3.9, 0.12), "concrete", 0.85)
        b.box((-hw + 2.2, depth - 4.25, top + 1.0), (0.9, 0.06, 2.0), "metal_paint", 0.8)
    elif kind == "billboard":
        key = "billboard:" + rng.choice(BILLBOARDS)
        wide = min(hw * 2 - 1.4, 9.4)
        high = wide / picture_aspect(key)
        foot = top + 1.35
        for k in range(4):
            x = (k / 3 - 0.5) * (wide - 0.6)
            b.box((x, 0.95, (top + foot + high) / 2), (0.1, 0.1, foot + high - top), "metal_dark")
            b.cyl((x, 0.95, foot + high * 0.8), (x, 2.9, top), 0.035, "metal_dark", n=5, caps=False)
        for z in (foot + 0.2, foot + high - 0.2):
            b.box((0, 0.9, z), (wide - 0.3, 0.06, 0.08), "metal_dark")
        b.box((0, 0.8, foot + high / 2), (wide, 0.12, high), "metal_dark", 1.0, skip="y")
        b.picture(key, -wide / 2 + 0.04, wide / 2 - 0.04, foot + 0.04, foot + high - 0.04, 0.735, "print_lit")
        frame(b, -wide / 2, wide / 2, foot, foot + high, 0.73, 0.07, 0.07, "aluminium", 0.7)
        b.box((0, 0.35, foot - 0.12), (wide, 0.6, 0.04), "grating")  # the painters' walkway
        for k in range(5):
            x = (k / 4 - 0.5) * (wide - 1.0)
            b.tube([(x, 0.7, foot - 0.08), (x, -0.1, foot - 0.05), (x, -0.25, foot + 0.12)], 0.018, "metal_dark", n=5)
            b.box((x, -0.25, foot + 0.17), (0.3, 0.12, 0.1), "metal_dark")
    if hw > 5:  # washing lines, and a jar terrace against the back wall
        x0, y0 = rng.uniform(-hw + 1.5, 0), depth * 0.35
        for x in (x0, x0 + 3.2):
            b.cyl((x, y0, top), (x, y0, top + 1.9), 0.025, "metal_dark", n=5)
        b.cyl((x0, y0, top + 1.8), (x0 + 3.2, y0, top + 1.8), 0.006, "metal_dark", n=3, caps=False)
        x = x0 + 0.25
        while x < x0 + 2.7:
            wide, drop = rng.uniform(0.35, 0.8), rng.uniform(0.5, 1.05)
            shade = rng.uniform(0.3, 1.2)
            for points in ([(x, y0, top + 1.8), (x + 0.03, y0 - 0.04, top + 1.8 - drop), (x + wide - 0.03, y0 + 0.03, top + 1.8 - drop),
                            (x + wide, y0, top + 1.8)],):
                b.poly(points, "awning", shade)
                b.poly(points[::-1], "awning", shade * 0.8)
            x += wide + rng.uniform(0.05, 0.3)
        for k in range(4):
            b.push(move(hw - 1.0 - k * 0.62, depth - 0.75, top))
            size = rng.uniform(0.75, 1.1)
            b.lathe([(0.16 * size, 0.0), (0.27 * size, 0.3 * size), (0.24 * size, 0.55 * size), (0.17 * size, 0.62 * size),
                     (0.2 * size, 0.66 * size), (0.0, 0.7 * size)], "clay", n=12, shade=0.7)
            b.pop()
    for _ in range(rng.randint(1, 3)):  # aerials, no two at the same angle
        ax, ay = rng.uniform(-hw + 1, hw - 1), rng.uniform(1, depth - 1)
        high = rng.uniform(2.4, 4.0)
        b.push(move(ax, ay, top) @ rot_z(rng.uniform(-60, 60)) @ rot_y(rng.uniform(-3, 3)))
        b.cyl((0, 0, 0), (0, 0, high), 0.022, "metal_dark", n=4)
        b.box((0, 0, high - 0.25), (0.02, 1.0, 0.02), "metal_dark")
        with b.fine():
            for i in range(6):
                b.box((0, -0.45 + i * 0.18, high - 0.25), (0.75 - i * 0.07, 0.014, 0.014), "metal_dark")
        b.pop()
