"""Office shoes with a hard rubber heel on trowelled concrete and on 5 mm steel deck plate.

A step is not one event: the heel lands (several contacts within a few milliseconds), the
sole rolls or slaps down 40 to 85 ms later, grit is crushed under both, and the push-off
scuffs. The left foot is planted, the right one is a little lazier: less heel, a later toe and
a longer scuff. Running shortens the roll and hardens the heel.
"""

from __future__ import annotations

import numpy as np

from ..cc0 import cut
from ..contact import Hits, bounces, bubbles, cluster, grains, rubbing, smooth_speed
from ..dsp import bp, convolve, curve_filter, env, hp, lp, samples, shaped_noise, wander
from ..materials import ICE, Body, housing, plate
from ..room import with_room


def _shoe(side: str) -> tuple[Body, Body]:
    shift = 1.0 if side == "l" else 1.07
    heel = housing(
        f"shoe_heel_{side}",
        [
            (92 * shift, 0.017, 1.0),
            (158 * shift, 0.013, 1.0),
            (290 * shift, 0.0095, 0.75),
            (610 * shift, 0.006, 0.55),
            (1180 * shift, 0.0042, 0.5),
            (2150 * shift, 0.0022, 0.24),
            (3500 * shift, 0.0019, 0.24),
        ],
        points=4,
        seconds=0.12,
        spread=0.06,
        air=(700.0, 6500.0, 0.0034, 0.55),
    )
    sole = housing(
        f"shoe_sole_{side}",
        [
            (135 * shift, 0.012, 0.45),
            (400 * shift, 0.0075, 0.65),
            (880 * shift, 0.0048, 0.8),
            (1650 * shift, 0.0034, 0.65),
            (2800 * shift, 0.0021, 0.4),
        ],
        points=4,
        seconds=0.12,
        spread=0.08,
        air=(600.0, 5500.0, 0.0065, 0.8),
    )
    return heel, sole


_GRIT = housing(
    "grit",
    [(1900, 0.0013, 0.7), (3100, 0.001, 1.0), (4700, 0.0007, 0.8), (7300, 0.0005, 0.4)],
    points=4,
    seconds=0.02,
    spread=0.16,
)


def _deck() -> Body:
    return plate(
        "deck_plate", (1.15, 0.78), 0.005, eta=0.034, base_rate=24.0, points=5, seconds=0.7,
        modal_to=3000.0, dense_to=9000.0, dense_level=0.7, low_cut=70.0,
    )


def _step_forces(
    rng: np.random.Generator, side: str, running: bool
) -> tuple[Hits, Hits, float, float]:
    """Heel and sole contacts, the moment the sole lands and how much the foot scuffs."""
    lazy = side == "r"
    contact = float(rng.uniform(0.0009, 0.0015) if running else rng.uniform(0.0014, 0.0023))
    firmness = float(rng.uniform(0.75, 1.1)) * (0.82 if lazy else 1.0)
    heel = cluster(rng, 0.004, firmness, contact, int(rng.integers(6, 12)), 0.0065, 0.5)
    if rng.random() < 0.45:
        # The heel's outer edge touches first and the rest follows.
        edge = cluster(rng, 0.004, 0.3 * firmness, contact * 0.7, 3, 0.003)
        heel = heel.__class__().extend(edge).extend(heel, 1.0, float(rng.uniform(0.004, 0.011)))
    gap = rng.uniform(0.034, 0.052) if running else rng.uniform(0.060, 0.088)
    toe = 0.004 + float(gap) * (1.08 if lazy else 1.0)
    weight = float(rng.uniform(0.4, 0.75) if running else rng.uniform(0.22, 0.5))
    sole = Hits()
    # The sole unrolls: contacts spread over its length instead of one slap.
    for part in range(int(rng.integers(3, 6))):
        sole.extend(
            cluster(
                rng, toe + part * float(rng.uniform(0.003, 0.0085)), weight * 0.75**part,
                contact * float(rng.uniform(1.2, 2.2)), int(rng.integers(3, 7)), 0.006, 0.7,
            )
        )
    return heel, sole, toe, (1.5 if lazy else 0.8) * float(rng.uniform(0.6, 1.4))


