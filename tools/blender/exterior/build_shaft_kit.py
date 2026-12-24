"""Builds the shaft kit: the structure, plant and bridges of the vertical shaft under the Bureau.

    blender -b --factory-startup --python tools/blender/exterior/build_shaft_kit.py

Output: game/stages/exterior/kit/shaft/{structure,plant,bridges}.glb
Wall pieces have their origin on the wall plane and reach towards -Y (Godot +Z, into the void).
The bridge runs along X with the top of its deck at z = 0. `<name>_col` meshes become static
collision on import; `<name>_lod1` meshes are the far versions.
"""

from __future__ import annotations

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from common import MeshBuilder, decimated_copy, export_glb, move, reset_scene, rot_x, rot_y, rot_z  # noqa: E402

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
OUT = os.path.join(REPO, "game", "stages", "exterior", "kit", "shaft")

MODULE = 5.0  # Width of one wall bay.
LEVEL = 36.0  # Height of one level: eight floors of 4.5 m.
BRIDGE_LENGTH = 40.0
BRIDGE_WIDTH = 2.6
RAIL_HEIGHT = 1.25
LANDING_DEPTH = 3.0
LANDING_WIDTH = 9.0


def rail(b: MeshBuilder, x0: float, x1: float, y: float, z: float, posts: int, height: float = 1.1) -> None:
    """A handrail along X: posts, top rail, knee rail and a toe board."""
    for k in range(posts + 1):
        x = x0 + (x1 - x0) * k / posts
        b.box((x, y, z + height / 2), (0.05, 0.05, height), "metal_paint", 0.85)
    b.box(((x0 + x1) / 2, y, z + height), (x1 - x0, 0.07, 0.06), "metal_paint")
    b.box(((x0 + x1) / 2, y, z + height * 0.52), (x1 - x0, 0.035, 0.035), "metal_paint", 0.9)
    b.box(((x0 + x1) / 2, y, z + 0.07), (x1 - x0, 0.02, 0.14), "metal_dark")


def ring_beam() -> MeshBuilder:
    """One bay of the ring that marks a level: a concrete beam, a catwalk on it and its railing."""
    b = MeshBuilder()
    h = MODULE / 2
    b.box((0, -0.8, -0.6), (MODULE, 1.6, 1.2), "concrete", 0.95)
    b.box((0, -1.64, -0.25), (MODULE, 0.08, 0.5), "concrete_dark")
    b.box((0, -0.95, 0.03), (MODULE, 1.5, 0.06), "grating")
    rail(b, -h, h, -1.66, 0.06, 4)
    # Brackets under the beam and a conduit along its face.
    for x in (-1.25, 1.25):
        b.prism([(-1.6, -1.2), (0.0, -2.3), (0.0, -1.2)], x - 0.1, x + 0.1, "concrete_dark")
    b.cyl((-h, -1.72, -0.75), (h, -1.72, -0.75), 0.05, "pipe", n=5, caps=False)
    b.cyl((-h, -1.72, -0.95), (h, -1.72, -0.95), 0.035, "pipe", n=5, caps=False, shade=0.8)
    return b


def floor_ledge() -> MeshBuilder:
    """One bay of the thin ledge between two floors, with its drip edge."""
    b = MeshBuilder()
    b.box((0, -0.2, -0.2), (MODULE, 0.4, 0.4), "concrete", 0.9)
    b.box((0, -0.43, -0.08), (MODULE, 0.06, 0.16), "concrete_dark")
    return b


def pier(corner: bool = False) -> MeshBuilder:
    """A pilaster one level tall. The corner version wraps the corner of the shaft."""
    b = MeshBuilder()
    width, depth = (2.6, 2.6) if corner else (1.3, 1.0)
    b.box((0, -depth / 2, LEVEL / 2), (width, depth, LEVEL), "concrete", 1.0, skip="zZ")
    # Formwork joints every 4.5 m and a chamfer strip.
    for k in range(8):
        z = k * 4.5
        b.box((0, -depth / 2, z + 0.04), (width + 0.06, depth + 0.06, 0.08), "concrete_dark")
    b.box((0, -depth - 0.03, LEVEL / 2), (width * 0.28, 0.06, LEVEL), "concrete_dark", 0.9, skip="zZ")
    return b


