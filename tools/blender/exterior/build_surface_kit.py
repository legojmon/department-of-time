"""Builds the frozen-surface kit: buildings, the Bureau portal, street furniture, vehicles, birds.

    blender -b --factory-startup --python tools/blender/exterior/build_surface_kit.py

Output: game/stages/exterior/kit/surface/{buildings,street,vehicles}.glb
All shop names are invented; no real brands, logos or national symbols.
"""

from __future__ import annotations

import math
import os
import random
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from common import (MeshBuilder, decimated_copy, export_glb, move, picture_aspect, reset_scene, rot_x, rot_y,  # noqa: E402
                    rot_z, scale, soften)
from street_fronts import building, frame  # noqa: E402

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
OUT = os.path.join(REPO, "game", "stages", "exterior", "kit", "surface")

def clock_face(b: MeshBuilder, radius: float) -> None:
    """A clock in the XZ plane facing -Y, stopped at 16:47."""
    b.push(rot_x(90))
    b.cyl((0, 0, -0.05), (0, 0, 0.18), radius + 0.25, "metal_dark", n=48)
    b.cyl((0, 0, 0.18), (0, 0, 0.2), radius, "dial", n=48)
    b.pop()
    for i in range(60):
        if i % 5:
            angle = math.radians(i * 6)
            b.push(move(math.sin(angle) * (radius - 0.14), -0.205, math.cos(angle) * (radius - 0.14)) @ rot_y(math.degrees(angle)))
            b.box((0, 0, 0), (0.025, 0.012, 0.12), "sign_dark")
            b.pop()
    for i in range(12):
        angle = math.radians(i * 30)
        length = 0.5 if i % 3 == 0 else 0.28
        b.push(move(math.sin(angle) * (radius - 0.15 - length / 2), -0.21, math.cos(angle) * (radius - 0.15 - length / 2))
               @ rot_y(math.degrees(angle)))
        b.box((0, 0, 0), (0.12 if i % 3 == 0 else 0.07, 0.02, length), "sign_dark")
        b.pop()
    for angle_deg, length, thick in (((4 + 47 / 60) * 30, radius * 0.55, 0.16), (47 * 6, radius * 0.86, 0.1)):
        b.push(move(0, -0.24, 0) @ rot_y(angle_deg))
        b.box((0, 0, length / 2 - 0.2), (thick, 0.03, length + 0.2), "sign_dark")
        b.pop()
    b.push(rot_x(90))
    b.cyl((0, 0, 0.2), (0, 0, 0.3), 0.16, "metal_dark", n=10)
    b.pop()


def station() -> MeshBuilder:
    """The old central station that closes the avenue: a 34 m front with a 42 m clock tower, stopped at 16:47."""
    b = MeshBuilder()
    width, depth, height = 34.0, 16.0, 17.0
    hw = width / 2
    arcade, floor_h = 6.0, 5.5
    b.box((0, depth / 2 + 0.2, height / 2), (width, depth - 0.4, height), "concrete", 0.9, skip="yz", mats={"Z": "roofing"})
    b.poly([(-hw, 0.4, 0), (hw, 0.4, 0), (hw, 0.4, height), (-hw, 0.4, height)], "window_wall", 0.45)
    b.box((0, 0.1, height + 0.5), (width + 0.6, 0.9, 1.0), "concrete", 0.82)                # cornice
    b.box((0, 0.2, arcade - 0.3), (width, 0.4, 0.6), "concrete", 0.85)                      # arcade beam
    bays = 8
    bay_w = width / bays
    for k in range(bays + 1):                                                               # piers
        x = -hw + k * bay_w
        b.box((x, 0.05, height / 2), (0.9, 0.7, height), "concrete", 0.95 if k % 2 else 0.9)
    for k in range(bays):
        xa = -hw + k * bay_w + 0.45
        xb = xa + bay_w - 0.9
        b.poly([(xa, 0.38, 0.3), (xb, 0.38, 0.3), (xb, 0.38, arcade - 0.6), (xa, 0.38, arcade - 0.6)], "glass", 0.55)
        b.box(((xa + xb) / 2, 0.34, 2.6), (xb - xa, 0.08, 0.1), "metal_dark")
        b.box(((xa + xb) / 2, 0.34, 1.3), (0.08, 0.08, 2.6), "metal_dark")
        for i in range(2):
            z0 = arcade + i * floor_h
            b.box(((xa + xb) / 2, 0.2, z0 + 0.6), (xb - xa, 0.4, 1.2), "concrete", 0.93)
            lit = (k * 7 + i * 3) % 5 == 0
            b.poly([(xa, 0.34, z0 + 1.2), (xb, 0.34, z0 + 1.2), (xb, 0.34, z0 + floor_h - 0.5), (xa, 0.34, z0 + floor_h - 0.5)],
                   "glass_lit" if lit else "glass", 1.0 if lit else 0.75)
            for frac in (0.33, 0.66):
                b.box((xa + (xb - xa) * frac, 0.3, z0 + floor_h / 2 + 0.35), (0.07, 0.07, floor_h - 1.7), "metal_dark")
            b.box(((xa + xb) / 2, 0.3, z0 + 3.2), (xb - xa, 0.07, 0.07), "metal_dark")
            b.box(((xa + xb) / 2, 0.2, z0 + floor_h - 0.25), (xb - xa, 0.4, 0.5), "concrete", 0.93)
    b.box((0, -2.0, 5.3), (bay_w * 4, 4.4, 0.3), "concrete_dark", 0.8)                      # canopy
    b.box((0, -4.15, 5.05), (bay_w * 4, 0.1, 0.25), "metal_dark")
    for x in (-bay_w * 2 + 0.3, bay_w * 2 - 0.3):
        b.cyl((x, -3.8, 0), (x, -3.8, 5.15), 0.16, "metal_dark", n=8)
    b.box((0, -4.1, 5.95), (9.5, 0.2, 1.7), "metal_dark", 1.0, skip="y")
    b.picture("small:중앙역", -4.7, 4.7, 5.13, 6.77, -4.205, "print_lit")
    frame(b, -4.75, 4.75, 5.1, 6.8, -4.21, 0.05, 0.05, "aluminium", 0.8)
    # Clock tower.
    tw, th = 10.0, 42.0
    b.box((0, tw / 2 - 0.8, th / 2), (tw, tw, th), "concrete", 0.97, skip="z")
    for z in (height + 1.2, 27.0, 39.2):
        b.box((0, tw / 2 - 0.8, z), (tw + 0.7, tw + 0.7, 0.6), "concrete", 0.84)
    for side in (-1, 1):
        for x in (side * 1.6, side * 3.6):
            b.box((x, -0.95, 22.3), (0.5, 0.4, 8.6), "concrete", 0.86)
            b.poly([(x - 0.9, -0.82, 18.4), (x - 0.3, -0.82, 18.4), (x - 0.3, -0.82, 26.0), (x - 0.9, -0.82, 26.0)], "glass", 0.5)
    b.push(move(0, -0.82, 33.3))
    clock_face(b, 3.7)
    b.pop()
    for side in (-1, 1):                                                                    # side clocks
        b.push(move(side * (tw / 2 + 0.02), tw / 2 - 0.8, 33.3) @ rot_z(90 * side))
        clock_face(b, 3.7)
        b.pop()
    b.box((0, tw / 2 - 0.8, th + 0.5), (tw - 1.6, tw - 1.6, 1.0), "concrete_dark", 0.8)
    b.cyl((0, tw / 2 - 0.8, th + 1.0), (0, tw / 2 - 0.8, th + 9.0), 0.12, "metal_dark", n=6, r1=0.03)
    for i in range(7):                                                                      # steps
        b.box((0, -0.6 - i * 0.4, 0.02 + (6 - i) * 0.0), (bay_w * 4 + 2.0 + i * 0.0, 0.4, 0.04), "concrete", 0.88)
    return b



