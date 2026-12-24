"""Every part of the T-01, placed from the turnaround sheet (art/concepts/t01/final/t01_turnaround.png).

Dimensions were read off the sheet at 0.48 mm per pixel of the half-size side view and fitted to the CC0
forearm (source/arm_source.json). All numbers are metres in the device frame described in geo.py.
The wearer's eye sees the rear (dial), the top (level strips) and the left side (-X, thumb side).
"""

from __future__ import annotations

import math

import bpy
from mathutils import Vector

from . import geo
from .geo import box, cyl, hex_bolt, lathe, mirrored, prism, rect, ring_segment, rounded, tube, use

# Receiver
REC_Y0, REC_Y1 = -0.075, 0.057
REC_HALF_W = 0.033
REC_Z0, REC_Z1 = 0.040, 0.104
# Emitter rods: the upper rod carries the future (orange) side, the lower one the past (blue) side
ROD_Z = {"Future": 0.100, "Past": 0.070}
FRONT = 0.015                                         # how far the bracket sits ahead of the first layout
ROD_BASE_Y = 0.139 + FRONT
TIP_BASE_Y = 0.1975
TIP_LENGTH = 0.0300
MUZZLE_Y = TIP_BASE_Y + TIP_LENGTH
# Level strips (windows in the top housing)
STRIP_HALF_W = 0.0070
STRIP_WINDOW_HALF_W = 0.0080
STRIP_HOUSING_HALF_W = 0.0158
STRIP_Z = 0.1150
STRIP_Y = {"Past": (-0.015, 0.025), "Future": (-0.063, -0.023)}
# Dial
DIAL_PIVOT = Vector((0.0, -0.0790, 0.0665))
DIAL_FACE_Y = -0.0772
DIAL_WINDOW = (0.0, 0.0795, 0.046, 0.036)          # centre x, centre z, width, height
NEEDLE_LENGTH = 0.0255
NEEDLE_SWEEP_DEG = 46.0                               # needle travel either side of vertical
KNOB_CENTRE = Vector((0.0, -0.0848, 0.0510))
ROTOR_CENTRE = Vector((0.0, 0.1190 + FRONT, 0.0850))
# Cuff
CUFF_R_IN, CUFF_R_OUT = 0.0365, 0.0465
CUFF_Y0, CUFF_Y1 = -0.030, 0.050
# Wrist port: where on the wrist, as an angle from the back of the hand towards the thumb
PORT_Y = 0.097
PORT_ANGLE_DEG = 52.0


def _bolts(prefix: str, positions: list[tuple[float, float, float]], normal: tuple[float, float, float],
           radius: float = 0.0016, surf: str = "steel") -> None:
    for index, position in enumerate(positions):
        hex_bolt(f"{prefix}_bolt{index}", position, normal, radius, radius * 0.7, surf)


def _slotted_panel(name: str, y0: float, y1: float, slots: list[float], slot_z: tuple[float, float]) -> list[bpy.types.Object]:
    """Cream enamel side panel (+X side) with milled vent slots and the dark cavity behind them."""
    x0, x1 = REC_HALF_W, REC_HALF_W + 0.0022
    panel = prism(name, rect((y0 + y1) / 2, 0.073, y1 - y0, 0.046, 0.0025), "X", x0, x1, 0.0005, "enamel")
    cutters = [prism(f"{name}_cut{i}", rounded(y, sum(slot_z) / 2, 0.0022, slot_z[1] - slot_z[0], 0.0009, 3), "X",
                     x0 - 0.001, x1 + 0.001, 0.0, "dark") for i, y in enumerate(slots)]
    geo.cut(panel, cutters)
    back = box(f"{name}_cavity", (x0 - 0.0006, min(slots) - 0.002, slot_z[0] - 0.001),
               (x0 + 0.0004, max(slots) + 0.002, slot_z[1] + 0.001), 0.0, "dark")
    return [panel, back]