def pipe_bundle(seed: int) -> MeshBuilder:
    """One level of risers: pipes of several sizes, flanges, wall brackets and one duct."""
    rng = random.Random(seed)
    b = MeshBuilder()
    x = -1.3
    while x < 1.2:
        r = rng.choice((0.09, 0.14, 0.2, 0.28))
        cx = x + r
        y = -0.35 - r
        b.cyl((cx, y, 0), (cx, y, LEVEL), r, "pipe", n=8, caps=False, shade=rng.uniform(0.75, 1.1))
        for k in range(6):
            z = 3.0 + k * 6.0 + rng.uniform(-0.6, 0.6)
            b.cyl((cx, y, z - 0.05), (cx, y, z + 0.05), r + 0.05, "metal_dark", n=8)
        x += r * 2 + rng.uniform(0.08, 0.2)
    b.box((1.75, -0.55, LEVEL / 2), (0.7, 0.7, LEVEL), "metal_paint", 0.8, skip="zZ")
    for k in range(9):
        z = k * 4.5 + 2.2
        b.box((0.2, -0.16, z), (3.6, 0.32, 0.1), "metal_dark")
        b.box((1.75, -0.55, z + 1.0), (0.78, 0.78, 0.06), "metal_dark")
    return b


def cable_tray() -> MeshBuilder:
    """One bay of cable tray hung under a ring beam, with its sagging cables."""
    b = MeshBuilder()
    h = MODULE / 2
    b.box((0, -0.45, 0), (MODULE, 0.5, 0.03), "grating")
    for y in (-0.2, -0.7):
        b.box((0, y, 0.05), (MODULE, 0.02, 0.1), "metal_dark")
    for x in (-1.6, 0.0, 1.6):
        b.box((x, -0.45, 0.5), (0.03, 0.03, 1.0), "metal_dark")
    for k, y in enumerate((-0.3, -0.42, -0.55, -0.63)):
        sag = 0.02 + 0.015 * k
        pts = [(-h, y, 0.06), (-h / 2, y, 0.06 + sag), (0, y, 0.06), (h / 2, y, 0.06 + sag), (h, y, 0.06)]
        b.tube(pts, 0.022 + 0.006 * (k % 2), "rubber", n=4)
    return b


def lift_mast() -> MeshBuilder:
    """One level of freight lift guide: two rails, ties and bracing."""
    b = MeshBuilder()
    for x in (-2.2, 2.2):
        b.box((x, -0.5, LEVEL / 2), (0.22, 0.3, LEVEL), "metal_paint", 0.8, skip="zZ")
        b.box((x, -2.9, LEVEL / 2), (0.14, 0.14, LEVEL), "metal_paint", 0.7, skip="zZ")
    for k in range(12):
        z = k * 3.0 + 1.5
        b.box((0, -0.5, z), (4.4, 0.12, 0.12), "metal_dark")
        for x in (-2.2, 2.2):
            b.box((x, -1.7, z), (0.1, 2.4, 0.1), "metal_dark")
        side = 1 if k % 2 == 0 else -1
        b.cyl((-2.2 * side, -0.5, z), (2.2 * side, -0.5, z + 3.0), 0.04, "metal_dark", n=4, caps=False)
    # The two hoist cables and the counterweight guides at the back.
    for x in (-0.25, 0.25):
        b.cyl((x, -1.7, 0), (x, -1.7, LEVEL), 0.025, "rubber", n=4, caps=False)
    for x in (-3.1, -2.6):
        b.box((x, -0.35, LEVEL / 2), (0.08, 0.08, LEVEL), "metal_dark", skip="zZ")
    return b


