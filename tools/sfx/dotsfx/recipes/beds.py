"""Rooms with nobody making a sound. Stereo loops, periodic by construction: every noise is
made in the frequency domain at the loop's own length and every hum partial closes on itself,
so there is no crossfade to hear. They are kept free of events that could be recognised the
second time round; what happens in a room is the stage's job."""

from __future__ import annotations

import numpy as np

from ..cc0 import recording
from ..discharge import magnetic_hum
from ..dsp import EPS, SR, curve_filter, samples, shaped_noise, wander
from ..room import hall


def _rms(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(x * x))) + EPS


def _cloud(rng: np.random.Generator, n: int, source: np.ndarray, grain_s: float = 2.6) -> np.ndarray:
    """An endless version of a recorded noise: long pieces from random places laid over each
    other with equal-power slopes, running round the end of the loop."""
    count = int(np.ceil(n / (samples(grain_s) / 2)))
    hop = n / count
    size = int(2 * hop)
    slope = np.sin(np.pi * (np.arange(size) + 0.5) / size)
    out = np.zeros(n)
    for index in range(count):
        start = int(rng.integers(0, len(source) - size))
        piece = source[start : start + size] * slope
        if rng.random() < 0.5:
            piece = piece[::-1]
        at = int(index * hop)
        head = min(size, n - at)
        out[at : at + head] += piece[:head]
        out[: size - head] += piece[head:]
    return out / _rms(out)


def _in_hall(x: np.ndarray, place: str, wet: float) -> np.ndarray:
    """Circular convolution with the hall, so the loop stays closed."""
    response = hall(place, 1.6)
    padded = np.zeros(len(x))
    padded[: len(response)] = response[: len(x)]
    y = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(padded), len(x))
    return x * (1.0 - wet) + wet * y / _rms(y) * _rms(x)


def room_tone(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """The training hall: forty-year-old ballasts and a ventilation duct behind the wall."""
    n = samples(24.0)
    channels = []
    duct_common = shaped_noise(rng, n, [40, 80, 160, 400, 1200, 4000, 10000], [-9, -1, 0, -5, -15, -30, -50])
    cabin = recording("TRAIN_CABIN")
    ballasts = [
        magnetic_hum(rng, n, tuple(-3.0 - 1.4 * k + float(rng.uniform(-5, 4)) for k in range(18)), 0.12, periodic=True)
        for _ in range(3)
    ]
    for side in range(2):
        air = _cloud(rng, n, cabin)
        air = curve_filter(air, [40, 90, 180, 500, 1200, 3000, 8000, 14000], [-20, -8, -2, 0, -6, -15, -30, -50])
        own = shaped_noise(rng, n, [60, 140, 350, 900, 2500, 7000, 14000], [-12, -3, 0, -4, -13, -26, -46])
        breath = np.clip(1.0 + 0.10 * wander(rng, n, 0.4) + 0.05 * wander(rng, n, 2.0), 0.5, 1.6)
        vent = (0.75 * air / _rms(air) + 0.55 * own + 0.45 * duct_common) * breath
        # One fitting is nearer each ear, the third is overhead.
        hum = 1.0 * ballasts[side] + 0.45 * ballasts[1 - side] + 0.6 * ballasts[2]
        hum = _in_hall(hum, "wall" if side == 0 else "near", 0.55)
        hum = curve_filter(hum, [100, 200, 900, 2500, 5000, 10000], [-5, -2, 0, -3, -12, -34])
        channels.append(vent / _rms(vent) + 0.30 * hum / _rms(hum))
    return np.stack(channels, axis=1)


def shaft(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Ninety metres of open shaft: air moving slowly past ledges, the far machinery felt
    more than heard. Nothing below 45 Hz: that would only eat headroom."""
    n = samples(24.0)
    t_common = shaped_noise(rng, n, [30, 48, 75, 130, 260, 700, 2000, 8000], [-24, -6, 0, -3, -9, -20, -34, -60])
    cabin = recording("TRAIN_CABIN")
    channels = []
    ledges = [(118, 9.0), (171, 11.0), (243, 10.0), (347, 12.0), (505, 13.0)]
    moods = [np.clip(0.8 + 0.8 * wander(rng, n, 0.35), 0.0, 3.0) for _ in ledges]
    for _side in range(2):
        x = 0.9 * t_common
        own = shaped_noise(rng, n, [35, 60, 110, 240, 600, 1800, 7000], [-20, -4, 0, -6, -15, -30, -56])
        x = x + 0.7 * own * np.clip(1.0 + 0.22 * wander(rng, n, 0.5), 0.4, 1.8)
        for (centre, q), mood in zip(ledges, moods):
            low, high = centre / (1 + 1 / q), centre * (1 + 1 / q)
            moan = shaped_noise(rng, n, [low / 2, low, centre, high, high * 2], [-34, -9, 0, -9, -34])
            x = x + 0.16 * (118 / centre) ** 0.35 * moan * mood
        far = _cloud(rng, n, cabin, 3.4)
        far = curve_filter(far, [40, 90, 220, 700, 2000, 8000], [-14, -3, 0, -10, -24, -55])
        x = x + 0.4 * far / _rms(far)
        drizzle = shaped_noise(rng, n, [400, 1200, 3500, 8000, 14000], [-20, -4, 0, -8, -26])
        x = x + 0.022 * drizzle * np.clip(1.0 + 0.4 * wander(rng, n, 1.0), 0.0, 3.0)
        channels.append(x / _rms(x))
    return np.stack(channels, axis=1)


def frozen_street(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """16:47 above ground. Nothing moves, so nothing sounds: only the pressure of air that has
    stopped, and the ear's own floor."""
    n = samples(20.0)
    common = shaped_noise(rng, n, [60, 110, 220, 500, 1100, 2500, 6000, 14000], [-20, -6, 0, -3, -9, -17, -25, -38])
    channels = []
    for _side in range(2):
        own = shaped_noise(rng, n, [70, 140, 300, 700, 1800, 5000, 14000], [-20, -5, 0, -4, -11, -20, -34])
        still = np.clip(1.0 + 0.05 * wander(rng, n, 0.25), 0.8, 1.2)
        x = (0.75 * common + 0.65 * own) * still
        channels.append(x / _rms(x))
    return np.stack(channels, axis=1)