def build_receiver() -> None:
    use("Body", "gunmetal")
    prism("core", rect(0.0, (REC_Z0 + REC_Z1) / 2, REC_HALF_W * 2, REC_Z1 - REC_Z0, (0.008, 0.008, 0.006, 0.006)),
          "Y", REC_Y0, REC_Y1, 0.0008)

    # --- side cladding, built on +X and mirrored
    side: list[bpy.types.Object] = []
    side += _slotted_panel("panel_front", 0.012, 0.053, [0.0165 + 0.0042 * i for i in range(5)], (0.059, 0.088))
    side += _slotted_panel("panel_rear", -0.072, -0.049, [-0.0672 + 0.0046 * i for i in range(4)], (0.060, 0.087))
    x = REC_HALF_W
    side.append(prism("plate_mid", rect(-0.0185, 0.0815, 0.053, 0.031, 0.003), "X", x, x + 0.0028, 0.0006, "steel"))
    side.append(prism("plate_raised", rect(-0.027, 0.0825, 0.026, 0.021, 0.002), "X", x + 0.0028, x + 0.0042, 0.0005,
                      "alu"))
    side.append(prism("plate_low", rect(-0.0185, 0.056, 0.053, 0.014, 0.002), "X", x, x + 0.0022, 0.0006, "gunmetal"))
    side.append(box("plate_rib", (x + 0.0028, -0.010, 0.0705), (x + 0.0040, 0.0005, 0.0738), 0.0004, "steel"))
    side.append(box("plate_rib2", (x + 0.0028, -0.010, 0.0768), (x + 0.0040, 0.0005, 0.0801), 0.0004, "steel"))
    for part in list(side):
        side.append(mirrored(part))
    for sign in (1.0, -1.0):
        tag = "R" if sign > 0 else "L"
        _bolts(f"plate_mid_{tag}", [(sign * (x + 0.0028), y, z) for y in (-0.0415, 0.0045) for z in (0.0695, 0.0935)],
               (sign, 0.0, 0.0))
        _bolts(f"plate_low_{tag}", [(sign * (x + 0.0022), y, 0.056) for y in (-0.040, 0.003)], (sign, 0.0, 0.0), 0.0014)
        _bolts(f"panel_{tag}", [(sign * (x + 0.0022), y, z) for (y, z) in ((0.0495, 0.054), (0.0495, 0.092),
                                                                             (-0.0515, 0.054), (-0.0515, 0.092))],
               (sign, 0.0, 0.0), 0.0012)

    # --- top: level-strip housing, cooling fins, rod clamp
    housing = prism("strip_housing", rect(0.0, 0.111, STRIP_HOUSING_HALF_W * 2, 0.014, (0.0, 0.0, 0.004, 0.004)), "Y", -0.068, 0.030,
                    0.0007, "gunmetal")
    geo.cut(housing, [box(f"strip_window_{side_name}", (-STRIP_WINDOW_HALF_W, y0 - 0.001, 0.1145), (STRIP_WINDOW_HALF_W, y1 + 0.001, 0.125), 0.0)
                      for side_name, (y0, y1) in STRIP_Y.items()])
    _bolts("strip_housing", [(sx * 0.0119, y, 0.118) for sx in (-1, 1) for y in (0.0262, -0.019, -0.0642)],
           (0.0, 0.0, 1.0), 0.0011)
    for sign in (1.0, -1.0):
        for i in range(13):
            y = -0.066 + i * 0.0075
            box(f"fin_{'R' if sign > 0 else 'L'}{i}", (min(sign * 0.0174, sign * 0.0266), y, 0.1035),
                (max(sign * 0.0174, sign * 0.0266), y + 0.0038, 0.1058), 0.0003, "steel")
    box("rod_clamp", (-0.012, 0.040, 0.094), (0.012, 0.060, 0.1125), 0.0007, "gunmetal", 0.0035)
    _bolts("rod_clamp", [(sx * 0.0075, 0.050, 0.1125) for sx in (-1, 1)], (0.0, 0.0, 1.0), 0.0015)


def build_strips() -> None:
    """The two barcode level strips: separate emissive quads with clean 0..1 UVs, u along the strip.
    u = 0 is the outer end of each strip (front for the past, rear for the future) so both fill inwards."""
    for side_name, (y0, y1) in STRIP_Y.items():
        use(f"Barcode_{side_name}")
        w = STRIP_HALF_W
        if side_name == "Past":      # u runs from the front end back towards the divider
            corners = [(w, y1, STRIP_Z), (-w, y1, STRIP_Z), (-w, y0, STRIP_Z), (w, y0, STRIP_Z)]
            uvs = [(0.0, 1.0), (0.0, 0.0), (1.0, 0.0), (1.0, 1.0)]
        else:                        # u runs from the rear end forward towards the divider
            corners = [(-w, y0, STRIP_Z), (w, y0, STRIP_Z), (w, y1, STRIP_Z), (-w, y1, STRIP_Z)]
            uvs = [(0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)]
        geo.quad(f"strip_{side_name}", corners, uvs, "barcode")
        use("Glass")
        z = 0.1173
        g = STRIP_WINDOW_HALF_W
        geo.quad(f"strip_glass_{side_name}", [(-g, y0 - 0.001, z), (g, y0 - 0.001, z), (g, y1 + 0.001, z), (-g, y1 + 0.001, z)],
                 [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)], "glass")


