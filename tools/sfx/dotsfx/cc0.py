"""The CC0 recordings some sounds borrow from (audio/source/freesound_cc0, see its
sources.json). They are 32 kHz copies made from MP3 previews, so nothing above 14 kHz in them
is trusted: they give texture and measured decays, and the models give the top."""

from __future__ import annotations

from functools import lru_cache
from pathlib import Path

import numpy as np
from scipy import signal

from .dsp import SR, fade, read_wav, samples

FOLDER = Path(__file__).resolve().parents[3] / "audio" / "source" / "freesound_cc0"


@lru_cache(maxsize=None)
def recording(name: str) -> np.ndarray:
    """A whole recording as 48 kHz mono."""
    x, rate, _ = read_wav(FOLDER / f"{name}.wav")
    return signal.resample_poly(x, SR, rate) if rate != SR else x


def cut(name: str, start_s: float, end_s: float, in_s: float = 0.001, out_s: float = 0.01) -> np.ndarray:
    """A faded slice of a recording."""
    return fade(recording(name)[samples(start_s) : samples(end_s)], in_s, out_s)