def lift_car() -> MeshBuilder:
    """An open freight cage: platform, mesh sides, a head beam and a lamp."""
    b = MeshBuilder()
    b.box((0, -1.7, 0.1), (4.0, 2.3, 0.2), "metal_paint", 0.7)
    for x in (-1.95, 1.95):
        for y in (-0.6, -2.8):
            b.box((x, y, 1.9), (0.1, 0.1, 3.4), "metal_paint", 0.8)
    b.box((0, -1.7, 3.65), (4.0, 2.3, 0.12), "metal_paint", 0.75)
    b.box((0, -1.7, 3.95), (0.5, 0.5, 0.5), "metal_dark")
    for x in (-1.97, 1.97):
        b.box((x, -1.7, 1.2), (0.03, 2.2, 2.0), "grating")
    b.box((0, -0.58, 1.2), (3.9, 0.03, 2.0), "grating")
    # Hazard stripes on the sill and a crate left on the platform.
    for k in range(8):
        b.box((-1.75 + k * 0.5, -2.86, 0.1), (0.25, 0.03, 0.2), "numeral" if k % 2 == 0 else "metal_dark")
    b.box((-0.9, -1.5, 0.65), (1.2, 1.0, 0.9), "wood", 0.8)
    b.box((0.8, -1.9, 0.5), (0.8, 0.8, 0.6), "wood", 0.65)
    b.box((1.7, -2.75, 3.45), (0.24, 0.12, 0.14), "lamp")
    return b


def lift_counterweight() -> MeshBuilder:
    """The counterweight: a frame full of iron slabs, travelling behind the car."""
    b = MeshBuilder()
    b.box((-2.85, -0.35, 1.6), (0.7, 0.5, 3.2), "metal_dark", 1.2)
    for k in range(8):
        b.box((-2.85, -0.35, 0.2 + k * 0.4), (0.76, 0.56, 0.04), "metal_paint", 0.6)
    b.cyl((-2.85, -0.62, 3.4), (-2.85, -0.08, 3.4), 0.24, "metal_paint", n=10)
    b.box((-2.85, -0.63, 1.6), (0.3, 0.02, 0.6), "numeral")
    return b


def truss_side(b: MeshBuilder, length: float, y: float, top: float, bottom: float, bays: int) -> None:
    """A Warren truss in the XZ plane at depth `y`."""
    b.box((0, y, top), (length, 0.14, 0.14), "metal_paint", 0.8)
    b.box((0, y, bottom), (length, 0.16, 0.16), "metal_paint", 0.7)
    step = length / bays
    for k in range(bays):
        x0 = -length / 2 + k * step
        up = k % 2 == 0
        b.cyl((x0, y, bottom if up else top), (x0 + step, y, top if up else bottom), 0.05, "metal_dark", n=4, caps=False)
        b.box((x0, y, (top + bottom) / 2), (0.08, 0.08, top - bottom), "metal_dark")


def bridge() -> MeshBuilder:
    """The walkable bridge: stringers, railings with mesh infill, lamps, a truss underneath."""
    b = MeshBuilder()
    length, half = BRIDGE_LENGTH, BRIDGE_WIDTH / 2
    # The deck itself is an open grating drawn by the scene (exterior_grating.gdshader).
    for y in (-half, 0.0, half):
        b.box((0, y, -0.14), (length, 0.16 if y else 0.1, 0.2), "metal_paint", 0.8)
    for y in (-half, half):
        rail(b, -length / 2, length / 2, y, 0.0, 32, RAIL_HEIGHT)
        # Mesh infill between the toe board and the knee rail, and rods above it.
        b.box((0, y, 0.4), (length, 0.012, 0.52), "grating", 0.8)
        for k in range(160):
            x = -length / 2 + (k + 0.5) * length / 160
            b.box((x, y, 0.95), (0.014, 0.014, 0.6), "metal_paint", 0.9)
        truss_side(b, length, y, -0.3, -3.0, 16)
    for k in range(17):
        x = -length / 2 + k * length / 16
        b.box((x, 0, -0.18), (0.12, BRIDGE_WIDTH, 0.12), "metal_dark")
        b.box((x, 0, -3.0), (0.1, BRIDGE_WIDTH, 0.1), "metal_dark")
        if k < 16:
            b.cyl((x, -half, -3.0), (x + length / 16, half, -3.0), 0.035, "metal_dark", n=4, caps=False)
    # Lamp posts on alternating sides and a cable duct under one rail.
    for k in range(5):
        x = -16.0 + k * 8.0
        y = half if k % 2 == 0 else -half
        b.box((x, y, 1.7), (0.07, 0.07, 3.4), "metal_paint", 0.8)
        b.box((x, y * 0.72, 3.38), (0.1, abs(y) * 0.6, 0.06), "metal_paint", 0.8)
        b.box((x, y * 0.5, 3.3), (0.5, 0.16, 0.08), "lamp")
        b.box((x, y * 0.5, 3.36), (0.6, 0.24, 0.05), "metal_dark")
    b.cyl((-length / 2, half + 0.14, -0.1), (length / 2, half + 0.14, -0.1), 0.07, "pipe", n=6, caps=False)
    b.cyl((-length / 2, -half - 0.12, -0.14), (length / 2, -half - 0.12, -0.14), 0.04, "rubber", n=5, caps=False)
    return b