def build_rear() -> None:
    use("Body", "gunmetal")
    cx, cz, w, h = DIAL_WINDOW
    radii = (0.004, 0.004, 0.012, 0.012)
    bezel = prism("rear_bezel", rect(0.0, 0.072, 0.062, 0.060, (0.007, 0.007, 0.005, 0.005)), "Y", -0.083, REC_Y0,
                  0.0008, "gunmetal")
    geo.cut(bezel, [prism("rear_window", rounded(cx, cz, w, h, radii), "Y", -0.09, REC_Y0 + 0.001, 0.0)])
    trim = prism("dial_trim", rounded(cx, cz, w + 0.0036, h + 0.0036, [r + 0.0018 for r in radii]), "Y", -0.0844,
                 -0.0828, 0.0004, "brass")
    geo.cut(trim, [prism("dial_trim_cut", rounded(cx, cz, w, h, radii), "Y", -0.09, -0.08, 0.0)])
    use("Dial_Face", "dial")       # its own node and material: the printed face is lit by an instrument lamp
    face = prism("dial_face", rounded(cx, cz, w + 0.001, h + 0.001, radii), "Y", DIAL_FACE_Y, DIAL_FACE_Y + 0.0006,
                 0.0, "dial")
    geo.planar_aux_uv(face, cx - w / 2 - 0.0005, cx + w / 2 + 0.0005, cz - h / 2 - 0.0005, cz + h / 2 + 0.0005)
    use("Body", "gunmetal")
    cyl("dial_bearing", 0.0034, (0.0, DIAL_FACE_Y, DIAL_PIVOT.z), (0.0, DIAL_FACE_Y - 0.0009, DIAL_PIVOT.z), 16, 0.0003,
        "steel")
    box("rear_plate", (-0.024, -0.0848, 0.0432), (0.024, -0.083, 0.0588), 0.0006, "steel", 0.003)
    _bolts("rear_plate", [(sx * 0.0185, -0.0848, 0.051) for sx in (-1, 1)], (0.0, -1.0, 0.0), 0.0021)
    _bolts("rear_bezel", [(sx * 0.0265, -0.083, z) for sx in (-1, 1) for z in (0.1005, 0.0645)], (0.0, -1.0, 0.0),
           0.0013)

    # chrome guard handles either side of the dial
    for sign in (1.0, -1.0):
        tag = "R" if sign > 0 else "L"
        px = sign * 0.0288
        path = geo.fillet_path([(px, -0.083, 0.0945), (px, -0.0975, 0.0945), (px, -0.0975, 0.0485),
                                (px, -0.083, 0.0485)], 0.0065, 7)
        tube(f"guard_{tag}", path, 0.0026, 12, "chrome", caps=False)
        for z in (0.0945, 0.0485):
            cyl(f"guard_mount_{tag}_{z}", 0.0042, (px, -0.083, z), (px, -0.0872, z), 14, 0.0005, "steel")

    use("Glass")
    glass = prism("dial_glass", rounded(cx, cz, w, h, radii), "Y", -0.0834, -0.0830, 0.0, "glass")
    glass["explicit_uv"] = False

    use("Dial_Needle", "needle")
    py, pz = DIAL_PIVOT.y, DIAL_PIVOT.z
    prism("needle_blade", [(-0.00075, pz - 0.0052), (0.00075, pz - 0.0052), (0.00028, pz + NEEDLE_LENGTH),
                           (-0.00028, pz + NEEDLE_LENGTH)], "Y", py - 0.0002, py + 0.0002, 0.0, "needle")
    cyl("needle_counterweight", 0.0016, (0.0, py - 0.0003, pz - 0.0052), (0.0, py + 0.0003, pz - 0.0052), 12, 0.0,
        "needle")
    lathe("needle_hub", [(0.0, -0.0018), (0.0014, -0.0018), (0.0024, -0.0008), (0.0024, 0.0006)], (0.0, py, pz),
          (0.0, 1.0, 0.0), 16, 0.0, "brass")

    use("Dial_Knob", "steel")
    kx, ky, kz = KNOB_CENTRE
    cyl("knob_collar", 0.0078, (kx, ky, kz), (kx, ky - 0.0022, kz), 24, 0.0004, "gunmetal")
    geo.gear("knob_grip", 0.0068, 0.0062, 24, (kx, kz), ky - 0.0112, ky - 0.0022, 0.5, 0.00025, "steel")
    lathe("knob_cap", [(0.0058, 0.0), (0.0058, 0.0008), (0.0048, 0.0016), (0.0, 0.0018)], (kx, ky - 0.0112, kz),
          (0.0, -1.0, 0.0), 24, 0.0, "chrome")
    box("knob_pointer", (kx - 0.0005, ky - 0.0134, kz + 0.0012), (kx + 0.0005, ky - 0.0128, kz + 0.0054), 0.0, "dark")


