"""Loose things that get knocked about, and the fixtures of an office that can be used.

A knock is one landing and what follows it within a tenth of a second: the game reports every
bounce by itself, so a bounce baked into the file would be heard twice. Each surface comes
soft and hard. A faster hit is not only louder: it touches for a shorter time, so it is
brighter, and it wakes more small rattles.
"""

from __future__ import annotations

import numpy as np

from ..contact import Hits, bounces, cluster, grains, rubbing, smooth_speed, stick_slip
from ..discharge import magnetic_hum
from ..dsp import EPS, SR, bp, curve_filter, env, hp, samples, shaped_noise, wander
from ..materials import WOOD, Body, housing, plate
from ..room import hall, with_room
from .ui import _paper


def _norm(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + EPS)


def _rms(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(x * x))) + EPS


def _close(x: np.ndarray, wet_db: float, seconds: float) -> np.ndarray:
    """Small things are heard from an arm's length, so the hall only colours them. A long tail
    in every file would give a switch and a carton the same ending; the bigger and louder the
    thing, the more of the room it is allowed."""
    return with_room(x, "near", wet_db, seconds, tail_only=0.6)


def _slab() -> Body:
    """The floor's own short answer: screed over concrete, all but dead."""
    return housing("things_floor", [(118, 0.010, 0.6), (190, 0.009, 1.0), (325, 0.007, 0.9), (610, 0.004, 0.6)], 3, 0.1, 0.08, air=(200.0, 1800.0, 0.004, 0.25))


def _things(surface: str) -> list[Body]:
    """Two different objects of each kind, so that the takes are not all of one cup."""
    if surface == "ceramic":
        return [
            housing("mug", [(1720, 0.034, 0.7), (2380, 0.028, 1.0), (3910, 0.020, 0.8), (5480, 0.013, 0.6), (7900, 0.008, 0.35)], 5, 0.35, 0.03, air=(900.0, 9000.0, 0.004, 0.35)),
            housing("saucer", [(1180, 0.026, 0.6), (2090, 0.030, 1.0), (3320, 0.022, 0.9), (4870, 0.014, 0.6), (6700, 0.009, 0.4)], 5, 0.35, 0.03, air=(900.0, 9000.0, 0.004, 0.35)),
        ]
    if surface == "steel":
        return [
            plate("steel_tin", (0.17, 0.13), 0.0005, eta=0.010, base_rate=16.0, points=6, seconds=0.5, modal_to=5000.0, dense_to=14000.0, dense_level=0.5, low_cut=250.0),
            housing("steel_flask", [(690, 0.030, 0.8), (1240, 0.034, 1.0), (2170, 0.024, 0.9), (3480, 0.016, 0.7), (5300, 0.010, 0.5), (8100, 0.006, 0.3)], 5, 0.4, 0.03, air=(700.0, 9000.0, 0.005, 0.3)),
        ]
    if surface == "wood":
        return [
            housing("wood_tray", [(410, 0.013, 0.9), (720, 0.011, 1.0), (1190, 0.008, 0.8), (1950, 0.005, 0.5), (3100, 0.003, 0.3)], 5, 0.12, 0.06, air=(400.0, 4500.0, 0.004, 0.35)),
            plate("wood_stool", (0.36, 0.30), 0.016, WOOD, eta=0.040, base_rate=32.0, points=5, seconds=0.25, modal_to=3000.0, dense_to=6000.0, dense_level=0.4, low_cut=120.0),
        ]
    if surface == "plastic":
        return [
            housing("plastic_bin", [(290, 0.014, 0.8), (520, 0.012, 1.0), (930, 0.008, 0.8), (1640, 0.005, 0.6), (2900, 0.003, 0.4)], 5, 0.12, 0.08, air=(500.0, 6000.0, 0.005, 0.5)),
            housing("plastic_cup", [(820, 0.008, 0.9), (1370, 0.007, 1.0), (2280, 0.005, 0.8), (3900, 0.003, 0.5)], 5, 0.08, 0.08, air=(700.0, 7000.0, 0.004, 0.5)),
        ]
    return [
        housing("carton", [(96, 0.018, 0.7), (158, 0.015, 1.0), (247, 0.012, 0.9), (430, 0.007, 0.7), (790, 0.004, 0.4)], 5, 0.15, 0.09, air=(250.0, 3500.0, 0.010, 0.7)),
        housing("carton_small", [(210, 0.012, 0.8), (345, 0.010, 1.0), (560, 0.007, 0.8), (980, 0.004, 0.5)], 5, 0.12, 0.09, air=(350.0, 4500.0, 0.008, 0.7)),
    ]


