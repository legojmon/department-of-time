"""Things in the rooms, timed to how the playtest props move:

- the cabinet eases with exp(-7 t), so its weight arrives about 0.35 s after it starts;
- a door leaf travels 0.75 m in 1.11 s with a smooth start and stop;
- the shutter follows 1 - exp(-2.6 t): most slats run past in the first half second.

The stage may play them against other motions; the doc lists where the main impact sits.
"""

from __future__ import annotations

import numpy as np

from ..cc0 import cut
from ..contact import Hits, bounces, bubbles, cluster, grains, rubbing, smooth_speed, stick_slip
from ..discharge import magnetic_hum
from ..dsp import (
    EPS, SR, bp, convolve, curve_filter, env, fade, hp, lp, mix_at, samples, shaped_noise, times, wander,
)
from ..materials import ICE, Body, housing, plate, spring
from ..room import with_room


def _norm(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + EPS)


def _rms(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(x * x))) + EPS


# --- filing cabinet ----------------------------------------------------------------------


def _cabinet_bodies() -> dict[str, Body]:
    """Loaded with paper, so the big sheets are damped; the drawer fronts ring a bit more."""
    return {
        "side": plate("cabinet_side", (1.32, 0.62), 0.0009, eta=0.019, base_rate=9.0, points=5, seconds=0.9, modal_to=1300.0, dense_to=9000.0, dense_level=0.32),
        "back": plate("cabinet_back", (1.30, 0.88), 0.0007, eta=0.017, base_rate=8.0, points=5, seconds=0.9, modal_to=1100.0, dense_to=9000.0, dense_level=0.28),
        "drawer": plate("cabinet_drawer", (0.83, 0.29), 0.0010, eta=0.015, base_rate=11.0, points=6, seconds=0.6, modal_to=2200.0, dense_to=10000.0, dense_level=0.34),
        "handle": housing("cabinet_handle", [(780, 0.012, 0.6), (1530, 0.011, 1.0), (2740, 0.008, 0.8), (4300, 0.005, 0.5)], 4, 0.1, 0.05),
        "mass": housing("cabinet_mass", [(58, 0.055, 0.8), (83, 0.050, 1.0), (127, 0.036, 0.9), (205, 0.024, 0.6)], 3, 0.4, 0.05),
    }


def _drawers(rng: np.random.Generator, bodies: dict[str, Body], n: int, at: float, level: float, spread: float) -> np.ndarray:
    """Four loaded drawers thrown against their stops, each with its own play and timing."""
    x = np.zeros(n)
    for _ in range(4):
        start = at + abs(float(rng.normal(0.0, spread)))
        hits = bounces(
            rng, start, level * float(rng.uniform(0.45, 1.1)), float(rng.uniform(0.022, 0.058)),
            float(rng.uniform(0.4, 0.58)), float(rng.uniform(0.00018, 0.0004)), -30.0,
        )
        x += bodies["drawer"].strike(rng, hits, n)
        # The handle and its label holder tremble a little after the front.
        x += 0.12 * bodies["handle"].strike(rng, bounces(rng, start + 0.004, level * 0.6, 0.011, 0.5, 90e-6, -24.0), n)
    return x


def _panels(rng: np.random.Generator, bodies: dict[str, Body], hits: Hits, n: int) -> np.ndarray:
    return bodies["side"].strike(rng, hits, n) + 0.8 * bodies["back"].strike(rng, hits, n)


