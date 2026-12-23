"""High voltage in air, as a crowd of small explosions.

An arc fed from the mains strikes, dies at the zero crossing and strikes again 120 times a
second. Where in each half-cycle it strikes depends on how long and hot the channel is, so the
timing jitters, half-cycles are missed and others strike two or three times. The channel
stretches for a tenth of a second or so, getting louder and later, then snaps back to a
shorter path with a bright crack. Each strike is a pressure pulse of some tens of microseconds;
what gives an arc its voice is the crowd, the body of the thing it jumps from, and the hiss of
corona between strikes. There is no oscillator anywhere in here.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from .dsp import EPS, SR, bp, hp, lp, samples, times, wander

HALF_CYCLES = 120.0


@dataclass
class Strikes:
    """Discharges as (time, strength, width) arrays."""

    t: np.ndarray
    a: np.ndarray
    w: np.ndarray

    def pressure(self, n: int, wrap: bool = False) -> np.ndarray:
        """Pressure pulses: a steep positive front, then a longer, shallower rarefaction."""
        out = np.zeros(n)
        for t, a, w in zip(self.t, self.a, self.w):
            at = t * SR
            first = int(np.floor(at))
            k = np.arange(first, first + int(9.0 * w * SR) + 3)
            u = np.maximum((k - at) / (w * SR), 0.0)
            pulse = a * ((1.0 - 0.62 * u) * np.exp(-0.62 * u) * (u > 0.0))
            if wrap:
                np.add.at(out, k % n, pulse)
            else:
                inside = (k >= 0) & (k < n)
                out[k[inside]] += pulse[inside]
        return out


def strikes(
    rng: np.random.Generator,
    seconds: float,
    intensity: np.ndarray,
    restrikes: float = 1.4,
    misfire: float = 0.16,
    stretch_s: float = 0.11,
    width_s: tuple[float, float] = (24e-6, 80e-6),
    stray_rate: float = 60.0,
) -> Strikes:
    """Discharge times for [seconds] of arc. [intensity] (0..1, sampled at 1 kHz) scales how
    many half-cycles fire and how hard; [stretch_s] is the mean life of one channel before it
    snaps to a new path."""
    t, a, w = [], [], []

    def level(at: float) -> float:
        return float(intensity[min(int(at * 1000.0), len(intensity) - 1)])

    channel_start, channel_life = 0.0, float(rng.exponential(stretch_s)) + 0.02
    half = 0
    while half / HALF_CYCLES < seconds:
        start = half / HALF_CYCLES
        half += 1
        power = level(start)
        if start > channel_start + channel_life:
            # The channel lets go and strikes across the shortest gap: a bright double crack.
            channel_start, channel_life = start, float(rng.exponential(stretch_s)) + 0.02
            for _ in range(int(rng.integers(2, 5))):
                t.append(start + float(rng.exponential(0.0007)))
                a.append(power * float(rng.lognormal(0.75, 0.5)))
                w.append(float(rng.uniform(width_s[0], width_s[1] * 0.8)))
        if power <= 0.01 or rng.random() < misfire + 0.5 * (1.0 - power) ** 2:
            continue
        age = min((start - channel_start) / max(channel_life, 0.02), 1.0)
        phase = 0.18 + 0.2 * age + 0.07 * float(rng.standard_normal())
        for index in range(1 + int(rng.poisson(restrikes * power))):
            when = start + np.clip(phase, 0.02, 0.95) / HALF_CYCLES
            t.append(when)
            swing = np.sin(np.pi * np.clip(phase, 0.05, 0.95))
            a.append(power * swing * (0.55 + 0.6 * age) * float(rng.lognormal(-0.25, 0.62)) * 0.8**index)
            w.append(float(np.exp(rng.uniform(np.log(width_s[0]), np.log(width_s[1])))) * (1 + 0.5 * age))
            phase += float(rng.exponential(0.16)) + 0.02
    for when in np.sort(rng.random(rng.poisson(stray_rate * seconds)) * seconds):
        if rng.random() < level(when):
            t.append(float(when))
            a.append(level(when) * float(rng.lognormal(-1.2, 0.8)))
            w.append(float(rng.uniform(18e-6, 45e-6)))
    signs = np.where(rng.random(len(t)) < 0.8, 1.0, -1.0)
    return Strikes(np.array(t), np.array(a) * signs, np.array(w))


def corona(
    rng: np.random.Generator, n: int, intensity: np.ndarray, periodic: bool = False
) -> np.ndarray:
    """The frying hiss between strikes: air noise that swells with each half-cycle, unevenly.
    [intensity] is per sample."""
    white = rng.standard_normal(n)
    if periodic:
        white = np.concatenate([white[-4096:], white])
        air = (bp(white, 1800.0, 9500.0, 1) + 0.35 * bp(white, 500.0, 1800.0, 1))[4096:]
    else:
        air = bp(white, 1800.0, 9500.0, 1) + 0.35 * bp(white, 500.0, 1800.0, 1)
    phase = np.pi * HALF_CYCLES * times(n) + 0.35 * wander(rng, n, 9.0)
    swell = np.abs(np.sin(phase)) ** 2.4
    breath = np.clip(1.0 + 0.45 * wander(rng, n, 7.0) + 0.3 * wander(rng, n, 60.0), 0.05, 3.0)
    y = air * (0.18 + 0.82 * swell) * breath * intensity
    return y / (np.sqrt(np.mean(air * air)) + EPS)


def magnetic_hum(
    rng: np.random.Generator,
    n: int,
    levels_db: tuple[float, ...],
    unsteady: float = 0.18,
    base_hz: float = 120.0,
    periodic: bool = False,
) -> np.ndarray:
    """Iron under alternating current: harmonics of 120 Hz whose levels wander separately,
    plus the chatter of loose laminations near each current peak. In a periodic hum every
    partial closes on itself at the loop point."""
    seconds = n / SR
    out = np.zeros(n)
    t = times(n)
    for index, level in enumerate(levels_db):
        f = base_hz * (index + 1)
        if periodic:
            f = round(f * seconds) / seconds
        drift = 0.05 * (index + 1) * wander(rng, n, 1.3)
        swing = np.clip(1.0 + unsteady * wander(rng, n, 3.0), 0.1, 2.0)
        out += 10.0 ** (level / 20.0) * swing * np.sin(
            2.0 * np.pi * f * t + drift + float(rng.uniform(0.0, 2.0 * np.pi))
        )
    peaks = np.abs(np.sin(np.pi * base_hz * t)) ** 14
    loose = np.clip(0.4 + 0.6 * wander(rng, n, 5.0), 0.0, 2.0)
    out += 0.16 * peaks * loose * bp(rng.standard_normal(n), 700.0, 3200.0, 1)
    return out


def real_pops(recording: np.ndarray, threshold: float = 0.12, length_s: float = 0.011) -> list[np.ndarray]:
    """Cuts the separate pops out of a recording of discharges, each with a short tail, so
    they can be scattered as grains. Loudness is evened out; colour is left alone."""
    x = hp(recording, 260.0)
    found: list[np.ndarray] = []
    level = np.abs(x)
    at = 0
    size, before = samples(length_s), samples(0.0009)
    while at < len(x) - size:
        ahead = np.nonzero(level[at : len(x) - size] > threshold)[0]
        if len(ahead) == 0:
            break
        peak = at + int(ahead[0])
        peak += int(np.argmax(level[peak : peak + samples(0.0015)]))
        start = max(0, peak - before)
        cut = x[start : start + size].copy()
        cut[: before // 2] *= np.linspace(0.0, 1.0, before // 2)
        cut *= np.exp(-np.maximum(np.arange(size) - before, 0) / (0.35 * size))
        cut[-samples(0.002) :] *= np.linspace(1.0, 0.0, samples(0.002))
        found.append(cut / (np.max(np.abs(cut)) + EPS))
        at = peak + samples(0.009)
    return found


def scatter(
    rng: np.random.Generator, n: int, pops: list[np.ndarray], when: Strikes, share: float, wrap: bool = False
) -> np.ndarray:
    """Puts a random recorded pop on about [share] of the strongest strikes, each played with
    its own tilt so that a handful of recordings does not repeat audibly."""
    out = np.zeros(n)
    if len(when.t) == 0 or not pops:
        return out
    limit = np.quantile(np.abs(when.a), 1.0 - share)
    for t, a in zip(when.t, when.a):
        if abs(a) < limit:
            continue
        grain = pops[int(rng.integers(len(pops)))]
        grain = grain[: int(len(grain) * float(rng.uniform(0.45, 1.0)))]
        colour = float(rng.uniform(-0.75, 0.45))
        grain = grain - colour * np.concatenate([[0.0], grain[:-1]])
        k = np.arange(len(grain)) + int(t * SR)
        if wrap:
            np.add.at(out, k % n, a * grain)
        else:
            inside = k < n
            out[k[inside]] += a * grain[inside]
    return lp(out, 11000.0, 1)