def _grit(rng: np.random.Generator, n: int, toe: float, amount: float) -> np.ndarray:
    def rate(t: float) -> float:
        heel = np.exp(-max(t - 0.004, 0.0) / 0.012) * (t > 0.004)
        roll = np.exp(-(((t - toe - 0.012) / 0.022) ** 2))
        leave = 0.35 * np.exp(-(((t - toe - 0.075) / 0.03) ** 2))
        return float(420.0 * heel + 520.0 * roll + 300.0 * leave) + 6.0

    hits = grains(rng, rate, 0.004, toe + 0.15, 0.8 * amount, (45e-6, 200e-6), 0.65, 900.0)
    return _GRIT.strike(rng, hits, n)


def _scuff(rng: np.random.Generator, n: int, toe: float, speed: float) -> np.ndarray:
    start = toe + float(rng.uniform(-0.004, 0.012))
    curve = smooth_speed(
        n,
        [
            (0.0, 0.0), (start, 0.0), (start + 0.014, 0.42 * speed),
            (start + 0.04, 0.16 * speed), (start + 0.066, 0.3 * speed), (start + 0.11, 0.0),
        ],
        0.014,
    )
    return rubbing(rng, curve, 0.00016)


def concrete_step(rng: np.random.Generator, side: str, running: bool) -> np.ndarray:
    n = samples(0.34)
    heel_body, sole_body = _shoe(side)
    heel, sole, toe, scuffing = _step_forces(rng, side, running)
    x = 1.0 * heel_body.strike(rng, heel, n)
    x += 0.8 * sole_body.strike(rng, sole, n)
    x += 0.11 * _grit(rng, n, toe, 1.0)
    x += 0.0045 * scuffing * _scuff(rng, n, toe, 1.35 if running else 1.0) / 0.02
    x = curve_filter(x, [60, 110, 400, 1500, 5000, 9000, 16000], [-8, -1, 0, 1, -2, -8, -20])
    return with_room(x, "feet", -9.0, 0.55, tail_only=0.35)


def steel_step(rng: np.random.Generator, side: str, running: bool) -> np.ndarray:
    n = samples(0.55)
    heel_body, sole_body = _shoe(side)
    heel, sole, toe, scuffing = _step_forces(rng, side, running)
    shoe = 0.6 * heel_body.strike(rng, heel, n) + 0.5 * sole_body.strike(rng, sole, n)
    deck = _deck()
    both = Hits().extend(heel).extend(sole, 0.7)
    plate_sound = deck.strike(rng, both, n)
    # The plate lifts off its joists and chatters back onto the bolts.
    rattle = Hits()
    for start, level in ((0.010, 0.10), (toe + 0.012, 0.06)):
        rattle.extend(
            bounces(rng, start + float(rng.uniform(0, 0.012)), level * float(rng.uniform(0.4, 1.6)),
                    float(rng.uniform(0.009, 0.026)), 0.5, 110e-6)
        )
    plate_sound += 0.55 * deck.strike(rng, rattle, n)
    # A recorded step on metal, struck again by this step's own contacts.
    real = hp(cut("FOOT_METAL", 0.004, float(rng.uniform(0.16, 0.30)), 0.0004, 0.05), 90.0)
    force = both.render(samples(0.2))
    recorded = convolve(force, real, n)
    x = 0.55 * shoe / _rms(shoe) + 1.0 * plate_sound / _rms(plate_sound) + 0.7 * recorded / _rms(recorded)
    x += 0.10 * _grit(rng, n, toe, 1.0) / 0.05
    x += 0.10 * scuffing * bp(_scuff(rng, n, toe, 1.0), 900.0, 6000.0) / 0.02
    x = curve_filter(x, [60, 120, 400, 1000, 2500, 6000, 10000, 16000], [-10, -3, -1, 1, 3, 0, -5, -14])
    return with_room(x, "feet", -10.0, 0.6, tail_only=0.35)