def bureau_portal() -> MeshBuilder:
    """The Bureau's entrance: a brutalist slab 34 m wide and 24 m tall with a deep 9 x 15 m recess."""
    b = MeshBuilder()
    width, height, depth = 34.0, 24.0, 10.0
    rw, rh, rd = 9.0, 15.0, 6.0                       # recess width, height, depth
    hw = width / 2
    # Two flanking masses and the lintel mass over the recess.
    for side in (-1, 1):
        cx = side * (rw / 2 + (hw - rw / 2) / 2)
        b.box((cx, depth / 2, height / 2), (hw - rw / 2, depth, height), "concrete", 0.95, skip="z")
    b.box((0, depth / 2, rh + (height - rh) / 2), (rw, depth, height - rh), "concrete", 0.95)
    b.box((0, rd + (depth - rd) / 2, rh / 2), (rw, depth - rd, rh), "concrete_dark", 0.8, skip="zZ")
    # Board-formed fins on the flanks and slit windows.
    for side in (-1, 1):
        for k in range(7):
            x = side * (rw / 2 + 1.2 + k * 1.75)
            b.box((x, -0.35, height / 2 + 0.6), (0.5, 0.7, height - 1.2), "concrete", 0.88)
            if k < 6:
                b.poly([(x + side * 0.55, 0.02 - 0.02, 5.0), (x + side * 1.2, 0.0, 5.0), (x + side * 1.2, 0.0, 20.0),
                        (x + side * 0.55, 0.0, 20.0)][:: side], "glass", 0.5)
    # Cornice and plinth.
    b.box((0, depth / 2 - 0.4, height + 0.4), (width + 1.6, depth + 0.8, 0.8), "concrete", 0.82)
    b.box((0, -0.5, 0.45), (width + 1.0, 1.0, 0.9), "concrete_dark", 0.8)
    # Carved name above the recess.
    b.push(move(0, -0.02, rh + 3.9))
    b.text("시간 관리국", 1.45, "metal_dark", depth=0.14, shade=0.8, spacing=1.12)
    b.pop()
    b.box((0, -0.06, rh + 1.6), (rw + 6.0, 0.12, 0.12), "concrete_dark", 0.5)
    # Inside the recess: back wall glazing grid, canopy, revolving door.
    for k in range(5):
        x = -rw / 2 + 0.9 + k * (rw - 1.8) / 4
        b.box((x, rd - 0.15, rh / 2 + 1.7), (0.22, 0.3, rh - 3.4), "metal_dark")
    for k in range(4):
        b.box((0, rd - 0.15, 3.5 + k * 3.0), (rw - 0.4, 0.3, 0.2), "metal_dark")
    b.poly([(-rw / 2, rd - 0.05, 3.4), (rw / 2, rd - 0.05, 3.4), (rw / 2, rd - 0.05, rh), (-rw / 2, rd - 0.05, rh)],
           "glass", 0.7)
    b.box((0, rd - 2.2, 3.35), (rw - 1.2, 3.6, 0.22), "metal_dark", 0.9)                   # canopy
    b.box((0, rd - 4.0, 3.2), (rw - 1.2, 0.06, 0.14), "chrome")
    drum_r = 1.7
    b.push(move(0, rd - 1.9, 0))
    b.cyl((0, 0, 0.9), (0, 0, 0.96), drum_r + 0.12, "metal_dark", n=24)
    b.cyl((0, 0, 3.05), (0, 0, 3.25), drum_r + 0.12, "metal_dark", n=24)
    for arc_start in (25, 205):                                                           # curved glass walls
        b.push(move(0, 0, 0) @ rot_z(arc_start))
        b.lathe([(drum_r, 0.96), (drum_r, 3.05)], "glass", n=8, arc=math.radians(130), shade=0.9)
        b.lathe([(drum_r - 0.01, 3.05), (drum_r - 0.01, 0.96)], "glass", n=8, arc=math.radians(130), shade=0.9)
        b.pop()
    for k in range(4):                                                                     # wings, mid-turn
        b.push(rot_z(k * 90 + 17))
        b.box((drum_r / 2, 0, 2.0), (drum_r - 0.06, 0.05, 2.05), "glass", 0.85)
        b.box((drum_r / 2, 0, 1.0), (drum_r - 0.06, 0.07, 0.08), "chrome")
        b.box((drum_r / 2, 0, 3.0), (drum_r - 0.06, 0.07, 0.08), "chrome")
        b.box((drum_r - 0.05, 0, 2.0), (0.06, 0.07, 2.05), "chrome")
        b.pop()
    b.cyl((0, 0, 0.96), (0, 0, 3.05), 0.06, "chrome", n=8)
    b.pop()
    for side in (-1, 1):                                                                   # flanking walls of the door
        b.box((side * (drum_r + (rw / 2 - drum_r) / 2 + 0.1), rd - 1.9, 2.1), (rw / 2 - drum_r - 0.2, 0.3, 2.4),
              "concrete_dark", 0.75)
    # Brass plate on the left jamb of the recess, at eye level.
    b.push(move(-rw / 2 - 1.7, -0.72, 2.25))
    b.box((0, 0.02, 0), (1.9, 0.05, 0.62), "brass")
    for sx in (-0.86, 0.86):
        for sz in (-0.24, 0.24):
            b.push(move(sx, -0.01, sz) @ rot_x(90))
            b.cyl((0, 0, 0), (0, 0, 0.02), 0.03, "brass", n=8, shade=0.7)
            b.pop()
    b.push(move(0, -0.012, 0))
    b.text("시간 관리국", 0.3, "sign_dark", depth=0.008, spacing=1.2)
    b.pop()
    b.pop()
    # Steps: plaza level 0.9 m, six risers in front of the recess and flanks.
    for i in range(6):
        b.box((0, -1.0 - i * 0.42 - 0.21, 0.9 - (i + 1) * 0.15 + 0.075), (width + 1.0, 0.42, 0.15), "concrete", 0.9 - i * 0.01)
    b.box((0, rd / 2 - 0.5, 0.45), (rw, rd + 1.0, 0.9), "tile", 0.75, skip="z")           # recess floor
    for side in (-1, 1):                                                                   # cheek walls and lamps
        b.box((side * (hw + 0.2), -2.3, 0.75), (0.7, 3.6, 1.5), "concrete", 0.85)
        b.box((side * (rw / 2 + 0.45), -0.75, 3.6), (0.3, 0.2, 1.4), "lamp_dim", 0.9)
    return b


def bureau_portal_collision() -> MeshBuilder:
    b = MeshBuilder()
    width, height, depth, rw, rd = 34.0, 24.0, 10.0, 9.0, 6.0
    hw = width / 2
    for side in (-1, 1):
        b.box((side * (rw / 2 + (hw - rw / 2) / 2), depth / 2 - 0.5, height / 2), (hw - rw / 2, depth + 1.0, height), "concrete")
        b.box((side * (hw + 0.2), -2.3, 0.75), (0.7, 3.6, 1.5), "concrete")
    b.box((0, rd - 1.9 + 2.0, 6.0), (rw, 4.0, 12.0), "concrete")
    b.box((0, rd / 2 - 0.5, 0.45), (rw, rd + 1.0, 0.9), "concrete")
    # Steps as one ramp.
    b.poly([(-hw - 0.5, -1.0, 0.9), (-hw - 0.5, -3.52, 0.0), (hw + 0.5, -3.52, 0.0), (hw + 0.5, -1.0, 0.9)], "concrete")
    b.box((0, -0.5, 0.45), (width + 1.0, 1.0, 0.9), "concrete")
    return b


# ------------------------------------------------------------------------------------------ street furniture

def lamppost() -> MeshBuilder:
    b = MeshBuilder()
    b.cyl((0, 0, 0), (0, 0, 0.9), 0.14, "metal_paint", n=8, r1=0.11)
    b.cyl((0, 0, 0.9), (0, 0, 8.6), 0.1, "metal_paint", n=8, r1=0.06)
    pts = [(0, 0, 8.6), (0, -0.25, 9.05), (0, -0.9, 9.35), (0, -2.0, 9.45)]
    b.tube(pts, 0.05, "metal_paint", n=6)
    b.box((0, -2.35, 9.42), (0.34, 0.9, 0.14), "metal_paint", 0.9)
    b.box((0, -2.4, 9.33), (0.26, 0.66, 0.05), "glass", 0.9)
    return b


def traffic_light() -> MeshBuilder:
    """Pole with a mast arm over the road (-Y) carrying a horizontal three-lens head; one lens is stuck on."""
    b = MeshBuilder()
    b.cyl((0, 0, 0), (0, 0, 6.4), 0.13, "metal_paint", n=8, r1=0.1)
    b.tube([(0, 0, 6.0), (0, -0.8, 6.5), (0, -6.5, 6.7)], 0.07, "metal_paint", n=6)
    for cy in (-3.4, -6.0):
        b.box((0, cy, 6.35), (0.3, 1.25, 0.42), "metal_dark")
        b.box((0.0, cy, 6.6), (0.36, 1.3, 0.04), "metal_dark")
        for k, mat in enumerate(("lamp", "glass", "glass")):
            b.push(move(-0.16, cy - 0.4 + k * 0.4, 6.35) @ rot_y(-90))
            b.cyl((0, 0, 0), (0, 0, 0.03), 0.14, mat, n=10)
            b.pop()
            b.push(move(-0.19, cy - 0.4 + k * 0.4, 6.5))
            b.box((0, 0, 0), (0.22, 0.34, 0.02), "metal_dark")
            b.pop()
    # Pedestrian head on the pole, facing along the kerb (+X).
    b.box((0.22, 0, 2.9), (0.26, 0.3, 0.62), "metal_dark")
    for z, mat in ((3.05, "glass"), (2.75, "lamp")):
        b.box((0.36, 0, z), (0.02, 0.2, 0.2), mat)
    b.box((0.0, 0.2, 1.3), (0.16, 0.12, 0.3), "metal_paint", 0.8)
    return b


def utility_pole() -> MeshBuilder:
    b = MeshBuilder()
    b.cyl((0, 0, 0), (0, 0, 11.0), 0.17, "concrete", n=8, r1=0.11)
    for z, w in ((10.3, 2.4), (9.5, 2.0)):
        b.box((0, 0, z), (w, 0.1, 0.1), "metal_dark")
        for x in (-w / 2 + 0.12, 0, w / 2 - 0.12):
            b.cyl((x, 0, z + 0.05), (x, 0, z + 0.3), 0.05, "sign_light", n=6, shade=0.8)
    for x in (-0.36, 0.36):
        b.cyl((x, 0, 7.6), (x, 0, 8.5), 0.24, "metal_paint", n=10, shade=0.8)
        b.cyl((x, 0, 8.5), (x, 0, 8.7), 0.06, "sign_light", n=6)
    b.box((0, 0, 7.5), (1.3, 0.1, 0.1), "metal_dark")
    b.box((0, 0, 6.4), (0.5, 0.3, 0.3), "metal_dark")
    for i in range(6):
        b.box((0.17, 0, 1.2 + i * 0.4), (0.16, 0.03, 0.03), "metal_dark")
    for turn, z, key in ((0, 1.25, "poster:2"), (180, 1.4, "poster:5"), (-90, 1.05, "poster:1")):
        b.push(rot_z(turn))
        b.picture(key, -0.13, 0.13, z, z + 0.38, -0.168, "print", 0.85)
        b.pop()
    return b


