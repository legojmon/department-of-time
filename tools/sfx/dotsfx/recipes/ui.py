"""Paper, ink and a desk. These play on the UI bus, close and without the hall: they belong to
the form in the wearer's hands, not to the room."""

from __future__ import annotations

import numpy as np

from ..cc0 import cut
from ..contact import Hits, cluster, grains, rubbing, smooth_speed
from ..dsp import EPS, SR, bp, convolve, curve_filter, env, fade, hp, lp, mix_at, samples, shaped_noise, wander
from ..materials import WOOD, housing, plate

#: The three stamps in the recording, from the handle taking up to the pad letting go.
STAMPS = ((0.026, 0.150), (0.340, 0.488), (0.548, 0.672))


def _norm(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + EPS)


def _desk() -> object:
    return plate("desk_top", (1.2, 0.7), 0.024, WOOD, eta=0.045, base_rate=30.0, points=5, seconds=0.35, modal_to=2500.0, dense_to=5000.0, dense_level=0.5, low_cut=70.0)


def _paper(rng: np.random.Generator, n: int, speed: np.ndarray, grain_m: float = 0.00007) -> np.ndarray:
    """A sheet moving: friction of its fibres and the crackle of the sheet buckling."""
    rub = rubbing(rng, speed, grain_m, 1.1)
    peak = float(np.max(speed)) + EPS
    sheet = housing("paper_sheet", [(760, 0.0022, 0.5), (1650, 0.0017, 0.9), (2900, 0.0012, 1.0), (4600, 0.0008, 0.7), (6900, 0.0006, 0.35)], 6, 0.02, 0.18)
    buckle = grains(rng, lambda t: 420.0 * float(speed[min(int(t * SR), n - 1)]) / peak, 0.0, n / SR, 0.4, (40e-6, 220e-6), 1.0, 430.0)
    # A sheet that has nearly stopped only ticks faintly; at full level that is a click.
    buckle.a = [a * (float(speed[min(int(t * SR), n - 1)]) / peak) ** 0.8 for t, a in zip(buckle.t, buckle.a)]
    crackle = sheet.strike(rng, buckle, n)
    return 0.6 * rub / (np.sqrt(np.mean(rub**2)) + EPS) + 0.5 * crackle / (np.sqrt(np.mean(crackle**2)) + EPS)


def _stamp(rng: np.random.Generator, variant: int, heavy: bool) -> np.ndarray:
    n = samples(0.55 if heavy else 0.40)
    x = np.zeros(n)
    start, end = STAMPS[variant % len(STAMPS)]
    start += float(rng.uniform(-0.002, 0.004))
    strike = cut("TERMINAL_STAMP", start, end, 0.003, 0.03)
    main = int(np.argmax(np.abs(strike))) / SR
    # Each impression lands in its own way: the recording is re-struck by a short cluster.
    press = cluster(rng, 0.0, 1.0, 0.00018 if heavy else 0.00012, 4, 0.0035, float(rng.uniform(0.15, 0.4)))
    body = _norm(convolve(press.render(samples(0.012)), strike))
    colour = [[90, 300, 900, 2500, 6000, 12000], (rng.uniform(-2.2, 2.2, 6) - np.array([0, 0, 0, 0, 1, 5])).tolist()]
    body = curve_filter(np.concatenate([body, np.zeros(2048)]), *colour)
    mix_at(x, body, 0.0, 0.85)
    desk = _desk()
    hit = cluster(rng, main, 1.0, 0.0021 if heavy else 0.0028, 6, 0.007, 0.6)
    x += (0.62 if heavy else 0.34) * _norm(desk.strike(rng, hit, n))
    knee = housing("desk_frame", [(96, 0.016, 0.6), (147, 0.014, 0.9), (228, 0.011, 0.8), (355, 0.008, 0.5)], 2, 0.25, 0.05)
    if heavy:
        x += 0.30 * _norm(knee.strike(rng, cluster(rng, main + 0.001, 1.0, 0.004, 3, 0.006), n))
    # Tacky rubber leaves the paper and the sheet settles back.
    peel_at = main + float(rng.uniform(0.085, 0.14))
    peel = smooth_speed(n, [(0, 0), (peel_at, 0.0), (peel_at + 0.012, 0.5), (peel_at + 0.05, 0.12), (peel_at + 0.09, 0.0)], 0.01)
    x += (0.035 if heavy else 0.028) * _norm(_paper(rng, n, peel))
    pins = Hits()
    for _ in range(int(rng.integers(1, 4))):
        pins.extend(cluster(rng, main + float(rng.uniform(0.02, 0.1)), float(rng.uniform(0.2, 0.7)), 0.0005, 3, 0.003, 0.5))
    x += 0.05 * desk.strike(rng, pins, n)
    return curve_filter(x, [60, 100, 220, 500, 2500, 7000, 14000], [-20, -9, -3, 0, 0, -4, -16])