#: Contact time in seconds (soft hit, hard hit), how much of the floor is heard, how much the
#: thing rattles after it lands, and how much of the room comes back (dB).
_TOUCH: dict[str, tuple[float, float, float, float, float]] = {
    "ceramic": (0.00022, 0.00010, 0.30, 0.55, -21.0),
    "steel": (0.00026, 0.00011, 0.28, 0.70, -20.0),
    "wood": (0.00080, 0.00038, 0.45, 0.35, -21.0),
    "plastic": (0.00070, 0.00030, 0.30, 0.45, -23.0),
    "cardboard": (0.00260, 0.00130, 0.50, 0.15, -25.0),
}


def _knock(rng: np.random.Generator, surface: str, hard: bool, variant: int) -> np.ndarray:
    if surface == "paper":
        return _paper_drop(rng, hard)
    n = samples(0.42)
    soft_s, hard_s, floor, rattle, wet = _TOUCH[surface]
    contact = (hard_s if hard else soft_s) * float(rng.uniform(0.85, 1.2))
    kinds = _things(surface)
    body = kinds[variant % len(kinds)]
    # An edge or a corner touches first; the rest of the rim follows as the thing tips flat.
    at = 0.003
    hits = cluster(rng, at, 1.0, contact, 7 if hard else 4, 0.004, 0.5)
    tip = float(rng.uniform(0.016, 0.042)) * (0.8 if hard else 1.0)
    hits.extend(cluster(rng, at + tip, float(rng.uniform(0.25, 0.6)), contact * 1.2, 4, 0.004, 0.5))
    shiver = bounces(rng, at + tip * float(rng.uniform(1.4, 1.9)), rattle * float(rng.uniform(0.2, 0.42)), float(rng.uniform(0.011, 0.022)), 0.55, contact, -26.0 if hard else -18.0)
    hits.extend(shiver)
    x = _norm(body.strike(rng, hits, n))
    x += floor * (1.0 if hard else 0.7) * _norm(_slab().strike(rng, cluster(rng, at, 1.0, 0.0022 if hard else 0.0034, 5, 0.006, 0.6), n))
    # It scrapes a little way on the grit of the floor before it lies still.
    slide_s = float(rng.uniform(0.05, 0.13)) * (1.3 if hard else 0.8)
    speed = smooth_speed(n, [(0, 0), (at, 0.0), (at + 0.01, 0.6), (at + slide_s, 0.12), (at + slide_s + 0.04, 0.0)], 0.01)
    grit = grains(rng, lambda t: 1500.0 * float(speed[min(int(t * SR), n - 1)]), 0.0, n / SR, 0.3, (contact * 0.6, contact * 2.0), 0.7, 950.0)
    scrape = body.strike(rng, grit, n)
    dust = bp(rubbing(rng, speed, 0.0004), 400.0, 5000.0, 1)
    x += (0.10 if hard else 0.07) * _norm(scrape) + 0.030 * _norm(dust)
    if surface == "cardboard":
        flap = smooth_speed(n, [(0, 0), (at, 0.1), (at + 0.012, 0.6), (at + 0.07, 0.1), (at + 0.12, 0.0)], 0.01)
        x += (0.10 if hard else 0.07) * _norm(_paper(rng, n, flap, 0.00016))
    tilt = [-9, -1, 0, 0, -4, -13] if hard else [-9, 0, 0, -4, -12, -24]
    x = curve_filter(x, [90, 300, 1000, 3500, 9000, 15000], tilt)
    return _close(x, wet, 0.55)