def build_front() -> None:
    use("Body", "gunmetal")
    f = FRONT
    box("shroud", (-0.0150, REC_Y1, 0.0755), (0.0150, 0.109 + f, 0.0945), 0.0006, "gunmetal", 0.002)
    for sign in (1.0, -1.0):
        tag = "R" if sign > 0 else "L"
        x0, x1 = sorted((sign * 0.0150, sign * 0.0168))
        prism(f"shroud_panel_{tag}", rect(0.083 + f / 2, 0.085, 0.044 + f, 0.0150, 0.0018), "X", x0, x1, 0.0004, "enamel")
        _bolts(f"shroud_{tag}", [(sign * 0.0168, y, z) for y in (0.0650, 0.1010 + f) for z in (0.0805, 0.0895)],
               (sign, 0.0, 0.0), 0.0010)
    for side_name, z in ROD_Z.items():
        cyl(f"sleeve_{side_name}", 0.0056, (0.0, REC_Y1, z), (0.0, 0.130 + f, z), 20, 0.0004, "steel")
        for (y0, y1) in ((REC_Y1, 0.0635), (0.101 + f, 0.1075 + f)):
            cyl(f"sleeve_collar_{side_name}_{y0}", 0.0070, (0.0, y0, z), (0.0, y1, z), 20, 0.0005, "gunmetal")
        cyl(f"rod_boss_{side_name}", 0.0082, (0.0, 0.1275 + f, z), (0.0, 0.1405 + f, z), 20, 0.0006, "steel")
    prism("bracket", rect(0.0, 0.085, 0.022, 0.058, 0.004), "Y", 0.129 + f, 0.138 + f, 0.0007, "gunmetal")
    _bolts("bracket", [(sx * 0.0072, 0.138 + f, z) for sx in (-1, 1) for z in (0.0795, 0.0905)], (0.0, 1.0, 0.0), 0.0015)
    cyl("rotor_axle", 0.0022, (0.0, 0.109 + f, ROTOR_CENTRE.z), (0.0, 0.129 + f, ROTOR_CENTRE.z), 12, 0.0, "steel")

    use("Rotor", "brass")
    geo.gear("rotor_wheel", 0.0086, 0.0071, 10, (0.0, ROTOR_CENTRE.z), 0.1118 + f, 0.1262 + f, 0.55, 0.0003, "brass")
    for (y0, y1) in ((0.1106 + f, 0.1118 + f), (0.1262 + f, 0.1274 + f)):
        cyl(f"rotor_flange_{y0}", 0.0064, (0.0, y0, ROTOR_CENTRE.z), (0.0, y1, ROTOR_CENTRE.z), 20, 0.0003, "steel")

    for side_name, z in ROD_Z.items():
        use(f"Rod_{side_name}", "chrome")
        cyl(f"rod_{side_name}", 0.0034, (0.0, 0.112 + f, z), (0.0, 0.187, z), 16, 0.0, "chrome")
        ribs = [(0.0062, 0.0), (0.0062, 0.0028), (0.0050, 0.0028), (0.0050, 0.0046), (0.0066, 0.0046), (0.0066, 0.0078),
                (0.0050, 0.0078), (0.0050, 0.0096), (0.0060, 0.0096), (0.0060, 0.0122), (0.0050, 0.0135)]
        lathe(f"rod_collar_{side_name}", ribs, (0.0, 0.1855, z), (0.0, 1.0, 0.0), 20, 0.0003, "brass")
        use(f"Tip_{side_name}")
        tip = lathe(f"tip_{side_name}", [(0.0, 0.0), (0.0048, 0.0), (0.0072, 0.0042), (0.0072, 0.0175), (0.0, TIP_LENGTH)],
                    (0.0, TIP_BASE_Y, z), (0.0, 1.0, 0.0), 6, 0.0, "crystal", False)
        tip["explicit_uv"] = False
        use(f"Muzzle_{side_name}")
        geo.empty(f"Muzzle_{side_name}", (0.0, MUZZLE_Y, z), (0.0, 1.0, 0.0))


