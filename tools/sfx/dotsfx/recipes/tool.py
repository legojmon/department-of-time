"""The T-01: a forearm-mounted machine of cast housings, pawls, contactors and two electrodes.

The two selections are two different mechanisms, so they can be told apart with the pitch
ignored. The past emitter draws in: a clutch drags and grips, then one heavy, closed clunk with
nothing after it. The future emitter lets out: a sear trips, a brass follower snaps outward
through three teeth, and a spring and the open brass horn ring on for a tenth of a second.
"""

from __future__ import annotations

import numpy as np

from ..cc0 import cut, recording
from ..contact import Hits, bounces, cluster, grains, rubbing, smooth_speed, stick_slip
from ..discharge import Strikes, corona, magnetic_hum, real_pops, scatter, strikes
from ..dsp import EPS, SR, bp, curve_filter, env, fade, hp, lp, mix_at, ramp, samples, shaped_noise, times, wander
from ..materials import BRASS, beam, housing, plate, spring
from ..room import with_room

FRAME = housing(
    "t01_frame",
    [
        (235, 0.016, 0.9), (410, 0.014, 1.0), (690, 0.011, 0.9), (1130, 0.008, 0.8),
        (1820, 0.006, 0.6), (2900, 0.004, 0.45), (4600, 0.0026, 0.25),
    ],
    points=4, seconds=0.12, spread=0.035, air=(500.0, 6000.0, 0.004, 0.35),
)
PAWL = housing(
    "t01_pawl", [(f * 1.0, t, g) for f, t, g in beam(1650.0, 4, 0.0065, 0.5)], 3, 0.06, 0.03,
    air=(1500.0, 9000.0, 0.0016, 0.5),
)
HORN = housing(
    "t01_brass_horn",
    [
        (1240, 0.060, 0.55), (2090, 0.085, 0.9), (3320, 0.070, 1.0), (4710, 0.045, 0.6),
        (6480, 0.028, 0.35), (8900, 0.014, 0.18),
    ],
    points=4, seconds=0.45, spread=0.006,
)
#: What the arcs jump from: a ceramic insulator with a metal collar, small and dead.
ELECTRODE = {
    0: housing(
        "electrode_past", [(640, 0.0032, 0.7), (1150, 0.0026, 1.0), (1980, 0.0019, 0.9), (3300, 0.0013, 0.6)],
        3, 0.03, 0.05,
    ),
    1: housing(
        "electrode_future", [(910, 0.0038, 0.6), (1720, 0.0031, 1.0), (2950, 0.0022, 0.95), (4900, 0.0014, 0.6)],
        3, 0.03, 0.05,
    ),
}


def _rms(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(x * x))) + EPS


def _norm(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + EPS)


def select_past(rng: np.random.Generator, _variant: int) -> np.ndarray:
    n = samples(0.34)
    grip = float(rng.uniform(0.034, 0.046))
    # The clutch drags in: friction that speeds up into the stop.
    drag = smooth_speed(n, [(0, 0.05), (grip * 0.5, 0.2), (grip - 0.002, 0.95), (grip + 0.004, 0.0)], 0.006)
    x = 0.075 * _norm(bp(rubbing(rng, drag, 0.00026), 250.0, 4200.0, 1))
    teeth = stick_slip(rng, drag, 0.0021, 0.16, 210e-6, 0.4)
    x += 0.35 * FRAME.strike(rng, teeth, n)
    first = cluster(rng, 0.002, 0.13, 240e-6, 4, 0.003)
    x += 0.5 * PAWL.strike(rng, first, n)
    # One heavy closing: the armature seats in felt-lined steel.
    seat = cluster(rng, grip, 1.0, 0.00095, 9, 0.0042, 0.55)
    x += 1.0 * FRAME.strike(rng, seat, n)
    x += 0.16 * PAWL.strike(rng, seat, n)
    heavy = housing("t01_armature", [(118, 0.021, 1.0), (196, 0.017, 0.9), (330, 0.011, 0.6)], 2, 0.16, 0.04)
    x += 0.62 * heavy.strike(rng, cluster(rng, grip + 0.0006, 1.0, 0.0024, 3, 0.004), n)
    after = bounces(rng, grip + float(rng.uniform(0.011, 0.019)), 0.17, 0.013, 0.36, 0.0005, -24.0)
    x += 0.8 * FRAME.strike(rng, after, n)
    x = curve_filter(x, [60, 110, 600, 2200, 5000, 12000], [-10, 0, 1, -2, -9, -24])
    return with_room(x, "arm", -3.0, 0.4)


