"""How things touch: contact forces, not sounds.

No real contact is one clean click. A heel, a pawl or a drawer front lands on a few asperities
within milliseconds, chatters, and bounces with a coefficient of restitution that is never
twice the same. [class Hits] collects such micro-impacts as (time, impulse, contact time) and
renders them as a force signal that then drives a resonant body from materials.py. The contact
time sets the brightness: a hard steel edge touches for 60 microseconds, a rubber heel for 3 ms.
"""

from __future__ import annotations

from collections.abc import Callable

import numpy as np

from .dsp import EPS, SR, bp, lp, mix_at, samples


class Hits:
    """A list of micro-impacts, rendered to a force signal with [method render]."""

    def __init__(self) -> None:
        self.t: list[float] = []
        self.a: list[float] = []
        self.tc: list[float] = []

    def add(self, t: float, amp: float, contact_s: float) -> "Hits":
        if t >= 0.0:
            self.t.append(t)
            self.a.append(amp)
            self.tc.append(contact_s)
        return self

    def extend(self, other: "Hits", gain: float = 1.0, shift: float = 0.0) -> "Hits":
        for t, a, tc in zip(other.t, other.a, other.tc):
            self.add(t + shift, a * gain, tc)
        return self

    def render(self, n: int, wrap: bool = False) -> np.ndarray:
        """Force signal of n samples. Each impact is a rounded half-sine pulse of unit area
        times its amplitude, placed between samples. With [wrap] pulses run round the end."""
        out = np.zeros(n)
        for t, a, tc in zip(self.t, self.a, self.tc):
            centre = t * SR
            width = max(tc * SR, 1.6)
            first = int(np.floor(centre))
            k = np.arange(first, first + int(np.ceil(width)) + 2)
            u = (k - centre) / width
            shape = np.where((u > 0.0) & (u < 1.0), np.sin(np.pi * np.clip(u, 0, 1)) ** 1.5, 0.0)
            area = shape.sum()
            if area <= 0.0:
                shape[0], area = 1.0, 1.0
            pulse = a * shape / area
            if wrap:
                np.add.at(out, k % n, pulse)
            else:
                inside = (k >= 0) & (k < n)
                out[k[inside]] += pulse[inside]
        return out

    def split(self, rng: np.random.Generator, parts: int) -> list["Hits"]:
        """Deals the impacts out over several strike points of a body."""
        out = [Hits() for _ in range(parts)]
        for t, a, tc in zip(self.t, self.a, self.tc):
            out[int(rng.integers(parts))].add(t, a, tc)
        return out


def cluster(
    rng: np.random.Generator,
    t0: float,
    amp: float,
    contact_s: float,
    count: int = 6,
    spread_s: float = 0.004,
    spill: float = 0.45,
) -> Hits:
    """One landing: a main impact among [count] asperity contacts within [spread_s]. The
    strongest is not the first, and about [spill] of the impulse goes to the others."""
    hits = Hits()
    lead = float(rng.uniform(0.05, 0.3)) * spread_s
    hits.add(t0 + lead, amp * float(rng.uniform(0.85, 1.1)), contact_s * float(rng.uniform(0.85, 1.2)))
    offsets = np.sort(rng.beta(1.1, 2.4, count)) * spread_s
    weights = rng.lognormal(0.0, 0.7, count)
    weights *= spill / (weights.sum() + EPS)
    for offset, weight in zip(offsets, weights):
        hits.add(
            t0 + float(offset),
            amp * float(weight) * float(rng.uniform(0.7, 1.4)),
            contact_s * float(rng.uniform(0.25, 0.8)),
        )
    return hits


def bounces(
    rng: np.random.Generator,
    t0: float,
    amp: float,
    first_gap_s: float,
    restitution: float,
    contact_s: float,
    floor_db: float = -34.0,
    count: int = 24,
) -> Hits:
    """A part that lands, hops and settles: gaps and impulses shrink by a restitution that
    wanders, with the occasional double contact."""
    hits = Hits()
    t, a, gap = t0, amp, first_gap_s
    floor = abs(amp) * 10.0 ** (floor_db / 20.0)
    for _ in range(count):
        if abs(a) < floor or gap < 0.0008:
            break
        hits.extend(cluster(rng, t, a, contact_s, int(rng.integers(1, 4)), min(gap * 0.3, 0.003)))
        t += gap * float(rng.uniform(0.8, 1.2))
        e = float(np.clip(rng.normal(restitution, 0.12), 0.12, 0.88))
        a *= e
        gap *= e
    return hits