def wire_span(length: float = 32.0) -> MeshBuilder:
    """Sagging conductors between two poles (along +X from the pole at the origin)."""
    b = MeshBuilder()
    specs = [(-1.08, 10.6, 0.9, 0.014), (0.0, 10.6, 1.0, 0.014), (1.08, 10.6, 0.85, 0.014), (-0.88, 9.8, 1.2, 0.014),
             (0.88, 9.8, 1.1, 0.014), (0.1, 6.4, 1.6, 0.03), (-0.1, 6.2, 1.9, 0.022)]
    for y, z, sag, radius in specs:
        pts = []
        for i in range(11):
            t = i / 10
            pts.append((t * length, y, z - sag * 4 * t * (1 - t)))
        b.tube(pts, radius, "cable", n=3)
    return b


def bus_stop() -> MeshBuilder:
    b = MeshBuilder()
    for x in (-1.6, 1.6):
        b.cyl((x, 0.5, 0), (x, 0.5, 2.5), 0.045, "metal_paint", n=6)
    b.box((0, 0.2, 2.55), (3.8, 1.5, 0.08), "metal_paint", 0.8)
    b.poly([(-1.6, 0.52, 0.5), (1.6, 0.52, 0.5), (1.6, 0.52, 2.2), (-1.6, 0.52, 2.2)], "glass", 0.9)
    b.poly([(1.6, 0.52, 0.5), (-1.6, 0.52, 0.5), (-1.6, 0.52, 2.2), (1.6, 0.52, 2.2)], "glass", 0.9)
    b.box((0, 0.25, 0.45), (2.6, 0.4, 0.06), "wood", 0.9)
    for x in (-1.1, 1.1):
        b.box((x, 0.25, 0.22), (0.06, 0.3, 0.44), "metal_dark")
    b.box((0, 0.2, 2.44), (3.7, 1.4, 0.03), "lamp_dim", 0.6)
    for x, key in ((-0.95, "poster:0"), (0.0, "poster:4"), (0.95, "poster:3")):  # bills behind the bench
        b.box((x, 0.5, 1.45), (0.84, 0.04, 1.2), "aluminium", 0.8)
        b.picture(key, x - 0.4, x + 0.4, 0.88, 2.02, 0.478, "print", 0.95, (0.0, 0.0, 1.0, 0.975))
    b.cyl((2.6, -0.2, 0), (2.6, -0.2, 3.1), 0.04, "metal_paint", n=8)
    b.box((2.6, -0.2, 2.75), (0.5, 0.05, 0.5), "metal_dark")
    b.box((2.6, -0.2, 2.1), (0.5, 0.04, 0.68), "metal_dark")
    for sign in (-1, 1):
        b.push(move(2.6, -0.2, 0.0) @ rot_z(0 if sign > 0 else 180))
        b.picture("small:버스", -0.23, 0.23, 2.52, 2.98, -0.027, "print")
        b.picture("small:행선", -0.23, 0.23, 2.2, 2.4, -0.022, "print", 1.0, (0.0, 0.0, 0.36, 1.0))
        b.picture("small:전차", -0.23, 0.23, 1.98, 2.18, -0.022, "print", 1.0, (0.0, 0.0, 0.43, 1.0))
        b.pop()
    return b


def phone_booth() -> MeshBuilder:
    b = MeshBuilder()
    for x in (-0.48, 0.48):
        for y in (-0.48, 0.48):
            b.box((x, y, 1.15), (0.06, 0.06, 2.3), "metal_paint")
    b.box((0, 0, 2.38), (1.1, 1.1, 0.2), "metal_paint", 0.85)
    b.box((0, 0, 0.04), (1.05, 1.05, 0.08), "metal_dark")
    for rot in (0, 90, 180):
        b.push(rot_z(rot))
        b.poly([(-0.45, 0.48, 0.3), (0.45, 0.48, 0.3), (0.45, 0.48, 2.25), (-0.45, 0.48, 2.25)], "glass", 0.9)
        b.poly([(0.45, 0.48, 0.3), (-0.45, 0.48, 0.3), (-0.45, 0.48, 2.25), (0.45, 0.48, 2.25)], "glass", 0.9)
        b.pop()
    b.box((0, 0.36, 1.35), (0.3, 0.14, 0.42), "metal_dark")
    b.box((0, 0.3, 1.0), (0.5, 0.3, 0.04), "metal_paint")
    for turn in (0, 90, 180, 270):
        b.push(rot_z(turn))
        b.picture("small:공중전화", -0.5, 0.5, 2.29, 2.475, -0.556, "print_lit")
        b.pop()
    b.box((0, 0, 2.26), (0.7, 0.7, 0.03), "lamp", 0.8)
    b.tube([(0.1, 0.27, 1.42), (0.12, 0.2, 1.2), (0.06, 0.2, 1.05), (0.02, 0.27, 1.2)], 0.008, "rubber", n=5)
    b.box((-0.06, 0.28, 1.45), (0.05, 0.05, 0.2), "rubber")
    return b


def post_box() -> MeshBuilder:
    b = MeshBuilder()
    b.lathe([(0.27, 0.0), (0.27, 0.12), (0.23, 0.14), (0.23, 1.05), (0.26, 1.08), (0.26, 1.16), (0.2, 1.28), (0.0, 1.34)],
            "metal_paint", n=12, shade=0.75)
    b.box((0, -0.235, 0.92), (0.22, 0.03, 0.035), "rubber")
    b.box((0, -0.235, 0.6), (0.16, 0.02, 0.2), "sign_light", 0.8)
    return b


def trash_bin() -> MeshBuilder:
    b = MeshBuilder()
    b.lathe([(0.2, 0.0), (0.24, 0.75), (0.25, 0.78)], "metal_paint", n=10, shade=0.7)
    b.lathe([(0.23, 0.76), (0.19, 0.02)], "metal_dark", n=10)
    return b


def plane_leaf(b: MeshBuilder, at: Vector, out: Vector, side: Vector, size: float, shade: float) -> None:
    """A dry plane leaf: three lobes, folded a little along the midrib, with both faces."""
    lift = out.cross(side) * size * 0.2
    stem, tip = at, at + out * size
    for way in (1, -1):
        lobe = at + out * size * 0.42 + side * way * size * 0.52 + lift
        notch = at + out * size * 0.56 + side * way * size * 0.2 + lift * 0.4
        for points in ((stem, lobe, notch), (stem, notch, tip)):
            points = points if way > 0 else points[::-1]
            b.poly(points, "foliage", shade * (1.0 if way > 0 else 0.82))
            b.poly(points[::-1], "foliage", shade * 0.62)


def leaf_litter(seed: int) -> MeshBuilder:
    """What the tree has let go, lying wet on the paving within a couple of metres."""
    rng = random.Random(seed)
    b = MeshBuilder()
    for _ in range(46):
        reach, way = 0.4 + abs(rng.gauss(0, 1.0)), rng.uniform(0, math.tau)
        spin = rng.uniform(0, math.tau)
        out = Vector((math.cos(spin), math.sin(spin), rng.uniform(-0.02, 0.05)))
        side = Vector((-math.sin(spin), math.cos(spin), rng.uniform(-0.06, 0.06))).normalized()
        plane_leaf(b, Vector((reach * math.cos(way), reach * math.sin(way), rng.uniform(0.012, 0.025))), out, side,
                   rng.uniform(0.1, 0.18), rng.uniform(0.5, 1.6))
    return b


def street_tree() -> MeshBuilder:
    """A pollarded plane tree late in the year: knuckled boughs, thin shoots, the leaves that are left."""
    rng = random.Random(7)
    b = MeshBuilder()

    def limb(start: Vector, heading: Vector, length: float, r0: float, r1: float, sides: int, bend: float,
             steps: int) -> list[Vector]:
        points = [start]
        direction = heading.normalized()
        for step in range(steps):
            wander = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1.0))) * bend
            direction = (direction + wander).normalized()
            points.append(points[-1] + direction * (length / steps))
            f0, f1 = step / steps, (step + 1) / steps
            b.cyl(points[-2], points[-1], r0 + (r1 - r0) * f0, "wood", n=sides, r1=r0 + (r1 - r0) * f1,
                  shade=0.55, caps=False)
        return points

    def leaf(at: Vector) -> None:
        spin = rng.uniform(0, 2 * math.pi)
        droop = rng.uniform(0.2, 1.1)
        out = Vector((math.cos(spin) * math.cos(droop), math.sin(spin) * math.cos(droop), -math.sin(droop)))
        side = Vector((-math.sin(spin), math.cos(spin), rng.uniform(-0.5, 0.5))).normalized()
        plane_leaf(b, at, out, side, rng.uniform(0.1, 0.19), rng.uniform(0.6, 1.5))

    trunk = limb(Vector((0, 0, 0)), Vector((0.02, 0.01, 1)), 2.9, 0.17, 0.12, 8, 0.05, 3)
    for k in range(6):
        angle = k * 2.4 + rng.uniform(-0.3, 0.3)
        heading = Vector((math.cos(angle), math.sin(angle), rng.uniform(0.75, 1.5)))
        bough = limb(trunk[-1] - Vector((0, 0, rng.uniform(0, 0.4))), heading, rng.uniform(1.7, 2.3), 0.085, 0.05, 5, 0.16, 3)
        for n in range(4):
            root = bough[1 + n % 3] if n < 3 else bough[-1]
            spread = Vector((math.cos(angle + (n - 1.5) * 0.8), math.sin(angle + (n - 1.5) * 0.8), rng.uniform(0.3, 1.3)))
            shoot = limb(root, spread, rng.uniform(1.0, 1.7), 0.034, 0.016, 4, 0.22, 2)
            for m in range(4):
                at = shoot[1 + m % 2]
                twig_way = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 1.0))) + spread * 0.6
                twig = limb(at, twig_way, rng.uniform(0.5, 0.95), 0.012, 0.004, 3, 0.2, 1)
                for _leaf in range(4):
                    leaf(twig[0].lerp(twig[1], rng.uniform(0.25, 1.0))
                         + Vector((rng.gauss(0, 0.07), rng.gauss(0, 0.07), rng.gauss(0, 0.07))))
    b.box((0, 0, 0.02), (1.3, 1.3, 0.04), "grating", 0.7)
    return b