def _paper_drop(rng: np.random.Generator, hard: bool) -> np.ndarray:
    """Soft: a sheet or two sliding to the floor. Hard: a bound file landing flat."""
    n = samples(0.5)
    x = np.zeros(n)
    land = float(rng.uniform(0.03, 0.05))
    fall = smooth_speed(n, [(0, 0.15), (land * 0.7, 0.7), (land + 0.012, 1.0), (land + 0.05, 0.25), (land + (0.12 if hard else 0.24), 0.0)], 0.012)
    x += (0.16 if hard else 0.5) * _norm(_paper(rng, n, fall, 0.00009))
    puff = shaped_noise(rng, n, [110, 280, 900, 3000, 9000], [-5, 0, -4, -14, -30])
    puff *= env(n, [(0, -50), (land - 0.004, -10), (land + 0.004, 0), (land + 0.03, -15), (land + 0.13, -44), (0.5, -80)])
    x += (0.32 if hard else 0.20) * _norm(puff)
    wad = housing("paper_file", [(195, 0.008, 0.8), (430, 0.006, 1.0), (880, 0.004, 0.9), (1750, 0.003, 0.7), (3300, 0.0017, 0.4)], 6, 0.06, 0.12, air=(400.0, 5500.0, 0.008, 0.7))
    sheets = Hits()
    for _ in range(int(rng.integers(3, 6)) if hard else 2):
        late = abs(float(rng.normal(0, 0.005 if hard else 0.018)))
        sheets.extend(cluster(rng, land + late, float(rng.uniform(0.4, 1.0)), 0.0004 if hard else 0.0007, 12, 0.010, 1.3))
    x += (0.85 if hard else 0.30) * _norm(wad.strike(rng, sheets, n))
    if hard:
        x += 0.40 * _norm(_slab().strike(rng, cluster(rng, land + 0.001, 1.0, 0.0034, 6, 0.008, 0.8), n))
        cover = cluster(rng, land + float(rng.uniform(0.04, 0.09)), 0.6, 0.0005, 8, 0.012, 1.0)
        x += 0.16 * _norm(wad.strike(rng, cover, n))
    x = curve_filter(x, [80, 130, 300, 900, 3500, 8000, 14000], [-18, -6, 0, 0, -1, -7, -20])
    return _close(x, -25.0, 0.4)


def knock_recipe(surface: str, hard: bool):
    def recipe(rng: np.random.Generator, variant: int) -> np.ndarray:
        return _knock(rng, surface, hard, variant)

    return recipe


# --- desk drawer -------------------------------------------------------------------------


def _drawer(rng: np.random.Generator, opening: bool) -> np.ndarray:
    """A steel desk drawer on worn slides with pens and clips loose in its tray."""
    n = samples(0.85)
    front = plate("desk_drawer", (0.42, 0.14), 0.0010, eta=0.022, base_rate=22.0, points=5, seconds=0.4, modal_to=3000.0, dense_to=11000.0, dense_level=0.5, low_cut=140.0)
    slide = housing("drawer_slide", [(520, 0.012, 0.8), (940, 0.010, 1.0), (1720, 0.007, 0.8), (3050, 0.005, 0.5), (5200, 0.003, 0.3)], 4, 0.1, 0.06, air=(600.0, 6000.0, 0.004, 0.4))
    desk = housing("drawer_desk", [(104, 0.022, 0.8), (163, 0.018, 1.0), (268, 0.013, 0.8), (450, 0.008, 0.5)], 3, 0.2, 0.06)
    pens = housing("drawer_pens", [(1850, 0.007, 0.8), (2900, 0.006, 1.0), (4350, 0.004, 0.8), (6600, 0.003, 0.5)], 6, 0.06, 0.12)
    run = float(rng.uniform(0.34, 0.44))
    begin = 0.045 if opening else 0.0
    points = [(0, 0), (begin, 0.0), (begin + 0.05, 0.75), (begin + run * 0.6, 0.85 if not opening else 0.6), (begin + run - 0.01, 0.7 if not opening else 0.35), (begin + run, 0.0)]
    speed = smooth_speed(n, points, 0.02) * np.clip(1.0 + 0.16 * wander(rng, n, 14.0), 0.4, 1.6)
    x = np.zeros(n)
    tread = rubbing(rng, speed, 0.0007, 1.1)
    rumble = front.ring([tread, np.roll(tread, 700)], n) + 0.7 * slide.ring([tread], n)
    x += 0.26 * _norm(rumble)
    rollers = stick_slip(rng, speed, 0.011, 0.5, 0.0004, 0.5)
    x += 0.20 * _norm(slide.strike(rng, rollers, n)) + 0.10 * _norm(front.strike(rng, rollers, n))
    stop = begin + run
    if opening:
        catch = cluster(rng, 0.006, 1.0, 0.00025, 5, 0.004, 0.6)
        x += 0.30 * _norm(slide.strike(rng, catch, n))
    hit = cluster(rng, stop, 1.0, 0.0011 if opening else 0.0006, 8, 0.006, 0.7)
    hit.extend(bounces(rng, stop + 0.02, 0.3, 0.022, 0.45, 0.0006, -22.0))
    level = 0.45 if opening else 0.95
    x += level * _norm(front.strike(rng, hit, n)) + 0.55 * level * _norm(desk.strike(rng, hit, n))
    # What lies in the tray keeps going when the drawer stops.
    loose = Hits()
    for _ in range(int(rng.integers(3, 6))):
        loose.extend(bounces(rng, stop + float(rng.uniform(0.004, 0.07)), float(rng.uniform(0.3, 1.0)), float(rng.uniform(0.008, 0.02)), 0.5, 0.00012, -20.0))
    x += 0.13 * _norm(pens.strike(rng, loose, n))
    x = curve_filter(x, [70, 130, 300, 1200, 4000, 9000, 15000], [-14, -4, 0, 0, -1, -6, -18])
    return _close(x, -20.0, 0.6)