def grains(
    rng: np.random.Generator,
    rate: Callable[[float], float],
    t0: float,
    t1: float,
    amp: float,
    contact_s: tuple[float, float],
    sigma: float = 0.9,
    peak_rate: float | None = None,
) -> Hits:
    """Poisson micro-impacts whose rate (per second) follows [rate]: grit, crumbs, chatter.
    Impulses are log-normal, so a few stand out and most are nearly lost; the rarest are held
    back, because one needle in a texture reads as a fault in the file."""
    hits = Hits()
    top = peak_rate or max(rate(t) for t in np.linspace(t0, t1, 64)) + EPS
    t = t0
    while True:
        t += float(rng.exponential(1.0 / top))
        if t >= t1:
            return hits
        if rng.random() * top <= rate(t):
            hits.add(
                t,
                amp * min(float(rng.lognormal(0.0, sigma)), float(np.exp(1.6 * sigma))) * (1.0 if rng.random() < 0.5 else -1.0),
                float(np.exp(rng.uniform(np.log(contact_s[0]), np.log(contact_s[1])))),
            )


def stick_slip(
    rng: np.random.Generator,
    speed: np.ndarray,
    slip_m: float,
    amp: float,
    contact_s: float,
    irregular: float = 0.45,
) -> Hits:
    """Creak and scrape: a loaded contact creeps with [speed] (m/s, per sample) and lets go
    every [slip_m] metres or so. The breaking load varies from slip to slip, a longer stick
    gives a bigger release, and small after-slips follow."""
    hits = Hits()
    travel = np.cumsum(np.abs(speed)) / SR
    at = float(rng.uniform(0.2, 1.0)) * slip_m
    while at < travel[-1]:
        t = float(np.searchsorted(travel, at)) / SR
        load = max(0.12, 1.0 + irregular * float(rng.standard_normal()))
        hits.add(t, amp * load, contact_s * float(rng.uniform(0.7, 1.5)))
        for _ in range(int(rng.poisson(0.7))):
            hits.add(
                t + float(rng.exponential(0.0014)),
                amp * load * float(rng.uniform(0.08, 0.35)),
                contact_s * float(rng.uniform(0.3, 0.8)),
            )
        at += slip_m * load
    return hits


def rubbing(
    rng: np.random.Generator, speed: np.ndarray, grain_m: float, exponent: float = 1.3
) -> np.ndarray:
    """Force of one rough surface sliding on another at [speed] m/s: noise whose level and
    brightness both follow the speed (cut-off near speed / [grain_m])."""
    n = len(speed)
    white = rng.standard_normal(n)
    level = np.abs(speed) ** exponent
    corner = np.abs(speed) / grain_m
    out = np.zeros(n)
    edges = [120.0, 350.0, 900.0, 2200.0, 5000.0, 11000.0]
    for low, high in zip(edges[:-1], edges[1:]):
        centre = np.sqrt(low * high)
        out += bp(white, low, high) * level / (1.0 + (centre / (corner + 1.0)) ** 2)
    roughness = 1.0 + 0.35 * lp(rng.standard_normal(n), 28.0) * np.sqrt(SR / 56.0)
    return out * np.maximum(roughness, 0.05)


def smooth_speed(n: int, points: list[tuple[float, float]], smooth_s: float = 0.012) -> np.ndarray:
    """A speed curve through (seconds, m/s) points, rounded at the corners."""
    t = np.arange(n) / SR
    raw = np.interp(t, [p[0] for p in points], [p[1] for p in points])
    size = max(3, samples(smooth_s) | 1)
    window = np.hanning(size + 2)[1:-1]
    return np.convolve(np.pad(raw, size // 2, mode="edge"), window / window.sum(), "valid")[:n]


def bubbles(
    rng: np.random.Generator, n: int, rate: Callable[[float], float], end: float, low: float, high: float
) -> np.ndarray:
    """Water closing over something: each trapped bubble rings at its own size and rises a
    little as it nears the surface. Where bubbles are few they are also small and soft."""
    x = np.zeros(n)
    top = max(rate(t) for t in np.linspace(0.0, end, 64)) + EPS
    hits = grains(rng, rate, 0.0, end, 1.0, (1e-4, 2e-4), 0.8)
    for t, a in zip(hits.t, hits.a):
        f = float(np.exp(rng.uniform(np.log(low), np.log(high))))
        tau = 5.5 / f + 0.0015
        k = np.arange(int(min(7 * tau, 0.12) * SR)) / SR
        rise = 1.0 + float(rng.uniform(0.0, 5.0)) * k
        y = np.sin(2 * np.pi * f * k * rise) * np.exp(-k / tau) * np.minimum(k / 0.0006, 1.0)
        mix_at(x, y, t, a * (low / f) ** 0.4 * min(rate(t) / top, 1.0) ** 0.6)
    return x