def bridge_collision() -> MeshBuilder:
    b = MeshBuilder()
    half = BRIDGE_WIDTH / 2
    b.box((0, 0, -0.15), (BRIDGE_LENGTH, BRIDGE_WIDTH + 0.2, 0.3), "concrete")
    for y in (-half, half):
        b.box((0, y, RAIL_HEIGHT / 2), (BRIDGE_LENGTH, 0.1, RAIL_HEIGHT), "concrete")
    return b


def service_bridge(length: float = 46.0) -> MeshBuilder:
    """A light span seen from afar on other levels: deck, rails and a truss, no small parts."""
    b = MeshBuilder()
    b.box((0, 0, -0.04), (length, 1.8, 0.08), "grating")
    for y in (-0.9, 0.9):
        b.box((0, y, 1.1), (length, 0.07, 0.07), "metal_paint")
        b.box((0, y, 0.55), (length, 0.04, 0.04), "metal_paint", 0.9)
        for k in range(24):
            x = -length / 2 + k * length / 23
            b.box((x, y, 0.55), (0.05, 0.05, 1.1), "metal_paint", 0.85)
        truss_side(b, length, y, -0.2, -2.2, 14)
    for k in range(4):
        x = -15.0 + k * 10.0
        b.box((x, 0.9, 2.4), (0.3, 0.14, 0.08), "lamp_dim")
        b.box((x, 0.9, 1.75), (0.05, 0.05, 1.3), "metal_paint")
    return b


def duct_span(length: float = 46.0) -> MeshBuilder:
    """A ventilation duct across the shaft, hung from a pipe rack."""
    b = MeshBuilder()
    b.box((0, 0, 0), (length, 1.6, 1.2), "metal_paint", 0.75, skip="xX")
    for k in range(int(length / 2.3)):
        x = -length / 2 + 1.0 + k * 2.3
        b.box((x, 0, 0), (0.08, 1.68, 1.28), "metal_dark")
    for y in (-1.2, 1.25, 1.6):
        b.cyl((-length / 2, y, 0.3), (length / 2, y, 0.3), 0.16 if y < 0 else 0.1, "pipe", n=6, caps=False)
    truss_side(b, length, -1.5, 1.0, -0.9, 12)
    truss_side(b, length, 1.9, 1.0, -0.9, 12)
    return b


