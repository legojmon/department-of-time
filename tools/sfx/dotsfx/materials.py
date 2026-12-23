"""What rings: resonant bodies built from plate, beam and housing modes.

A body holds several strike points. Its lowest modes are explicit (frequency, decay, how
strongly each point drives them); above that the modes of a real sheet lie so close together
that they are a noise with a decay per frequency, which is how [class Body] makes them. Decay
follows a loss factor (tau = 1 / (pi f eta)), so high notes always die first, and close pairs
of modes beat, so no tail is a clean exponential. The mode frequencies of an object are fixed
by the object's name: variants of a sound differ in how it is struck, never in what it is.
"""

from __future__ import annotations

import numpy as np
from scipy import fft as sfft

from .contact import Hits
from .dsp import EPS, SR, bp, db, rng_of, samples, times, wander

C_AIR = 343.0
#: Plate wave speed sqrt(E / rho (1 - nu^2)) in m/s, density in kg/m3.
STEEL = (5270.0, 7850.0)
BRASS = (3700.0, 8500.0)
CERAMIC = (9200.0, 3700.0)
ICE = (3300.0, 917.0)
WOOD = (3400.0, 650.0)


class Body:
    """Impulse responses of one object at several strike points."""

    def __init__(self, responses: list[np.ndarray]) -> None:
        peak = max(np.sqrt(np.sum(r * r)) for r in responses) + EPS
        self.responses = [r / peak for r in responses]
        self._spectra: dict[int, list[np.ndarray]] = {}

    def ring(self, forces: list[np.ndarray] | np.ndarray, n: int) -> np.ndarray:
        """Sound of the body under force signals, one per strike point (fewer is fine)."""
        if isinstance(forces, np.ndarray):
            forces = [forces]
        size = sfft.next_fast_len(n + len(self.responses[0]), real=True)
        if size not in self._spectra:
            self._spectra[size] = [sfft.rfft(r, size) for r in self.responses]
        spectra = self._spectra[size]
        total = np.zeros(size // 2 + 1, dtype=complex)
        for index, force in enumerate(forces):
            if np.any(force):
                total += sfft.rfft(force[:n], size) * spectra[index % len(spectra)]
        return sfft.irfft(total, size)[:n]

    def strike(self, rng: np.random.Generator, hits: Hits, n: int) -> np.ndarray:
        """Sound of impacts dealt out over the strike points."""
        parts = hits.split(rng, len(self.responses))
        return self.ring([part.render(n) for part in parts], n)

    def loop(self, force: np.ndarray, point: int = 0) -> np.ndarray:
        """Steady response to a force that repeats every len(force) samples (for loops)."""
        n = len(force)
        response = self.responses[point % len(self.responses)]
        folded = np.zeros(n)
        for start in range(0, len(response), n):
            part = response[start : start + n]
            folded[: len(part)] += part
        return np.fft.irfft(np.fft.rfft(force) * np.fft.rfft(folded), n)


#: Objects already built in this process: a name is one object, whatever strikes it.
_BODIES: dict[str, Body] = {}


def _keep(name: str, body: Body) -> Body:
    _BODIES[name] = body
    return body


def _decays(freqs: np.ndarray, eta: float, base_rate: float) -> np.ndarray:
    return 1.0 / (np.pi * freqs * eta + base_rate)


def _modal(freqs: np.ndarray, taus: np.ndarray, gains: np.ndarray, phases: np.ndarray, n: int) -> np.ndarray:
    """Sum of damped sines at several points at once: [gains] and [phases] are (points, modes),
    the result (points, n). A power series is the product of a coarse and a fine one, which
    spares almost every call to exp and sin."""
    out = np.zeros((gains.shape[0], n))
    fine = 256
    for mode, (f, tau) in enumerate(zip(freqs, taus)):
        count = min(n, int(7.0 * tau * SR) + 8)
        pole = (-1.0 / tau + 2j * np.pi * f) / SR
        coarse = np.exp(pole * fine * np.arange(count // fine + 1))
        wave = np.outer(coarse, np.exp(pole * np.arange(fine))).ravel()[:count]
        level = gains[:, mode]
        out[:, :count] += np.outer(level * np.cos(phases[:, mode]), wave.imag)
        out[:, :count] += np.outer(level * np.sin(phases[:, mode]), wave.real)
    return out


def _dense(
    rng: np.random.Generator,
    n: int,
    low: float,
    high: float,
    eta: float,
    base_rate: float,
    slope_db_per_oct: float = 0.0,
) -> np.ndarray:
    """The crowd of modes between [low] and [high]: noise bands that each decay at their own
    rate, with the uneven level that beating between neighbours gives."""
    out = np.zeros(n)
    t = times(n)
    f = low
    while f < high:
        top = min(f * 1.35, high)
        centre = np.sqrt(f * top)
        tau = float(_decays(np.array([centre]), eta, base_rate)[0])
        count = min(n, int(7.0 * tau * SR) + 64)
        band = bp(rng.standard_normal(count + 512), f, top, 2)[512 : 512 + count]
        flutter = 1.0 + 0.5 * wander(rng, count, min(0.35 / tau, 400.0)) if count > 256 else 1.0
        gain = db(slope_db_per_oct * np.log2(centre / low))
        out[:count] += gain * band * np.maximum(flutter, 0.05) * np.exp(-t[:count] / tau)
        f = top
    return out


def _density(x: np.ndarray, low: float, high: float) -> float:
    """Amplitude per root hertz between two frequencies."""
    size = max(len(x), 8192)
    power = np.abs(sfft.rfft(x, size)) ** 2
    freqs = sfft.rfftfreq(size, 1.0 / SR)
    return float(np.sqrt(np.mean(power[(freqs >= low) & (freqs < high)]))) + EPS


def plate(
    name: str,
    size: tuple[float, float],
    thickness: float,
    material: tuple[float, float] = STEEL,
    eta: float = 0.012,
    base_rate: float = 4.0,
    points: int = 4,
    seconds: float = 1.2,
    modal_to: float = 2200.0,
    dense_to: float = 13000.0,
    max_modes: int = 220,
    dense_level: float = 1.0,
    low_cut: float = 60.0,
) -> Body:
    """A panel: modes f = 0.453 cL h ((m/a)^2 + (n/b)^2), pulled out of place by ribs and
    welds, radiating poorly below the coincidence frequency."""
    if name in _BODIES:
        return _BODIES[name]
    rng = rng_of("body", name)
    speed, _ = material
    a, b = size
    stiffness = 0.453 * speed * thickness
    m, k = np.meshgrid(np.arange(1, 90), np.arange(1, 90))
    m, k = m.ravel(), k.ravel()
    f = stiffness * ((m / a) ** 2 + (k / b) ** 2)
    keep = (f > low_cut) & (f < modal_to)
    f, m, k = f[keep], m[keep], k[keep]
    order = np.argsort(f)[:max_modes]
    f, m, k = f[order], m[order], k[order]
    top = float(f[-1]) if len(f) == max_modes else modal_to
    f = f * (1.0 + 0.035 * rng.standard_normal(len(f)))
    twin = f * (1.0 + rng.uniform(0.001, 0.006, len(f)))
    coincidence = C_AIR**2 / (1.8 * speed * thickness)
    radiate = np.minimum(1.0, (f / coincidence) ** 0.5)
    scatter = np.exp(0.35 * rng.standard_normal(len(f)))
    taus = _decays(f, eta, base_rate) / scatter
    n = samples(seconds)
    px, py = rng.uniform(0.08, 0.92, (2, points, 1))
    shape = np.sin(np.pi * m * px) * np.sin(np.pi * k * py)
    gains = radiate * shape * np.exp(0.25 * rng.standard_normal((points, len(f))))
    phases = rng.uniform(-0.6, 0.6, (points, len(f)))
    responses = _modal(f, taus, gains * 0.75, phases, n)
    responses += _modal(twin, taus * 0.9, gains * 0.4, phases + 0.5, n)
    if top < dense_to:
        # The crowd takes over at the level the last explicit modes have, whatever that is, and
        # falls from there so that [dense_level] of it is left at the top: no step to be seen
        # or heard where one description hands over to the other.
        slope = 20.0 * np.log10(dense_level) / np.log2(dense_to / top) + 1.2
        lead = min(n, samples(0.03))
        for response in responses:
            tail = _dense(rng, n, top, dense_to, eta, base_rate, slope_db_per_oct=slope)
            below = _density(response[:lead], top / 1.5, top)
            response += tail * below / _density(tail[:lead], top, top * 1.35)
    return _keep(name, Body(list(responses)))


def housing(
    name: str,
    modes: list[tuple[float, float, float]],
    points: int = 3,
    seconds: float = 0.3,
    spread: float = 0.02,
    air: tuple[float, float, float, float] | None = None,
) -> Body:
    """A small solid object from a few (frequency, tau, gain) modes, each split into two or
    three close ones so that it beats. [air] = (low, high, tau, gain) adds the short dense
    burst of the parts that are too small to name."""
    if name in _BODIES:
        return _BODIES[name]
    rng = rng_of("body", name)
    n = samples(seconds)
    f, tau, gain = [], [], []
    for freq, decay, level in modes:
        for _ in range(int(rng.integers(2, 4))):
            f.append(freq * float(np.exp(rng.normal(0.0, spread))))
            tau.append(decay * float(rng.uniform(0.6, 1.15)))
            gain.append(level * float(rng.uniform(0.35, 1.0)))
    freqs, taus, gains = np.array(f), np.array(tau), np.array(gain)
    reach = np.exp(0.6 * rng.standard_normal((points, len(freqs))))
    phases = rng.uniform(-np.pi, np.pi, (points, len(freqs)))
    responses = _modal(freqs, taus, gains * reach, phases, n)
    if air is not None:
        low, high, decay, level = air
        for response in responses:
            burst = bp(rng.standard_normal(n + 256), low, high, 1)[256:]
            response += level * burst * np.exp(-times(n) / decay)
    return _keep(name, Body(list(responses)))


def beam(
    first_hz: float, count: int, tau_first: float, power: float = 0.7
) -> list[tuple[float, float, float]]:
    """Mode table of a free bar (1, 2.76, 5.40, 8.93, ...) for [func housing]."""
    ratios = [((2 * k + 1) / 3.0112) ** 2 for k in range(1, count + 1)]
    return [(first_hz * r, tau_first / r**power, 1.0 / r**0.35) for r in ratios if first_hz * r < 17000]


def spring(
    rng: np.random.Generator, n: int, coil_hz: float, echoes: int, tau: float
) -> np.ndarray:
    """A small steel spring let go: a train of echoes that smear into falling chirps because
    high frequencies run along the wire faster."""
    f = sfft.rfftfreq(n, 1.0 / SR)
    total = np.zeros(len(f), dtype=complex)
    trip = 1.0 / coil_hz
    for echo in range(1, echoes + 1):
        delay = trip * echo * (1.0 + 1.6 * (np.clip(f, 40.0, None) / 5200.0) ** -0.5 * 0.35)
        level = np.exp(-echo * trip / tau) * float(rng.uniform(0.6, 1.0))
        total += level * np.exp(-2j * np.pi * f * delay) * (-1.0) ** echo
    shape = 1.0 / (1.0 + (900.0 / np.maximum(f, 1.0)) ** 4) / (1.0 + (f / 6500.0) ** 4)
    y = sfft.irfft(total * shape, n)
    return y / (np.max(np.abs(y)) + EPS)
