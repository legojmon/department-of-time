"""The street of the title vista: road, platform, shelter, Bureau, clock tower, buildings, wires."""

from __future__ import annotations

import math

import bpy
from mathutils import Matrix, Vector

import plan
from kit import Mesh, Nodes, emitter, finish, new_material, rng, solid

BUREAU_X = 2.0


# ----------------------------------------------------------------------------- ground looks

def wet_ground(name: str, grey: float, dry_rough: float, wet_rough: float, puddles: float,
               scale: float = 1.0) -> bpy.types.Material:
    """Dark wet mineral surface with standing water in its low places."""
    mat, n = new_material(name)
    pos = n.position()
    aggregate = n.add("ShaderNodeTexVoronoi", {"Vector": pos, "Scale": 210.0 * scale}, feature="F1")
    coarse = n.noise(pos, 0.55, 5.0, 0.6)
    patch = n.noise(n.scaled(pos, (1.0, 0.45, 1.0)), 0.42, 6.0, 0.62)
    water = n.ramp(patch, 0.56 - puddles * 0.12, 0.60 - puddles * 0.12)
    tone = n.ramp(coarse, 0.25, 0.75, 0.65, 1.3)
    speck = n.ramp(aggregate.outputs["Distance"], 0.0, 0.6, 1.25, 0.75)
    value = n.math("MULTIPLY", n.math("MULTIPLY", tone, speck), grey)
    value = n.math("MULTIPLY", value, n.ramp(water, 0.0, 1.0, 1.0, 0.45))
    film = n.ramp(n.noise(pos, 7.0, 4.0), 0.35, 0.65, wet_rough, dry_rough)
    rough = n.math("MULTIPLY", film, n.ramp(water, 0.0, 1.0, 1.0, 0.06))
    height = n.math("ADD", n.math("MULTIPLY", aggregate.outputs["Distance"], 0.5),
                    n.math("MULTIPLY", n.noise(pos, 34.0, 6.0), 1.4))
    height = n.math("MULTIPLY", height, n.ramp(water, 0.0, 0.8, 1.0, 0.0))
    relief = n.add("ShaderNodeBump", {"Height": height, "Strength": 0.55, "Distance": 0.004})
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": n.grey(value), "Roughness": rough, "IOR": 1.36})
    n.tree.links.new(relief.outputs[0], bsdf.inputs["Normal"])
    return finish(mat, n, bsdf.outputs[0])


def water_film(name: str) -> bpy.types.Material:
    mat, n = new_material(name)
    ripple = n.add("ShaderNodeBump", {"Height": n.noise(n.position(), 9.0, 2.0), "Strength": 0.05,
                                      "Distance": 0.01})
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": (0.006, 0.006, 0.006, 1.0), "Roughness": 0.03,
                                              "IOR": 1.36})
    n.tree.links.new(ripple.outputs[0], bsdf.inputs["Normal"])
    return finish(mat, n, bsdf.outputs[0])


def stone(name: str) -> bpy.types.Material:
    """Granite setts: every stone its own grey, worn smooth on top and wet."""
    mat, n = new_material(name)
    pos = n.position()
    island = n.add("ShaderNodeNewGeometry").outputs["Random Per Island"]
    grain = n.noise(pos, 260.0, 3.0, 0.7)
    value = n.math("MULTIPLY", n.ramp(island, 0.0, 1.0, 0.030, 0.105), n.ramp(grain, 0.3, 0.7, 0.75, 1.25))
    rough = n.math("ADD", n.ramp(island, 0.0, 1.0, 0.13, 0.24), n.ramp(grain, 0.3, 0.7, 0.0, 0.12))
    height = n.math("ADD", n.math("MULTIPLY", n.noise(pos, 42.0, 4.0), 1.0), n.math("MULTIPLY", grain, 0.18))
    relief = n.add("ShaderNodeBump", {"Height": height, "Strength": 0.5, "Distance": 0.006})
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": n.grey(value), "Roughness": rough, "IOR": 1.42})
    n.tree.links.new(relief.outputs[0], bsdf.inputs["Normal"])
    return finish(mat, n, bsdf.outputs[0])


# --------------------------------------------------------------------------------- ground