def build_cuff() -> None:
    use("Cuff", "gunmetal")
    ring_segment("cuff_saddle", CUFF_R_IN, CUFF_R_OUT, -31.0, 31.0, CUFF_Y0, CUFF_Y1, 8, 0.001)
    ring_segment("cuff_liner", 0.0278, CUFF_R_IN, -168.0, 168.0, 0.0425, 0.0518, 36, 0.0008, "rubber")
    for sign in (1.0, -1.0):
        tag = "R" if sign > 0 else "L"

        def arc(a0: float, a1: float) -> tuple[float, float]:
            return (a0, a1) if sign > 0 else (-a1, -a0)

        def radial(angle: float, radius: float, y: float) -> tuple[tuple[float, float, float], tuple[float, float, float]]:
            a = math.radians(angle) * sign
            n = (math.sin(a), 0.0, math.cos(a))
            return (n[0] * radius, y, n[2] * radius), n

        ring_segment(f"cuff_upper_{tag}", CUFF_R_IN, CUFF_R_OUT, *arc(34.0, 80.0), CUFF_Y0, CUFF_Y1, 6, 0.001)
        ring_segment(f"cuff_ceramic_{tag}", CUFF_R_OUT - 0.0004, CUFF_R_OUT + 0.0030, *arc(41.0, 76.0), -0.0235, 0.0435, 6,
                     0.0009, "ceramic")
        for angle in (45.5, 71.5):
            for y in (-0.0185, 0.0385):
                position, normal = radial(angle, CUFF_R_OUT + 0.0030, y)
                hex_bolt(f"cuff_ceramic_bolt_{tag}_{angle}_{y}", position, normal, 0.0014, 0.0009)
        # hinge between the upper and lower shells
        (hx, _, hz), _ = radial(86.0, CUFF_R_OUT + 0.0012, 0.0)
        for index, (y0, y1) in enumerate(((-0.0325, -0.0065), (-0.0035, 0.0235), (0.0265, 0.0525))):
            cyl(f"cuff_hinge_{tag}{index}", 0.0052, (hx, y0, hz), (hx, y1, hz), 16, 0.0006, "steel" if index == 1 else "gunmetal")
        cyl(f"cuff_hinge_pin_{tag}", 0.0022, (hx, -0.0345, hz), (hx, 0.0545, hz), 10, 0.0003, "brass")
        # segmented underside: overlapping lamellae, then the jaw
        for index, (a0, a1) in enumerate(((92.0, 109.0), (110.5, 127.5), (129.0, 146.0))):
            lift = 0.0014 if index % 2 == 0 else 0.0
            ring_segment(f"cuff_lamella_{tag}{index}", CUFF_R_IN, CUFF_R_OUT + lift, *arc(a0, a1), CUFF_Y0, CUFF_Y1, 3,
                         0.0009)
            for y in (-0.023, 0.043):
                position, normal = radial((a0 + a1) / 2, CUFF_R_OUT + lift, y)
                hex_bolt(f"cuff_lamella_bolt_{tag}{index}_{y}", position, normal, 0.0013, 0.0009)
        ring_segment(f"cuff_jaw_{tag}", CUFF_R_IN, CUFF_R_OUT - 0.0008, *arc(147.5, 165.0), CUFF_Y0 + 0.004, CUFF_Y1 - 0.004,
                     3, 0.0009, "steel")
        for i in range(5):
            y = -0.019 + i * 0.012
            ring_segment(f"cuff_jaw_rib_{tag}{i}", CUFF_R_OUT - 0.0010, CUFF_R_OUT + 0.0008, *arc(149.5, 163.0), y, y + 0.005, 2,
                         0.0004, "gunmetal")
    # latch bridging the open jaws under the wrist
    box("cuff_latch", (-0.013, 0.004, -0.0492), (0.013, 0.022, -0.0462), 0.0006, "steel", 0.002, "Z")
    for sx in (-1, 1):
        cyl(f"cuff_latch_pin_{sx}", 0.0019, (sx * 0.0098, 0.002, -0.0474), (sx * 0.0098, 0.024, -0.0474), 10, 0.0003, "brass")