def guard_rail() -> MeshBuilder:
    b = MeshBuilder()
    for x in (-1.0, 1.0):
        b.box((x, 0, 0.5), (0.06, 0.06, 1.0), "metal_paint")
    for z in (0.25, 0.9):
        b.box((0, 0, z), (2.0, 0.04, 0.05), "metal_paint")
    for i in range(7):
        b.box((-0.75 + i * 0.25, 0, 0.575), (0.025, 0.025, 0.6), "metal_paint")
    return b


def hoarding() -> MeshBuilder:
    """Construction fence panel, 3 m wide: the well-motivated end of the walkable street."""
    b = MeshBuilder()
    for i in range(12):
        x = -1.5 + i * 0.25
        b.poly([(x, 0, 0), (x + 0.125, -0.04, 0), (x + 0.125, -0.04, 2.6), (x, 0, 2.6)], "metal_paint", 0.9)
        b.poly([(x + 0.125, -0.04, 0), (x + 0.25, 0, 0), (x + 0.25, 0, 2.6), (x + 0.125, -0.04, 2.6)], "metal_paint", 0.7)
        b.poly([(x + 0.25, 0.02, 0), (x, 0.02, 0), (x, 0.02, 2.6), (x + 0.25, 0.02, 2.6)], "metal_paint", 0.5)
    for x, z, key in ((-1.08, 1.0, "poster:0"), (-0.4, 1.04, "poster:4"), (0.27, 0.98, "poster:0"), (0.95, 1.02, "poster:1")):
        b.picture(key, x - 0.31, x + 0.31, z, z + 0.62 / 0.684, -0.046, "print", 0.8)
    for x in (-1.45, 1.45):
        b.box((x, 0.1, 1.4), (0.08, 0.08, 2.8), "metal_dark")
    b.box((0, 0.1, 2.2), (3.0, 0.06, 0.06), "metal_dark")
    return b


def barricade() -> MeshBuilder:
    b = MeshBuilder()
    for x in (-0.8, 0.8):
        for y in (-0.25, 0.25):
            b.cyl((x, y, 0), (x, 0, 1.05), 0.025, "metal_paint", n=5)
    b.box((0, 0, 0.9), (1.9, 0.04, 0.26), "sign_light")
    for i in range(4):
        x = -0.72 + i * 0.48
        b.poly([(x, -0.025, 0.78), (x + 0.16, -0.025, 0.78), (x + 0.3, -0.025, 1.02), (x + 0.14, -0.025, 1.02)], "sign_dark")
    b.box((0, 0, 0.45), (1.7, 0.03, 0.12), "sign_light", 0.9)
    return b


def road_cone() -> MeshBuilder:
    b = MeshBuilder()
    b.box((0, 0, 0.015), (0.36, 0.36, 0.03), "rubber")
    b.lathe([(0.14, 0.03), (0.1, 0.3)], "sign_dark", n=8, shade=1.6)
    b.lathe([(0.1, 0.3), (0.075, 0.45)], "sign_light", n=8)
    b.lathe([(0.075, 0.45), (0.03, 0.7), (0.0, 0.71)], "sign_dark", n=8, shade=1.6)
    return b


def kiosk() -> MeshBuilder:
    rng = random.Random(3)
    b = MeshBuilder()
    b.box((0, 0.6, 1.2), (2.4, 1.2, 2.4), "metal_paint", 0.85, skip="y")
    b.poly([(-1.2, 0, 0), (1.2, 0, 0), (1.2, 0, 0.9), (-1.2, 0, 0.9)], "metal_paint", 0.7)
    b.poly([(-1.2, 0.5, 0.9), (1.2, 0.5, 0.9), (1.2, 0.5, 2.1), (-1.2, 0.5, 2.1)], "sign_dark", 0.4)
    b.box((0, -0.1, 0.93), (2.5, 0.5, 0.05), "wood")
    b.poly([(-1.3, 0.05, 2.45), (-1.3, -1.1, 2.1), (1.3, -1.1, 2.1), (1.3, 0.05, 2.45)], "awning", 0.9)
    b.poly([(1.3, 0.05, 2.45), (1.3, -1.1, 2.1), (-1.3, -1.1, 2.1), (-1.3, 0.05, 2.45)], "awning", 0.45)
    for row in range(3):                                                                   # magazines in their racks
        for i in range(8):
            k = rng.randrange(6)
            y, z = -0.3 + row * 0.13, 0.97 + row * 0.09
            b.push(move(-1.02 + i * 0.29, y, z) @ rot_x(-32))
            b.picture(f"poster:{k}", -0.125, 0.125, 0.0, 0.3, 0.0, "print", rng.uniform(0.7, 1.0), (0.0, 0.0, 1.0, 0.82))
            b.pop()
    for row in range(2):
        for i in range(7):
            b.box((-0.96 + i * 0.32, 0.42, 1.42 + row * 0.33), (0.26, 0.05, rng.uniform(0.16, 0.26)), "sign_light", rng.uniform(0.3, 0.95))
        b.box((0, 0.42, 1.29 + row * 0.33), (2.3, 0.12, 0.02), "wood")
    b.box((0, -0.45, 2.27), (1.6, 0.05, 0.04), "lamp", 0.9)
    b.box((0, -1.12, 2.3), (2.5, 0.05, 0.34), "metal_dark", skip="y")
    b.picture("small:신문", -1.23, 1.23, 2.145, 2.455, -1.146, "print_lit")
    frame(b, -1.25, 1.25, 2.13, 2.47, -1.15, 0.02, 0.03, "aluminium", 0.8)
    return b


def manhole() -> MeshBuilder:
    b = MeshBuilder()
    b.cyl((0, 0, 0.004), (0, 0, 0.012), 0.36, "metal_dark", n=16)
    b.cyl((0, 0, 0.012), (0, 0, 0.016), 0.3, "grating", n=16, shade=0.8)
    return b


def pigeon(pose: int) -> MeshBuilder:
    """A pigeon about 0.33 m long flying towards -Y; pose 0 wings up, 1 level, 2 wings down."""
    b = MeshBuilder()
    b.push(rot_x(90))
    profile = [(0.0, -0.15), (0.035, -0.12), (0.055, -0.04), (0.058, 0.03), (0.04, 0.1), (0.028, 0.14), (0.03, 0.17),
               (0.012, 0.2), (0.0, 0.205)]
    b.lathe(profile, "figure", n=6, shade=0.42)
    b.pop()
    b.poly([(0, -0.2, 0.0), (0.01, -0.235, -0.005), (-0.01, -0.235, -0.005)], "figure", 0.2)            # beak
    b.poly([(-0.02, 0.12, 0.01), (0.02, 0.12, 0.01), (0.05, 0.26, 0.0), (-0.05, 0.26, 0.0)], "figure", 0.3)  # tail
    b.poly([(0.02, 0.12, 0.01), (-0.02, 0.12, 0.01), (-0.05, 0.26, 0.0), (0.05, 0.26, 0.0)], "figure", 0.3)
    lift = (55.0, 8.0, -38.0)[pose]
    for side in (-1, 1):
        b.push(move(side * 0.035, 0.0, 0.02) @ rot_y(-side * lift))
        inner = [(0, -0.07, 0), (side * 0.17, -0.09, 0), (side * 0.17, 0.05, 0), (0, 0.07, 0)]
        outer = [(side * 0.17, -0.09, 0), (side * 0.36, -0.02, 0.01 * (1 if pose else -1)), (side * 0.3, 0.07, 0),
                 (side * 0.17, 0.05, 0)]
        for quad, shade in ((inner, 0.5), (outer, 0.34)):
            b.poly(quad if side > 0 else quad[::-1], "figure", shade)
            b.poly(quad[::-1] if side > 0 else quad, "figure", shade * 0.8)
        b.pop()
    return b