def ground() -> None:
    z = plan.ROAD_Z
    asphalt = wet_ground("asphalt", 0.030, 0.42, 0.2, 0.55)
    slabs = wet_ground("slabs", 0.105, 0.5, 0.24, 0.25, 0.7)
    setts = stone("setts")
    film = water_film("film")
    rail_steel = solid("rail_steel", 0.42, 0.16, 1.0, 0.2, 30.0, 0.1, 90.0)
    kerb_stone = solid("kerb_stone", 0.15, 0.3, 0.0, 0.3, 14.0, 0.3, 160.0)

    road = Mesh()
    bed_right = 5.55
    road.add([(bed_right, -3, z), (12.0, -3, z), (12.0, 80, z), (bed_right, 80, z)], [(0, 1, 2, 3)])
    # Beyond the modelled setts the track bed is the same asphalt.
    road.add([(0.1, 52, z), (bed_right, 52, z), (bed_right, 80, z), (0.1, 80, z)], [(0, 1, 2, 3)])
    road.add([(bed_right, -3, z - 0.05), (bed_right, 80, z - 0.05), (bed_right, 80, z), (bed_right, -3, z)], [(0, 1, 2, 3)])
    road.build("Asphalt", [asphalt], smooth=None)

    water = Mesh()
    water.add([(0.1, -1, z - 0.0055), (6.2, -1, z - 0.0055), (6.2, 52, z - 0.0055),
               (0.1, 52, z - 0.0055)], [(0, 1, 2, 3)])
    water.build("Film", [film], smooth=None)

    # Setts: courses across the track bed, broken by the rails.
    random = rng(1647)
    bed = Mesh()
    rails_x = [t + s * plan.GAUGE * 0.5 for t in plan.TRACKS for s in (-1.0, 1.0)]
    y = 1.6
    row = 0
    while y < 52.0:
        depth = random.uniform(0.098, 0.118)
        x = plan.KERB_X + 0.02 - random.uniform(0.0, 0.16)
        while x < bed_right:
            width = random.uniform(0.15, 0.215)
            x0, x1 = max(x, plan.KERB_X + 0.005), min(x + width, bed_right)
            for rail in rails_x:  # Stones are cut where a rail runs through the course.
                if x0 < rail + 0.075 and x1 > rail - 0.055:
                    if rail - x0 > x1 - rail:
                        x1 = rail - 0.055
                    else:
                        x0 = rail + 0.075
            if x1 - x0 > 0.035:
                _sett(bed, random, x0 + 0.006, x1 - 0.006, y + 0.006, y + depth - 0.006, z)
            x += width
        y += depth
        row += 1
    bed.build("Setts", [setts], smooth=60.0)

    rails = Mesh()
    for rail in rails_x:
        for x0, x1, top in ((-0.045, 0.012, 0.001), (0.046, 0.068, -0.002)):
            rails.box((rail + x0, -2, z - 0.05), (rail + x1, 84, z + top))
    rails.build("Rails", [rail_steel], bevel=0.004)

    # The platform and both pavements: concrete slabs behind granite kerbs.
    paving = Mesh()
    size = 0.36
    y = 0.6
    while y < 24.0:
        x = plan.KERB_X - 0.26
        while x > -4.2:
            lift = random.uniform(-0.0025, 0.0025)
            tilt = [random.uniform(-0.0015, 0.0015) for _ in range(4)]
            x0, x1, y0, y1 = x - size + 0.004, x - 0.004, y + 0.004, y + size - 0.004
            top = [(x0, y0, lift + tilt[0]), (x1, y0, lift + tilt[1]), (x1, y1, lift + tilt[2]),
                   (x0, y1, lift + tilt[3])]
            low = [(px, py, -0.02) for px, py, _ in top]
            paving.add(low + top, [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
            x -= size
        y += size
    paving.build("Paving", [slabs], bevel=0.003, segments=1)
    under = Mesh()
    under.add([(-12.0, -3, -0.009), (plan.KERB_X - 0.02, -3, -0.009), (plan.KERB_X - 0.02, 80, -0.009),
               (-12.0, 80, -0.009)], [(0, 1, 2, 3)])
    under.add([(12.0, -3, -0.02), (21.0, -3, -0.02), (21.0, 80, -0.02), (12.0, 80, -0.02)], [(0, 1, 2, 3)])
    under.build("PavingFar", [slabs], smooth=None)
    kerb = Mesh()
    y = 0.2
    while y < 80.0:
        kerb.box((plan.KERB_X - 0.25, y + 0.004, -0.4), (plan.KERB_X, y + 0.996, 0.006))
        if y > 6.0:
            kerb.box((12.0, y + 0.004, -0.4), (12.25, y + 0.996, 0.0))
        y += 1.0
    kerb.build("Kerb", [kerb_stone], bevel=0.018, segments=3)


def _sett(out: Mesh, random, x0: float, x1: float, y0: float, y1: float, z: float) -> None:
    """One stone: a shoulder ring and a slightly domed, tilted crown."""
    centre_x, centre_y = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    # The bed has sunk a little along the rails, so water stands there.
    sag = 0.0045 * math.sin(centre_x * 2.3 + 1.0) * math.sin(centre_y * 0.8) + 0.003 * math.sin(centre_y * 0.31)
    lift = z + random.uniform(-0.004, 0.003) + sag
    slope_x, slope_y = random.uniform(-0.035, 0.035), random.uniform(-0.03, 0.03)
    pts = []
    for inset, height in ((0.0, -0.03), (0.0, -0.013), (0.006, -0.004), (0.017, 0.0)):
        for px, py in ((x0 + inset, y0 + inset), (x1 - inset, y0 + inset), (x1 - inset, y1 - inset),
                       (x0 + inset, y1 - inset)):
            jitter = random.uniform(-0.002, 0.002)
            pts.append((px + jitter, py + jitter,
                        lift + height + (px - centre_x) * slope_x + (py - centre_y) * slope_y))
    pts.append((centre_x, centre_y, lift + 0.0025))
    faces = []
    for ring in range(3):
        for k in range(4):
            a, b = ring * 4 + k, ring * 4 + (k + 1) % 4
            faces.append((a, b, b + 4, a + 4))
    for k in range(4):
        faces.append((12 + k, 12 + (k + 1) % 4, 16))
    out.add(pts, faces)


# -------------------------------------------------------------------------------- shelter

def shelter() -> None:
    paint = solid("shelter_paint", 0.055, 0.34, 0.0, 0.35, 9.0, 0.2, 120.0, 0.45, coat=0.3)
    slate = solid("shelter_slate", 0.075, 0.6, 0.0, 0.35, 5.0, 0.35, 70.0, 0.3)
    wall = solid("shelter_wall", 0.10, 0.75, 0.0, 0.3, 4.0, 0.4, 50.0, 0.5)
    glass = _frosted("shelter_glass")
    y0, y1 = 0.9, 7.6
    front, back = -1.05, -3.05
    top = 2.42
    # Corrugated sheet, falling to the back.
    sheet = Mesh()
    waves = 210
    columns = 14
    pts = []
    for i in range(waves + 1):
        y = y0 - 0.1 + (y1 - y0 + 0.2) * i / waves
        for j in range(columns + 1):
            t = j / columns
            x = front + 0.06 + (back - front - 0.12) * t
            pts.append((x, y, top + 0.05 - 0.22 * t + 0.02 * math.sin(2 * math.pi * y / 0.146)))
    faces = [(i * (columns + 1) + j, i * (columns + 1) + j + 1, (i + 1) * (columns + 1) + j + 1,
              (i + 1) * (columns + 1) + j) for i in range(waves) for j in range(columns)]
    sheet.add(pts, faces)
    sheet.build("ShelterRoof", [slate], smooth=180.0, layer="near").modifiers.new("Thick", "SOLIDIFY").thickness = 0.007
    frame = Mesh()
    for y in (y0, 3.15, 5.35, y1 - 0.12):
        frame.box((back, y - 0.03, top - 0.31), (front, y + 0.03, top - 0.24))  # Ties.
        frame.add([(front + 0.02, y - 0.028, top - 0.02), (front + 0.02, y + 0.028, top - 0.02),
                   (back - 0.02, y + 0.028, top - 0.24), (back - 0.02, y - 0.028, top - 0.24),
                   (front + 0.02, y - 0.028, top - 0.09), (front + 0.02, y + 0.028, top - 0.09),
                   (back - 0.02, y + 0.028, top - 0.31), (back - 0.02, y - 0.028, top - 0.31)],
                  [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
    for t in (0.12, 0.5, 0.88):  # Purlins.
        x = front + (back - front) * t
        frame.box((x - 0.022, y0 - 0.05, top - 0.045 - 0.22 * t), (x + 0.022, y1 + 0.05, top + 0.012 - 0.22 * t))
    frame.build("ShelterFrame", [paint], bevel=0.004, layer="near")
    gutter = Mesh()  # Half-round gutter along the front edge.
    ring = [(0.055 * math.cos(a), 0.055 * math.sin(a)) for a in [math.pi + math.pi * k / 10 for k in range(11)]]
    inner = [(0.049 * math.cos(a), 0.049 * math.sin(a)) for a in [2 * math.pi - math.pi * k / 10 for k in range(11)]]
    outline = ring + inner
    count = len(outline)
    pts = [(front + 0.09 + px, y, top + 0.005 + pz) for y in (y0 - 0.12, y1 + 0.12) for px, pz in outline]
    faces = [(k, (k + 1) % count, (k + 1) % count + count, k + count) for k in range(count)]
    faces.append(tuple(count + k for k in range(count)))
    gutter.add(pts, faces)
    gutter.build("ShelterGutter", [paint], smooth=50.0, layer="near")
    posts = Mesh()
    for y in (y1 - 0.12,):
        posts.tube([(front - 0.16, y, 0.0), (front - 0.16, y, top - 0.06)], 0.038, 20)
        posts.lathe([(0.0, 0.03), (0.085, 0.03), (0.09, 0.0)], 20, 0, Matrix.Translation((front - 0.16, y, 0.0)))
    for y in (y0, 3.15, 5.35, y1 - 0.12):
        posts.tube([(back + 0.06, y, 0.0), (back + 0.06, y, top - 0.28)], 0.034, 16)
    posts.build("ShelterPosts", [paint], smooth=50.0, layer="near")
    low = Mesh()
    low.box((back - 0.08, y0 - 0.05, 0.0), (back + 0.02, y1 + 0.02, 0.86))
    low.box((back - 0.11, y0 - 0.08, 0.86), (back + 0.06, y1 + 0.05, 0.91))
    low.build("ShelterWall", [wall], bevel=0.012, layer="near")
    panes = Mesh()
    panes.box((back - 0.032, y0, 0.93), (back - 0.024, y1 - 0.1, top - 0.3))
    panes.build("ShelterGlass", [glass], smooth=None, layer="near")
    bars = Mesh()
    y = y0
    while y < y1:
        bars.box((back - 0.05, y - 0.014, 0.9), (back - 0.005, y + 0.014, top - 0.28))
        y += 0.733
    bars.box((back - 0.05, y0, 1.62), (back - 0.005, y1 - 0.1, 1.648))
    bars.build("ShelterBars", [paint], bevel=0.003, layer="near")


def _frosted(name: str) -> bpy.types.Material:
    mat, n = new_material(name)
    pos = n.position()
    cloud = n.ramp(n.noise(pos, 1.6, 5.0), 0.3, 0.7, 0.6, 1.2)
    runs = n.ramp(n.noise(n.scaled(pos, (1.0, 8.0, 0.5)), 1.7, 4.0), 0.3, 0.7, 0.82, 1.08)
    back = n.add("ShaderNodeBsdfTranslucent", {"Color": n.grey(n.math("MULTIPLY", n.math("MULTIPLY", cloud, runs), 0.55))})
    gloss = n.add("ShaderNodeBsdfGlossy", {"Color": (0.6, 0.6, 0.6, 1.0), "Roughness": 0.22})
    fresnel = n.add("ShaderNodeFresnel", {"IOR": 1.4})
    mix = n.add("ShaderNodeMixShader", {0: fresnel.outputs[0]})
    n.tree.links.new(back.outputs[0], mix.inputs[1])
    n.tree.links.new(gloss.outputs[0], mix.inputs[2])
    return finish(mat, n, mix.outputs[0])


def bench() -> None:
    """A slatted platform bench: cast-iron ends, five varnished boards, soaked."""
    wood, n = new_material("bench_wood")
    pos = n.position()
    grain = n.noise(n.scaled(pos, (9.0, 0.55, 9.0)), 9.0, 7.0, 0.65)
    value = n.math("MULTIPLY", n.ramp(grain, 0.3, 0.7, 0.55, 1.4), 0.050)
    relief = n.add("ShaderNodeBump", {"Height": grain, "Strength": 0.35, "Distance": 0.003})
    beads = n.add("ShaderNodeTexVoronoi", {"Vector": pos, "Scale": 95.0, "Randomness": 1.0}, feature="F1")
    size = n.noise(pos, 30.0, 2.0)
    bead = n.math("MULTIPLY", n.ramp(beads.outputs["Distance"], 0.12, 0.42, 1.0, 0.0), n.ramp(size, 0.52, 0.62))
    drops = n.add("ShaderNodeBump", {"Height": bead, "Strength": 0.9, "Distance": 0.0035})
    n.tree.links.new(relief.outputs[0], drops.inputs["Normal"])
    rough = n.math("MULTIPLY", n.ramp(grain, 0.3, 0.7, 0.16, 0.34), n.ramp(bead, 0.0, 0.5, 1.0, 0.25))
    bsdf = n.add("ShaderNodeBsdfPrincipled", {"Base Color": n.grey(value), "Roughness": rough, "Coat Weight": 0.6,
                                              "Coat Roughness": 0.08})
    n.tree.links.new(drops.outputs[0], bsdf.inputs["Normal"])
    n.tree.links.new(drops.outputs[0], bsdf.inputs["Coat Normal"])
    finish(wood, n, bsdf.outputs[0])
    iron = solid("bench_iron", 0.035, 0.32, 0.6, 0.3, 40.0, 0.35, 220.0, coat=0.4)
    x0, x1, y0, y1 = -1.02, -0.56, 4.0, 5.75
    boards = Mesh()
    pitch = (x1 - x0) / 5.0
    for k in range(5):
        dip = 0.012 * (1.0 - ((k - 2.0) / 2.0) ** 2)
        boards.box((x0 + k * pitch + 0.007, y0, 0.425 - dip), (x0 + (k + 1) * pitch - 0.007, y1, 0.452 - dip))
    boards.build("BenchBoards", [wood], bevel=0.006, segments=3, layer="near")
    irons = Mesh()
    for y in (y0 + 0.14, y1 - 0.14):
        irons.box((x0 + 0.01, y - 0.02, 0.385), (x1 - 0.01, y + 0.02, 0.412))
        for x, lean in ((x0 + 0.05, -0.035), (x1 - 0.05, 0.035)):
            irons.tube([(x, y, 0.395), (x + lean * 0.4, y, 0.2), (x + lean, y, 0.0)], [0.02, 0.016, 0.022], 12)
            irons.lathe([(0.0, 0.014), (0.045, 0.012), (0.05, 0.0)], 16, 0, Matrix.Translation((x + lean, y, 0.0)))
        irons.tube([(x0 + 0.05, y, 0.14), (x1 - 0.05, y, 0.14)], 0.011, 10)
    irons.tube([((x0 + x1) * 0.5, y0 + 0.14, 0.14), ((x0 + x1) * 0.5, y1 - 0.14, 0.14)], 0.011, 10)
    irons.build("BenchIron", [iron], bevel=0.0, layer="near")


def stop_pole() -> None:
    """The stop post: a steel pipe with a plain enamel plate and the lit-from-behind rim of rain."""
    paint = solid("pole_paint", 0.05, 0.3, 0.0, 0.3, 12.0, 0.15, 140.0, 0.4, coat=0.5)
    enamel = solid("pole_enamel", 0.30, 0.22, 0.0, 0.25, 7.0, 0.1, 60.0, 0.3, coat=0.6)
    x, y = -0.40, 6.1
    pole = Mesh()
    pole.tube([(x, y, 0.0), (x, y, 2.86)], 0.026, 20)
    pole.lathe([(0.0, 2.91), (0.018, 2.90), (0.031, 2.875), (0.031, 2.855), (0.026, 2.85)], 20, 0,
               Matrix.Translation((x, y, 0.0)))
    pole.lathe([(0.036, 0.16), (0.036, 0.05), (0.075, 0.035), (0.11, 0.03), (0.115, 0.0)], 24, 0,
               Matrix.Translation((x, y, 0.0)))
    for z in (2.18, 2.70):
        pole.box((x - 0.035, y - 0.034, z - 0.014), (x + 0.035, y + 0.034, z + 0.014))
    pole.build("StopPole", [paint], smooth=50.0, layer="near")
    plate = Mesh()
    plate.box((x - 0.17, y - 0.046, 2.12), (x + 0.17, y - 0.038, 2.76))
    plate.build("StopPlateBack", [paint], bevel=0.003, layer="near")
    field = Mesh()
    field.box((x - 0.15, y - 0.049, 2.24), (x + 0.15, y - 0.045, 2.74))
    field.build("StopPlateField", [enamel], bevel=0.0015, layer="near")
    mark = Mesh()  # A tram, reduced to a sign: body, two windows left open, two wheels.
    cx, cz, front = x, 2.50, y - 0.0505
    for lo, hi in (((-0.085, 0.045), (0.085, 0.062)), ((-0.085, -0.055), (0.085, -0.004)),
                   ((-0.085, -0.004), (-0.066, 0.045)), ((-0.009, -0.004), (0.009, 0.045)),
                   ((0.066, -0.004), (0.085, 0.045)), ((-0.011, 0.062), (0.011, 0.078)),
                   ((-0.055, 0.078), (0.055, 0.086))):
        mark.box((cx + lo[0], front, cz + lo[1]), (cx + hi[0], front + 0.004, cz + hi[1]))
    for wx in (-0.045, 0.045):
        ring = [(0.0145 * math.cos(2 * math.pi * k / 20), 0.0145 * math.sin(2 * math.pi * k / 20)) for k in range(20)]
        mark.add([(cx + wx + a, front, cz - 0.074 + b) for a, b in ring], [tuple(range(20))])
    mark.build("StopMark", [paint], smooth=None, layer="near")


# --------------------------------------------------------------------------------- Bureau

def _hall_light(name: str, seen: float, reflected: float) -> bpy.types.Material:
    """The bright hall. The road is given more of it than the eye, as a long exposure would."""
    mat, n = new_material(name)
    path = n.add("ShaderNodeLightPath")
    strength = n.math("ADD", seen, n.math("MULTIPLY", path.outputs["Is Glossy Ray"], reflected - seen))
    height = n.add("ShaderNodeSeparateXYZ")
    n.tree.links.new(n.position(), height.inputs[0])
    fall = n.ramp(height.outputs[2], 1.6, 10.5, 1.45, 0.42)
    glow = n.add("ShaderNodeEmission", {"Color": (1.0, 1.0, 1.0, 1.0)})
    n.tree.links.new(n.math("MULTIPLY", strength, fall), glow.inputs["Strength"])
    return finish(mat, n, glow.outputs[0])


def bureau() -> None:
    concrete = solid("bureau_concrete", 0.30, 0.8, 0.0, 0.3, 0.5, 0.0, 60.0, 0.45)
    dark = solid("bureau_dark", 0.05, 0.4, 0.0, 0.3, 0.8)
    pane = solid("bureau_glass", 0.012, 0.3, 0.0, 0.2, 1.0)
    dim = emitter("bureau_lit", 1.0, 0.33)
    light = _hall_light("bureau_door", 3.4, 42.0)
    leaf = solid("bureau_leaf", 0.03, 0.3, 0.6)
    y = plan.BUREAU_Y
    cx, half, base, height = BUREAU_X, plan.BUREAU_HALF, 1.65, 25.0
    portal_half, portal_top = 5.2, 13.2
    body = Mesh()
    body.box((cx - half, y + 1.1, 0.0), (cx - portal_half, y + 14.0, height))
    body.box((cx + portal_half, y + 1.1, 0.0), (cx + half, y + 14.0, height))
    body.box((cx - portal_half, y + 1.1, portal_top), (cx + portal_half, y + 14.0, height))
    body.box((cx - half - 0.5, y - 0.5, height), (cx + half + 0.5, y + 14.5, height + 1.9))
    body.box((cx - half - 0.3, y - 0.3, height - 1.0), (cx + half + 0.3, y + 1.4, height - 0.55))
    body.box((cx - half, y - 0.1, 0.0), (cx + half, y + 1.2, base + 1.3))
    # Fins, one storey-high order across the whole front.
    pitch = 1.72
    index = 0
    x = cx + portal_half + 0.9
    while x < cx + half - 0.1:
        for side in (-1.0, 1.0):
            fx = cx + side * (x - cx)
            body.box((fx - 0.24, y - 0.25, base + 1.3), (fx + 0.24, y + 1.2, height - 0.5))
        x += pitch
        index += 1
    # The portal: a deep plain frame standing forward of the fins.
    for side in (-1.0, 1.0):
        body.box((cx + side * portal_half - 0.95, y - 2.6, 0.0), (cx + side * portal_half + 0.95, y + 1.2, portal_top))
    body.box((cx - portal_half - 0.95, y - 2.6, portal_top - 1.0), (cx + portal_half + 0.95, y + 1.2, portal_top + 1.7))
    for step in range(9):  # Steps.
        run = 0.62 * step
        body.box((cx - 9.6 + 0.0 * step, y - 8.4 + run, -0.2), (cx + 9.6, y + 1.0, base * (step + 1) / 9.0))
    for side in (-1.0, 1.0):
        body.box((cx + side * 10.2 - 0.6, y - 8.6, -0.2), (cx + side * 10.2 + 0.6, y, base + 0.5))
    body.build("Bureau", [concrete], bevel=0.05, segments=1)
    glazing = Mesh()
    spandrels = Mesh()
    lit = Mesh()
    random = rng(9)
    for side in (-1.0, 1.0):
        k = 0
        x = portal_half + 0.9
        while x < half - pitch:
            for floor in range(6):
                z0 = base + 1.7 + floor * 3.42
                lo = cx + side * (x + pitch * 0.5) - (pitch * 0.5 - 0.24)
                hi = lo + pitch - 0.48
                target = lit if random.random() < 0.10 else glazing
                target.box((lo, y + 0.86, z0 + 1.0), (hi, y + 0.9, z0 + 2.9))
                spandrels.box((lo, y + 0.55, z0 - 0.35), (hi, y + 1.15, z0 + 0.95))
            x += pitch
            k += 1
    glazing.build("BureauGlass", [pane], smooth=None)
    spandrels.build("BureauSpandrels", [dark], smooth=None)
    lit.build("BureauLit", [dim], smooth=None)
    # The entrance: a bright hall seen through tall open doors.
    inner_half, inner_top = 1.95, base + 8.6
    wall = Mesh()
    wall.box((cx - portal_half, y + 0.6, 0.0), (cx - inner_half, y + 1.4, portal_top))
    wall.box((cx + inner_half, y + 0.6, 0.0), (cx + portal_half, y + 1.4, portal_top))
    wall.box((cx - inner_half, y + 0.6, inner_top), (cx + inner_half, y + 1.4, portal_top))
    wall.build("BureauEntrance", [dark], bevel=0.03, segments=1)
    hall = Mesh()
    hall.add([(cx - inner_half, y + 2.6, base), (cx + inner_half, y + 2.6, base), (cx + inner_half, y + 2.6, inner_top),
              (cx - inner_half, y + 2.6, inner_top)], [(0, 1, 2, 3)])
    hall.build("BureauHall", [light], smooth=None)
    doors = Mesh()
    for side in (-1.0, 1.0):
        doors.box((cx + side * inner_half - 0.09, y - 1.2, base), (cx + side * inner_half + 0.09, y + 0.6, base + 6.2))
    doors.box((cx - inner_half, y + 0.7, base + 6.2), (cx + inner_half, y + 0.8, base + 6.42))
    for t in (-0.5, 0.0, 0.5):
        doors.box((cx + t * inner_half - 0.05, y + 0.7, base + 6.4), (cx + t * inner_half + 0.05, y + 0.8, inner_top))
    doors.build("BureauDoors", [leaf], smooth=None)
    seal = Mesh()  # The dial over the door: the Bureau's mark, a ring and twelve ticks, no lettering.
    turn = Matrix.Translation((cx, y - 2.66, portal_top + 0.35)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    ring = Mesh()
    for r0, r1 in ((0.98, 1.10), (0.60, 0.66)):
        n = 48
        pts = [(r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n), 0.0) for r in (r0, r1) for k in range(n)]
        ring.add(pts, [(k, (k + 1) % n, (k + 1) % n + n, k + n) for k in range(n)], 0, turn)
    for k in range(12):
        a = 2 * math.pi * k / 12
        ring.box((-0.03, 0.72, -0.01), (0.03, 0.92, 0.01), 0, turn @ Matrix.Rotation(a, 4, "Z"))
    ring.build("BureauDial", [emitter("bureau_metal", 1.0, 0.75)], smooth=None)
    poles = Mesh()
    flags = Mesh()
    for index, px in enumerate((-13.2, -11.6, -10.0)):
        top = 13.0 if index == 1 else 12.0
        poles.tube([(cx + px, y - 9.0, 0.0), (cx + px, y - 9.0, top)], [0.07, 0.04], 10)
        cloth = []
        for i in range(15):
            for j in range(9):
                u, v = i / 14.0, j / 8.0
                sway = 0.24 * math.sin(u * 7.0 + index * 1.3 + v * 1.2) * u
                cloth.append((cx + px - 0.05 - 1.9 * u * 0.86 + 0.1 * v * u, y - 9.0 + sway,
                              top - 0.2 - 1.3 * v - 0.75 * u * u - 0.1 * math.sin(u * 5.0 + index)))
        flags.add(cloth, [(i * 9 + j, i * 9 + j + 1, (i + 1) * 9 + j + 1, (i + 1) * 9 + j) for i in range(14)
                          for j in range(8)])
    poles.build("FlagPoles", [dark], smooth=50.0)
    flags.build("Flags", [solid("flag_cloth", 0.24, 0.8)], smooth=180.0)


# ------------------------------------------------------------------------------ clock tower

def clock_tower() -> None:
    concrete = solid("tower_concrete", 0.19, 0.8, 0.0, 0.3, 0.7, 0.0, 60.0, 0.5)
    dark = solid("tower_dark", 0.035, 0.45, 0.2)
    face = emitter("tower_face", 1.0, 0.62)
    ink = solid("tower_ink", 0.010, 0.5)
    tx, ty = plan.TOWER
    turn = Matrix.Translation((tx, ty, 0.0)) @ Matrix.Rotation(math.radians(-9.0), 4, "Z")
    w = 3.0
    clock_z, r = plan.TOWER_CLOCK_Z, plan.TOWER_CLOCK_R
    body = Mesh()
    body.box((-w, -w, 0.0), (w, w, 11.2), 0, turn)
    for sx in (-1, 1):  # Corner piers run past the clock stage.
        for sy in (-1, 1):
            body.box((sx * w - 0.55, sy * w - 0.55, 0.0), (sx * w + 0.55, sy * w + 0.55, 17.6), 0, turn)
    body.box((-w + 0.1, -w + 0.1, 11.2), (w - 0.1, w - 0.1, 17.4), 0, turn)
    body.box((-w - 0.75, -w - 0.75, 10.9), (w + 0.75, w + 0.75, 11.5), 0, turn)
    body.box((-w - 0.9, -w - 0.9, 17.4), (w + 0.9, w + 0.9, 18.1), 0, turn)
    body.box((-w * 0.72, -w * 0.72, 18.1), (w * 0.72, w * 0.72, 19.1), 0, turn)
    body.box((-w * 0.45, -w * 0.45, 19.1), (w * 0.45, w * 0.45, 19.8), 0, turn)
    body.tube([turn @ Vector((0, 0, 19.8)), turn @ Vector((0, 0, 23.4))], [0.07, 0.03], 8)
    for k in range(-2, 3):  # Slender piers on the shaft with slots between them.
        body.box((k * 1.0 - 0.16, -w - 0.28, 1.0), (k * 1.0 + 0.16, -w, 10.9), 0, turn)
    body.build("Tower", [concrete], bevel=0.05, segments=1)
    slots = Mesh()
    for k in (-1.5, -0.5, 0.5, 1.5):
        slots.box((k - 0.28, -w - 0.03, 2.0), (k + 0.28, -w + 0.01, 10.2), 0, turn)
    slots.build("TowerSlots", [dark], smooth=None)
    front = turn @ Matrix.Translation((0.0, -w - 0.12, clock_z)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    dial = Mesh()
    n = 72
    dial.add([(0, 0, 0.02)] + [(r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n), 0.02)
                               for k in range(n)], [(0, k + 1, (k + 1) % n + 1) for k in range(n)], 0, front)
    dial.build("ClockFace", [face], smooth=None)
    marks = Mesh()
    marks.lathe([(r - 0.02, -0.25), (r - 0.02, 0.16), (r + 0.26, 0.16), (r + 0.26, -0.25)], n, 0, front)
    for k in range(60):
        a = -2 * math.pi * k / 60
        long_mark = k % 5 == 0
        inner = r * (0.76 if long_mark else 0.90)
        half = 0.085 if long_mark else 0.028
        marks.box((-half, inner, 0.03), (half, r * 0.955, 0.05), 0, front @ Matrix.Rotation(a, 4, "Z"))
    hour = -math.radians((4 + 47 / 60) * 30)
    minute = -math.radians(47 * 6)
    marks.add([(-0.13, -0.42, 0.10), (0.13, -0.42, 0.10), (0.10, r * 0.56, 0.10), (0.0, r * 0.63, 0.10),
               (-0.10, r * 0.56, 0.10)], [(0, 1, 2, 3, 4)], 0, front @ Matrix.Rotation(hour, 4, "Z"))
    marks.add([(-0.095, -0.5, 0.13), (0.095, -0.5, 0.13), (0.055, r * 0.86, 0.13), (0.0, r * 0.90, 0.13),
               (-0.055, r * 0.86, 0.13)], [(0, 1, 2, 3, 4)], 0, front @ Matrix.Rotation(minute, 4, "Z"))
    marks.lathe([(0.0, 0.16), (0.2, 0.16), (0.2, 0.05)], 20, 0, front)
    marks.build("ClockMarks", [ink], smooth=None)
    # The low station wing the tower grows out of.
    wing = Mesh()
    wing.box((-1.0, -2.0, 0.0), (15.0, 9.0, 8.4), 0, turn)
    wing.box((-1.4, -2.4, 8.4), (15.4, 9.4, 9.0), 0, turn)
    wing.build("Station", [concrete], bevel=0.05, segments=1)


# ---------------------------------------------------------------------------------- fronts

def fronts() -> None:
    """Ordinary buildings along both pavements: recessed windows, sills, cornices, pipes."""
    greys = [solid("front_a", 0.13, 0.8, 0.0, 0.3, 0.8, 0.0, 60.0, 0.5), solid("front_b", 0.08, 0.7, 0.0, 0.3, 0.9, 0.0, 60.0, 0.4),
             solid("front_c", 0.18, 0.8, 0.0, 0.3, 0.7, 0.0, 60.0, 0.55)]
    pane = solid("front_glass", 0.025, 0.1, 0.0, 0.2, 1.0)
    lit = emitter("front_lit", 1.0, 0.30)
    metal = solid("front_metal", 0.06, 0.5, 0.4)
    random = rng(47)
    rows = [(1.0, plan.RIGHT_LINE, 8.0, [(12, 15.4), (9, 19.2), (11, 12.2), (15.4, 12.6), (9, 9.6), (8.6, 12.9)]),
            (-1.0, plan.LEFT_LINE, 9.0, [(10, 13.0), (12, 16.6), (9, 12.4), (11, 15.0), (12, 11.4)])]
    for side, line, start, blocks in rows:
        y = start
        for index, (width, height) in enumerate(blocks):
            _front(side, line, y, width - 0.3, height, greys[index % 3], pane, lit, metal, random)
            y += width


def _front(side: float, line: float, y0: float, width: float, height: float, wall, pane, lit, metal, random) -> None:
    """One front. Built as piers and spandrels, so every window is a real recess."""
    depth = 9.0
    floor = 3.1
    floors = int((height - 3.8) / floor)
    bays = max(3, round(width / 2.5))
    pitch = width / bays

    def place(a: float, b: float, c: float) -> tuple[float, float, float]:
        return (line + side * a, b, c)

    def box(target: Mesh, a0: float, b0: float, c0: float, a1: float, b1: float, c1: float) -> None:
        p, q = place(a0, b0, c0), place(a1, b1, c1)
        target.box([min(p[i], q[i]) for i in range(3)], [max(p[i], q[i]) for i in range(3)])

    body = Mesh()
    box(body, 0.5, y0, 0.0, depth, y0 + width, height)
    box(body, 0.0, y0, height - 0.9, 0.6, y0 + width, height)
    box(body, -0.18, y0 - 0.1, height - 0.25, 0.6, y0 + width + 0.1, height + 0.12)
    box(body, 0.0, y0, 3.2, 0.6, y0 + width, 4.0)
    box(body, -0.55, y0 + 0.3, 3.05, 0.2, y0 + width - 0.3, 3.2)
    for bay in range(bays + 1):
        b = y0 + bay * pitch
        half = 0.32 if 0 < bay < bays else 0.42
        box(body, 0.0, max(b - half, y0), 0.0, 0.6, min(b + half, y0 + width), height - 0.9)
    glass, bright, sills = Mesh(), Mesh(), Mesh()
    for level in range(floors):
        z0 = 4.0 + level * floor
        box(body, 0.06, y0, z0 + 2.15, 0.6, y0 + width, z0 + floor)
        for bay in range(bays):
            b0, b1 = y0 + bay * pitch + 0.32, y0 + (bay + 1) * pitch - 0.32
            target = bright if random.random() < 0.09 else glass
            box(target, 0.33, b0, z0 + 0.5, 0.37, b1, z0 + 2.15)
            box(body, 0.10, b0, z0 - 0.05, 0.5, b1, z0 + 0.5)
            box(sills, -0.06, b0 - 0.05, z0 + 0.46, 0.3, b1 + 0.05, z0 + 0.54)
            box(sills, 0.30, (b0 + b1) * 0.5 - 0.03, z0 + 0.5, 0.36, (b0 + b1) * 0.5 + 0.03, z0 + 2.15)
            if random.random() < 0.16:
                box(sills, -0.42, b0 + 0.1, z0 - 0.1, 0.02, b0 + 0.85, z0 + 0.42)
    for bay in range(bays):
        box(glass, 0.42, y0 + bay * pitch + 0.3, 0.3, 0.46, y0 + (bay + 1) * pitch - 0.3, 3.05)
    pipe = Mesh()
    b = y0 + width - 0.55
    pipe.tube([place(-0.09, b, 0.2), place(-0.09, b, height - 0.3)], 0.06, 8)
    name = "Front_%s_%d" % ("R" if side > 0 else "L", int(y0))
    body.build(name, [wall], bevel=0.03, segments=1)
    sills.build(name + "_sills", [wall], smooth=None)
    glass.build(name + "_glass", [pane], smooth=None)
    if bright.verts:
        bright.build(name + "_lit", [lit], smooth=None)
    pipe.build(name + "_pipe", [metal], smooth=50.0)


def wires() -> None:
    steel = solid("wire", 0.03, 0.5, 0.3)
    out = Mesh()
    track = plan.TRACKS[0]
    out.tube([(track, 4.0, 5.35), (track, 80.0, 5.35)], 0.011, 6)
    for y, right in ((21.0, 6.6), (39.0, 6.9), (58.0, 7.2)):  # Spans that carry it, sagging to the wire.
        left_end, right_end = Vector((-8.6, y, 6.6)), Vector((12.55, y, right))
        middle = Vector((track, y, 5.55))
        points = [left_end + (middle - left_end) * (k / 8.0) - Vector((0, 0, 0.10 * math.sin(math.pi * k / 8.0))) for k in range(9)]
        points += [middle + (right_end - middle) * (k / 8.0) - Vector((0, 0, 0.12 * math.sin(math.pi * k / 8.0))) for k in range(1, 9)]
        out.tube(points, 0.009, 6)
        out.tube([(track, y, 5.35), (track, y, 5.58)], 0.012, 6)
    out.build("Wires", [steel], smooth=50.0)
    posts = Mesh()
    for y in (25.0, 44.0, 62.0):  # Lamp posts on the right pavement.
        base = Vector((12.7, y, 0.0))
        points = [base, base + Vector((0, 0, 6.2)), base + Vector((-0.15, 0, 7.0)), base + Vector((-0.75, 0, 7.45)),
                  base + Vector((-1.7, 0, 7.55))]
        posts.tube(points, [0.085, 0.06, 0.055, 0.05, 0.045], 10)
        posts.box(base + Vector((-2.35, -0.14, 7.48)), base + Vector((-1.6, 0.14, 7.62)))
    posts.build("LampPosts", [steel], smooth=50.0)