def cabinet_right(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Pulled back upright by its own past: the first quarter second is the ring of the old
    fall running backwards into the scrape of the foot, then the base drops flat."""
    n = samples(1.55)
    bodies = _cabinet_bodies()
    down = 0.375 + float(rng.uniform(-0.02, 0.03))
    x = np.zeros(n)
    past = _panels(rng, bodies, cluster(rng, 0.0, 1.0, 0.0008, 9, 0.02, 0.8), samples(0.3))
    past = (past + 0.6 * _drawers(rng, bodies, samples(0.3), 0.0, 1.0, 0.03))[::-1]
    x[: len(past)] += 0.12 * fade(_norm(past), 0.06, 0.012)
    pivot = smooth_speed(n, [(0, 0.0), (0.012, 0.75), (0.1, 0.55), (0.25, 0.22), (down, 0.05), (down + 0.03, 0)], 0.02)
    creak = stick_slip(rng, pivot, 0.0042, 0.5, 0.0007, 0.55)
    x += 0.16 * _norm(_panels(rng, bodies, creak, n))
    grind = bp(rubbing(rng, pivot, 0.0005), 300.0, 4500.0, 1)
    x += 0.05 * _norm(grind)
    x += 0.24 * _norm(_drawers(rng, bodies, n, 0.03, 0.7, 0.09))
    base = Hits()
    for corner in range(4):
        base.extend(cluster(rng, down + (corner // 2) * float(rng.uniform(0.018, 0.05)) + float(rng.uniform(0, 0.006)), 1.0 - 0.18 * corner, 0.0009, 7, 0.006, 0.6))
    base.extend(bounces(rng, down + 0.085, 0.3, float(rng.uniform(0.05, 0.08)), 0.45, 0.0009, -24.0))
    x += 0.8 * _norm(_panels(rng, bodies, base, n))
    x += 0.62 * _norm(bodies["mass"].strike(rng, base, n))
    x += 0.55 * _norm(_drawers(rng, bodies, n, down + 0.012, 1.0, 0.05))
    x = curve_filter(x, [45, 75, 250, 1200, 4000, 9000, 16000], [-14, -2, 0, 0, -4, -12, -26])
    return with_room(x, "wall", -9.0, 2.0, tail_only=0.6)


def cabinet_fall(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Tips, gathers its drawers and lands flat on its side; then the doors of a dozen loose
    things inside find their places."""
    n = samples(2.1)
    bodies = _cabinet_bodies()
    land = 0.335 + float(rng.uniform(-0.015, 0.025))
    x = np.zeros(n)
    tip = smooth_speed(n, [(0, 0.05), (0.03, 0.25), (0.2, 0.5), (land - 0.03, 0.3), (land, 0.0)], 0.02)
    x += 0.10 * _norm(_panels(rng, bodies, stick_slip(rng, tip, 0.0055, 0.5, 0.0009, 0.6), n))
    x += 0.15 * _norm(_drawers(rng, bodies, n, 0.07, 0.6, 0.06))
    slam = Hits()
    slam.extend(cluster(rng, land, 1.0, 0.0011, 16, 0.014, 0.9))
    slam.extend(cluster(rng, land + float(rng.uniform(0.012, 0.03)), 0.75, 0.0008, 12, 0.012, 0.9))
    slam.extend(bounces(rng, land + float(rng.uniform(0.09, 0.14)), 0.42, float(rng.uniform(0.07, 0.11)), 0.46, 0.0010, -26.0))
    x += 1.0 * _norm(_panels(rng, bodies, slam, n))
    x += 0.85 * _norm(bodies["mass"].strike(rng, slam, n))
    x += 0.62 * _norm(_drawers(rng, bodies, n, land + 0.004, 1.0, 0.035))
    x += 0.24 * _norm(_drawers(rng, bodies, n, land + 0.17, 0.6, 0.12))
    # Files and hanging folders slump: soft, late, papery.
    slump = shaped_noise(rng, n, [80, 200, 900, 3000, 8000], [-10, 0, -3, -12, -30])
    slump *= env(n, [(0, -80), (land, -60), (land + 0.02, 0), (land + 0.14, -9), (land + 0.45, -30), (2.0, -80)])
    x += 0.10 * _norm(slump * np.clip(1 + 0.7 * wander(rng, n, 25.0), 0, 3))
    x = curve_filter(x, [42, 70, 250, 1200, 4000, 9000, 16000], [-14, -2, 0, 0, -4, -12, -26])
    return with_room(x, "wall", -7.0, 2.3, tail_only=0.65)


# --- sliding steel door ------------------------------------------------------------------

DOOR_SECONDS = 1.11
DOOR_TRAVEL = 0.75


def _door_leaf() -> Body:
    return plate("door_leaf", (0.8, 2.6), 0.0016, eta=0.020, base_rate=10.0, points=6, seconds=0.9, modal_to=1000.0, dense_to=7000.0, dense_level=0.3, low_cut=45.0)


def _door_rail() -> Body:
    return housing("door_rail", [(310, 0.03, 0.6), (585, 0.026, 0.9), (960, 0.020, 1.0), (1640, 0.013, 0.8), (2800, 0.007, 0.5), (4600, 0.004, 0.3)], 4, 0.25, 0.04, air=(500.0, 5000.0, 0.006, 0.3))


def _door_motion(rng: np.random.Generator, n: int, begin: float) -> tuple[np.ndarray, np.ndarray]:
    """Speed (m/s) and travel (m) per sample of a leaf that starts at [begin]."""
    t = times(n)
    u = np.clip((t - begin) / DOOR_SECONDS, 0.0, 1.0)
    speed = DOOR_TRAVEL * 6.0 * u * (1.0 - u) / DOOR_SECONDS
    speed = speed * np.clip(1.0 + 0.07 * wander(rng, n, 9.0), 0.6, 1.4)
    return speed, np.cumsum(speed) / SR


def _door_rolling(rng: np.random.Generator, n: int, begin: float) -> np.ndarray:
    """Two leaves on hung rollers: rumble of the tread, a flat on every wheel, rail joints,
    dry bearings, and the leaf itself drumming."""
    x = np.zeros(n)
    leaf, rail = _door_leaf(), _door_rail()
    for which in range(2):
        speed, travel = _door_motion(rng, n, begin + 0.018 * which)
        tread = rubbing(rng, speed, 0.0016, 1.1)
        rumble = leaf.ring([tread, np.roll(tread, 900) * 0.7], n)
        hits = Hits()
        for _wheel in range(4):
            circumference = 0.235 * float(rng.uniform(0.97, 1.03))
            at = float(rng.uniform(0.0, circumference))
            deep = float(rng.uniform(0.35, 1.0))
            while at < travel[-1]:
                when = float(np.searchsorted(travel, at)) / SR
                pace = speed[min(int(when * SR), n - 1)]
                hits.extend(cluster(rng, when, deep * pace * float(rng.uniform(0.7, 1.25)), 0.0006, 3, 0.004, 0.6))
                at += circumference
        for joint in (0.21, 0.58):
            for wheel_at in (0.0, 0.055):
                place = joint + wheel_at
                if place < travel[-1]:
                    when = float(np.searchsorted(travel, place)) / SR
                    pace = speed[min(int(when * SR), n - 1)]
                    hits.extend(cluster(rng, when, 1.9 * pace, 0.00035, 5, 0.003, 0.6))
        dry = grains(rng, lambda t, s=speed: 900.0 * float(s[min(int(t * SR), n - 1)]), 0.0, n / SR, 0.05, (60e-6, 240e-6), 0.8, 1000.0)
        knock = leaf.strike(rng, hits, n) * 0.8 + rail.strike(rng, hits, n) * 0.6
        bearing = rail.strike(rng, dry, n)
        side = 1.0 if which == 0 else 0.8
        x += side * (0.50 * rumble / _rms(rumble) + 0.42 * knock / _rms(knock) + 0.16 * bearing / _rms(bearing))
        squeal = smooth_speed(n, [(0, 0), (begin + 0.25, 0.0), (begin + 0.4, 0.05), (begin + 0.75, 0.03), (begin + 0.95, 0.0)], 0.05)
        dry_pin = rail.strike(rng, stick_slip(rng, squeal * float(rng.uniform(0.3, 1.0)), 0.00016, 0.2, 0.0004, 0.35), n)
        x += side * 0.10 * dry_pin / _rms(dry_pin) * float(rng.uniform(0.3, 1.0))
    return x


def _bolt(rng: np.random.Generator, n: int, at: float, weight: float) -> np.ndarray:
    """A thumb-thick bolt driven through its keep, with a slice of a recorded mechanical door
    for the air around it."""
    rail = _door_rail()
    keep = housing("door_bolt", [(182, 0.030, 0.9), (347, 0.026, 1.0), (640, 0.022, 0.9), (1210, 0.015, 0.8), (2250, 0.010, 0.6), (3900, 0.006, 0.35)], 4, 0.25, 0.03, air=(700.0, 6500.0, 0.006, 0.35))
    slide = smooth_speed(n, [(0, 0), (at, 0.0), (at + 0.01, 0.9), (at + 0.05, 0.7), (at + 0.058, 0.0)], 0.005)
    x = 0.16 * _norm(bp(rubbing(rng, slide, 0.0004), 350.0, 4500.0, 1))
    hits = cluster(rng, at + 0.055, weight, 0.0005, 9, 0.005, 0.6)
    hits.extend(bounces(rng, at + 0.055 + float(rng.uniform(0.015, 0.025)), 0.28 * weight, 0.016, 0.45, 0.0004, -24.0))
    x += 1.0 * _norm(keep.strike(rng, hits, n)) + 0.35 * _norm(rail.strike(rng, hits, n))
    real = hp(cut("DOOR_LIFT", 0.045, 0.045 + float(rng.uniform(0.12, 0.2)), 0.002, 0.08), 180.0)
    mix_at(x, _norm(convolve(cluster(rng, 0.0, 1.0, 0.0004, 4, 0.006, 0.7).render(samples(0.02)), real)), at + 0.052, 0.22)
    return x


def door_open(rng: np.random.Generator, _variant: int) -> np.ndarray:
    n = samples(1.9)
    x = 0.75 * _bolt(rng, n, 0.0, 0.8)
    begin = 0.0
    rolling = _door_rolling(rng, n, begin)
    # Breaking loose: seals and rust let go before the leaf really moves.
    loose = smooth_speed(n, [(0, 0), (0.03, 0.08), (0.16, 0.2), (0.24, 0.0)], 0.02)
    crack = _door_leaf().strike(rng, stick_slip(rng, loose, 0.0035, 0.5, 0.0008, 0.6), n)
    x += 0.20 * _norm(rolling) + 0.16 * _norm(crack)
    x += 0.30 * _norm(rolling) * env(n, [(0, -14), (0.3, 0), (0.85, 0), (1.12, -10), (1.9, -40)])
    stop = begin + DOOR_SECONDS - 0.015
    leaf = _door_leaf()
    hits = Hits()
    for which in range(2):
        hits.extend(cluster(rng, stop + which * float(rng.uniform(0.012, 0.035)), 0.9, 0.0018, 6, 0.008, 0.6))
    hits.extend(bounces(rng, stop + 0.08, 0.2, 0.05, 0.4, 0.0015, -22.0))
    mass = housing("door_mass", [(64, 0.05, 0.9), (98, 0.042, 1.0), (149, 0.03, 0.7)], 2, 0.35, 0.05)
    x += 0.48 * _norm(leaf.strike(rng, hits, n)) + 0.30 * _norm(mass.strike(rng, hits, n))
    x = curve_filter(x, [48, 80, 250, 1200, 4000, 9000, 16000], [-14, -2, 0, 0, -4, -13, -26])
    return with_room(x, "wall", -9.0, 2.0, tail_only=0.6)


def door_close(rng: np.random.Generator, _variant: int) -> np.ndarray:
    n = samples(2.1)
    rolling = _door_rolling(rng, n, 0.0)
    x = 0.42 * _norm(rolling) * env(n, [(0, -6), (0.25, 0), (0.9, 0), (1.12, -12), (2.0, -40)])
    meet = DOOR_SECONDS - 0.02
    leaf = _door_leaf()
    hits = cluster(rng, meet, 1.0, 0.0010, 14, 0.010, 0.85)
    hits.extend(cluster(rng, meet + float(rng.uniform(0.014, 0.03)), 0.55, 0.0009, 8, 0.008, 0.8))
    hits.extend(bounces(rng, meet + 0.075, 0.24, 0.048, 0.42, 0.0010, -24.0))
    mass = housing("door_mass", [(64, 0.05, 0.9), (98, 0.042, 1.0), (149, 0.03, 0.7)], 2, 0.35, 0.05)
    x += 0.9 * _norm(leaf.strike(rng, hits, n)) + 0.62 * _norm(mass.strike(rng, hits, n))
    x += 0.5 * _bolt(rng, n, meet + float(rng.uniform(0.15, 0.21)), 1.0)
    x = curve_filter(x, [48, 80, 250, 1200, 4000, 9000, 16000], [-14, -2, 0, 0, -4, -13, -26])
    return with_room(x, "wall", -7.5, 2.3, tail_only=0.6)


# --- roll-up shutter ---------------------------------------------------------------------

SLATS = 16
ROLL_RATE = 2.6


def _shutter(rng: np.random.Generator, up: bool, jammed: bool = False) -> np.ndarray:
    """Sixteen hooked slats running over a drum. Each one knocks as its hook takes the bend,
    drags its ends along the rails and sets its neighbours off."""
    n = samples(2.5)
    slat = plate("shutter_slat", (3.0, 0.16), 0.0010, eta=0.017, base_rate=14.0, points=8, seconds=0.5, modal_to=2600.0, dense_to=9500.0, dense_level=0.3, low_cut=110.0)
    curtain = plate("shutter_curtain", (3.0, 1.6), 0.0010, eta=0.030, base_rate=16.0, points=4, seconds=0.5, modal_to=900.0, dense_to=5000.0, dense_level=0.3, low_cut=50.0)
    x = np.zeros(n)
    t = times(n)
    speed = 3.3 * ROLL_RATE * np.exp(-ROLL_RATE * t) * np.clip(t / 0.035, 0, 1)
    speed[t > 1.75] *= np.exp(-(t[t > 1.75] - 1.75) / 0.05)
    hooks, chatter = Hits(), Hits()
    for index in range(1, SLATS * 2):
        # Two knocks a slat: the hook, then the belly of the slat meeting the coil.
        share = min(index / (SLATS * 2.0), 0.987)
        when = -np.log(1.0 - share) / ROLL_RATE + float(rng.normal(0.0, 0.004))
        if when < 0.0:
            continue
        pace = np.exp(-ROLL_RATE * when) ** 0.6
        level = (1.0 if index % 2 else 0.55) * pace * float(rng.lognormal(-0.1, 0.4))
        hooks.extend(cluster(rng, when, level, 0.00032, 6, 0.006, 0.7))
        chatter.extend(bounces(rng, when + float(rng.uniform(0.002, 0.012)), 0.35 * level, float(rng.uniform(0.006, 0.018)), 0.52, 0.00016, -20.0))
    knocks = slat.strike(rng, hooks, n) + 0.6 * slat.strike(rng, chatter, n)
    body = curtain.strike(rng, hooks, n)
    scrape = rubbing(rng, speed, 0.0009, 1.0)
    rails = slat.ring([scrape, np.roll(scrape, 1700), np.roll(scrape, 5200)], n)
    drum = housing("shutter_drum", [(76, 0.06, 0.8), (121, 0.05, 1.0), (188, 0.035, 0.8), (330, 0.02, 0.5)], 3, 0.4, 0.05)
    turning = drum.ring([lp(scrape, 500.0)], n)
    x += 0.80 * _norm(knocks) + 0.42 * _norm(body) + 0.20 * _norm(rails) + 0.22 * _norm(turning)
    axle = _door_rail().strike(rng, stick_slip(rng, 0.012 * speed, 0.0009, 0.3, 0.0005, 0.5), n)
    x += 0.07 * _norm(axle)
    bar_at = float(rng.uniform(1.28, 1.42)) if up else float(rng.uniform(1.18, 1.32))
    bar = Hits()
    bar.extend(cluster(rng, bar_at, 1.0, 0.0012, 10, 0.012, 0.8))
    bar.extend(cluster(rng, bar_at + float(rng.uniform(0.02, 0.05)), 0.6, 0.0010, 8, 0.010, 0.8))
    bar.extend(bounces(rng, bar_at + 0.1, 0.2, 0.06, 0.4, 0.0010, -22.0))
    level = 0.42 if up else 0.8
    x += level * _norm(curtain.strike(rng, bar, n)) + 0.6 * level * _norm(drum.strike(rng, bar, n))
    x += 0.3 * level * _norm(slat.strike(rng, bar, n))
    if up:
        # The balance spring in the drum relaxes as the weight goes.
        coil = spring(rng, samples(0.6), float(rng.uniform(41, 47)), 14, 0.16)
        mix_at(x, coil * env(len(coil), [(0, -20), (0.03, 0), (0.6, -14)]), bar_at - 0.02, 0.05)
    if jammed:
        # Something bent gives way before anything moves: the curtain is dragged a hand's
        # width against its rails, then the hook that held it lets go.
        held = float(rng.uniform(0.17, 0.24))
        pull = smooth_speed(n, [(0, 0.05), (0.05, 0.2), (held - 0.02, 0.5), (held, 0.0)], 0.015)
        groan = curtain.strike(rng, stick_slip(rng, pull, 0.0062, 1.0, 0.0011, 0.6), n)
        grate = slat.strike(rng, stick_slip(rng, pull, 0.0024, 0.6, 0.00045, 0.6), n)
        snap = cluster(rng, held, 1.0, 0.00035, 12, 0.008, 0.9)
        x = np.concatenate([np.zeros(samples(held)), x])[:n]
        x += 0.42 * _norm(groan) + 0.22 * _norm(grate)
        x += 0.75 * _norm(slat.strike(rng, snap, n)) + 0.45 * _norm(curtain.strike(rng, snap, n))
    x = curve_filter(x, [48, 85, 250, 1200, 3500, 8000, 16000], [-14, -3, 0, 0, -4, -13, -26])
    return with_room(x, "wall", -9.0, 2.0, tail_only=0.6)


def shutter_up(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _shutter(rng, True)


def shutter_down(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return _shutter(rng, False)


def shutter_unjam(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """The shutter that stuck hours ago breaks loose, then runs up like any other."""
    return _shutter(rng, True, True)


# --- leaning locker ----------------------------------------------------------------------


def _locker_bodies() -> dict[str, Body]:
    """Empty, so it rings longer and higher than the paper-filled cabinet; two thin doors hang
    loose on their hinges."""
    return {
        "shell": plate("locker_shell", (1.8, 0.6), 0.0008, eta=0.011, base_rate=6.0, points=5, seconds=1.2, modal_to=1500.0, dense_to=9000.0, dense_level=0.22),
        "door": plate("locker_door", (1.7, 0.39), 0.0008, eta=0.012, base_rate=8.0, points=6, seconds=0.9, modal_to=2000.0, dense_to=10000.0, dense_level=0.26),
        "latch": housing("locker_latch", [(1120, 0.010, 0.7), (1980, 0.009, 1.0), (3260, 0.006, 0.8), (5200, 0.004, 0.4)], 4, 0.08, 0.05),
        "mass": housing("locker_mass", [(74, 0.045, 1.0), (112, 0.038, 1.0), (178, 0.028, 0.7)], 3, 0.35, 0.05),
    }


def _doors(rng: np.random.Generator, bodies: dict[str, Body], n: int, at: float, level: float) -> np.ndarray:
    """Both doors bang open against their stops and shut again, latches chattering."""
    x = np.zeros(n)
    for _ in range(2):
        start = at + abs(float(rng.normal(0.0, 0.03)))
        flap = bounces(rng, start, level * float(rng.uniform(0.6, 1.1)), float(rng.uniform(0.06, 0.13)), float(rng.uniform(0.45, 0.62)), 0.0003, -28.0)
        x += bodies["door"].strike(rng, flap, n)
        x += 0.16 * bodies["latch"].strike(rng, bounces(rng, start + 0.006, level, 0.019, 0.55, 90e-6, -26.0), n)
    return x


def locker_lean(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """It gives another degree: a creak at the foot and a sheet popping through."""
    n = samples(1.1)
    bodies = _locker_bodies()
    give = smooth_speed(n, [(0, 0.0), (0.03, 0.05), (0.16, 0.02), (0.3, 0.055), (0.62, 0.012), (0.85, 0.0)], 0.03)
    slips = stick_slip(rng, give * float(rng.uniform(0.8, 1.3)), 0.0011, 0.5, 0.0009, 0.7)
    x = 0.6 * _norm(bodies["shell"].strike(rng, slips, n))
    pop = cluster(rng, float(rng.uniform(0.2, 0.55)), 1.0, 0.0016, 4, 0.006, 0.4)
    x += 0.5 * _norm(bodies["door"].strike(rng, pop, n))
    x += 0.07 * _norm(bodies["latch"].strike(rng, grains(rng, lambda t: 14.0 * np.exp(-t / 0.5), 0.02, 0.9, 1.0, (90e-6, 200e-6), 0.8), n))
    x = curve_filter(x, [70, 130, 350, 1500, 4500, 12000], [-14, -3, 0, 0, -6, -24])
    return with_room(x, "near", -10.0, 1.2, tail_only=0.5)


def locker_fall(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Leans past its foot and goes: tin on concrete, doors flying, a hollow box ringing. It
    eases with exp(-8 t), so it lands 0.3 s after it lets go."""
    n = samples(2.3)
    bodies = _locker_bodies()
    land = 0.300 + float(rng.uniform(-0.012, 0.022))
    tip = smooth_speed(n, [(0, 0.05), (0.03, 0.2), (0.15, 0.45), (land - 0.03, 0.3), (land, 0.0)], 0.02)
    x = 0.12 * _norm(bodies["shell"].strike(rng, stick_slip(rng, tip, 0.006, 0.5, 0.0009, 0.6), n))
    x += 0.10 * _norm(bodies["latch"].strike(rng, bounces(rng, 0.09, 1.0, 0.03, 0.6, 90e-6), n))
    slam = cluster(rng, land, 1.0, 0.0008, 18, 0.013, 1.0)
    slam.extend(cluster(rng, land + float(rng.uniform(0.014, 0.035)), 0.7, 0.0007, 12, 0.012, 0.9))
    slam.extend(bounces(rng, land + float(rng.uniform(0.10, 0.16)), 0.5, float(rng.uniform(0.08, 0.12)), 0.5, 0.0008, -28.0))
    x += 1.0 * _norm(bodies["shell"].strike(rng, slam, n)) + 0.5 * _norm(bodies["mass"].strike(rng, slam, n))
    x += 0.75 * _norm(_doors(rng, bodies, n, land + 0.004, 1.0))
    x += 0.22 * _norm(_doors(rng, bodies, n, land + 0.33, 0.5))
    x = curve_filter(x, [48, 85, 250, 1200, 4000, 9000, 16000], [-14, -2, 0, 0, -4, -12, -26])
    return with_room(x, "wall", -8.0, 2.3, tail_only=0.65)


def locker_right(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """The fall taken back: the hollow ring runs in reverse, doors clap to, the foot drops."""
    n = samples(1.6)
    bodies = _locker_bodies()
    down = 0.33 + float(rng.uniform(-0.02, 0.03))
    lead = samples(0.28)
    past = bodies["shell"].strike(rng, cluster(rng, 0.0, 1.0, 0.0008, 10, 0.02, 0.8), lead)
    past = (past + 0.5 * _doors(rng, bodies, lead, 0.0, 1.0))[::-1]
    x = np.zeros(n)
    x[:lead] += 0.14 * fade(_norm(past), 0.06, 0.012)
    pivot = smooth_speed(n, [(0, 0.0), (0.012, 0.7), (0.1, 0.5), (0.22, 0.2), (down, 0.05), (down + 0.03, 0)], 0.02)
    x += 0.15 * _norm(bodies["shell"].strike(rng, stick_slip(rng, pivot, 0.0045, 0.5, 0.0007, 0.6), n))
    foot = Hits()
    for corner in range(4):
        foot.extend(cluster(rng, down + (corner // 2) * float(rng.uniform(0.02, 0.06)), 1.0 - 0.18 * corner, 0.0008, 6, 0.006, 0.6))
    foot.extend(bounces(rng, down + 0.1, 0.3, float(rng.uniform(0.05, 0.09)), 0.45, 0.0008, -24.0))
    x += 0.75 * _norm(bodies["shell"].strike(rng, foot, n)) + 0.42 * _norm(bodies["mass"].strike(rng, foot, n))
    x += 0.6 * _norm(_doors(rng, bodies, n, down + 0.015, 1.0))
    x = curve_filter(x, [48, 85, 250, 1200, 4000, 9000, 16000], [-14, -2, 0, 0, -4, -12, -26])
    return with_room(x, "wall", -9.5, 2.0, tail_only=0.6)


# --- small things ------------------------------------------------------------------------


def clock_tick(rng: np.random.Generator, variant: int) -> np.ndarray:
    """A bureau wall clock: the pallet drops on the wheel, the wheel recoils, the train takes
    up its play. Even variants are the entry pallet, odd ones the exit pallet."""
    n = samples(0.16)
    even = variant % 2 == 0
    case = housing("clock_case", [(385, 0.011, 0.7), (640, 0.010, 1.0), (1180, 0.007, 0.8), (1960, 0.005, 0.6), (3150, 0.0032, 0.35)], 3, 0.09, 0.03, air=(700.0, 5000.0, 0.003, 0.25))
    pallet = housing("clock_pallet", [(2450, 0.0034, 0.9), (3870, 0.0028, 1.0), (5600, 0.0018, 0.5)], 3, 0.04, 0.03)
    hits = cluster(rng, 0.002, 1.0 if even else 0.78, 95e-6, 3, 0.0012, 0.4)
    drop = 0.002 + float(rng.uniform(0.0055, 0.0075) if even else rng.uniform(0.0080, 0.0105))
    hits.extend(cluster(rng, drop, 0.55 if even else 0.85, 130e-6, 3, 0.0014, 0.4))
    hits.extend(cluster(rng, drop + float(rng.uniform(0.004, 0.012)), 0.2, 180e-6, 2, 0.002, 0.5))
    x = 0.55 * pallet.strike(rng, hits, n) + 1.0 * case.strike(rng, hits, n)
    x = curve_filter(x, [150, 350, 1000, 3500, 6500, 14000], [-16, -3, 0, -2, -8, -24])
    return with_room(x, "near", -13.0, 0.35, tail_only=0.4)


def _flexural(rng: np.random.Generator, n: int, metres: float, at: float) -> np.ndarray:
    """A crack heard through the sheet itself: bending waves run faster the higher they are,
    so a click arrives as a short falling sweep."""
    f = np.maximum(np.fft.rfftfreq(n, 1.0 / SR), 20.0)
    delay = at + metres / (2.0 * np.sqrt(2.0 * np.pi * f) * 6.9)
    level = 1.0 / (1.0 + (260.0 / f) ** 4) / (1.0 + (f / 4200.0) ** 3)
    level = level * np.exp(0.5 * np.interp(np.log(f), np.linspace(3, 11, 60), rng.standard_normal(60)))
    return _norm(np.fft.irfft(level * np.exp(-2j * np.pi * f * delay), n))


def _fracture(rng: np.random.Generator, at: float, length_s: float, count: int, contact: float) -> Hits:
    """A running crack: it advances in jumps, most of them tiny, a few that carry."""
    hits = Hits()
    steps = np.sort(rng.beta(0.9, 1.7, count)) * length_s
    sizes = np.minimum((1.0 - rng.random(count)) ** (-1.0 / 1.5), 14.0) / 14.0
    for step, size in zip(steps, sizes):
        hits.add(at + float(step), float(size) * (1.0 if rng.random() < 0.7 else -1.0), contact * float(rng.uniform(0.5, 1.8)))
    return hits


def _ice_sheet() -> Body:
    return plate("ice_sheet", (1.9, 1.4), 0.045, ICE, eta=0.034, base_rate=22.0, points=6, seconds=0.5, modal_to=5000.0, dense_to=9000.0, dense_level=0.6, low_cut=70.0)


_SHARD = housing("ice_shard", [(1680, 0.012, 0.7), (2590, 0.011, 1.0), (3740, 0.008, 0.9), (5350, 0.005, 0.6), (7600, 0.003, 0.3)], 8, 0.1, 0.12)


def ice_crack(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """A sheet taking load: one or two running cracks and their echo along the sheet."""
    n = samples(1.0)
    sheet = _ice_sheet()
    x = np.zeros(n)
    at = 0.003
    for index in range(int(rng.integers(2, 4))):
        length = float(rng.uniform(0.02, 0.09))
        hits = _fracture(rng, at, length, int(rng.integers(26, 60)), 90e-6)
        hits.extend(cluster(rng, at, 0.9, 0.00016, 6, 0.004, 0.8))
        level = 0.75**index * float(rng.uniform(0.7, 1.0))
        x += level * (_norm(sheet.strike(rng, hits, n)) + 0.25 * _norm(_SHARD.strike(rng, hits, n)))
        x += 0.15 * level * _flexural(rng, n, float(rng.uniform(9.0, 24.0)), at)
        at += float(rng.uniform(0.08, 0.26))
    x = curve_filter(x, [70, 140, 600, 3000, 7000, 14000], [-16, -3, 0, 0, -5, -20])
    return with_room(x, "near", -9.0, 1.1, tail_only=0.5)


def ice_break(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Going through: the sheet fails, plates tip and knock, shards skate, water comes up."""
    n = samples(1.9)
    sheet = _ice_sheet()
    x = np.zeros(n)
    fail = float(rng.uniform(0.035, 0.09))
    warn = _fracture(rng, 0.002, fail, 24, 80e-6)
    x += 0.4 * _norm(sheet.strike(rng, warn, n))
    burst = _fracture(rng, fail, 0.13, 130, 110e-6)
    burst.extend(cluster(rng, fail, 1.6, 0.0004, 14, 0.012, 1.2))
    x += 1.0 * _norm(sheet.strike(rng, burst, n)) + 0.3 * _norm(_SHARD.strike(rng, burst, n))
    slabs = Hits()
    for _ in range(int(rng.integers(3, 6))):
        slabs.extend(cluster(rng, fail + float(rng.uniform(0.06, 0.42)), float(rng.uniform(0.35, 0.9)), 0.0007, 7, 0.008, 0.8))
    x += 0.55 * _norm(sheet.strike(rng, slabs, n))
    shards = Hits()
    for _ in range(int(rng.integers(14, 26))):
        start = fail + 0.03 + float(rng.gamma(2.0, 0.14))
        shards.extend(bounces(rng, start, float(rng.lognormal(-0.9, 0.7)), float(rng.uniform(0.02, 0.07)), 0.5, 100e-6, -20.0, 7))
    x += 0.30 * _norm(_SHARD.strike(rng, shards, n))
    slush = shaped_noise(rng, n, [150, 400, 1200, 4000, 9000], [-12, -2, 0, -9, -26])
    slush *= env(n, [(0, -80), (fail, -50), (fail + 0.05, 0), (fail + 0.3, -8), (1.1, -26), (1.85, -70)])
    x += 0.11 * _norm(slush * np.clip(1 + 0.8 * wander(rng, n, 18.0), 0, 3))
    water = bubbles(rng, n, lambda t: 170.0 * np.exp(-max(t - fail - 0.12, 0.0) / 0.42) * (t > fail + 0.05) + 0.01, 1.6, 320.0, 2300.0)
    x += 0.20 * _norm(water)
    x = curve_filter(x, [55, 110, 600, 3000, 7000, 14000], [-14, -2, 0, 0, -5, -20])
    return with_room(x, "near", -8.0, 1.5, tail_only=0.55)


def ice_melt(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """A basin of ice losing its hours at once: it rots, sags and is water within half a
    second, which then slaps about between concrete walls and calms."""
    n = samples(3.0)
    sheet = _ice_sheet()
    give = _fracture(rng, 0.002, 0.42, 150, 170e-6)
    give.extend(cluster(rng, float(rng.uniform(0.07, 0.13)), 1.2, 0.0009, 14, 0.03, 1.3))
    for _ in range(int(rng.integers(3, 6))):
        give.extend(cluster(rng, float(rng.uniform(0.12, 0.5)), float(rng.uniform(0.3, 0.8)), 0.0011, 7, 0.012, 0.9))
    x = 0.85 * _norm(sheet.strike(rng, give, n))
    x += 0.10 * _norm(_SHARD.strike(rng, _fracture(rng, 0.05, 0.6, 60, 110e-6), n))
    # The drop: a broad rush, then slower slaps of the water it has become.
    rush = shaped_noise(rng, n, [90, 220, 600, 1600, 4500, 10000], [-8, 0, 0, -5, -14, -32])
    swell = env(n, [(0, -50), (0.12, -18), (0.32, 0), (0.6, -5), (1.1, -15), (2.0, -30), (2.95, -60)])
    churn = np.clip(1.0 + 0.7 * wander(rng, n, 7.0) + 0.5 * wander(rng, n, 24.0), 0.05, 3.5)
    x += 0.32 * _norm(rush * swell * churn)
    water = bubbles(rng, n, lambda t: 420.0 * np.exp(-(((t - 0.45) / 0.3) ** 2)) + 90.0 * np.exp(-t / 0.7) * (t > 0.2) + 1.5, 2.8, 170.0, 2400.0)
    x += 0.62 * _norm(water)
    x = curve_filter(x, [50, 100, 500, 2500, 6500, 14000], [-14, -2, 0, 0, -6, -22])
    return with_room(x, "near", -8.0, 1.6, tail_only=0.55)


def ice_freeze(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Water given its youth back: crystals race across the basin, the sheet swells against
    the walls and complains, and a last crack runs through it."""
    n = samples(2.2)
    sheet = _ice_sheet()
    x = np.zeros(n)

    def race(t: float) -> float:
        return float(90.0 + 1500.0 * np.exp(-(((t - 0.34) / 0.17) ** 2))) if t < 0.85 else float(90.0 * np.exp(-(t - 0.85) / 0.3))

    crystals = grains(rng, race, 0.0, 1.9, 1.0, (30e-6, 140e-6), 1.0, 1650.0)
    x += 0.36 * _norm(_SHARD.strike(rng, crystals, n) * ramp_in(n))
    x += 0.34 * _norm(sheet.strike(rng, crystals, n))
    swell = smooth_speed(n, [(0, 0.0), (0.1, 0.05), (0.4, 0.5), (0.7, 0.2), (1.1, 0.03), (1.4, 0.0)], 0.04)
    x += 0.42 * _norm(sheet.strike(rng, stick_slip(rng, swell, 0.0095, 1.0, 0.0012, 0.7), n))
    lock = 0.52 + float(rng.uniform(-0.04, 0.06))
    last = _fracture(rng, lock, float(rng.uniform(0.04, 0.1)), 50, 110e-6)
    last.extend(cluster(rng, lock, 1.1, 0.0005, 9, 0.008, 0.9))
    x += 0.8 * _norm(sheet.strike(rng, last, n))
    x += 0.13 * _flexural(rng, n, float(rng.uniform(14.0, 30.0)), lock)
    for _ in range(int(rng.integers(1, 4))):
        late = float(rng.uniform(0.8, 1.7))
        x += float(rng.uniform(0.1, 0.28)) * _norm(sheet.strike(rng, _fracture(rng, late, 0.03, 18, 100e-6), n))
    x = curve_filter(x, [60, 120, 600, 3000, 7000, 14000], [-14, -2, 0, 0, -6, -22])
    return with_room(x, "near", -8.5, 1.5, tail_only=0.55)


def ramp_in(n: int) -> np.ndarray:
    return np.minimum(times(n) / 0.12, 1.0)


def tape_wind(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """The recorder given hours: both spools at three turns a second, the tape's edge
    fluttering between the flanges. Loop of 4 s: twelve turns, and ten of the slower spool."""
    seconds = 4.0
    n = samples(seconds)
    t = times(n)
    deck = housing("tape_deck", [(140, 0.02, 0.6), (265, 0.018, 1.0), (520, 0.013, 0.8), (1050, 0.008, 0.6), (2300, 0.004, 0.35)], 4, 0.15, 0.04)
    motor = shaped_noise(rng, n, [70, 170, 420, 1300, 4000], [-12, -2, 0, -9, -28])
    motor = motor * (1.0 + 0.3 * np.sin(2 * np.pi * 49.0 * t + 0.8 * wander(rng, n, 3.0)))
    x = 0.42 * motor + 0.12 * magnetic_hum(rng, n, (-2, -5, -8, -13, -14, -20), 0.15, periodic=True)
    for turns, rough in ((12, 1.0), (10, 0.7)):
        phase = 2 * np.pi * turns * t / seconds + 0.12 * wander(rng, n, 2.0)
        edge = 0.25 + np.exp(-3.0 * (1.0 - np.cos(phase))) + 0.5 * np.exp(-8.0 * (1.0 - np.cos(phase + 2.2)))
        flap = shaped_noise(rng, n, [250, 700, 1900, 4500, 9000], [-14, -2, 0, -7, -24])
        x += 0.5 * rough * flap * edge * np.clip(1 + 0.6 * wander(rng, n, 45.0), 0, 3)
        ticks = Hits()
        for turn in range(turns):
            for spoke in (0.3, 0.64, 0.97):
                when = (turn + spoke + float(rng.normal(0, 0.012))) * seconds / turns
                ticks.extend(cluster(rng, when, rough * float(rng.lognormal(-0.3, 0.5)), 0.00028, 3, 0.003, 0.7))
        ring = deck.loop(ticks.render(n, wrap=True), turns % 4)
        x += 0.42 * rough * ring / _rms(ring)
    x += 0.10 * shaped_noise(rng, n, [500, 2000, 5000, 9000, 14000], [-18, -3, 0, -4, -18])
    return curve_filter(x, [70, 140, 500, 2500, 6000, 14000], [-14, -3, 0, -1, -6, -20])


def tape_reel(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """A public-address recorder: motor, belt, two reels that each rub once a turn, oxide
    hiss. Loop of 6 s: five turns of one reel, four of the other."""
    seconds = 6.0
    n = samples(seconds)
    t = times(n)
    x = 0.34 * magnetic_hum(rng, n, (-2, -6, -8, -14, -13, -20, -24), 0.12, periodic=True)
    deck = housing("tape_deck", [(140, 0.02, 0.6), (265, 0.018, 1.0), (520, 0.013, 0.8), (1050, 0.008, 0.6), (2300, 0.004, 0.35)], 4, 0.15, 0.04)
    motor = shaped_noise(rng, n, [60, 150, 400, 1200, 4000], [-14, -3, 0, -10, -30])
    motor *= 1.0 + 0.22 * np.sin(2 * np.pi * 24.5 * t + 0.6 * wander(rng, n, 2.0))
    x += 0.32 * motor
    for turns, rough in ((5, 1.0), (4, 0.75)):
        phase = 2 * np.pi * turns * t / seconds
        near = np.exp(-4.0 * (1.0 - np.cos(phase + 0.10 * wander(rng, n, 1.0) + rough)))
        near2 = 0.4 * np.exp(-9.0 * (1.0 - np.cos(phase + 2.4 + rough)))
        rub = shaped_noise(rng, n, [200, 700, 2200, 5000, 10000], [-14, -2, 0, -8, -26])
        x += 0.26 * rough * rub * (0.12 + near + near2) * np.clip(1 + 0.4 * wander(rng, n, 30.0), 0, 3)
        ticks = Hits()
        for turn in range(turns):
            for spoke in (0.31, 0.64, 0.97):
                if rng.random() < 0.75:
                    when = (turn + spoke + float(rng.normal(0, 0.006))) * seconds / turns
                    ticks.extend(cluster(rng, when, rough * float(rng.lognormal(-0.3, 0.5)), 0.0003, 3, 0.003, 0.7))
        x += 0.9 * deck.loop(ticks.render(n, wrap=True), turns % 4)
    belt = grains(rng, lambda s: 26.0, 0.0, seconds, 0.12, (150e-6, 500e-6), 0.9)
    x += deck.loop(belt.render(n, wrap=True), 2)
    x += 0.055 * shaped_noise(rng, n, [500, 2000, 5000, 9000, 14000], [-20, -4, 0, -3, -16])
    return curve_filter(x, [70, 140, 500, 2500, 6000, 14000], [-14, -3, 0, -1, -5, -18])


def cake_decay(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Twelve days of a sponge cake in two seconds: crumb letting go, cream sagging, a skin of
    sugar crazing. Meant to be noticed only with the ear close."""
    n = samples(float(rng.uniform(1.9, 2.5)))
    seconds = n / SR
    crumb = housing("cake_crumb", [(210, 0.0045, 0.8), (430, 0.0035, 1.0), (820, 0.0024, 0.8), (1600, 0.0014, 0.5)], 6, 0.03, 0.12)
    sugar = housing("cake_sugar", [(2300, 0.0012, 0.8), (3800, 0.0009, 1.0), (5900, 0.0006, 0.5)], 6, 0.015, 0.15)
    surge = np.clip(1.0 + 0.9 * wander(rng, n, 2.6), 0.05, 3.5) * np.interp(times(n), [0, 0.12, seconds * 0.5, seconds], [0.2, 1.0, 0.7, 0.05])
    soft = grains(rng, lambda t: 90.0 * float(surge[min(int(t * SR), n - 1)]), 0.0, seconds - 0.1, 0.5, (0.0006, 0.0028), 1.0, 320.0)
    skin = grains(rng, lambda t: 26.0 * float(surge[min(int(t * SR), n - 1)]), 0.0, seconds - 0.1, 0.3, (60e-6, 200e-6), 1.1, 95.0)
    x = 1.0 * crumb.strike(rng, soft, n) + 0.42 * sugar.strike(rng, skin, n)
    sag = shaped_noise(rng, n, [100, 250, 700, 2000, 5000], [-10, 0, -4, -16, -34]) * surge**1.4
    x += 0.22 * _rms(x) * sag * np.clip(1 + 0.8 * wander(rng, n, 14.0), 0, 3)
    wet = bubbles(rng, n, lambda t: 3.2 * float(surge[min(int(t * SR), n - 1)]) + 0.01, seconds - 0.2, 380.0, 1300.0)
    x += 0.35 * _rms(x) * wet / (_rms(wet) + 1e-6) * 0.6
    return curve_filter(x, [90, 180, 600, 2500, 6000, 14000], [-14, -2, 0, -2, -9, -26])
