"""The last stage, the same for every file: level, peaks, a noise floor and clean ends."""

from __future__ import annotations

import numpy as np

from .catalog import Sound
from .dsp import (
    EPS, SR, db, fade, hp, integrated, limit, momentary_max, rng_of, samples, saturate, shaped_noise, to_db,
    true_peak_db,
)

CEILING_DB = -1.6
#: Level of the recorder's own noise under a one-shot, relative to full scale.
FLOOR_DB = -75.0


def seed_name(sound: Sound, variant: int) -> tuple[str, int]:
    return (f"sfx/v1/{sound.id}", variant)


def measure(sound: Sound, x: np.ndarray) -> float:
    """The loudness the catalogue speaks of: integrated for loops, momentary for one-shots."""
    return integrated(x) if sound.loop else momentary_max(x)


def _trim(x: np.ndarray, below_db: float = -58.0) -> np.ndarray:
    """Cuts the end where the sound has sunk [below_db] under its peak for good."""
    size = samples(0.01)
    level = np.sqrt(np.convolve(x * x, np.ones(size) / size, "same"))
    alive = np.nonzero(level > np.max(level) * db(below_db))[0]
    return x[: min(len(x), int(alive[-1]) + samples(0.05))]


def _zero_start(x: np.ndarray) -> np.ndarray:
    """Turns a loop so that it begins on a quiet rising zero crossing."""
    mono = x if x.ndim == 1 else x.mean(axis=1)
    rising = np.nonzero((mono[:-1] <= 0.0) & (mono[1:] > 0.0))[0]
    calm = rising[np.argmin(np.abs(mono[rising]) + np.abs(mono[rising + 1]))]
    return np.roll(x, -int(calm), axis=0)


def finish(sound: Sound, variant: int, raw: np.ndarray) -> np.ndarray:
    rng = rng_of(*seed_name(sound, variant), "master")
    if sound.loop:
        x = raw - raw.mean(axis=0)
        x = x * db(sound.level - integrated(np.concatenate([x, x[: samples(1.0)]])))
        peak = true_peak_db(x)
        if peak > CEILING_DB:
            x = _limit_loop(x)
        return _zero_start(x)
    x = hp(raw, sound.hp, 2)
    x = _trim(x)
    x = saturate(x, sound.drive)
    x = fade(x, 0.0006, min(0.12, 0.3 * len(x) / SR))
    for _ in range(4):
        x = x * db(sound.level - momentary_max(x))
        if true_peak_db(x) <= CEILING_DB:
            break
        x = limit(x, CEILING_DB - 0.2)
    if true_peak_db(x) > CEILING_DB:
        x = x * db(CEILING_DB - true_peak_db(x))
    floor = shaped_noise(rng, len(x), [40, 120, 500, 3000, 12000, 20000], [2, 6, 2, 0, -3, -14])
    floor = fade(floor * db(FLOOR_DB), min(0.008, len(x) / SR * 0.2), min(0.14, len(x) / SR * 0.4))
    y = x + floor
    y -= y.mean()
    return fade(y, 0.0005, 0.004)


def _limit_loop(x: np.ndarray) -> np.ndarray:
    """Limits a loop as if it had been running for ever."""
    margin = samples(0.05)
    if x.ndim == 2:
        return x * db(CEILING_DB - true_peak_db(x))
    long = np.concatenate([x[-margin:], x, x[:margin]])
    return limit(long, CEILING_DB - 0.2)[margin:-margin]


def render(sound: Sound, variant: int) -> np.ndarray:
    raw = sound.recipe(rng_of(*seed_name(sound, variant)), variant)
    return finish(sound, variant, raw)


def headroom_note(x: np.ndarray) -> str:
    return f"{to_db(np.max(np.abs(x)) + EPS):.1f} dBFS"