def splash_crown() -> MeshBuilder:
    """A frozen splash where a drop hit a puddle: a thin crown wall with droplets leaving its rim."""
    rng = random.Random(11)
    b = MeshBuilder()
    b.lathe([(0.016, 0.0), (0.022, 0.012), (0.03, 0.022)], "glass", n=10)
    b.lathe([(0.027, 0.022), (0.02, 0.012), (0.012, 0.0)], "glass", n=10)
    for i in range(10):
        angle = i * math.tau / 10
        base = (math.cos(angle) * 0.03, math.sin(angle) * 0.03, 0.022)
        tip = (math.cos(angle) * 0.04, math.sin(angle) * 0.04, 0.034 + rng.random() * 0.01)
        b.cyl(base, tip, 0.004, "glass", n=4, r1=0.001, caps=False)
        drop = (math.cos(angle) * (0.05 + rng.random() * 0.02), math.sin(angle) * (0.05 + rng.random() * 0.02),
                0.045 + rng.random() * 0.03)
        b.push(move(*drop))
        b.lathe([(0.0, -0.004), (0.004, 0.0), (0.0, 0.004)], "glass", n=4)
        b.pop()
    b.push(move(0, 0, 0.0))
    b.lathe([(0.0, 0.03), (0.006, 0.034), (0.005, 0.046), (0.0, 0.05)], "glass", n=5)     # rebound bead
    b.pop()
    return b


def port_fitting() -> MeshBuilder:
    """The optional colour hint: a registered brass port freshly bolted to a lamppost, with its tag."""
    b = MeshBuilder()
    pole_r = 0.105
    b.lathe([(pole_r + 0.004, -0.06), (pole_r + 0.014, -0.05), (pole_r + 0.014, 0.05), (pole_r + 0.004, 0.06)], "brass", n=16)
    b.push(move(0, -pole_r - 0.01, 0) @ rot_x(90))
    b.cyl((0, 0, 0), (0, 0, 0.02), 0.07, "brass", n=6)                                     # hex flange
    b.cyl((0, 0, 0.02), (0, 0, 0.075), 0.042, "brass", n=12)
    b.cyl((0, 0, 0.075), (0, 0, 0.09), 0.05, "brass", n=12, shade=0.8)
    b.cyl((0, 0, 0.09), (0, 0, 0.096), 0.03, "lamp", n=10)                                 # pilot lens
    for k in range(6):
        angle = k * math.tau / 6
        b.cyl((math.cos(angle) * 0.055, math.sin(angle) * 0.055, 0.02), (math.cos(angle) * 0.055, math.sin(angle) * 0.055, 0.03),
              0.009, "brass", n=6, shade=0.7)
    b.pop()
    for side in (-1, 1):                                                                   # clamp bolts
        b.cyl((side * (pole_r + 0.02), -0.03, 0.0), (side * (pole_r + 0.02), 0.03, 0.0), 0.012, "brass", n=6, shade=0.7)
    # Tag on a wire loop, hanging below the port.
    b.tube([(0.03, -pole_r - 0.06, -0.03), (0.05, -pole_r - 0.05, -0.1), (0.045, -pole_r - 0.03, -0.14)], 0.0025, "brass", n=3)
    b.push(move(0.045, -pole_r - 0.03, -0.215) @ rot_z(12) @ rot_x(-6))
    b.box((0, 0, 0), (0.17, 0.004, 0.15), "tag")
    b.push(move(0, -0.003, 0.035))
    b.text("지상 회수 예정", 0.026, "sign_dark", depth=0.0)
    b.pop()
    b.push(move(0, -0.003, -0.012))
    b.text("제 0001 호", 0.022, "sign_dark", depth=0.0)
    b.pop()
    b.push(move(0, -0.003, -0.05))
    b.text("시간 관리국", 0.018, "sign_dark", depth=0.0)
    b.pop()
    b.pop()
    return b


# ------------------------------------------------------------------------------------------ vehicles

def wheel(b: MeshBuilder, x: float, y: float, radius: float, width: float, steer: float = 0.0) -> None:
    """A tyre with a shoulder and, on the side that shows, a pressed steel rim with slots and a cap."""
    b.push(move(x, y, radius) @ rot_z(steer) @ rot_y(90 if x > 0 else -90))
    half, rim = width / 2, radius * 0.64
    b.lathe([(rim, -half), (radius * 0.96, -half), (radius, -half * 0.6), (radius, half * 0.6), (radius * 0.94, half), (rim, half * 0.9)],
            "rubber", n=16)
    b.lathe([(rim, half * 0.9), (rim * 0.92, half * 0.98), (rim * 0.84, half * 0.7), (rim * 0.46, half * 0.62), (rim * 0.36, half * 0.95),
             (0.0, half * 1.02)], "chrome", n=16, shade=0.82)
    for k in range(8):
        angle = k * math.tau / 8
        b.push(move(math.cos(angle) * rim * 0.65, math.sin(angle) * rim * 0.65, half * 0.69) @ rot_z(math.degrees(angle)))
        w, h = rim * 0.09, rim * 0.13
        b.poly([(-w, -h, 0), (w, -h, 0), (w, h, 0), (-w, h, 0)], "rubber")
        b.pop()
    b.pop()


def plates(b: MeshBuilder, number: int, front: float, back: float, z_front: float, z_back: float) -> None:
    b.picture(f"plate:{number % 4}", -0.17, 0.17, z_front - 0.08, z_front + 0.08, -front, "print")
    b.push(rot_z(180))
    b.picture(f"plate:{number % 4}", -0.17, 0.17, z_back - 0.08, z_back + 0.08, -back, "print")
    b.pop()


def seam(b: MeshBuilder, points: list[tuple[float, float]], half_width: float, wide: float = 0.012) -> None:
    """The dark gap round a door or a lid, along (y, z) points, on both flanks."""
    for side in (-1, 1):
        for (ya, za), (yb, zb) in zip(points, points[1:]):
            length = math.hypot(yb - ya, zb - za)
            b.push(move(side * half_width, (ya + yb) / 2, (za + zb) / 2) @ rot_x(math.degrees(math.atan2(zb - za, yb - ya))))
            b.box((0, 0, 0), (0.008, length, wide), "rubber")
            b.pop()


def pressed_steel(half_length: float, belt: float, roof: float, lean: float, plan: float = 0.07, sill: float = 0.05):
    """The curve of a body: flanks lean in over the belt line and under the sill, the ends draw in."""

    def shape(x: float, y: float, z: float) -> tuple[float, float, float]:
        over = min(max((z - belt) / (roof - belt), 0.0), 1.0)
        under = min(max((0.55 - z) / 0.35, 0.0), 1.0)
        end = min(abs(y) / half_length, 1.0)
        narrow = 1.0 - lean * over ** 1.3 - sill * under - plan * end ** 5
        bow = 1.0 - 0.035 * min(abs(x) / 0.8, 1.0) ** 3 * end ** 6
        return x * narrow, y * bow, z

    return shape


def wipers(b: MeshBuilder, y: float, z: float, half_width: float, tilt: float, length: float) -> None:
    """Two wipers stopped mid-sweep on a windscreen at height z, leaning back by `tilt` degrees."""
    for x, sweep in ((-half_width * 0.45, 38.0), (half_width * 0.35, 38.0)):
        b.push(move(x, y, z) @ rot_x(-tilt) @ rot_y(-sweep))
        b.box((0, -0.02, length / 2), (0.022, 0.02, length), "rubber")
        b.box((0, -0.035, length * 0.6), (0.035, 0.012, length * 0.75), "rubber")
        b.pop()


