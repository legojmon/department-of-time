"""Every sound: which recipe makes it, how many variants, how loud the file and the mix are.

[member Sound.level] is the loudness of the stored file: highest 400 ms momentary loudness for
one-shots, gated integrated loudness for loops (LUFS). Files are stored well above their place
in the mix so that 16 bits are enough; [member Sound.mix_db] is the trim the game adds. The
same trims are in game/audio/sfx_catalog.gd and a test keeps the two equal.
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass, field

import numpy as np

from .recipes import beds, feet, props, things, tool, ui

Recipe = Callable[[np.random.Generator, int], np.ndarray]

MODEL = "physical model"
MIXED = "physical model with a CC0 recorded layer"


@dataclass(frozen=True)
class Sound:
    id: str
    folder: str
    recipe: Recipe
    variants: int
    level: float
    mix_db: float
    bus: str
    method: str
    sources: tuple[str, ...] = ()
    loop: bool = False
    hp: float = 45.0
    drive: float = 0.7
    #: Accepted distance of the stored file from [member level], in LU.
    tolerance: float = 1.0
    #: Accepted spectral centroid of the loudest 200 ms, in hertz.
    centroid: tuple[float, float] = (200.0, 5000.0)
    #: Accepted time from the loudest moment to 40 dB below it, in seconds (one-shots).
    decay: tuple[float, float] = (0.02, 2.5)
    seconds: tuple[float, float] = field(default=(0.05, 2.6))


def _steps() -> list[Sound]:
    out = []
    for surface, sources, method in (
        ("concrete", (), f"{MODEL}: heel and sole contact clusters on shoe modes, grit, scuff"),
        ("steel", ("FOOT_METAL",), f"{MIXED}: the same contacts on 5 mm deck plate modes and on a recorded step"),
    ):
        for gait in ("walk", "run"):
            for side in ("l", "r"):
                level = {"walk": -25.0, "run": -23.0}[gait] + (1.0 if surface == "steel" else 0.0)
                out.append(
                    Sound(
                        f"foot_{surface}_{gait}_{side}", "feet", feet.step_recipe(surface, gait, side), 5,
                        level, -8.0 if gait == "walk" else -6.5, "SFX", method, sources,
                        centroid=(250.0, 3200.0), decay=(0.03, 0.6), seconds=(0.12, 1.2),
                    )
                )
    for surface, method in (
        ("ice", f"{MODEL}: the same contacts on a 45 mm ice sheet, frost"),
        ("water", f"{MODEL}: shoe slap, thrown water, closing bubbles"),
    ):
        for side in ("l", "r"):
            out.append(
                Sound(
                    f"foot_{surface}_walk_{side}", "feet", feet.step_recipe(surface, "walk", side), 5, -24.0, -11.0 if surface == "ice" else -8.5,
                    "SFX", method, centroid=(250.0, 3600.0), decay=(0.03, 0.8), seconds=(0.12, 1.3),
                )
            )
    return out


#: Loose things by the surface name their scenes give them: what is struck, then the accepted
#: centroid. The game picks soft or hard by the speed of the hit and trims within each.
KNOCKS: dict[str, tuple[str, tuple[float, float]]] = {
    "ceramic": ("mug or saucer modes", (900.0, 5500.0)),
    "paper": ("sheets, displaced air", (250.0, 4500.0)),
    "cardboard": ("damped carton walls, flaps", (130.0, 2200.0)),
    "steel": ("tin or flask modes", (600.0, 5000.0)),
    "wood": ("tray or stool modes", (250.0, 2600.0)),
    "plastic": ("bin or cup modes", (300.0, 3200.0)),
}


def _knocks() -> list[Sound]:
    out = []
    for surface, (what, centroid) in KNOCKS.items():
        for hard in (False, True):
            out.append(
                Sound(
                    f"knock_{surface}_{'hard' if hard else 'soft'}", "things", things.knock_recipe(surface, hard), 5,
                    -20.0 if hard else -26.0, -2.0 if hard else -5.0, "SFX",
                    f"{MODEL}: {what}, floor, grit; one landing, no baked bounces",
                    hp=70.0, centroid=centroid, decay=(0.02, 0.8), seconds=(0.1, 1.6),
                )
            )
    return out


def _fixture(sound_id: str, recipe: Recipe, level: float, mix_db: float, what: str, **limits: object) -> Sound:
    return Sound(sound_id, "things", recipe, 4, level, mix_db, "SFX", f"{MODEL}: {what}", hp=70.0, **limits)


SOUNDS: list[Sound] = _steps() + _knocks() + [
    _fixture("drawer_open", things.drawer_open, -23.0, -3.0, "catch, worn slides, end stop, loose pens", centroid=(250.0, 3200.0), decay=(0.05, 0.9), seconds=(0.4, 1.9)),
    _fixture("drawer_close", things.drawer_close, -20.0, -3.0, "worn slides, front against the frame, loose pens", centroid=(200.0, 3000.0), decay=(0.05, 0.9), seconds=(0.4, 1.9)),
    _fixture("switch_on", things.switch_on, -27.0, -4.0, "bakelite tumbler, wall box, contact blade", centroid=(500.0, 4500.0), decay=(0.005, 0.4), seconds=(0.06, 1.1)),
    _fixture("switch_off", things.switch_off, -27.5, -4.0, "bakelite tumbler, wall box", centroid=(400.0, 4200.0), decay=(0.005, 0.4), seconds=(0.06, 1.1)),
    _fixture("valve_turn", things.valve_turn, -24.0, -4.0, "dry packing on the stem, threads, pipe", centroid=(200.0, 2600.0), decay=(0.05, 1.5), seconds=(0.7, 2.5)),
    _fixture("lid_open", things.lid_open, -25.0, -4.0, "hinge, thin lid against its stop", centroid=(300.0, 3800.0), decay=(0.05, 0.9), seconds=(0.3, 2.0)),
    _fixture("lid_close", things.lid_close, -21.0, -3.0, "thin lid on the can", centroid=(300.0, 3800.0), decay=(0.05, 0.9), seconds=(0.3, 2.0)),
    _fixture("phone_lift", things.phone_lift, -25.0, -4.0, "handset off its prongs, hook switch, gongs, cord", centroid=(300.0, 3000.0), decay=(0.03, 0.6), seconds=(0.2, 1.7)),
    _fixture("phone_down", things.phone_down, -22.0, -4.0, "handset on its prongs, hook switch, gongs", centroid=(300.0, 3000.0), decay=(0.03, 0.6), seconds=(0.2, 1.7)),
    _fixture("page_lift", things.page_lift, -31.0, -4.0, "sheet friction, buckling, flap", centroid=(700.0, 5500.0), decay=(0.05, 0.6), seconds=(0.2, 1.1)),
    _fixture("page_down", things.page_down, -30.0, -4.0, "sheet friction, flap, desk", centroid=(500.0, 5500.0), decay=(0.05, 0.6), seconds=(0.2, 1.1)),
    Sound("lights_sag", "things", things.lights_sag, 1, -29.0, -12.0, "SFX", f"{MODEL}: ballasts on a low line, tubes striking again", loop=True, hp=70.0, centroid=(120.0, 1800.0), seconds=(5.9, 6.1)),
    Sound("jump_takeoff", "feet", feet.takeoff, 5, -29.0, -5.0, "SFX", f"{MODEL}: soles pressing free, cloth", centroid=(300.0, 3500.0), decay=(0.05, 0.6), seconds=(0.15, 1.0)),
    Sound("land_soft", "feet", feet.land_soft, 5, -23.0, -5.0, "SFX", f"{MODEL}: two shoes, body weight, cloth", centroid=(150.0, 2500.0), decay=(0.04, 0.8), seconds=(0.2, 1.4)),
    Sound("land_hard", "feet", feet.land_hard, 5, -19.0, -3.0, "SFX", f"{MODEL}: two shoes, body weight, cloth, loose buckles", centroid=(120.0, 2200.0), decay=(0.05, 1.2), seconds=(0.3, 2.0)),
    Sound("t01_select_past", "tool", tool.select_past, 6, -21.0, -4.0, "SFX", f"{MODEL}: clutch drag into one damped steel closing", centroid=(200.0, 1500.0), decay=(0.02, 0.45), seconds=(0.12, 0.8)),
    Sound("t01_select_future", "tool", tool.select_future, 6, -22.0, -4.0, "SFX", f"{MODEL}: sear, three-tooth ratchet, ringing brass and a spring", hp=120.0, centroid=(1600.0, 5500.0), decay=(0.05, 0.6), seconds=(0.2, 1.0)),
    Sound("t01_deselect", "tool", tool.deselect, 5, -25.0, -5.0, "SFX", f"{MODEL}: pawl lifted, return spring", hp=70.0, centroid=(500.0, 3500.0), decay=(0.02, 0.35), seconds=(0.1, 0.7)),
    Sound("t01_refused", "tool", tool.refused, 5, -22.0, -5.0, "SFX", f"{MODEL}: relay contacts chattering at mains rate", hp=70.0, centroid=(350.0, 2600.0), decay=(0.03, 0.35), seconds=(0.1, 0.7)),
    Sound("arc_attach", "tool", tool.arc_attach, 6, -19.0, -4.0, "SFX", f"{MIXED}: irregular discharge train, recorded pops and static", ("PRESSURE_BURST", "CRT_GLITCH"), hp=80.0, centroid=(900.0, 5000.0), decay=(0.08, 1.1), seconds=(0.35, 1.6)),
    Sound("arc_release", "tool", tool.arc_release, 4, -24.0, -6.0, "SFX", f"{MIXED}: discharge train guttering out", ("PRESSURE_BURST", "CRT_GLITCH"), hp=100.0, centroid=(900.0, 5500.0), decay=(0.03, 0.6), seconds=(0.12, 1.0)),
    Sound("arc_held", "tool", tool.arc_held, 2, -26.0, -8.0, "SFX", f"{MIXED}: mains-struck discharge train, one electrode per side", ("PRESSURE_BURST", "CRT_GLITCH"), loop=True, hp=100.0, centroid=(900.0, 5000.0), seconds=(4.9, 5.1)),
    Sound("transfer_body", "tool", tool.transfer_body, 1, -24.0, -9.0, "SFX", f"{MODEL}: loaded windings, loose frame, air", loop=True, centroid=(120.0, 900.0), seconds=(5.9, 6.1)),
    Sound("transfer_tension", "tool", tool.transfer_tension, 1, -25.0, -9.0, "SFX", f"{MIXED}: dense discharges, runaway escapement, strain", ("PRESSURE_BURST", "CRT_GLITCH"), loop=True, hp=100.0, centroid=(1000.0, 5000.0), seconds=(5.9, 6.1)),
    Sound("transfer_start", "tool", tool.transfer_start, 4, -18.0, -4.0, "SFX", f"{MIXED}: contactor throw, inrush hum, arcs", ("PRESSURE_BURST", "CRT_GLITCH"), centroid=(200.0, 2800.0), decay=(0.1, 1.2), seconds=(0.5, 2.0)),
    Sound("transfer_stop", "tool", tool.transfer_stop, 4, -20.0, -4.0, "SFX", f"{MIXED}: drawn contacts, iron falling back, cooling ticks", ("PRESSURE_BURST", "CRT_GLITCH"), centroid=(200.0, 3200.0), decay=(0.05, 1.2), seconds=(0.4, 2.0)),
    Sound("transfer_end", "tool", tool.transfer_end, 4, -18.0, -3.0, "SFX", f"{MODEL}: counter train running down into a hard stop", centroid=(200.0, 2800.0), decay=(0.08, 1.2), seconds=(0.4, 2.0)),
    Sound("cabinet_right", "props", props.cabinet_right, 4, -17.0, -2.0, "SFX", f"{MODEL}: sheet-steel panels, four loose drawers, reversed ring, foot slam", centroid=(150.0, 2200.0), decay=(0.2, 2.0), seconds=(1.0, 3.6)),
    Sound("cabinet_fall", "props", props.cabinet_fall, 4, -15.0, 0.0, "SFX", f"{MODEL}: sheet-steel panels, four loose drawers, paper", centroid=(120.0, 2000.0), decay=(0.3, 2.4), seconds=(1.2, 4.4)),
    Sound("door_open", "props", props.door_open, 4, -18.0, -3.0, "SFX", f"{MIXED}: bolt, break-away, rollers with flats, buffer stop", ("DOOR_LIFT",), centroid=(150.0, 2500.0), decay=(0.1, 2.9), seconds=(1.4, 4.0)),
    Sound("door_close", "props", props.door_close, 4, -17.0, -2.0, "SFX", f"{MIXED}: rollers with flats, leaves meeting, bolt", ("DOOR_LIFT",), centroid=(150.0, 2500.0), decay=(0.1, 2.4), seconds=(1.4, 4.4)),
    Sound("shutter_up", "props", props.shutter_up, 4, -17.0, -2.0, "SFX", f"{MODEL}: sixteen hooked slats over a drum, rails, stop bar", centroid=(200.0, 2800.0), decay=(0.3, 3.0), seconds=(1.6, 4.6)),
    Sound("shutter_down", "props", props.shutter_down, 4, -17.0, -2.0, "SFX", f"{MODEL}: sixteen hooked slats over a drum, rails, bar on the floor", centroid=(200.0, 2800.0), decay=(0.3, 2.6), seconds=(1.6, 4.6)),
    Sound("shutter_unjam", "props", props.shutter_unjam, 4, -17.0, -1.5, "SFX", f"{MODEL}: jammed curtain dragged, hook snapping, then the run up", centroid=(200.0, 2800.0), decay=(0.3, 3.0), seconds=(1.6, 4.8)),
    Sound("locker_lean", "props", props.locker_lean, 4, -26.0, -6.0, "SFX", f"{MODEL}: stick-slip at the foot, a sheet popping through", centroid=(200.0, 2800.0), decay=(0.05, 1.8), seconds=(0.5, 2.4)),
    Sound("locker_fall", "props", props.locker_fall, 4, -15.0, 0.0, "SFX", f"{MODEL}: empty sheet-steel shell, two loose doors, latches", centroid=(150.0, 2600.0), decay=(0.3, 2.6), seconds=(1.2, 4.6)),
    Sound("locker_right", "props", props.locker_right, 4, -17.0, -2.0, "SFX", f"{MODEL}: reversed ring, doors clapping to, foot drop", centroid=(150.0, 2600.0), decay=(0.2, 2.0), seconds=(1.0, 3.6)),
    Sound("clock_tick", "props", props.clock_tick, 6, -34.0, -4.0, "SFX", f"{MODEL}: pallet, wheel recoil, case", hp=130.0, centroid=(700.0, 4200.0), decay=(0.01, 0.4), seconds=(0.06, 0.6)),
    Sound("ice_crack", "props", props.ice_crack, 5, -20.0, -3.0, "SFX", f"{MODEL}: running fractures on an ice sheet, bending-wave dispersion", centroid=(500.0, 4500.0), decay=(0.1, 1.4), seconds=(0.4, 2.2)),
    Sound("ice_break", "props", props.ice_break, 4, -17.0, -1.0, "SFX", f"{MODEL}: fracture burst, slabs, shards, bubbles", centroid=(300.0, 3800.0), decay=(0.2, 2.2), seconds=(1.0, 3.6)),
    Sound("ice_melt", "props", props.ice_melt, 4, -18.0, -2.0, "SFX", f"{MODEL}: rotting fractures, a basin of water, bubbles", centroid=(250.0, 3000.0), decay=(0.2, 2.8), seconds=(1.4, 4.8)),
    Sound("ice_freeze", "props", props.ice_freeze, 4, -19.0, -2.0, "SFX", f"{MODEL}: racing crystals, a sheet swelling against its walls", centroid=(400.0, 4200.0), decay=(0.2, 2.4), seconds=(1.0, 3.8)),
    Sound("tape_wind", "props", props.tape_wind, 1, -26.0, -7.0, "SFX", f"{MODEL}: spools at three turns a second, fluttering tape edge", loop=True, hp=60.0, centroid=(250.0, 4000.0), seconds=(3.9, 4.1)),
    Sound("tape_reel", "props", props.tape_reel, 1, -28.0, -8.0, "SFX", f"{MODEL}: motor, belt, two reels rubbing once a turn, oxide hiss", loop=True, hp=60.0, centroid=(200.0, 3500.0), seconds=(5.9, 6.1)),
    Sound("cake_decay", "props", props.cake_decay, 4, -36.0, -6.0, "SFX", f"{MODEL}: crumb and sugar micro-contacts, slow sag", hp=80.0, centroid=(200.0, 2500.0), decay=(0.02, 2.4), seconds=(0.9, 3.2)),
    Sound("ui_stamp_heavy", "ui", ui.stamp_heavy, 6, -20.0, -5.0, "UI", f"{MIXED}: recorded rubber stamp re-struck on a modelled desk", ("TERMINAL_STAMP",), centroid=(150.0, 3000.0), decay=(0.02, 0.5), seconds=(0.2, 0.8)),
    Sound("ui_stamp_light", "ui", ui.stamp_light, 6, -23.0, -6.0, "UI", f"{MIXED}: recorded rubber stamp re-struck on a modelled desk", ("TERMINAL_STAMP",), centroid=(200.0, 3600.0), decay=(0.02, 0.4), seconds=(0.15, 0.7)),
    Sound("ui_row_focus", "ui", ui.row_focus, 6, -34.0, -11.0, "UI", f"{MODEL}: paper edge or pen tip friction", hp=200.0, centroid=(1200.0, 6000.0), decay=(0.005, 0.2), seconds=(0.03, 0.2)),
    Sound("ui_pause_slap", "ui", ui.pause_slap, 5, -22.0, -8.0, "UI", f"{MODEL}: sheets, displaced air, desk", centroid=(250.0, 3000.0), decay=(0.02, 0.5), seconds=(0.15, 0.8)),
    Sound("bed_room", "beds", beds.room_tone, 1, -30.0, -16.0, "Ambience", f"{MIXED}: ballast hum, ventilation from a recorded cabin, hall response", ("TRAIN_CABIN",), loop=True, centroid=(80.0, 700.0), seconds=(23.9, 24.1)),
    Sound("bed_shaft", "beds", beds.shaft, 1, -28.0, -12.0, "Ambience", f"{MIXED}: air past ledges, distant machinery from a recorded cabin", ("TRAIN_CABIN",), loop=True, centroid=(60.0, 500.0), seconds=(23.9, 24.1)),
    Sound("bed_street", "beds", beds.frozen_street, 1, -32.0, -24.0, "Ambience", f"{MODEL}: still air", loop=True, centroid=(100.0, 1200.0), seconds=(19.9, 20.1)),
]

BY_ID: dict[str, Sound] = {sound.id: sound for sound in SOUNDS}


def file_name(sound: Sound, variant: int) -> str:
    """Path of a variant (from 0) under game/audio/sfx."""
    return f"{sound.folder}/{sound.id}_{variant + 1:02d}.wav"