def select_future(rng: np.random.Generator, _variant: int) -> np.ndarray:
    n = samples(0.52)
    x = np.zeros(n)
    # The sear trips at once: a thin steel tick, no weight behind it.
    trip = cluster(rng, 0.002, 0.7, 90e-6, 4, 0.0016, 0.5)
    x += 0.55 * PAWL.strike(rng, trip, n)
    at = 0.002
    teeth = Hits()
    for tooth in range(3):
        at += float(rng.uniform(0.0135, 0.0175)) * 0.82**tooth
        teeth.extend(cluster(rng, at, (0.45, 0.62, 1.0)[tooth] * float(rng.uniform(0.8, 1.15)), 120e-6, 4, 0.0014, 0.45))
    x += 0.4 * PAWL.strike(rng, teeth, n) + 0.13 * FRAME.strike(rng, teeth, n)
    x += 0.5 * HORN.strike(rng, teeth, n)
    chatter = bounces(rng, at + float(rng.uniform(0.006, 0.010)), 0.3, 0.0085, 0.55, 80e-6, -30.0)
    x += 0.3 * HORN.strike(rng, chatter, n)
    coil = spring(rng, samples(0.34), float(rng.uniform(118, 134)), 22, 0.075)
    mix_at(x, coil * env(len(coil), [(0, -30), (0.012, 0), (0.34, -9)]), at, 0.055 * float(rng.uniform(0.7, 1.3)))
    # The collar slides out along its rod.
    out = smooth_speed(n, [(0, 0), (0.004, 0.7), (at, 0.5), (at + 0.05, 0.12), (at + 0.11, 0.0)], 0.006)
    x += 0.03 * _norm(bp(rubbing(rng, out, 0.00011), 1200.0, 7500.0, 1))
    x = curve_filter(x, [100, 300, 1200, 4000, 8000, 14000], [-20, -6, 0, 0, -6, -18])
    return with_room(x, "arm", -3.0, 0.4)