def sedan(taxi: bool = False, hatch: bool = False) -> MeshBuilder:
    """Boxy three-box saloon (or hatchback), 4.3 m long, front towards -Y. Period shape, no real model."""
    b = MeshBuilder()
    length = 4.3 if not hatch else 3.8
    hl, hw = length / 2, 0.8
    wb = 1.25 if not hatch else 1.12                  # half wheelbase
    r = 0.3

    def arch(cx: float) -> list[tuple[float, float]]:
        return [(cx + math.cos(a) * (r + 0.07), 0.3 + math.sin(a) * (r + 0.07) - 0.02)
                for a in [math.radians(d) for d in (0, 30, 60, 90, 120, 150, 180)]]

    lower = [(-hl, 0.42), (-hl + 0.04, 0.24)] + arch(-wb)[::-1] + arch(wb)[::-1] + [(hl - 0.04, 0.24), (hl, 0.45),
             (hl, 0.74), (hl - 0.9 if not hatch else hl - 0.2, 0.86), (-hl + 1.05, 0.86), (-hl + 0.05, 0.74), (-hl, 0.7)]
    b.push(rot_z(90))                                   # profile X -> world Y (front at -Y), extrusion along X
    b.prism(lower, -hw, hw, "car_paint")
    if hatch:
        cabin = [(-hl + 1.1, 0.86), (hl - 0.2, 0.86), (hl - 0.55, 1.36), (-hl + 1.75, 1.36)]
    else:
        cabin = [(-hl + 1.1, 0.86), (hl - 0.95, 0.86), (hl - 1.35, 1.36), (-hl + 1.75, 1.36)]
    b.prism(cabin, -hw + 0.09, hw - 0.09, "glass", 0.9)
    roof = [(cabin[3][0] - 0.03, 1.36), (cabin[2][0] + 0.03, 1.36), (cabin[2][0] + 0.03, 1.4), (cabin[3][0] - 0.03, 1.4)]
    b.prism(roof, -hw + 0.08, hw - 0.08, "car_paint", 0.9)
    for side in (-1, 1):                                # pillars
        ys = (side * (hw - 0.095), side * (hw - 0.07))
        y0, y1 = min(ys), max(ys)
        for xa, xb, xc, xd in ((cabin[0][0], cabin[0][0] + 0.1, cabin[3][0] + 0.08, cabin[3][0]),
                               (0.1, 0.2, 0.2, 0.1),
                               (cabin[1][0] - 0.12, cabin[1][0], cabin[2][0], cabin[2][0] - 0.1)):
            b.prism([(xa, 0.86), (xb, 0.86), (xc, 1.37), (xd, 1.37)], y0, y1, "car_paint", 0.85)
        b.prism([(-hl + 0.2, 0.52), (hl - 0.2, 0.52), (hl - 0.2, 0.56), (-hl + 0.2, 0.56)], side * hw - 0.012, side * hw + 0.012,
                "rubber")                               # rubbing strip
    b.pop()
    # Front and rear details.
    b.box((0, -hl - 0.05, 0.36), (1.66, 0.14, 0.13), "chrome", 0.9)
    b.box((0, hl + 0.05, 0.38), (1.66, 0.14, 0.13), "chrome", 0.9)
    b.box((0, -hl - 0.005, 0.6), (0.86, 0.03, 0.17), "metal_dark")
    for k in range(5):                                  # grille
        b.box((0, -hl - 0.024, 0.535 + k * 0.032), (0.84, 0.014, 0.01), "chrome")
    b.box((0, -hl - 0.026, 0.6), (0.03, 0.016, 0.17), "chrome")
    frame(b, -0.77, 0.77, 0.5, 0.7, -hl - 0.02, 0.014, 0.05, "chrome", 0.9)
    door = -hl + 1.18
    middle, last = 0.16, hl - (1.12 if not hatch else 0.72)
    seam(b, [(door, 0.36), (door, 0.86)], hw + 0.001)
    seam(b, [(middle, 0.36), (middle, 0.86)], hw + 0.001)
    seam(b, [(last, 0.72), (last, 0.86)], hw + 0.001)
    seam(b, [(door, 0.36), (last - 0.36, 0.36)], hw + 0.001)
    seam(b, [(-hl + 1.02, 0.845), (-hl + 0.06, 0.735)], hw + 0.001, 0.008)
    for side in (-1, 1):
        for y in (middle - 0.16, last - 0.2):           # door handles
            b.box((side * (hw + 0.012), y, 0.74), (0.03, 0.13, 0.024), "chrome")
        b.box((side * (hw - 0.05), (cabin[0][0] + cabin[1][0]) / 2, 0.868), (0.05, cabin[1][0] - cabin[0][0], 0.014), "chrome")
    b.cyl((-hw + 0.12, -hl + 1.0, 0.84), (-hw + 0.12, -hl + 1.18, 1.62), 0.004, "chrome", n=4)
    b.cyl((0.45, hl + 0.02, 0.25), (0.45, hl - 0.4, 0.25), 0.025, "metal_dark", n=8)
    for side in (-1, 1):
        for k in (0, 1):                                # twin round lamps in their bezels
            b.push(move(side * (0.67 - k * 0.17), -hl - 0.012, 0.6) @ rot_x(90))
            b.cyl((0, 0, 0), (0, 0, 0.03), 0.078, "chrome", n=14)
            b.lathe([(0.064, 0.031), (0.05, 0.042), (0.0, 0.05)], "lamp_dim", n=14)
            b.pop()
        b.box((side * 0.6, -hl - 0.06, 0.45), (0.2, 0.05, 0.04), "lamp_dim", 0.7)
        b.box((side * 0.58, hl + 0.005, 0.6), (0.36, 0.03, 0.15), "lamp_dim", 0.5)
        b.box((side * (hw + 0.07), -hl + 1.25, 0.95), (0.12, 0.07, 0.09), "car_paint", 0.8)
    plates(b, 1 if taxi else (2 if hatch else 0), hl + 0.128, hl + 0.128, 0.37, 0.39)
    wipers(b, -hl + 1.13, 0.88, hw, 52.0, 0.42)
    for sx in (-1, 1):
        for sy in (-1, 1):
            wheel(b, sx * (hw - 0.09), sy * wb, r, 0.18)
    if taxi:
        b.box((0, -0.3, 1.475), (0.5, 0.16, 0.15), "metal_dark")
        for turn in (0, 180):
            b.push(move(0, -0.3, 1.475) @ rot_z(turn))
            b.picture("small:택시", -0.24, 0.24, -0.07, 0.07, -0.083, "print_lit")
            b.pop()
    b.warp(pressed_steel(hl, 0.86, 1.4, 0.17))
    return b


def city_bus() -> MeshBuilder:
    """Front-engined flat-fronted city bus, 10.4 m, caught mid-turn (front wheels steered)."""
    rng = random.Random(5)
    b = MeshBuilder()
    hl, hw, z0, z1 = 5.2, 1.22, 0.42, 3.05
    b.box((0, 0, (z0 + 1.35) / 2), (hw * 2, hl * 2, 1.35 - z0), "car_paint", 0.95)                 # lower body
    b.box((0, 0, 2.05), (hw * 2 - 0.06, hl * 2 - 0.04, 1.4), "glass", 0.85)                        # glazing band
    b.box((0, 0, 2.9), (hw * 2, hl * 2, 0.3), "car_paint", 0.9)                                    # roof
    b.box((0, 0, 3.08), (hw * 2 - 0.5, hl * 2 - 0.9, 0.08), "car_paint", 0.8)
    for i in range(9):                                                                             # pillars
        y = -hl + 0.9 + i * 1.12
        for side in (-1, 1):
            b.box((side * hw, y, 2.05), (0.05, 0.1, 1.4), "car_paint", 0.85)
    for side in (-1, 1):
        b.box((side * hw, 0, 1.36), (0.03, hl * 2, 0.06), "chrome", 0.8)
        b.box((side * hw, 0, 1.95), (0.04, hl * 2 - 2.0, 0.04), "metal_dark")
    for side in (-1, 1):                                                                           # panel ribs and sliding lights
        for z in (0.62, 0.8, 1.12):
            b.box((side * (hw + 0.004), 0, z), (0.02, hl * 2 - 0.3, 0.02), "car_paint", 0.7)
        for i in range(8):
            y = -hl + 1.46 + i * 1.12
            b.box((side * (hw - 0.012), y, 2.36), (0.02, 1.0, 0.03), "aluminium")
            b.box((side * (hw - 0.012), y, 2.52), (0.02, 0.03, 0.3), "aluminium")
    for corner_x in (-1, 1):
        for corner_y in (-1, 1):
            b.box((corner_x * (hw - 0.03), corner_y * (hl - 0.03), 2.05), (0.1, 0.1, 1.4), "car_paint", 0.9)
    for y in (-hl + 1.5, 1.4):                                                                     # doors on +X
        b.box((hw + 0.005, y, 1.55), (0.03, 0.9, 2.2), "metal_dark", 0.8)
        b.box((hw + 0.02, y, 1.9), (0.02, 0.7, 1.2), "glass", 0.9)
    b.box((0, -hl - 0.01, 2.72), (1.7, 0.04, 0.3), "sign_dark")                                    # destination
    b.picture("small:행선", -0.82, 0.82, 2.59, 2.85, -hl - 0.033, "print_lit")
    for turn in (90, -90):                                                                         # route boards on the sides
        b.push(rot_z(turn))
        b.picture("small:행선", 1.6, 3.2, 1.06, 1.31, -hw - 0.004, "print")
        b.pop()
    b.box((0, -hl - 0.03, 0.55), (2.5, 0.16, 0.2), "chrome", 0.8)
    b.box((0, hl + 0.03, 0.55), (2.5, 0.16, 0.2), "chrome", 0.8)
    b.box((0, -hl - 0.01, 0.95), (1.2, 0.04, 0.36), "metal_dark")
    for side in (-1, 1):
        b.push(move(side * 0.92, -hl - 0.02, 0.95) @ rot_x(90))
        b.cyl((0, 0, 0), (0, 0, 0.04), 0.12, "lamp_dim", n=10)
        b.pop()
        b.box((side * 1.0, hl + 0.01, 1.0), (0.24, 0.03, 0.3), "lamp_dim", 0.5)
        b.box((side * (hw + 0.2), -hl + 0.1, 2.3), (0.05, 0.03, 0.34), "metal_dark")
        b.box((side * (hw + 0.1), -hl + 0.1, 2.44), (0.2, 0.03, 0.03), "metal_dark")
    for x, sweep in ((-0.55, 34.0), (0.5, 34.0)):
        b.push(move(x, -hl - 0.03, 1.4) @ rot_y(-sweep))
        b.box((0, 0, 0.36), (0.03, 0.03, 0.72), "rubber")
        b.pop()
    for sx in (-1, 1):
        wheel(b, sx * (hw - 0.16), -hl + 1.9, 0.48, 0.28, steer=-28.0)
        wheel(b, sx * (hw - 0.16), hl - 2.6, 0.48, 0.28)
        wheel(b, sx * (hw - 0.46), hl - 2.6, 0.48, 0.28)
    plates(b, 3, hl + 0.115, hl + 0.115, 0.55, 0.55)
    b.warp(pressed_steel(hl, 1.4, 3.1, 0.07, 0.05, 0.02))
    for i in range(7):                                                                             # seated passengers
        y = -hl + 2.2 + i * 1.1 + rng.uniform(-0.2, 0.2)
        side = rng.choice((-1, 1))
        b.push(move(side * (hw - 0.34), y, 1.52))
        b.lathe([(0.0, -0.1), (0.2, -0.05), (0.19, 0.3), (0.08, 0.42), (0.1, 0.5), (0.11, 0.62), (0.0, 0.72)], "figure", n=6,
                shade=rng.uniform(0.12, 0.3))
        b.pop()
    return b