def ice_step(rng: np.random.Generator, side: str, running: bool) -> np.ndarray:
    """A hard heel on a thick frozen basin: the shoe, the sheet answering low, frost."""
    n = samples(0.4)
    heel_body, sole_body = _shoe(side)
    heel, sole, toe, scuffing = _step_forces(rng, side, running)
    x = 1.0 * heel_body.strike(rng, heel, n) + 0.7 * sole_body.strike(rng, sole, n)
    sheet = plate("ice_sheet", (1.9, 1.4), 0.045, ICE, eta=0.034, base_rate=22.0, points=6, seconds=0.5, modal_to=5000.0, dense_to=9000.0, dense_level=0.6, low_cut=70.0)
    answer = sheet.strike(rng, Hits().extend(heel).extend(sole, 0.6), n)
    frost = grains(rng, lambda t: 700.0 * np.exp(-max(t - toe, 0.0) / 0.03) * (t > 0.004) + 5.0, 0.004, toe + 0.15, 1.0, (25e-6, 90e-6), 1.0, 720.0)
    x = x / _rms(x) + 0.75 * answer / _rms(answer) + 0.10 * _GRIT.strike(rng, frost, n) / 0.05
    x += 0.09 * scuffing * _scuff(rng, n, toe, 1.3) / 0.02
    x = curve_filter(x, [60, 110, 400, 1500, 5000, 9000, 16000], [-8, -1, 0, 1, -2, -8, -20])
    return with_room(x, "feet", -9.0, 0.55, tail_only=0.35)


def water_step(rng: np.random.Generator, side: str, running: bool) -> np.ndarray:
    """A shoe into a hand's depth of water: the slap, water thrown aside, bubbles closing in,
    and the drip off the sole as it leaves."""
    n = samples(0.62)
    heel_body, sole_body = _shoe(side)
    heel, sole, toe, _scuffing = _step_forces(rng, side, running)
    shoe = lp(0.8 * heel_body.strike(rng, heel, n) + 0.8 * sole_body.strike(rng, sole, n), 1500.0)
    throw = shaped_noise(rng, n, [150, 400, 1100, 3000, 7000, 14000], [-10, -1, 0, -5, -14, -32])
    length = float(rng.uniform(0.045, 0.085))
    throw *= env(n, [(0, -40), (0.006, -4), (0.02, 0), (toe, -5), (toe + 0.015, -1), (toe + length, -14), (toe + 0.3, -44), (0.6, -80)])
    throw *= np.clip(1.0 + 0.7 * wander(rng, n, 60.0) + 0.4 * wander(rng, n, 15.0), 0.03, 3.5)
    drops = bubbles(rng, n, lambda t: 380.0 * np.exp(-(((t - toe - 0.03) / 0.06) ** 2)) + 60.0 * np.exp(-t / 0.2), 0.5, 380.0, 3200.0)
    x = 0.8 * shoe / _rms(shoe) + 1.0 * throw / _rms(throw) + 0.75 * drops / _rms(drops)
    x = curve_filter(x, [60, 120, 500, 2500, 6000, 14000], [-10, -2, 0, 0, -5, -20])
    return with_room(x, "feet", -9.0, 0.6, tail_only=0.4)


def _rms(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(x * x))) + 1e-12


def cloth(rng: np.random.Generator, n: int, motion: np.ndarray) -> np.ndarray:
    """A wool-blend suit moving: thousands of fibre contacts, louder and brighter with speed,
    gathering in folds."""
    folds = np.clip(1.0 + 0.8 * wander(rng, n, 42.0) + 0.5 * wander(rng, n, 11.0), 0.0, 4.0)
    white = rng.standard_normal(n)
    speckle = np.abs(rng.standard_normal(n)) ** 2.2
    weave = lp(white * speckle, 5200.0, 1)
    soft = bp(weave, 280.0, 1500.0, 1) + 0.55 * bp(weave, 1500.0, 5200.0, 1) * np.sqrt(motion)
    return soft * motion**1.2 * folds