def build_cables(arm: bpy.types.Object | None) -> dict[str, Vector]:
    """Junction block, braided cables and the wrist port. Returns the port frame for the arm textures."""
    use("Body", "gunmetal")
    prism("junction", rect(-0.035, 0.0445, 0.018, 0.015, (0.002, 0.004, 0.002, 0.002)), "Y", -0.012, 0.024, 0.0007)
    _bolts("junction", [(-0.044, y, 0.0445) for y in (-0.006, 0.018)], (-1.0, 0.0, 0.0), 0.0014)
    sockets = [Vector((-0.0398, 0.024, 0.0478)), Vector((-0.0306, 0.024, 0.0482)), Vector((-0.0352, 0.024, 0.0412))]
    out_dir = Vector((0.0, 1.0, 0.0))
    for index, socket in enumerate(sockets):
        hex_nut = lathe(f"socket_nut{index}", [(0.0041, 0.0), (0.0041, 0.0026), (0.0034, 0.0030)], socket - out_dir * 0.0008,
                        out_dir, 6, 0.0, "steel")
        geo.mark_sharp(hex_nut, 40.0)
        cyl(f"socket_ferrule{index}", 0.0031, socket, socket + out_dir * 0.0085, 12, 0.0004, "steel")

    # --- port position on the wrist
    angle = math.radians(PORT_ANGLE_DEG)
    guess = Vector((-0.0265 * math.sin(angle), PORT_Y, 0.0205 * math.cos(angle)))
    normal = Vector((-math.sin(angle) / 0.0265, 0.0, math.cos(angle) / 0.0205)).normalized()
    centre = guess
    if arm is not None:
        hit, centre, face_normal, _ = arm.closest_point_on_mesh(guess)
        if hit:
            normal = (normal * 0.5 + face_normal * 0.5)
            normal.y *= 0.4
            normal.normalize()
    use("WristPort", "brass")
    barrel = [(0.0108, -0.0060), (0.0108, 0.0018), (0.0122, 0.0018), (0.0122, 0.0034), (0.0106, 0.0042), (0.0080, 0.0042),
              (0.0080, 0.0026), (0.0, 0.0026)]
    lathe("port_barrel", barrel, centre, normal, 28, 0.0004, "brass")
    side = normal.cross(Vector((0.0, 1.0, 0.0))).normalized()
    along = side.cross(normal).normalized()
    for i in range(6):
        a = math.radians(30.0 + 60.0 * i)
        hex_bolt(f"port_bolt{i}", centre + normal * 0.0042 + (side * math.cos(a) + along * math.sin(a)) * 0.0094, normal,
                 0.0011, 0.0008, "steel")
    lathe("port_plug", [(0.0072, 0.0020), (0.0072, 0.0070), (0.0062, 0.0082), (0.0, 0.0082)], centre, normal, 20, 0.0004,
          "gunmetal")
    back = (-along + normal * 0.42).normalized()        # connectors leave the plug towards the device
    ends: list[Vector] = []
    for index in range(3):
        base = centre + normal * 0.0060 + side * (index - 1) * 0.0047 + back * 0.0030
        cyl(f"port_connector{index}", 0.0030, base, base + back * 0.0088, 12, 0.0004, "steel")
        cyl(f"port_connector_ring{index}", 0.0035, base + back * 0.0030, base + back * 0.0048, 12, 0.0003, "brass")
        ends.append(base + back * 0.0080)

    use("Cables", "braid")
    order = sorted(range(3), key=lambda i: sockets[i].x)
    targets = sorted(ends, key=lambda p: p.x)
    for rank, index in enumerate(order):
        start = sockets[index] + out_dir * 0.0075
        end = targets[rank]
        lift = Vector((-0.002 * rank, 0.0, 0.004 + 0.0015 * rank))
        path = geo.bezier(start, start + out_dir * 0.034 + lift, end + back * 0.026 + lift * 0.5, end, 22)
        tube(f"cable{index}", path, 0.0022, 10, "braid")
    # short umbilicals from the receiver to the cuff shells
    for sign in (1.0, -1.0):
        for index, y in enumerate((-0.022, -0.012)):
            start = Vector((sign * 0.027, y, 0.0425))
            end = Vector((sign * 0.0455, y - 0.002, 0.0205))
            path = geo.bezier(start, start + Vector((sign * 0.014, 0.0, 0.004)), end + Vector((sign * 0.010, 0.0, 0.010)), end, 12)
            tube(f"umbilical_{'R' if sign > 0 else 'L'}{index}", path, 0.0017, 8, "braid")
            cyl(f"umbilical_end_{sign}_{index}", 0.0026, end + Vector((sign * 0.003, 0.0, 0.003)), end - Vector((sign * 0.001, 0, 0.001)),
                10, 0.0003, "steel")
    return {"centre": centre, "normal": normal, "side": side, "along": along}