def tarpaulin(b: MeshBuilder, y: float, z: float, half_width: float, half_length: float, high: float) -> None:
    """A tilt over three hoops: it sags between them and its skirt is pulled in by the rope."""
    across = [(-1.0, 0.0), (-1.02, 0.3), (-0.98, 0.62), (-0.8, 0.86), (-0.42, 0.97), (0.0, 1.0),
              (0.42, 0.97), (0.8, 0.86), (0.98, 0.62), (1.02, 0.3), (1.0, 0.0)]
    steps = 12
    rows = []
    for i in range(steps + 1):
        slack = abs(math.sin(math.pi * i / steps * 2.0))
        end = 1.0 if 0 < i < steps else 0.97
        rows.append([Vector((px * half_width * end * (1.0 - 0.05 * slack * pz), y - half_length + 2 * half_length * i / steps,
                             z + pz * high * end * (1.0 - 0.085 * slack) - (0.05 * abs(math.sin(i * 2.6)) if pz == 0.0 else 0.0)))
                     for px, pz in across])
    for near, far in zip(rows, rows[1:]):
        for k in range(len(across) - 1):
            b.poly([near[k], near[k + 1], far[k + 1], far[k]], "canvas", 0.95 if k % 2 else 1.0, True)
    b.poly(rows[0][::-1], "canvas", 0.72)
    b.poly(rows[-1], "canvas", 0.8)


def light_truck() -> MeshBuilder:
    """Cab-over one-ton truck with a tarpaulin load, 4.8 m."""
    b = MeshBuilder()
    hl, hw = 2.4, 0.82
    b.push(rot_z(90))
    cab = [(-hl, 0.5), (-hl + 1.45, 0.5), (-hl + 1.45, 1.95), (-hl + 0.42, 1.95), (-hl + 0.02, 1.15)]
    b.prism(cab, -hw, hw, "car_paint")
    b.prism([(-hl + 0.05, 1.18), (-hl + 0.44, 1.9), (-hl + 1.3, 1.9), (-hl + 1.3, 1.18)], -hw - 0.006, hw + 0.006, "glass", 0.9)
    b.pop()
    b.box((0, -hl + 0.02, 1.52), (1.5, 0.04, 0.6), "glass", 0.9)
    b.box((0, 0.75, 0.72), (hw * 2 + 0.06, 3.2, 0.12), "metal_dark")                               # bed
    for side in (-1, 1):
        b.box((side * (hw + 0.02), 0.75, 0.96), (0.04, 3.2, 0.38), "metal_paint", 0.8)
    b.box((0, 2.33, 0.96), (hw * 2 + 0.06, 0.04, 0.38), "metal_paint", 0.8)
    tarpaulin(b, 0.8, 1.13, 0.84, 1.5, 0.86)
    b.box((0, -hl - 0.04, 0.48), (1.66, 0.1, 0.14), "metal_dark")
    for side in (-1, 1):
        b.box((side * 0.58, -hl - 0.01, 0.8), (0.26, 0.04, 0.16), "lamp_dim")
        b.box((side * (hw + 0.1), -hl + 0.5, 1.5), (0.05, 0.1, 0.24), "metal_dark")
    wipers(b, -hl + 0.2, 1.22, hw, 62.0, 0.4)
    seam(b, [(-hl + 0.42, 0.56), (-hl + 0.42, 1.12)], hw + 0.002)
    seam(b, [(-hl + 1.3, 0.56), (-hl + 1.3, 1.16)], hw + 0.002)
    seam(b, [(-hl + 0.42, 0.56), (-hl + 1.3, 0.56)], hw + 0.002)
    for side in (-1, 1):
        b.box((side * (hw + 0.012), -hl + 1.18, 1.05), (0.03, 0.12, 0.024), "chrome")
        for k in range(5):                                                                         # lashing hooks and rope
            y = -0.55 + k * 0.62
            b.tube([(side * (hw + 0.045), y, 1.12), (side * 0.8, y + 0.12, 1.5), (side * 0.5, y + 0.2, 1.94)], 0.008, "rope", n=4)
    b.box((0, -hl - 0.012, 1.02), (1.2, 0.02, 0.1), "metal_dark")
    plates(b, 2, hl + 0.095, hl - 0.06, 0.48, 0.96)
    for sx in (-1, 1):
        wheel(b, sx * (hw - 0.1), -hl + 0.95, 0.31, 0.2)
        wheel(b, sx * (hw - 0.1), hl - 1.0, 0.31, 0.2)
    return b


def van() -> MeshBuilder:
    """One-box van, 4.4 m."""
    b = MeshBuilder()
    hl, hw = 2.2, 0.84
    b.push(rot_z(90))
    body = [(-hl, 0.4), (hl, 0.4), (hl, 1.85), (hl - 0.1, 1.93), (-hl + 0.75, 1.93), (-hl + 0.05, 1.12)]
    b.prism(body, -hw, hw, "car_paint")
    b.prism([(-hl + 0.12, 1.16), (-hl + 0.78, 1.84), (hl - 0.3, 1.84), (hl - 0.3, 1.16)], -hw - 0.006, hw + 0.006, "glass", 0.9)
    for xa in (-hl + 1.5, 0.2, 1.3):
        b.prism([(xa, 1.14), (xa + 0.09, 1.14), (xa + 0.09, 1.86), (xa, 1.86)], -hw - 0.01, hw + 0.01, "car_paint", 0.85)
    b.pop()
    b.push(move(0, -hl + 0.38, 1.5) @ rot_x(-43))
    b.box((0, 0, 0), (1.5, 0.02, 0.9), "glass", 0.9)
    b.pop()
    b.box((0, -hl - 0.04, 0.45), (1.7, 0.1, 0.14), "chrome", 0.8)
    b.box((0, hl + 0.04, 0.45), (1.7, 0.1, 0.14), "chrome", 0.8)
    for side in (-1, 1):
        b.box((side * 0.6, -hl - 0.01, 0.78), (0.28, 0.04, 0.17), "lamp_dim")
        b.box((side * 0.66, hl + 0.01, 0.9), (0.2, 0.03, 0.3), "lamp_dim", 0.5)
    wipers(b, -hl + 0.24, 1.2, hw, 47.0, 0.42)
    seam(b, [(-hl + 0.62, 0.5), (-hl + 0.62, 1.12)], hw + 0.002)
    seam(b, [(-hl + 1.52, 0.5), (-hl + 1.52, 1.12)], hw + 0.002)
    seam(b, [(0.26, 0.5), (0.26, 1.12)], hw + 0.002)
    seam(b, [(0.0, 0.98), (hl - 0.2, 0.98)], hw + 0.002, 0.02)
    for side in (-1, 1):
        b.box((side * (hw + 0.012), -hl + 1.38, 0.98), (0.03, 0.12, 0.024), "chrome")
        b.box((side * (hw + 0.07), -hl + 0.6, 1.3), (0.12, 0.05, 0.2), "metal_dark")
    b.box((0, -hl - 0.012, 0.78), (0.86, 0.02, 0.14), "metal_dark")
    plates(b, 1, hl + 0.095, hl + 0.095, 0.45, 0.45)
    b.warp(pressed_steel(hl, 1.14, 1.93, 0.13, 0.05))
    for sx in (-1, 1):
        wheel(b, sx * (hw - 0.1), -hl + 0.85, 0.3, 0.19)
        wheel(b, sx * (hw - 0.1), hl - 0.95, 0.3, 0.19)
    return b