def drawer_open(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _drawer(rng, True)


def drawer_close(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _drawer(rng, False)


# --- switch ------------------------------------------------------------------------------


def _switch(rng: np.random.Generator, on: bool) -> np.ndarray:
    """A bakelite tumbler: the finger loads a spring, the dolly goes over, the contact blade
    lands. Off is a little lower and has the blade leave instead."""
    n = samples(0.3)
    shell = housing("switch_shell", [(980, 0.0042, 0.7), (1760, 0.0038, 1.0), (2850, 0.0028, 0.9), (4600, 0.0018, 0.6), (7300, 0.0011, 0.3)], 4, 0.05, 0.05, air=(900.0, 8000.0, 0.002, 0.5))
    box = housing("switch_box", [(235, 0.013, 0.8), (390, 0.011, 1.0), (660, 0.008, 0.7), (1080, 0.005, 0.4)], 3, 0.12, 0.05)
    blade = housing("switch_blade", [(2300, 0.008, 0.7), (3650, 0.007, 1.0), (5900, 0.004, 0.6)], 3, 0.06, 0.04)
    over = 0.030 + float(rng.uniform(-0.006, 0.008))
    press = cluster(rng, over - 0.024, 0.14, 0.0012, 3, 0.006, 0.8)
    snap = cluster(rng, over, 1.0, 0.00013 if on else 0.00017, 5, 0.0016, 0.6)
    snap.extend(cluster(rng, over + float(rng.uniform(0.0035, 0.007)), 0.6, 0.00012, 4, 0.0014, 0.6))
    hits = Hits().extend(press).extend(snap)
    x = 0.8 * _norm(shell.strike(rng, hits, n)) + (0.50 if on else 0.62) * _norm(box.strike(rng, hits, n))
    contact = bounces(rng, over + 0.005, 0.7, 0.0032, 0.5, 60e-6, -20.0) if on else cluster(rng, over - 0.002, 0.5, 80e-6, 3, 0.001, 0.6)
    x += (0.24 if on else 0.13) * _norm(blade.strike(rng, contact, n))
    if on:
        # The tube's starter or the bulb's thread takes the current: barely there.
        tick = grains(rng, lambda t: 60.0 if t > over + 0.02 else 0.0, 0.0, 0.2, 0.25, (50e-6, 120e-6), 0.8, 60.0)
        x += 0.03 * _norm(blade.strike(rng, tick, n))
    x = curve_filter(x, [120, 220, 500, 2000, 5000, 10000, 16000], [-14, -4, 0, 0, -2, -8, -20])
    return _close(x, -24.0, 0.4)


def switch_on(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _switch(rng, True)


def switch_off(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _switch(rng, False)


# --- valve -------------------------------------------------------------------------------


def valve_turn(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """A cast handwheel a quarter turn at a time: dry packing groans on the stem, the threads
    grate, the pipe behind it answers."""
    n = samples(1.25)
    wheel = housing("valve_wheel", [(415, 0.035, 0.8), (870, 0.030, 1.0), (1540, 0.022, 0.8), (2620, 0.014, 0.5), (4300, 0.008, 0.3)], 4, 0.35, 0.03)
    pipe = housing("valve_pipe", [(142, 0.070, 0.8), (231, 0.060, 1.0), (388, 0.050, 0.9), (641, 0.036, 0.7), (1060, 0.022, 0.5)], 4, 0.5, 0.04)
    x = np.zeros(n)
    points = [(0.0, 0.0)]
    at = 0.02
    pulls = int(rng.integers(2, 4))
    for _ in range(pulls):
        length = float(rng.uniform(0.24, 0.36))
        top = float(rng.uniform(0.10, 0.18))
        points += [(at, 0.0), (at + 0.05, top), (at + length * 0.7, top * 0.7), (at + length, 0.0)]
        at += length + float(rng.uniform(0.03, 0.08))
    speed = smooth_speed(n, points, 0.02) * np.clip(1.0 + 0.3 * wander(rng, n, 11.0), 0.1, 2.0)
    groan = stick_slip(rng, speed, float(rng.uniform(0.00042, 0.00062)), 0.5, 0.0006, 0.22)
    grate = stick_slip(rng, speed, 0.0021, 0.6, 0.00035, 0.7)
    voice = pipe.strike(rng, groan, n)
    x += 0.55 * _norm(voice) + 0.24 * _norm(wheel.strike(rng, groan, n)) + 0.34 * _norm(wheel.strike(rng, grate, n))
    x += 0.08 * _norm(bp(rubbing(rng, speed, 0.00008), 500.0, 5000.0, 1))
    play = cluster(rng, 0.018, 1.0, 0.0005, 5, 0.006, 0.6)
    play.extend(cluster(rng, min(at - 0.03, 1.15), 0.6, 0.0007, 5, 0.006, 0.6))
    x += 0.30 * _norm(wheel.strike(rng, play, n)) + 0.24 * _norm(pipe.strike(rng, play, n))
    x = curve_filter(x, [80, 150, 400, 1500, 4000, 9000, 15000], [-14, -4, 0, 0, -2, -9, -20])
    return _close(x, -16.0, 0.9)


# --- waste bin lid -----------------------------------------------------------------------


def _lid(rng: np.random.Generator, opening: bool) -> np.ndarray:
    n = samples(0.8)
    lid = plate("bin_lid", (0.29, 0.27), 0.0006, eta=0.013, base_rate=17.0, points=5, seconds=0.6, modal_to=4200.0, dense_to=13000.0, dense_level=0.5, low_cut=170.0)
    can = housing("bin_can", [(168, 0.040, 0.8), (274, 0.036, 1.0), (455, 0.028, 0.8), (790, 0.018, 0.5)], 4, 0.3, 0.05)
    hinge = housing("bin_hinge", [(1350, 0.012, 0.8), (2240, 0.011, 1.0), (3400, 0.008, 0.7), (5100, 0.005, 0.4)], 3, 0.1, 0.05)
    end = float(rng.uniform(0.20, 0.27)) if opening else float(rng.uniform(0.14, 0.19))
    speed = smooth_speed(n, [(0, 0.0), (0.02, 0.05), (end * 0.6, 0.12), (end, 0.0)], 0.02)
    creak = stick_slip(rng, speed, 0.0006, 0.4, 0.00035, 0.4)
    x = 0.16 * _norm(hinge.strike(rng, creak, n)) + 0.06 * _norm(lid.strike(rng, creak, n))
    if opening:
        hits = cluster(rng, end, 0.8, 0.0007, 5, 0.006, 0.6)
        hits.extend(bounces(rng, end + 0.035, 0.3, 0.038, 0.45, 0.0006, -20.0))
        x += 0.12 * _norm(lid.strike(rng, cluster(rng, 0.008, 1.0, 0.0005, 4, 0.004), n))
    else:
        hits = cluster(rng, end, 1.0, 0.0003, 9, 0.007, 0.8)
        hits.extend(bounces(rng, end + float(rng.uniform(0.02, 0.035)), 0.4, 0.03, 0.5, 0.0003, -26.0))
    x += (0.5 if opening else 0.95) * _norm(lid.strike(rng, hits, n))
    x += (0.22 if opening else 0.55) * _norm(can.strike(rng, hits, n))
    x = curve_filter(x, [80, 160, 400, 1500, 4000, 9000, 15000], [-14, -4, 0, 0, -1, -6, -17])
    return _close(x, -18.0, 0.7)


def lid_open(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _lid(rng, True)


def lid_close(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _lid(rng, False)


# --- telephone ---------------------------------------------------------------------------


def _phone(rng: np.random.Generator, lifting: bool) -> np.ndarray:
    """A heavy desk set: the handset's hollow plastic on two prongs, the hook switch under
    it, and the two gongs inside, which any knock sets murmuring."""
    n = samples(0.75)
    handset = housing("phone_handset", [(430, 0.009, 0.8), (760, 0.008, 1.0), (1290, 0.006, 0.9), (2150, 0.004, 0.6), (3700, 0.0025, 0.35)], 5, 0.09, 0.06, air=(500.0, 5500.0, 0.004, 0.45))
    base = housing("phone_base", [(172, 0.016, 0.8), (288, 0.013, 1.0), (505, 0.009, 0.8), (910, 0.005, 0.5)], 4, 0.14, 0.06, air=(300.0, 3000.0, 0.005, 0.3))
    gongs = housing("phone_gongs", [(1085, 0.20, 0.8), (1312, 0.17, 1.0), (2890, 0.08, 0.5), (3490, 0.07, 0.5), (5410, 0.03, 0.25)], 2, 0.7, 0.002)
    x = np.zeros(n)
    hits = Hits()
    if lifting:
        off = 0.012
        hits.extend(cluster(rng, off, 0.7, 0.0005, 6, 0.008, 0.9))
        hits.extend(cluster(rng, off + float(rng.uniform(0.02, 0.05)), 0.35, 0.0005, 4, 0.006, 0.8))
        hook = off + float(rng.uniform(0.045, 0.07))
    else:
        off = 0.010
        hits.extend(cluster(rng, off, 0.9, 0.0004, 6, 0.005, 0.7))
        hits.extend(cluster(rng, off + float(rng.uniform(0.035, 0.08)), 1.0, 0.0004, 7, 0.006, 0.7))
        hits.extend(bounces(rng, off + 0.10, 0.2, 0.016, 0.45, 0.0004, -18.0))
        hook = off + float(rng.uniform(0.012, 0.03))
    switch = cluster(rng, hook, 1.0, 0.0002, 4, 0.003, 0.6)
    x += 0.9 * _norm(handset.strike(rng, hits, n)) + (0.35 if lifting else 0.6) * _norm(base.strike(rng, hits, n))
    x += 0.28 * _norm(handset.strike(rng, switch, n))
    murmur = gongs.strike(rng, Hits().extend(hits, 0.5).extend(switch), n)
    x += (0.030 if lifting else 0.055) * float(rng.uniform(0.6, 1.3)) * _norm(murmur)
    # The coiled cord brushes along the desk.
    brush = smooth_speed(n, [(0, 0), (0.05, 0.0), (0.12, 0.35 if lifting else 0.12), (0.36, 0.15 if lifting else 0.03), (0.52, 0.0)], 0.03)
    cord = grains(rng, lambda t: 700.0 * float(brush[min(int(t * SR), n - 1)]), 0.0, n / SR, 0.3, (0.0003, 0.0009), 0.8, 250.0)
    x += (0.07 if lifting else 0.03) * _norm(handset.strike(rng, cord, n))
    x = curve_filter(x, [80, 160, 400, 1500, 4000, 9000, 15000], [-15, -4, 0, 0, -2, -9, -20])
    return _close(x, -23.0, 0.45)


def phone_lift(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _phone(rng, True)


def phone_down(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _phone(rng, False)


# --- notes -------------------------------------------------------------------------------


def _page(rng: np.random.Generator, lifting: bool) -> np.ndarray:
    n = samples(0.55)
    if lifting:
        points = [(0, 0), (0.02, 0.25), (0.06, 0.12), (float(rng.uniform(0.12, 0.16)), 0.8), (float(rng.uniform(0.24, 0.3)), 0.2), (0.42, 0.0)]
    else:
        points = [(0, 0.05), (0.07, 0.3), (float(rng.uniform(0.11, 0.14)), 0.9), (0.18, 0.2), (float(rng.uniform(0.28, 0.34)), 0.1), (0.42, 0.0)]
    speed = smooth_speed(n, points, 0.018) * np.clip(1.0 + 0.45 * wander(rng, n, 16.0), 0.05, 2.2)
    x = 0.8 * _norm(_paper(rng, n, speed, 0.00006))
    # One sheet bends as a whole: a low flap under the rustle.
    flap = shaped_noise(rng, n, [130, 260, 700, 2000, 6000], [-8, 0, -4, -16, -32]) * speed**1.5
    x += 0.30 * _norm(flap)
    if not lifting:
        desk = plate("desk_top", (1.2, 0.7), 0.024, WOOD, eta=0.045, base_rate=30.0, points=5, seconds=0.35, modal_to=2500.0, dense_to=5000.0, dense_level=0.5, low_cut=70.0)
        x += 0.16 * _norm(desk.strike(rng, cluster(rng, 0.13, 1.0, 0.0028, 9, 0.016, 1.2), n))
    x = curve_filter(x, [130, 250, 700, 2500, 6000, 10000, 15000], [-16, -5, 0, 0, -2, -7, -18])
    return with_room(x, "arm", -14.0, 0.5, tail_only=0.5)


def page_lift(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _page(rng, True)


def page_down(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _page(rng, False)


# --- the lights while time is moved ------------------------------------------------------


def lights_sag(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Ceiling fittings starved by the tool: the hum drops in level and gains the rasp of
    ballasts on a low line, tubes lose their arc for a cycle or two and strike again."""
    n = samples(6.0)
    dips = np.clip(0.72 + 0.30 * wander(rng, n, 5.0) + 0.14 * wander(rng, n, 13.0), 0.12, 1.3)
    low = magnetic_hum(rng, n, (0.0, -5.0, -9.0, -12.0, -17.0, -21.0), 0.25, periodic=True)
    rasp = magnetic_hum(rng, n, tuple(-10.0 - 0.7 * k + float(rng.uniform(-5, 3)) for k in range(26)), 0.3, periodic=True)
    x = _norm(low) * (0.55 + 0.45 * dips) + 0.42 * _norm(hp(np.tile(rasp, 3), 350.0)[n : 2 * n]) * dips**2
    fitting = plate("light_fitting", (1.2, 0.16), 0.0007, eta=0.022, base_rate=26.0, points=5, seconds=0.4, modal_to=3000.0, dense_to=9000.0, dense_level=0.4, low_cut=160.0)
    strikes = Hits()
    for _ in range(13):
        t = float(rng.uniform(0.0, 6.0))
        for pulse in range(int(rng.integers(1, 4))):
            strikes.extend(cluster(rng, t + pulse / 120.0, float(rng.lognormal(-0.4, 0.5)), 0.00016, 3, 0.002, 0.6))
    ping = fitting.loop(strikes.render(n, wrap=True), 0)
    x += 0.30 * _norm(ping)
    air = shaped_noise(rng, n, [100, 300, 1500, 5000, 12000], [-10, -4, 0, -8, -26])
    x += 0.035 * _norm(air)
    response = np.zeros(n)
    ir = hall("near", 1.2)
    response[: len(ir)] = ir
    wet = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(response), n)
    x = x + 0.5 * _rms(x) * wet / _rms(wet)
    return curve_filter(x, [70, 120, 400, 2000, 5000, 9000, 15000], [-12, -1, 0, 0, -5, -14, -28])