def landing() -> MeshBuilder:
    """Where the bridge meets the wall: a platform, its railing, a steel door and a lamp."""
    b = MeshBuilder()
    w, d = LANDING_WIDTH, LANDING_DEPTH
    b.box((0, -d / 2, -0.25), (w, d, 0.5), "concrete", 0.95)
    b.box((0, -d / 2, 0.02), (w - 0.2, d - 0.1, 0.04), "grating")
    for x in (-w / 2 + 0.6, w / 2 - 0.6):
        b.prism([(-d, -0.5), (0.0, -2.6), (0.0, -0.5)], x - 0.15, x + 0.15, "concrete_dark")
    gap = BRIDGE_WIDTH / 2 + 0.05
    rail(b, -w / 2, -gap, -d + 0.05, 0.04, 3, RAIL_HEIGHT)
    rail(b, gap, w / 2, -d + 0.05, 0.04, 3, RAIL_HEIGHT)
    for x in (-w / 2 + 0.05, w / 2 - 0.05):
        b.push(move(x, -d / 2, 0.04) @ rot_z(90))
        rail(b, -d / 2, d / 2, 0, 0, 3, RAIL_HEIGHT)
        b.pop()
    # The door: a concrete frame standing proud of the wall, two steel leaves, a number plate.
    b.box((0, -0.2, 1.55), (3.2, 0.4, 3.1), "concrete", 1.05)
    b.box((0, -0.42, 1.25), (2.2, 0.06, 2.5), "metal_paint", 0.7)
    b.box((0, -0.46, 1.25), (0.03, 0.03, 2.5), "metal_dark")
    for x in (-0.55, 0.55):
        b.box((x, -0.46, 1.7), (0.5, 0.02, 0.4), "glass")
        b.box((x * 0.3, -0.47, 1.1), (0.04, 0.05, 0.3), "chrome")
    b.box((0, -0.5, 2.78), (1.5, 0.1, 0.16), "lamp")
    b.box((0, -0.48, 2.9), (1.7, 0.2, 0.08), "metal_dark")
    b.push(move(2.35, -0.03, 1.9))
    b.box((0, 0, 0), (1.1, 0.05, 0.7), "sign_dark")
    b.push(move(0, -0.035, 0.12))
    b.text("연결교", 0.24, "sign_light")
    b.pop()
    b.push(move(0, -0.035, -0.17))
    b.text("B4 · 4 → 9", 0.16, "sign_light")
    b.pop()
    b.pop()
    return b


def landing_collision() -> MeshBuilder:
    b = MeshBuilder()
    w, d = LANDING_WIDTH, LANDING_DEPTH
    gap = BRIDGE_WIDTH / 2
    b.box((0, -d / 2, -0.25), (w, d, 0.5), "concrete")
    b.box((0, -0.2, 1.6), (3.2, 0.5, 3.2), "concrete")
    for x0, x1 in ((-w / 2, -gap), (gap, w / 2)):
        b.box(((x0 + x1) / 2, -d + 0.05, RAIL_HEIGHT / 2), (x1 - x0, 0.1, RAIL_HEIGHT), "concrete")
    for x in (-w / 2 + 0.05, w / 2 - 0.05):
        b.box((x, -d / 2, RAIL_HEIGHT / 2), (0.1, d, RAIL_HEIGHT), "concrete")
    return b


def numeral(level: int) -> MeshBuilder:
    """The level mark: a huge stencilled B-number, a rule, and the floor range in small type."""
    b = MeshBuilder()
    b.push(move(0, -0.03, 0))
    width = b.text(f"B{level}", 9.0, "numeral_paint", spacing=1.08)
    b.pop()
    # Stencil bridges: bars of wall colour across the strokes.
    for x in (-width * 0.27, width * 0.23):
        b.box((x, -0.035, 0), (0.22, 0.012, 9.6), "concrete", 0.95, skip="Y")
    b.box((0, -0.035, 0.4), (width + 0.4, 0.012, 0.2), "concrete", 0.95, skip="Y")
    b.box((0, -0.03, -5.6), (width + 2.0, 0.01, 0.28), "numeral_paint", skip="Y")
    b.push(move(0, -0.03, -6.6))
    first = (level - 1) * 8 + 1
    b.text(f"지하 {first}–{first + 7} 층", 0.95, "numeral_paint", spacing=1.1)
    b.pop()
    return b