def tram() -> MeshBuilder:
    """A stopped two-bogie tram, 14 m: the west limit of the walkable street."""
    rng = random.Random(9)
    b = MeshBuilder()
    hl, hw = 7.0, 1.2
    b.box((0, 0, 0.95), (hw * 2, hl * 2, 1.1), "car_paint", 0.9)
    b.box((0, 0, 0.38), (hw * 2 - 0.2, hl * 2 - 0.6, 0.2), "metal_dark")
    b.box((0, 0, 2.05), (hw * 2 - 0.06, hl * 2 - 0.06, 1.1), "glass", 0.85)
    b.box((0, 0, 2.72), (hw * 2, hl * 2, 0.26), "car_paint", 0.85)
    b.box((0, 0, 2.92), (hw * 2 - 0.5, hl * 2 - 1.2, 0.14), "car_paint", 0.75)
    for i in range(12):
        y = -hl + 0.6 + i * (hl * 2 - 1.2) / 11
        for side in (-1, 1):
            b.box((side * hw, y, 2.05), (0.05, 0.11, 1.1), "car_paint", 0.85)
    for side in (-1, 1):
        b.box((side * hw, 0, 1.52), (0.03, hl * 2, 0.07), "chrome", 0.7)
        for y in (-hl + 1.3, hl - 1.3):
            b.box((side * (hw + 0.004), y, 1.45), (0.03, 1.0, 2.1), "metal_dark", 0.8)
    for end in (-1, 1):
        b.box((0, end * (hl + 0.02), 2.62), (1.2, 0.04, 0.22), "sign_dark")
        b.push(rot_z(0 if end < 0 else 180))
        b.picture("small:전차", -0.56, 0.56, 2.52, 2.72, -hl - 0.043, "print_lit")
        b.pop()
        b.push(move(0, end * (hl + 0.02), 1.15) @ rot_x(90))
        b.cyl((0, 0, -0.03), (0, 0, 0.03), 0.14, "lamp_dim", n=10)
        b.pop()
        b.box((0, end * (hl + 0.1), 0.5), (1.8, 0.2, 0.18), "metal_dark")
    for y in (-hl + 2.4, hl - 2.4):
        b.box((0, y, 0.3), (1.9, 2.0, 0.3), "metal_dark", 0.7)
        for dy in (-0.65, 0.65):
            for side in (-1, 1):
                b.push(move(side * 0.72, y + dy, 0.33) @ rot_y(90))
                b.cyl((0, 0, -0.05), (0, 0, 0.05), 0.33, "metal_dark", n=12, shade=0.6)
                b.pop()
    for side in (-1, 1):
        b.box((side * (hw + 0.004), 0, 1.2), (0.02, hl * 2 - 0.4, 0.1), "sign_light", 0.9)               # the lining
        for z in (0.55, 0.9, 1.34):
            b.box((side * (hw + 0.004), 0, z), (0.02, hl * 2 - 0.2, 0.018), "car_paint", 0.65)
    b.warp(pressed_steel(hl, 1.5, 2.95, 0.06, 0.12, 0.02))
    # Pantograph, raised to the overhead wire.
    b.box((0, 0.4, 3.05), (1.0, 1.4, 0.1), "metal_dark")
    b.tube([(-0.4, 0.9, 3.1), (-0.4, -0.2, 4.0), (-0.4, 0.5, 4.95)], 0.025, "metal_dark", n=4)
    b.tube([(0.4, 0.9, 3.1), (0.4, -0.2, 4.0), (0.4, 0.5, 4.95)], 0.025, "metal_dark", n=4)
    b.box((0, 0.5, 4.97), (1.5, 0.08, 0.04), "metal_dark")
    for i in range(9):
        y = -hl + 1.4 + i * 1.4 + rng.uniform(-0.2, 0.2)
        side = rng.choice((-1, 1))
        b.push(move(side * (hw - 0.34), y, 1.5))
        b.lathe([(0.0, -0.1), (0.2, -0.05), (0.19, 0.3), (0.08, 0.42), (0.1, 0.5), (0.11, 0.62), (0.0, 0.72)], "figure", n=6,
                shade=rng.uniform(0.12, 0.3))
        b.pop()
    return b


def bicycle() -> MeshBuilder:
    b = MeshBuilder()
    for y in (-0.52, 0.52):
        ring = [(0.0, y + math.cos(i * math.tau / 14) * 0.33, 0.34 + math.sin(i * math.tau / 14) * 0.33) for i in range(15)]
        b.tube(ring, 0.018, "rubber", n=4)
        for i in range(0, 14, 2):
            b.cyl((0, y, 0.34), ring[i], 0.003, "chrome", n=3, caps=False)
    frame = [((0, -0.52, 0.34), (0, -0.4, 0.95)), ((0, -0.4, 0.95), (0, 0.18, 0.9)), ((0, 0.18, 0.9), (0, 0.52, 0.34)),
             ((0, -0.4, 0.95), (0, 0.02, 0.32)), ((0, 0.02, 0.32), (0, 0.52, 0.34)), ((0, 0.18, 0.9), (0, 0.02, 0.32)),
             ((0, 0.18, 0.9), (0, 0.24, 1.0))]
    for a, c in frame:
        b.cyl(a, c, 0.016, "metal_paint", n=5, caps=False)
    b.box((0, 0.26, 1.02), (0.14, 0.26, 0.05), "rubber")
    b.cyl((-0.26, -0.42, 1.02), (0.26, -0.42, 1.02), 0.012, "chrome", n=5)
    b.box((0, 0.62, 0.72), (0.34, 0.36, 0.03), "metal_dark")
    b.cyl((0.12, 0.1, 0.0), (0.02, 0.05, 0.32), 0.008, "metal_dark", n=4)
    return b


def crane() -> MeshBuilder:
    """Distant tower crane silhouette, 70 m (the stopped building boom on the skyline)."""
    b = MeshBuilder()
    b.box((0, 0, 30), (1.8, 1.8, 60), "metal_dark")
    b.box((14, 0, 61), (46, 1.2, 1.4), "metal_dark")
    b.box((-9, 0, 61), (14, 1.2, 1.4), "metal_dark")
    b.box((-13, 0, 59.4), (4, 2.2, 2.4), "concrete_dark")
    b.box((0, 0, 65), (1.0, 1.0, 8), "metal_dark")
    b.poly([(0, 0, 69), (36, 0, 61.7), (36, 0, 61.5), (0, 0, 68.6)], "metal_dark")
    b.poly([(0, 0, 68.6), (36, 0, 61.5), (36, 0, 61.7), (0, 0, 69)], "metal_dark")
    b.poly([(0, 0, 69), (0, 0, 68.6), (-15, 0, 61.5), (-15, 0, 61.7)], "metal_dark")
    b.poly([(-15, 0, 61.7), (-15, 0, 61.5), (0, 0, 68.6), (0, 0, 69)], "metal_dark")
    b.box((24, 0, 48), (0.12, 0.12, 25), "metal_dark")
    return b


# ------------------------------------------------------------------------------------------ main

def main() -> None:
    parts = {"--buildings": build_buildings, "--street": build_street, "--vehicles": build_vehicles}
    wanted = [part for word, part in parts.items() if word in sys.argv]
    if wanted:
        for part in wanted:
            part()
        return
    build_buildings()
    build_street()
    build_vehicles()


def build_buildings() -> None:
    reset_scene()
    buildings = [
        ("bld_a", building(14.0, 3, 12.0, "tile", 101)),
        ("bld_b", building(18.0, 4, 13.0, "plaster", 102, rooftop="billboard")),
        ("bld_c", building(10.0, 2, 11.0, "brick", 103)),
        ("bld_d", building(22.0, 6, 14.0, "concrete", 104)),
        ("bld_e", building(12.0, 5, 12.0, "tile", 105, rooftop="billboard")),
        ("bld_f", building(16.0, 3, 12.0, "brick", 106)),
        ("bld_g", building(8.0, 4, 11.0, "plaster", 107)),
        ("bld_h", building(20.0, 8, 15.0, "tile", 108, rooftop="none")),
        ("bld_i", building(12.0, 3, 12.0, "plaster", 110, rooftop="billboard")),
        ("bld_j", building(16.0, 5, 12.0, "concrete", 111)),
        ("bld_k", building(9.0, 2, 11.0, "tile", 112)),
        ("bld_l", building(14.0, 4, 12.0, "brick", 113)),
        ("bld_m", building(10.0, 3, 11.0, "tile", 114)),
        ("bld_n", building(18.0, 2, 12.0, "plaster", 115, rooftop="billboard")),
        ("bld_station", station()),
        ("bureau_portal", bureau_portal()),
        ("bureau_portal_col", bureau_portal_collision()),
    ]
    objects = [mb.to_object(name) for name, mb in buildings]
    for name, mb in buildings:
        plain = mb.coarse()
        if name.startswith("bld_"):
            objects.append(plain.to_object(name + "_lod1"))
        print(f"  {name}: {mb.triangle_count()} tris, {plain.triangle_count()} from afar")
    export_glb(os.path.join(OUT, "buildings.glb"), objects)


def build_street() -> None:
    reset_scene()
    street = [
        ("lamppost", lamppost()), ("traffic_light", traffic_light()), ("utility_pole", utility_pole()),
        ("wire_span", wire_span()), ("bus_stop", bus_stop()), ("phone_booth", phone_booth()), ("post_box", post_box()),
        ("trash_bin", trash_bin()), ("street_tree", street_tree()), ("guard_rail", guard_rail()),
        ("leaf_litter_a", leaf_litter(21)), ("leaf_litter_b", leaf_litter(22)), ("hoarding", hoarding()),
        ("barricade", barricade()), ("road_cone", road_cone()), ("kiosk", kiosk()), ("manhole", manhole()),
        ("pigeon_a", pigeon(0)), ("pigeon_b", pigeon(1)), ("pigeon_c", pigeon(2)), ("splash_crown", splash_crown()),
        ("port_fitting", port_fitting()), ("crane", crane()), ("bicycle", bicycle()),
    ]
    objects = [mb.to_object(name) for name, mb in street]
    for name, mb in street:
        print(f"  {name}: {mb.triangle_count()} tris")
    export_glb(os.path.join(OUT, "street.glb"), objects)


def build_vehicles() -> None:
    reset_scene()
    vehicles = [
        ("sedan", sedan()), ("taxi", sedan(taxi=True)), ("hatchback", sedan(hatch=True)), ("city_bus", city_bus()),
        ("light_truck", light_truck()), ("van", van()), ("tram", tram()),
    ]
    objects = []
    for name, mb in vehicles:
        obj = mb.to_object(name)
        soften(obj, 0.03 if name in ("city_bus", "tram") else 0.022, (0.22, 0.15))
        objects.append(obj)
        objects.append(decimated_copy(obj, name + "_lod1", 0.22))
        print(f"  {name}: {sum(len(p.vertices) - 2 for p in obj.data.polygons)} tris")
    export_glb(os.path.join(OUT, "vehicles.glb"), objects)


main()
