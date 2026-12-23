"""Signal building blocks: seeded generators, filters, shaped noise, loudness and WAV output.

Everything is float64 mono at 48 kHz unless a function says otherwise. Functions that take a
generator never create their own, so a sound is a pure function of its seed.
"""

from __future__ import annotations

import hashlib
import struct
from pathlib import Path

import numpy as np
from scipy import fft as sfft
from scipy import signal

SR = 48_000
EPS = 1e-12


def seed_of(*key: object) -> int:
    """A stable 63-bit seed for a tuple of names and numbers (Python's hash() is salted)."""
    text = "/".join(str(part) for part in key).encode("utf-8")
    return int.from_bytes(hashlib.sha256(text).digest()[:8], "little") >> 1


def rng_of(*key: object) -> np.random.Generator:
    return np.random.default_rng(seed_of(*key))


def db(value: float | np.ndarray) -> float | np.ndarray:
    """Decibels to an amplitude factor."""
    return 10.0 ** (np.asarray(value, dtype=float) / 20.0)


def to_db(value: float) -> float:
    return float(20.0 * np.log10(max(float(value), EPS)))


def samples(seconds: float) -> int:
    return int(round(seconds * SR))


def times(n: int) -> np.ndarray:
    return np.arange(n) / SR


def mix_at(target: np.ndarray, source: np.ndarray, at_s: float, gain: float = 1.0) -> None:
    """Adds [source] into [target] starting at [at_s]; what does not fit is dropped."""
    start = samples(at_s)
    skip = max(0, -start)
    start = max(0, start)
    count = min(len(target) - start, len(source) - skip)
    if count > 0:
        target[start : start + count] += gain * source[skip : skip + count]


def pad(x: np.ndarray, n: int) -> np.ndarray:
    return x[:n] if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])


def convolve(x: np.ndarray, ir: np.ndarray, n: int | None = None) -> np.ndarray:
    y = signal.fftconvolve(x, ir)
    return pad(y, n) if n is not None else y


# --- filters -----------------------------------------------------------------------------


def _sos(kind: str, freq: float | tuple[float, float], order: int) -> np.ndarray:
    nyquist = SR / 2.0
    if isinstance(freq, tuple):
        edges = [min(max(f, 5.0), nyquist * 0.98) / nyquist for f in freq]
        return signal.butter(order, edges, btype=kind, output="sos")
    return signal.butter(order, min(max(freq, 5.0), nyquist * 0.98) / nyquist, kind, output="sos")


def lp(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("lowpass", freq, order), x)


def hp(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("highpass", freq, order), x)


def bp(x: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("bandpass", (low, high), order), x)


def peak_eq(x: np.ndarray, freq: float, gain_db: float, q: float) -> np.ndarray:
    a = 10.0 ** (gain_db / 40.0)
    w = 2.0 * np.pi * freq / SR
    alpha = np.sin(w) / (2.0 * q)
    b = np.array([1 + alpha * a, -2 * np.cos(w), 1 - alpha * a])
    c = np.array([1 + alpha / a, -2 * np.cos(w), 1 - alpha / a])
    return signal.lfilter(b / c[0], c / c[0], x)


def curve_filter(x: np.ndarray, freqs: list[float], gains_db: list[float]) -> np.ndarray:
    """Zero-phase circular filter with a gain curve given at a few frequencies (log-f)."""
    spectrum = sfft.rfft(x)
    return sfft.irfft(spectrum * _curve(len(x), freqs, gains_db), len(x))


def _curve(n: int, freqs: list[float], gains_db: list[float]) -> np.ndarray:
    f = np.maximum(sfft.rfftfreq(n, 1.0 / SR), 1.0)
    return db(np.interp(np.log(f), np.log(np.asarray(freqs, dtype=float)), gains_db))


# --- noise -------------------------------------------------------------------------------