def stamp_heavy(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Objective done: the department's stamp, brought down hard."""
    return _stamp(rng, variant, True)


def stamp_light(rng: np.random.Generator, variant: int) -> np.ndarray:
    """Menu choice: a clerk's small stamp."""
    return _stamp(rng, variant + 1, False)


def row_focus(rng: np.random.Generator, variant: int) -> np.ndarray:
    """The pen's tip or a paper edge passing a ruled line: a breath of friction, no click."""
    n = samples(0.11)
    length = float(rng.uniform(0.030, 0.060))
    peak = float(rng.uniform(0.25, 0.7)) * length
    speed = smooth_speed(n, [(0.0, 0.0), (0.003, 0.05), (0.003 + peak, 0.32), (0.003 + length, 0.04), (0.02 + length, 0.0)], 0.007)
    if variant % 2 == 0:
        x = _paper(rng, n, speed, 0.00005)
    else:
        nib = housing("pen_nib", [(1350, 0.003, 0.6), (2650, 0.0022, 1.0), (4300, 0.0015, 0.7)], 3, 0.03, 0.08)
        tip = grains(rng, lambda t: 2600.0 * float(speed[min(int(t * SR), n - 1)]), 0.0, 0.1, 0.3, (60e-6, 260e-6), 0.7, 900.0)
        x = nib.strike(rng, tip, n)
        x = x / (np.sqrt(np.mean(x**2)) + EPS) + 0.7 * _paper(rng, n, speed, 0.00008)
    return curve_filter(x, [200, 600, 1500, 4500, 8000, 14000], [-22, -6, 0, 0, -6, -20])


def pause_slap(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """A few sheets put down flat: air pressed out ahead of them, the slap, the corner that
    comes down last."""
    n = samples(0.46)
    land = float(rng.uniform(0.045, 0.07))
    x = np.zeros(n)
    fall = smooth_speed(n, [(0, 0.05), (land * 0.6, 0.6), (land, 1.0), (land + 0.01, 0.1), (land + 0.05, 0.0)], 0.01)
    x += 0.06 * _norm(_paper(rng, n, fall))
    puff = shaped_noise(rng, n, [120, 300, 1000, 3500, 9000], [-6, 0, -3, -12, -28])
    puff *= env(n, [(0, -44), (land - 0.004, -9), (land + 0.003, 0), (land + 0.03, -15), (land + 0.12, -42), (0.46, -80)])
    x += 0.30 * _norm(puff)
    sheets = Hits()
    for _ in range(int(rng.integers(3, 6))):
        sheets.extend(cluster(rng, land + abs(float(rng.normal(0, 0.0045))), float(rng.uniform(0.4, 1.0)), 0.00035, 14, 0.009, 1.4))
    slab = housing("paper_stack", [(240, 0.0065, 0.8), (520, 0.005, 1.0), (1050, 0.0038, 0.9), (2050, 0.0027, 0.7), (3700, 0.0016, 0.45)], 6, 0.05, 0.12, air=(500.0, 6500.0, 0.0085, 0.75))
    x += 0.85 * _norm(slab.strike(rng, sheets, n))
    x += 0.34 * _norm(_desk().strike(rng, cluster(rng, land + 0.001, 1.0, 0.0034, 8, 0.009, 0.8), n))
    corner = cluster(rng, land + float(rng.uniform(0.045, 0.1)), 0.5, 0.0004, 8, 0.012, 1.0)
    x += 0.13 * _norm(slab.strike(rng, corner, n))
    slide = smooth_speed(n, [(0, 0), (land + 0.02, 0.0), (land + 0.05, 0.22), (land + 0.13, 0.05), (land + 0.2, 0.0)], 0.02)
    x += 0.035 * _norm(_paper(rng, n, slide))
    return curve_filter(x, [70, 110, 220, 600, 3000, 7000, 14000], [-20, -8, -2, 0, 0, -5, -18])