def build_sutures(arm: bpy.types.Object, port: dict[str, Vector]) -> None:
    """Surgical thread around the port: short stitches lying on the skin."""
    use("WristPort", "thread")
    centre, normal, side, along = port["centre"], port["normal"], port["side"], port["along"]
    count = 11
    for i in range(count):
        a = math.radians(360.0 * i / count + 11.0)
        radial = side * math.cos(a) + along * math.sin(a)
        twist = radial.cross(normal) * (0.0011 if i % 2 else -0.0009)
        points = []
        for (r, lift) in ((0.0128, 0.0002), (0.0148, 0.0008), (0.0170, 0.0002)):
            probe = centre + radial * r + twist * ((r - 0.0128) / 0.0042) + normal * 0.004
            hit, location, hit_normal, _ = arm.closest_point_on_mesh(probe)
            points.append((location + hit_normal * lift) if hit else probe)
        tube(f"suture{i}", points, 0.00032, 5, "thread")


def build_markers() -> None:
    for sign, tag in ((1.0, "R"), (-1.0, "L")):
        use(f"Vent_{tag}")
        geo.empty(f"Vent_{tag}", (sign * 0.0362, 0.0250, 0.0735), (sign, 0.0, 0.0))


def build_all(arm: bpy.types.Object | None) -> dict[str, Vector]:
    build_receiver()
    build_strips()
    build_rear()
    build_front()
    build_cuff()
    port = build_cables(arm)
    if arm is not None:
        build_sutures(arm, port)
    build_markers()
    return port


# Pivot (node origin) of every glTF node, in the device frame.
PIVOTS: dict[str, Vector] = {
    "Body": Vector((0.0, 0.0, 0.0)),
    "Cuff": Vector((0.0, 0.0, 0.0)),
    "Cables": Vector((0.0, 0.0, 0.0)),
    "Glass": Vector((0.0, 0.0, 0.0)),
    "Arm": Vector((0.0, 0.0, 0.0)),
    "Rod_Past": Vector((0.0, ROD_BASE_Y, ROD_Z["Past"])),
    "Rod_Future": Vector((0.0, ROD_BASE_Y, ROD_Z["Future"])),
    "Tip_Past": Vector((0.0, TIP_BASE_Y, ROD_Z["Past"])),
    "Tip_Future": Vector((0.0, TIP_BASE_Y, ROD_Z["Future"])),
    "Barcode_Past": Vector((0.0, sum(STRIP_Y["Past"]) / 2, STRIP_Z)),
    "Barcode_Future": Vector((0.0, sum(STRIP_Y["Future"]) / 2, STRIP_Z)),
    "Dial_Needle": DIAL_PIVOT,
    "Dial_Knob": KNOB_CENTRE,
    "Rotor": ROTOR_CENTRE,
}

# Parent of every node (None = child of the root "T01").
PARENTS: dict[str, str | None] = {
    "Body": None, "Cuff": None, "Arm": None, "WristPort": None, "Cables": None,
    "Glass": "Body", "Rod_Past": "Body", "Rod_Future": "Body", "Tip_Past": "Rod_Past", "Tip_Future": "Rod_Future",
    "Muzzle_Past": "Tip_Past", "Muzzle_Future": "Tip_Future", "Barcode_Past": "Body", "Barcode_Future": "Body",
    "Dial_Needle": "Body", "Dial_Knob": "Body", "Dial_Face": "Body", "Rotor": "Body", "Vent_L": "Body", "Vent_R": "Body",
}
