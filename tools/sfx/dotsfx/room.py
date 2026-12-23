"""The training hall as an echo: an image-source model of 18 x 24 x 9 m of cast concrete.

Every reflection up to a length set by the wanted tail is one mirrored copy of the source.
Seven octave bands each have their own wall absorption and air loss, so the tail darkens the
way a real one does. Two things a bare image model gets wrong are put right: walls with
formwork seams, pilasters and pipes scatter, so arrival times are jittered more with every
bounce and late arrivals lose their common sign.

Only reflections are returned. The recipes add them to the dry sound at a level that suits the
sound's place: a door gets the hall, the tool on the wearer's own arm gets next to none.
"""

from __future__ import annotations

from functools import lru_cache

import numpy as np

from .dsp import EPS, SR, bp, convolve, fade, hp, lp, rng_of, samples

SIZE = (18.0, 24.0, 9.0)
C_AIR = 343.0
BANDS = (125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0)
#: Energy absorption per band: walls and ceiling of cast concrete with seams, openings and a
#: gallery; the floor also carries furniture.
WALL = (0.14, 0.13, 0.12, 0.11, 0.12, 0.14, 0.18)
FLOOR = (0.12, 0.12, 0.13, 0.15, 0.18, 0.22, 0.28)
#: Air absorption in 1/m (energy), 18 degrees C and 60 % humidity.
AIR = (0.0001, 0.0003, 0.0006, 0.0010, 0.0022, 0.0062, 0.0210)
#: Source and listener positions in metres from the south-west floor corner.
PLACES: dict[str, tuple[tuple[float, float, float], tuple[float, float, float]]] = {
    "feet": ((9.1, 13.0, 0.06), (9.0, 13.1, 1.62)),
    "arm": ((9.25, 12.7, 1.35), (9.0, 13.1, 1.62)),
    "near": ((7.4, 9.6, 1.1), (9.0, 13.1, 1.62)),
    "wall": ((9.4, 23.3, 1.3), (8.6, 14.4, 1.62)),
}


#: Longest tail computed for each place, in seconds; shorter ones are cut from it.
LONGEST = {"feet": 1.0, "arm": 0.5, "near": 1.6, "wall": 2.4}


def hall(place: str, seconds: float) -> np.ndarray:
    """Reflections of the hall for a place in [constant PLACES], scaled so that the direct
    sound would be 1 and counted from its arrival, faded out over the last third."""
    response = _reflections(place, max(seconds, LONGEST[place]))
    return fade(response[: samples(seconds)], 0.0, seconds * 0.35)


@lru_cache(maxsize=None)
def _reflections(place: str, seconds: float) -> np.ndarray:
    source, listener = (np.array(p) for p in PLACES[place])
    rng = rng_of("room", place)
    reach = C_AIR * seconds
    direct = float(np.linalg.norm(source - listener))
    axes = []
    for axis in range(3):
        count = int(np.ceil(reach / (2.0 * SIZE[axis]))) + 1
        n = np.repeat(np.arange(-count, count + 1), 2)
        flip = np.tile([0, 1], 2 * count + 1)
        position = 2.0 * n * SIZE[axis] + np.where(flip == 0, source[axis], -source[axis])
        axes.append((position - listener[axis], np.abs(n - flip), np.abs(n)))
    dx, dy, dz = np.meshgrid(axes[0][0], axes[1][0], axes[2][0], indexing="ij")
    distance = np.sqrt(dx * dx + dy * dy + dz * dz)
    low = axes[2][1][None, None, :]
    side = (
        (axes[0][1] + axes[0][2])[:, None, None]
        + (axes[1][1] + axes[1][2])[None, :, None]
        + axes[2][2][None, None, :]
    )
    keep = (distance < reach + direct) & (distance > direct + 1e-6)
    distance = distance[keep]
    side = np.broadcast_to(side, keep.shape)[keep]
    low = np.broadcast_to(low, keep.shape)[keep]
    bounces = side + low
    jitter = rng.standard_normal(len(distance)) * 0.00013 * np.minimum(bounces, 12)
    when = np.maximum((distance - direct) / C_AIR + jitter, 0.0003) * SR
    sign = np.where(rng.random(len(distance)) < np.clip((bounces - 2) * 0.14, 0.0, 0.5), -1.0, 1.0)
    index = np.floor(when).astype(int)
    part = when - index
    n = samples(seconds) + 2
    good = index < n - 1
    out = np.zeros(n)
    for band, centre in enumerate(BANDS):
        level = (
            sign
            * (1.0 - WALL[band]) ** (side / 2.0)
            * (1.0 - FLOOR[band]) ** (low / 2.0)
            * np.exp(-AIR[band] * distance / 2.0)
            * direct
            / distance
        )
        line = np.bincount(index[good], (level * (1.0 - part))[good], n)
        line += np.bincount(index[good] + 1, (level * part)[good], n)
        if band == 0:
            line = lp(line, centre * 1.414, 2)
        elif band == len(BANDS) - 1:
            line = lp(hp(line, centre / 1.414, 2), 14000.0, 1)
        else:
            line = bp(line, centre / 1.414, centre * 1.414, 1)
        out += line
    return hp(out, 70.0, 2)


def with_room(
    x: np.ndarray, place: str, wet_db: float, seconds: float, tail_only: float = 1.0
) -> np.ndarray:
    """[x] plus its reflections at [wet_db] relative to what the hall physically returns.
    [tail_only] scales what arrives after 60 ms against the early reflections. The result is
    longer than x by the length of the tail."""
    shaped = hall(place, seconds)
    split = samples(0.06)
    if tail_only != 1.0 and len(shaped) > split:
        curve = np.ones(len(shaped))
        curve[split:] = tail_only
        size = samples(0.02)
        curve = np.convolve(np.pad(curve, size, mode="edge"), np.ones(2 * size + 1) / (2 * size + 1), "valid")
        shaped *= curve
    # What is still ringing when x runs out must not be cut off: that is an audible tick.
    x = fade(x, 0.0, min(0.07, 0.25 * len(x) / SR))
    wet = convolve(x, shaped) * 10.0 ** (wet_db / 20.0)
    wet[: len(x)] += x
    return wet


def reverberation_time(place: str = "wall", seconds: float = 2.4) -> dict[float, float]:
    """T60 of the model per octave band from its Schroeder decay (for the notes and the QA)."""
    response = _reflections(place, seconds)
    out = {}
    for centre in BANDS:
        line = bp(response, centre / 1.414, centre * 1.414, 2)
        curve = np.cumsum(line[::-1] ** 2)[::-1]
        level = 10.0 * np.log10(curve / curve[0] + EPS)
        a, b = np.argmax(level < -5.0), np.argmax(level < -20.0)
        out[centre] = round(float((b - a) / SR * 4.0), 2)
    return out