def shaped_noise(
    rng: np.random.Generator, n: int, freqs: list[float], gains_db: list[float]
) -> np.ndarray:
    """Gaussian noise with the given spectrum (dB per root hertz), unit RMS, periodic in n."""
    y = curve_filter(rng.standard_normal(n), freqs, gains_db)
    return y / (np.sqrt(np.mean(y * y)) + EPS)


def wander(
    rng: np.random.Generator, n: int, rate_hz: float, low_hz: float = 0.0
) -> np.ndarray:
    """A slow random curve, zero mean and unit variance, periodic in n: what breath, load
    and temperature do to any real level. Energy up to about [rate_hz]."""
    bins = max(2, int(np.ceil(rate_hz * n / SR)))
    first = max(1, int(np.floor(low_hz * n / SR)))
    spectrum = np.zeros(n // 2 + 1, dtype=complex)
    last = min(bins + first, n // 2)
    count = last - first + 1
    roll = 1.0 / np.sqrt(1.0 + (np.arange(count) / max(count * 0.5, 1.0)) ** 2)
    spectrum[first : last + 1] = roll * (
        rng.standard_normal(count) + 1j * rng.standard_normal(count)
    )
    y = sfft.irfft(spectrum, n)
    return (y - y.mean()) / (y.std() + EPS)


def env(n: int, points: list[tuple[float, float]]) -> np.ndarray:
    """Amplitude envelope through (seconds, dB) points, straight lines in decibels."""
    t = times(n)
    return db(np.interp(t, [p[0] for p in points], [p[1] for p in points]))


def ramp(n: int, points: list[tuple[float, float]]) -> np.ndarray:
    """Linear curve through (seconds, value) points."""
    return np.interp(times(n), [p[0] for p in points], [p[1] for p in points])


def fade(x: np.ndarray, in_s: float, out_s: float) -> np.ndarray:
    y = x.copy()
    a, b = samples(in_s), samples(out_s)
    if a > 0:
        y[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    if b > 0:
        y[-b:] *= 0.5 + 0.5 * np.cos(np.pi * (np.arange(b) + 1) / b)
    return y


def saturate(x: np.ndarray, drive: float, bias: float = 0.08) -> np.ndarray:
    """Gentle uneven rounding of peaks, like a microphone and preamp near their limit."""
    peak = np.max(np.abs(x)) + EPS
    y = np.tanh(drive * (x / peak + bias)) - np.tanh(drive * bias)
    return y * peak / (np.tanh(drive * (1.0 + bias)) + EPS)


# --- level measurement (ITU-R BS.1770) ---------------------------------------------------

_K_SHELF = (
    np.array([1.53512485958697, -2.69169618940638, 1.19839281085285]),
    np.array([1.0, -1.69065929318241, 0.73248077421585]),
)
_K_HIGH = (np.array([1.0, -2.0, 1.0]), np.array([1.0, -1.99004745483398, 0.99007225036621]))


def _power(x: np.ndarray) -> np.ndarray:
    """K-weighted squared signal summed over channels; x is (n,) or (n, channels)."""
    y = x if x.ndim == 2 else x[:, None]
    y = signal.lfilter(*_K_SHELF, y, axis=0)
    y = signal.lfilter(*_K_HIGH, y, axis=0)
    return np.sum(y * y, axis=1)


def momentary_max(x: np.ndarray) -> float:
    """Highest 400 ms momentary loudness in LUFS. Shorter sounds are padded with silence, as
    a meter following them in a quiet room would read."""
    window = samples(0.4)
    power = np.concatenate([np.zeros(window), _power(x), np.zeros(window)])
    total = np.concatenate([[0.0], np.cumsum(power)])
    mean = (total[window:] - total[:-window]) / window
    return float(-0.691 + 10.0 * np.log10(np.max(mean) + EPS))


def integrated(x: np.ndarray) -> float:
    """Gated integrated loudness in LUFS (absolute gate -70, relative gate -10)."""
    window, hop = samples(0.4), samples(0.1)
    power = _power(x)
    if len(power) < window:
        return momentary_max(x)
    total = np.concatenate([[0.0], np.cumsum(power)])
    starts = np.arange(0, len(power) - window + 1, hop)
    blocks = (total[starts + window] - total[starts]) / window
    loud = blocks[-0.691 + 10 * np.log10(blocks + EPS) > -70.0]
    if len(loud) == 0:
        return -70.0
    gate = -0.691 + 10 * np.log10(np.mean(loud)) - 10.0
    kept = loud[-0.691 + 10 * np.log10(loud + EPS) > gate]
    return float(-0.691 + 10.0 * np.log10(np.mean(kept) + EPS))


def true_peak_db(x: np.ndarray) -> float:
    """Peak of the four times oversampled signal, in dBTP."""
    up = signal.resample_poly(x, 4, 1, axis=0)
    return to_db(np.max(np.abs(up)))


def limit(x: np.ndarray, ceiling_db: float, look_s: float = 0.0012) -> np.ndarray:
    """Look-ahead peak limiter on the oversampled envelope: only the few samples above the
    ceiling move, over about a millisecond."""
    up = signal.resample_poly(x, 4, 1)
    peaks = np.abs(pad(up, len(x) * 4)).reshape(len(x), 4).max(axis=1)
    need = np.minimum(1.0, db(ceiling_db) / (peaks + EPS))
    size = max(3, samples(look_s) | 1)
    from scipy.ndimage import minimum_filter1d

    held = minimum_filter1d(need, size * 2 + 1)
    window = np.hanning(size + 2)[1:-1]
    gain = np.convolve(np.pad(held, size // 2, mode="edge"), window / window.sum(), "valid")
    return x * gain[: len(x)]


# --- output ------------------------------------------------------------------------------


def write_wav(path: Path, x: np.ndarray, rng: np.random.Generator, loop: bool = False) -> None:
    """16-bit PCM with triangular dither. A loop gets a [code]smpl[/code] chunk over the whole
    file, which Godot's importer reads as a forward loop."""
    frames = x if x.ndim == 2 else x[:, None]
    dither = rng.random(frames.shape) - rng.random(frames.shape)
    pcm = np.clip(np.round(frames * 32767.0 + dither), -32768, 32767).astype("<i2")
    data = pcm.tobytes()
    channels = frames.shape[1]
    fmt = struct.pack("<HHIIHH", 1, channels, SR, SR * channels * 2, channels * 2, 16)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt
    if loop:
        header = struct.pack("<9I", 0, 0, round(1e9 / SR), 60, 0, 0, 0, 1, 0)
        points = struct.pack("<6I", 0, 0, 0, len(frames) - 1, 0, 0)
        smpl = header + points
        chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    chunks += b"data" + struct.pack("<I", len(data)) + data
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


def read_wav(path: Path) -> tuple[np.ndarray, int, dict[str, bytes]]:
    """Reads 16-bit PCM: samples (n,) or (n, channels) in -1..1, the rate, the raw chunks."""
    raw = path.read_bytes()
    if raw[:4] != b"RIFF" or raw[8:12] != b"WAVE":
        raise ValueError(f"{path}: not a WAVE file")
    chunks: dict[str, bytes] = {}
    at = 12
    while at + 8 <= len(raw):
        name = raw[at : at + 4].decode("latin-1")
        size = struct.unpack("<I", raw[at + 4 : at + 8])[0]
        chunks[name] = raw[at + 8 : at + 8 + size]
        at += 8 + size + (size & 1)
    tag, channels, rate, _, _, bits = struct.unpack("<HHIIHH", chunks["fmt "][:16])
    if tag != 1 or bits != 16:
        raise ValueError(f"{path}: expected 16-bit PCM, got format {tag} with {bits} bits")
    pcm = np.frombuffer(chunks["data"], dtype="<i2").astype(float) / 32768.0
    return (pcm.reshape(-1, channels) if channels > 1 else pcm), rate, chunks