def takeoff(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Leaving the ground: the soles press and scrape free, the jacket follows. No voice."""
    n = samples(0.42)
    push = float(rng.uniform(0.045, 0.075))
    heel_body, sole_body = _shoe("l" if rng.random() < 0.5 else "r")
    press = cluster(rng, 0.003, 0.35, 0.004, 5, 0.012, 0.8)
    leave = Hits()
    for foot in (0.0, float(rng.uniform(0.006, 0.02))):
        leave.extend(cluster(rng, push + foot, 0.4 * float(rng.uniform(0.7, 1.2)), 0.0021, 6, 0.010, 0.8))
    x = 0.7 * heel_body.strike(rng, press, n) + 1.0 * sole_body.strike(rng, leave, n)
    drag = smooth_speed(
        n, [(0, 0), (0.008, 0.1), (push, 0.75 * float(rng.uniform(0.8, 1.2))), (push + 0.03, 0.0)], 0.012
    )
    x += 0.012 * rubbing(rng, drag, 0.00014) / 0.02
    x += 0.05 * _grit(rng, n, push, 1.0)
    swing = smooth_speed(
        n,
        [(0, 0.05), (push * 0.7, 0.5), (push + 0.05, 1.0), (push + 0.13, 0.45), (push + 0.24, 0.2), (0.41, 0)],
        0.03,
    )
    coat = cloth(rng, n, swing)
    x += 0.055 * coat / (_rms(coat) + 1e-9)
    x = curve_filter(x, [60, 120, 500, 3000, 7000, 14000], [-10, -2, 0, 0, -6, -18])
    return with_room(x, "feet", -11.0, 0.45, tail_only=0.35)


def landing(rng: np.random.Generator, hard: bool) -> np.ndarray:
    """Both feet, never at the same time, then the weight, the coat and (hard) the tool's
    straps and buckles catching up."""
    n = samples(0.75 if hard else 0.5)
    x = np.zeros(n)
    second = float(rng.uniform(0.007, 0.032))
    order = ["l", "r"] if rng.random() < 0.5 else ["r", "l"]
    contact = float(rng.uniform(0.0011, 0.0016) if hard else rng.uniform(0.0021, 0.0034))
    for index, side in enumerate(order):
        heel_body, sole_body = _shoe(side)
        at = 0.004 + index * second
        ball = cluster(rng, at, 1.0 if index == 0 else 0.85, contact, 9, 0.010, 0.7)
        settle = cluster(rng, at + float(rng.uniform(0.018, 0.045)), 0.7, contact * 1.3, 8, 0.012, 0.6)
        x += 0.8 * sole_body.strike(rng, ball, n) + 0.95 * heel_body.strike(rng, settle, n)
    weight = housing(
        "body_weight", [(68, 0.034, 1.0), (104, 0.026, 0.9), (171, 0.016, 0.5)], 2, 0.25, 0.05
    )
    drop = cluster(rng, 0.012 + second, 1.0, 0.006, 4, 0.02, 0.6)
    x += (0.85 if hard else 0.32) * weight.strike(rng, drop, n)
    x += (0.16 if hard else 0.09) * _grit(rng, n, 0.03 + second, 1.0)
    slide = smooth_speed(n, [(0, 0), (0.02, 0.0), (0.035, 0.45 if hard else 0.25), (0.09, 0.0)], 0.014)
    x += 0.010 * rubbing(rng, slide, 0.00016) / 0.02
    fall = smooth_speed(n, [(0, 0.3), (0.04, 1.0), (0.11, 0.35), (0.22, 0.12), (0.4, 0.0)], 0.03)
    coat = cloth(rng, n, fall)
    x += (0.05 if hard else 0.04) * coat / (_rms(coat) + 1e-9)
    if hard:
        buckle = housing(
            "strap_buckle", [(1450, 0.012, 0.6), (2380, 0.009, 1.0), (3900, 0.006, 0.7), (6100, 0.004, 0.4)],
            4, 0.08, 0.03,
        )
        loose = Hits()
        for _ in range(int(rng.integers(2, 5))):
            loose.extend(
                bounces(rng, float(rng.uniform(0.02, 0.13)), float(rng.uniform(0.3, 1.0)), 0.017, 0.45, 90e-6)
            )
        x += 0.035 * buckle.strike(rng, loose, n)
    x = curve_filter(x, [50, 80, 400, 2000, 6000, 14000], [-9, -1, 0, 0, -5, -18])
    return with_room(x, "feet", -7.0 if hard else -10.0, 0.95 if hard else 0.5, tail_only=0.5)


def step_recipe(surface: str, gait: str, side: str):
    make = {"steel": steel_step, "ice": ice_step, "water": water_step}.get(surface, concrete_step)

    def recipe(rng: np.random.Generator, _variant: int) -> np.ndarray:
        return make(rng, side, gait == "run")

    return recipe


def land_soft(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return landing(rng, False)


def land_hard(rng: np.random.Generator, _variant: int) -> np.ndarray:
    return landing(rng, True)