def signal_lamp() -> MeshBuilder:
    """A caged beacon on a wall bracket."""
    b = MeshBuilder()
    b.box((0, -0.25, 0), (0.12, 0.5, 0.08), "metal_dark")
    b.cyl((0, -0.5, 0.0), (0, -0.5, 0.1), 0.16, "metal_dark", n=8)
    b.cyl((0, -0.5, 0.1), (0, -0.5, 0.34), 0.12, "lamp", n=8, r1=0.09)
    for k in range(4):
        a = k * math.pi / 2
        b.box((0.14 * math.cos(a), -0.5 + 0.14 * math.sin(a), 0.24), (0.015, 0.015, 0.3), "metal_dark")
    return b


def roof_cap(size_x: float = 60.0, size_y: float = 46.0) -> MeshBuilder:
    """The lid of the shaft: deep concrete coffers with glazed slots between them. Origin at the centre."""
    b = MeshBuilder()
    beams_x, beams_y = 7, 5
    for k in range(beams_x + 1):
        x = -size_x / 2 + k * size_x / beams_x
        b.box((x, 0, 2.0), (1.6, size_y, 4.0), "concrete", 0.8)
    for k in range(beams_y + 1):
        y = -size_y / 2 + k * size_y / beams_y
        b.box((0, y, 2.6), (size_x, 1.2, 2.8), "concrete", 0.7)
    for i in range(beams_x):
        for j in range(beams_y):
            x = -size_x / 2 + (i + 0.5) * size_x / beams_x
            y = -size_y / 2 + (j + 0.5) * size_y / beams_y
            lit = (i * 3 + j * 5) % 7 in (0, 3)
            b.box((x, y, 3.9), (size_x / beams_x, size_y / beams_y, 0.1), "lamp" if lit else "concrete_dark", skip="Z")
    return b


def intake() -> MeshBuilder:
    """A reservoir main: a great pipe that leaves the wall, turns down and enters the reservoir."""
    b = MeshBuilder()
    r = 1.5
    pts = [(0, 0.5, 0), (0, -4.0, 0), (0, -6.2, -0.9), (0, -7.4, -3.2), (0, -7.6, -30.0)]
    for a, c in zip(pts, pts[1:]):
        b.cyl(a, c, r, "pipe", n=12, caps=False, shade=0.8)
    for z in (-8.0, -16.0, -24.0):
        b.cyl((0, -7.6, z - 0.15), (0, -7.6, z + 0.15), r + 0.25, "metal_dark", n=12)
    b.cyl((0, -3.9, 0), (0, -4.2, 0), r + 0.25, "metal_dark", n=12)
    b.box((0, -3.8, -3.0), (0.4, 0.4, 3.0), "metal_dark")
    b.box((0, -1.9, -4.6), (0.3, 4.0, 0.3), "metal_dark")
    return b


def build(name: str, pieces: list[tuple[str, MeshBuilder]], lods: tuple[str, ...] = ()) -> None:
    reset_scene()
    objects = []
    for piece, mb in pieces:
        obj = mb.to_object(piece)
        objects.append(obj)
        print(f"  {piece}: {mb.triangle_count()} tris")
        if piece in lods:
            objects.append(decimated_copy(obj, piece + "_lod1", 0.25))
    export_glb(os.path.join(OUT, name + ".glb"), objects)


def main() -> None:
    structure = [
        ("ring_beam", ring_beam()), ("floor_ledge", floor_ledge()), ("pier", pier()),
        ("corner_pier", pier(corner=True)), ("roof_cap", roof_cap()),
    ]
    structure += [(f"numeral_b{level}", numeral(level)) for level in range(1, 9)]
    build("structure", structure)
    build("plant", [
        ("pipe_bundle_a", pipe_bundle(11)), ("pipe_bundle_b", pipe_bundle(23)), ("cable_tray", cable_tray()),
        ("lift_mast", lift_mast()), ("lift_car", lift_car()), ("lift_counterweight", lift_counterweight()),
        ("signal_lamp", signal_lamp()), ("intake", intake()),
    ])
    build("bridges", [
        ("bridge", bridge()), ("bridge_col", bridge_collision()), ("service_bridge", service_bridge()),
        ("duct_span", duct_span()), ("landing", landing()), ("landing_col", landing_collision()),
    ], lods=("bridge",))


main()