def deselect(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """The pawl is lifted and the return spring takes the slack back."""
    n = samples(0.26)
    lift = cluster(rng, 0.002, 0.55, 130e-6, 5, 0.0032, 0.6)
    x = 0.5 * PAWL.strike(rng, lift, n) + 0.32 * FRAME.strike(rng, lift, n)
    back = float(rng.uniform(0.031, 0.052))
    slack = smooth_speed(n, [(0, 0), (0.005, 0.35), (back, 0.16), (back + 0.02, 0.0)], 0.006)
    x += 0.022 * _norm(bp(rubbing(rng, slack, 0.0002), 500.0, 5200.0, 1))
    x += 0.36 * FRAME.strike(rng, cluster(rng, back, 0.6, 0.0008, 5, 0.004, 0.5), n)
    x += 0.10 * FRAME.strike(rng, bounces(rng, back + 0.014, 0.5, 0.01, 0.4, 0.0004, -20.0), n)
    x = curve_filter(x, [90, 200, 900, 3500, 7000, 14000], [-14, -4, 0, -1, -8, -22])
    return with_room(x, "arm", -4.0, 0.35)


def refused(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """A relay that pulls in, cannot hold and drops out: contacts chattering at mains rate
    against a locked pawl. Dry, dull, over."""
    n = samples(0.30)
    hits = cluster(rng, 0.002, 0.9, 0.00042, 6, 0.0026, 0.5)
    x = 0.8 * FRAME.strike(rng, hits, n) + 0.25 * PAWL.strike(rng, hits, n)
    t, level = 0.002 + 0.0095, 0.42
    chatter = Hits()
    for _ in range(int(rng.integers(5, 9))):
        chatter.extend(cluster(rng, t, level * float(rng.uniform(0.5, 1.3)), 0.00022, 3, 0.0015, 0.6))
        t += (1.0 / 120.0) * float(rng.uniform(0.86, 1.16)) * (2 if rng.random() < 0.2 else 1)
        level *= 0.86
    x += 0.55 * PAWL.strike(rng, chatter, n) + 0.35 * FRAME.strike(rng, chatter, n)
    x += 0.55 * FRAME.strike(rng, cluster(rng, t + 0.008, 0.6, 0.0011, 5, 0.004, 0.5), n)
    x = lp(x, 5200.0, 1)
    x = curve_filter(x, [80, 160, 700, 2500, 6000, 12000], [-14, -3, 1, 0, -8, -24])
    return with_room(x, "arm", -6.0, 0.3)


def _arc(
    rng: np.random.Generator, seconds: float, intensity: np.ndarray, side: int,
    hiss: float = 0.09, periodic: bool = False, **how: float,
) -> np.ndarray:
    """Discharges of [seconds] through an electrode: struck body, open air, recorded pops and
    corona together. [intensity] is a 1 kHz curve."""
    n = samples(seconds)
    when = strikes(rng, seconds, intensity, **how)
    air = when.pressure(n, periodic)
    if periodic:
        rung = ELECTRODE[side].loop(air, 0) + 0.7 * ELECTRODE[side].loop(np.roll(air, 37), 1)
    else:
        rung = ELECTRODE[side].ring([air, 0.7 * air], n)
    pops = real_pops(recording("PRESSURE_BURST"))
    per_sample = np.interp(times(n) * 1000.0, np.arange(len(intensity)), intensity)
    fry = corona(rng, n, per_sample, periodic)
    x = 1.0 * rung + 0.34 * air + 0.55 * scatter(rng, n, pops, when, 0.14, periodic)
    crackle = recording("CRT_GLITCH")
    offset = int(rng.integers(0, len(crackle) // 3))
    grain = np.resize(bp(crackle, 700.0, 7000.0, 2)[offset:], n)
    # Recorded electronic static, opened only by the discharges themselves.
    gate = lp(np.abs(air), 160.0, 1)
    texture = grain * gate / (np.max(gate) + EPS)
    return x + hiss * fry * _rms(x) / 0.09 * 0.5 + 0.35 * texture * _rms(x) / _rms(texture)


def arc_attach(rng: np.random.Generator, variant: int) -> np.ndarray:
    """The whip: a snap at the muzzle on the frame of the press, a stutter that climbs while
    the tip is under way, the bite at 62 ms (where TimeArcTimeline overshoots) and a crackle
    that calms down while the arc holds."""
    side = variant % 2
    seconds = 0.62
    n = samples(seconds)
    bite = 0.062 + float(rng.uniform(-0.003, 0.004))
    curve = np.interp(
        np.arange(int(seconds * 1000)) / 1000.0,
        [0.0, 0.004, bite, bite + 0.03, 0.18, 0.32, 0.45, 0.6],
        [0.3, 0.35, 0.8, 1.0, 0.62, 0.42, 0.16, 0.0],
    )
    x = _arc(rng, seconds, curve, side, restrikes=2.0, misfire=0.08, stretch_s=0.07, stray_rate=160.0)
    # The leader: discharges crowd together until it lands.
    t, lead_t, lead_a = 0.0015, [], []
    while t < bite:
        lead_t.append(t)
        lead_a.append((0.35 + 0.75 * t / bite) * float(rng.lognormal(-0.1, 0.5)))
        t += float(rng.exponential(0.0075 * (1.0 - 0.8 * t / bite))) + 0.0006
    lead_a[0] = 1.1
    crack_t = [bite + float(rng.exponential(0.0011)) for _ in range(int(rng.integers(9, 16)))]
    crack_a = [float(rng.lognormal(0.55, 0.55)) for _ in crack_t]
    extra = Strikes(
        np.array(lead_t + crack_t), np.array(lead_a + crack_a),
        rng.uniform(28e-6, 95e-6, len(lead_t) + len(crack_t)),
    )
    snap = extra.pressure(n)
    level = _rms(x[: samples(0.3)])
    x += 1.5 * ELECTRODE[side].ring([snap, snap], n) + 0.8 * snap
    # What the bite does to the brass port and the air: a short slap, no boom.
    port = housing("brass_port", [(520, 0.012, 0.8), (980, 0.011, 0.9), (1730, 0.009, 0.7), (2850, 0.006, 0.45)], 3, 0.1, 0.03)
    slap = cluster(rng, bite, 1.0, 0.00035, 6, 0.003, 0.6)
    x += 9.0 * level * _norm(port.strike(rng, slap, n)) * 0.55
    thud = housing("arc_thud", [(148, 0.012, 1.0), (237, 0.010, 0.8)], 2, 0.08, 0.05)
    x += 9.0 * level * _norm(thud.strike(rng, cluster(rng, bite, 1.0, 0.0016, 3, 0.004), n)) * 0.42
    x = curve_filter(x, [90, 180, 900, 4000, 7500, 11000, 16000], [-14, -4, 0, 0, -5, -12, -24])
    return with_room(x, "near", -13.0, 0.9, tail_only=0.45)


def arc_release(rng: np.random.Generator, variant: int) -> np.ndarray:
    """The channel is drawn out, gutters and goes: 120 ms, as the visible arc snaps back."""
    seconds = 0.3
    n = samples(seconds)
    curve = np.interp(np.arange(300) / 1000.0, [0, 0.03, 0.09, 0.125, 0.3], [0.8, 0.7, 0.35, 0.0, 0.0])
    x = _arc(rng, seconds, curve, variant % 2, misfire=0.22, stretch_s=0.05, stray_rate=140.0)
    last = Strikes(
        np.array([0.112 + float(rng.uniform(0, 0.02)), 0.114 + float(rng.uniform(0.002, 0.03))]),
        np.array([1.7, 0.7]) * 8.0 * _rms(x), np.array([60e-6, 40e-6]),
    ).pressure(n)
    x += ELECTRODE[variant % 2].ring([last, last], n) + 0.4 * last
    x = curve_filter(x, [100, 220, 900, 4000, 7500, 16000], [-16, -5, 0, 0, -6, -24])
    return with_room(x, "near", -14.0, 0.5, tail_only=0.4)


def arc_held(rng: np.random.Generator, variant: int) -> np.ndarray:
    """An arc that has found its port and sits there: loop. Variant 0 is the past electrode,
    variant 1 the future one."""
    seconds = 5.0
    curve = np.clip(
        0.62 + 0.13 * wander(rng, int(seconds * 1000) * 48, 1.6)[::48]
        + 0.09 * wander(rng, int(seconds * 1000) * 48, 9.0)[::48], 0.18, 1.0,
    )
    x = _arc(rng, seconds, curve, variant % 2, periodic=True, misfire=0.2, stretch_s=0.16, stray_rate=45.0)
    x = curve_filter(x, [100, 250, 900, 3500, 7000, 16000], [-16, -5, 0, 0, -7, -26])
    return x


def _loop_noise(rng: np.random.Generator, n: int, low: float, high: float) -> np.ndarray:
    return shaped_noise(rng, n, [low / 2, low, high, high * 2, high * 4], [-18, 0, 0, -12, -30])


def transfer_body(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """The weight of a transfer: windings under load, a frame they shake, and slow air."""
    n = samples(6.0)
    hum = magnetic_hum(rng, n, (-3.0, -1.0, -9.0, -7.0, -15.0, -13.0, -21.0, -20.0, -28.0), 0.2, periodic=True)
    # Loose screws: struck near the current peaks, and not at every one.
    t, hits = 0.0, Hits()
    mood = np.clip(0.55 + 0.5 * wander(rng, n, 2.0), 0.0, 1.6)
    while t < 6.0 - 0.004:
        t += 1.0 / 120.0
        if rng.random() < 0.34 * mood[min(int(t * SR), n - 1)]:
            hits.extend(cluster(rng, t + float(rng.normal(0.0, 0.0006)), float(rng.lognormal(-0.4, 0.6)), 0.0003, 2, 0.002))
    rattle = FRAME.loop(hits.render(n, wrap=True), 1) + 0.6 * FRAME.loop(hits.render(n, wrap=True), 2)
    load = _loop_noise(rng, n, 90.0, 420.0) * np.clip(1.0 + 0.3 * wander(rng, n, 4.0), 0.2, 2.0)
    x = 0.55 * hum / _rms(hum) + 0.30 * rattle / _rms(rattle) + 0.30 * load
    return curve_filter(x, [50, 90, 300, 1500, 4000, 12000], [-16, -2, 0, -1, -10, -30])


def transfer_tension(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """What rises with the rate: an arc fed hard, a clock train running away under it and the
    frame creaking. Time is counted by an escapement, so it is teeth that are heard, not a
    tone."""
    seconds = 6.0
    n = samples(seconds)
    curve = np.clip(0.9 + 0.1 * wander(rng, 6000 * 48, 2.5)[::48], 0.5, 1.0)
    arc = _arc(rng, seconds, curve, 0, periodic=True, restrikes=3.0, misfire=0.05, stretch_s=0.07, stray_rate=220.0)
    train = Hits()
    t, wheel = 0.0, 0
    uneven = 1.0 + 0.25 * rng.standard_normal(15)
    speed = 1.0 + 0.05 * wander(rng, n, 1.5)
    while t < seconds:
        tooth = 0.45 + 0.35 * abs(float(uneven[wheel % 15]))
        train.extend(cluster(rng, t, tooth * float(rng.uniform(0.6, 1.25)), 100e-6, 2, 0.0016, 0.6))
        t += (1.0 / 52.0) / float(speed[min(int(t * SR), n - 1)]) * float(rng.normal(1.0, 0.045))
        wheel += 1
    gears = PAWL.loop(train.render(n, wrap=True), 0) + 0.5 * FRAME.loop(train.render(n, wrap=True), 0)
    creep = np.clip(0.02 + 0.016 * wander(rng, n, 1.2), 0.002, 0.08)
    strain = FRAME.loop(stick_slip(rng, creep, 0.0011, 1.0, 0.0005, 0.6).render(n, wrap=True), 3)
    x = 0.62 * arc / _rms(arc) + 0.42 * gears / _rms(gears) + 0.2 * strain / _rms(strain)
    return curve_filter(x, [110, 260, 900, 3500, 7000, 16000], [-18, -6, 0, 0, -7, -26])


def _contactor(rng: np.random.Generator, n: int, at: float, weight: float) -> np.ndarray:
    """A fist-sized power relay throwing over: moving iron, then the contacts wiping."""
    iron = housing(
        "contactor", [(128, 0.024, 0.9), (212, 0.020, 1.0), (385, 0.015, 0.9), (760, 0.010, 0.7), (1490, 0.007, 0.5), (2700, 0.004, 0.3)],
        3, 0.2, 0.035, air=(600.0, 7000.0, 0.005, 0.4),
    )
    x = iron.strike(rng, cluster(rng, at, weight, 0.0007, 10, 0.005, 0.6), n)
    x += 0.5 * iron.strike(rng, bounces(rng, at + float(rng.uniform(0.012, 0.02)), 0.3 * weight, 0.014, 0.42, 0.0005, -26.0), n)
    wipe = cluster(rng, at + float(rng.uniform(0.004, 0.009)), 0.35 * weight, 110e-6, 5, 0.004, 0.7)
    return x + 0.5 * PAWL.strike(rng, wipe, n)


def transfer_start(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """The contactor throws and the windings take their inrush: a growl that settles while
    the rate climbs (0.4 s in the rules)."""
    n = samples(0.95)
    x = _contactor(rng, n, 0.003, 1.0)
    x /= np.max(np.abs(x))
    growl = magnetic_hum(rng, n, (0, -2, -3, -6, -7, -11, -13, -17, -20, -24), 0.35)
    growl *= env(n, [(0, -50), (0.004, -14), (0.03, 0), (0.12, -5), (0.35, -13), (0.6, -26), (0.9, -60)])
    x += 0.30 * _norm(growl)
    curve = np.interp(np.arange(950) / 1000.0, [0, 0.01, 0.05, 0.3, 0.55, 0.8], [0.2, 0.9, 0.7, 0.95, 0.5, 0.0])
    arc = _arc(rng, 0.95, curve, 0, restrikes=2.4, stretch_s=0.06, stray_rate=150.0)
    x += 0.34 * _norm(arc)
    x = curve_filter(x, [55, 100, 500, 3500, 7000, 14000], [-10, -1, 0, -1, -7, -22])
    return with_room(x, "near", -13.0, 1.0, tail_only=0.45)


def transfer_stop(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """Contacts pulled apart under load: a drawn arc, the iron falling back, the hum dying
    in the core, then a tick or two of metal cooling."""
    n = samples(1.15)
    drawn = int(rng.integers(42, 78))
    curve = np.interp(np.arange(1150), [0, 6, drawn, drawn + 9, 1150], [1.0, 0.9, 0.4, 0.0, 0.0])
    x = 0.55 * _norm(_arc(rng, 1.15, curve, 1, restrikes=2.6, misfire=0.1, stretch_s=0.03, stray_rate=260.0))
    fall = 0.012 + float(rng.uniform(0.0, 0.012))
    iron = _contactor(rng, n, fall, 0.8)
    x += 0.85 * _norm(iron)
    hum = magnetic_hum(rng, n, (0, -3, -10, -9, -17, -18), 0.25)
    hum *= env(n, [(0, -4), (0.05, -5), (0.16, -17), (0.34, -36), (0.5, -70)])
    x += 0.16 * _norm(hum)
    cooling = Hits()
    t = 0.24
    while t < 0.95:
        t += float(rng.exponential(0.24)) + 0.05
        cooling.extend(cluster(rng, t, float(rng.lognormal(-1.0, 0.5)), 130e-6, 2, 0.001, 0.3))
    x += 0.035 * PAWL.strike(rng, cooling, n) + 0.02 * FRAME.strike(rng, cooling, n)
    x = curve_filter(x, [55, 100, 500, 3500, 7000, 14000], [-10, -1, 0, -1, -7, -22])
    return with_room(x, "near", -13.0, 0.9, tail_only=0.45)


def transfer_end(rng: np.random.Generator, _variant: int) -> np.ndarray:
    """One side has run out or filled up: the counter train runs down tooth by tooth into a
    hard stop, and the weight behind it lands."""
    n = samples(1.05)
    teeth = Hits()
    t, gap = 0.003, float(rng.uniform(0.0085, 0.0105))
    count = int(rng.integers(8, 12))
    for index in range(count):
        teeth.extend(cluster(rng, t, (0.32 + 0.45 * index / count) * float(rng.uniform(0.7, 1.2)), 130e-6, 3, 0.0018, 0.5))
        t += gap * float(rng.uniform(0.88, 1.12))
        gap *= 1.13
    x = 0.42 * _norm(PAWL.strike(rng, teeth, n)) + 0.32 * _norm(FRAME.strike(rng, teeth, n))
    stop = t + 0.006
    slam = _contactor(rng, n, stop, 1.0)
    x += 1.0 * _norm(slam)
    gate = plate("t01_stop_plate", (0.11, 0.07), 0.003, BRASS, eta=0.009, base_rate=16.0, points=3, seconds=0.4, modal_to=9000.0, dense_to=9500.0, low_cut=200.0)
    x += 0.24 * _norm(gate.strike(rng, cluster(rng, stop, 1.0, 0.0002, 6, 0.003, 0.5), n))
    coil = spring(rng, samples(0.3), float(rng.uniform(84, 97)), 16, 0.06)
    mix_at(x, coil * env(len(coil), [(0, -30), (0.01, 0), (0.3, -12)]), stop, 0.045)
    x = curve_filter(x, [55, 100, 500, 3500, 7500, 14000], [-10, 0, 0, -1, -7, -22])
    return with_room(x, "near", -11.0, 1.0, tail_only=0.5)
