"""Mixes a walk through one room from the finished files: `python tools/sfx/preview.py`.

Writes build/sfx_preview.wav (and .mp3 when ffmpeg is there) and prints the cue list. Levels are
the ones the game uses: the trim of each sound, its distance, the same small random steps in level
and pitch, never the same take twice in a row. It is a listening aid, not a recording of the game;
game/audio/debug/sfx_room_probe.tscn makes one of those.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

import numpy as np  # noqa: E402

from dotsfx.catalog import BY_ID, file_name  # noqa: E402
from dotsfx.dsp import SR, db, fade, integrated, limit, mix_at, read_wav, rng_of, samples, true_peak_db, write_wav  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
SOUNDS = REPO / "game" / "audio" / "sfx"
OUT = REPO / "build" / "sfx_preview.wav"
LENGTH = 78.0
#: Louder than in the game by this much, so that it can be judged on small speakers.
LIFT_DB = 6.0


class Mix:
    def __init__(self) -> None:
        self.out = np.zeros((samples(LENGTH), 2))
        self.rng = rng_of("preview")
        self.last: dict[str, int] = {}
        self.cues: list[tuple[float, str]] = []

    def load(self, sound_id: str, take: int) -> np.ndarray:
        return read_wav(SOUNDS / file_name(BY_ID[sound_id], take))[0]

    def play(self, t: float, sound_id: str, pan: float = 0.0, gain_db: float = 0.0, note: str = "") -> None:
        """[pan] from -1 (left) to 1; [gain_db] is what distance takes away."""
        sound = BY_ID[sound_id]
        take = int(self.rng.integers(sound.variants))
        if sound.variants > 1 and take == self.last.get(sound_id):
            take = (take + 1) % sound.variants
        self.last[sound_id] = take
        x = self.load(sound_id, take)
        rate = 1.0 + float(self.rng.uniform(-0.03, 0.03))
        x = np.interp(np.arange(0, len(x) - 1, rate), np.arange(len(x)), x)
        x = x * db(sound.mix_db + gain_db + float(self.rng.uniform(-1.2, 1.2)))
        self._place(t, x, pan)
        if note:
            self.cues.append((t, f"{sound_id}: {note}"))

    def loop(self, t0: float, t1: float, sound_id: str, take: int = 0, pan: float = 0.0, gain_db: float = 0.0, rise: float = 0.15, fall: float = 0.2) -> None:
        sound = BY_ID[sound_id]
        x = self.load(sound_id, take)
        n = samples(t1 - t0)
        start = int(self.rng.integers(len(x)))
        x = np.take(x, np.arange(start, start + n), axis=0, mode="wrap") * db(sound.mix_db + gain_db)
        if x.ndim == 2:
            slope = fade(np.ones(n), rise, fall)
            at = samples(t0)
            self.out[at : at + n] += (x * slope[:, None])[: len(self.out) - at]
        else:
            self._place(t0, fade(x, rise, fall), pan)

    def _place(self, t: float, x: np.ndarray, pan: float) -> None:
        angle = (pan * 0.8 + 1.0) * np.pi / 4.0
        for side, gain in enumerate((np.cos(angle), np.sin(angle))):
            channel = self.out[:, side]
            mix_at(channel, x, t, gain * 1.19)

    def steps(self, t: float, count: int, surface: str, gait: str = "walk", note: str = "") -> float:
        """A row of steps with a person's uneven stride; returns the time after the last."""
        gap = 0.33 if gait == "run" else 0.52
        for index in range(count):
            side = "l" if index % 2 == 0 else "r"
            self.play(t, f"foot_{surface}_{gait}_{side}", -0.12 if side == "l" else 0.12, 0.0, note if index == 0 else "")
            t += gap * float(self.rng.uniform(0.94, 1.07))
        return t

    def transfer(self, t0: float, t1: float, ran_out: bool, note: str) -> None:
        self.play(t0, "transfer_start", 0.15, 0.0, note)
        self.loop(t0, t1, "arc_held", 0, -0.3)
        self.loop(t0, t1, "arc_held", 1, 0.35)
        self.loop(t0, t1 + 0.15, "transfer_body", 0, 0.1, 0.0, 0.7)
        self.loop(t0 + 0.5, t1 + 0.05, "transfer_tension", 0, 0.1, 0.0, 1.2, 0.1)
        self.loop(t0 + 0.1, t1 + 0.4, "lights_sag", 0, 0.0, 0.0, 0.6, 0.5)
        self.play(t1, "transfer_end" if ran_out else "transfer_stop", 0.1, 0.0, "one side ran out" if ran_out else "let go")
        self.play(t1 + 0.04, "arc_release", -0.3)
        self.play(t1 + 0.07, "arc_release", 0.35)


def build() -> Mix:
    m = Mix()
    m.loop(0.0, LENGTH, "bed_room", rise=2.0, fall=3.0)
    m.cues.append((0.0, "bed_room: the hall with nobody in it"))
    for tick in range(3, 76):
        m.play(tick + float(m.rng.uniform(-0.007, 0.007)), "clock_tick", 0.5, -7.0, "a wall clock, once a second" if tick == 3 else "")
    t = m.steps(4.0, 8, "concrete", note="walking in on concrete")
    m.play(t + 0.3, "switch_on", 0.2, 0.0, "a desk lamp")
    m.play(t + 1.7, "drawer_open", 0.1, 0.0, "the desk")
    m.play(t + 2.9, "page_lift", 0.0, 0.0, "a note from the drawer")
    m.play(t + 5.0, "page_down", 0.0)
    m.play(t + 5.9, "drawer_close", 0.1)
    m.play(t + 7.4, "phone_lift", -0.2, 0.0, "the telephone; nobody")
    m.play(t + 9.2, "phone_down", -0.2)
    m.play(t + 10.4, "knock_ceramic_soft", 0.3, -4.0, "an elbow catches a mug, a tin and a file")
    m.play(t + 10.62, "knock_ceramic_hard", 0.35, -4.0)
    m.play(t + 10.9, "knock_ceramic_soft", 0.4, -9.0)
    m.play(t + 11.5, "knock_steel_hard", 0.4, -6.0)
    m.play(t + 11.78, "knock_steel_soft", 0.45, -8.0)
    m.play(t + 12.2, "knock_paper_hard", 0.1, -2.0)
    t = m.steps(t + 13.2, 5, "steel", note="across the deck plates")
    m.play(t + 0.4, "t01_select_past", -0.2, 0.0, "left hand takes the jammed shutter")
    m.play(t + 0.42, "arc_attach", -0.4)
    m.loop(t + 0.5, t + 2.5, "arc_held", 0, -0.3, -4.0)
    m.play(t + 1.6, "t01_select_future", 0.2, 0.0, "right hand takes the leaning locker")
    m.play(t + 1.62, "arc_attach", 0.45)
    m.loop(t + 1.7, t + 2.5, "arc_held", 1, 0.35, -4.0)
    begin = t + 2.5
    m.transfer(begin, begin + 5.6, False, "hours cross over; the lights sag")
    m.play(begin + 1.7, "locker_lean", 0.5, -2.0, "it leans")
    m.play(begin + 3.6, "locker_lean", 0.5, -1.0)
    m.play(begin + 5.3, "locker_fall", 0.5, -1.0, "and comes down")
    t = begin + 8.8
    m.play(t, "t01_refused", 0.1, 0.0, "nothing to take there")
    m.play(t + 1.1, "t01_select_past", -0.2)
    m.play(t + 1.12, "arc_attach", -0.4)
    m.play(t + 1.9, "t01_select_future", 0.2, 0.0, "a blank tape for the rest")
    m.play(t + 1.92, "arc_attach", 0.4)
    m.transfer(t + 2.6, t + 7.2, True, "the last hours")
    m.loop(t + 2.8, t + 7.2, "tape_wind", 0, 0.4)
    m.play(t + 7.0, "shutter_unjam", -0.2, -1.0, "the shutter tears loose and runs up")
    m.play(t + 9.7, "ui_stamp_heavy", 0.0, 0.0, "approved")
    t = m.steps(t + 10.9, 5, "concrete", "run", "running for it")
    m.play(t, "jump_takeoff", 0.0, 0.0, "a jump")
    m.play(t + 0.66, "land_hard", 0.0)
    m.play(t + 1.9, "ui_pause_slap", 0.0, 0.0, "the pause form on the desk")
    for index in range(4):
        m.play(t + 2.8 + 0.27 * index, "ui_row_focus", 0.0, 0.0, "down the rows" if index == 0 else "")
    m.play(t + 4.4, "ui_stamp_light", 0.0, 0.0, "a choice made")
    t += 5.6
    m.play(t, "door_open", 0.2, -2.0, "the sliding door to the next room")
    t = m.steps(t + 2.6, 5, "ice", note="out over the frozen basin")
    m.play(t, "ice_crack", 0.1, 0.0, "it complains")
    m.play(t + 1.0, "ice_crack", -0.2, -2.0)
    m.play(t + 2.0, "ice_melt", 0.0, 0.0, "thirty hours of thaw")
    t = m.steps(t + 5.0, 4, "water", note="wading")
    m.play(t + 0.4, "ice_freeze", 0.0, 0.0, "and back again")
    m.play(t + 3.6, "valve_turn", -0.4, -2.0, "a stiff valve")
    m.play(t + 5.6, "lid_open", 0.3, 0.0, "the bin")
    m.play(t + 6.2, "knock_paper_soft", 0.3)
    m.play(t + 6.9, "lid_close", 0.3)
    m.play(t + 8.4, "door_close", 0.2, -2.0, "the door again")
    return m


def main() -> int:
    mix = build()
    x = fade_ends(mix.out * db(LIFT_DB))
    if true_peak_db(x) > -1.5:
        x = np.stack([limit(x[:, side], -1.7) for side in range(2)], axis=1)
    OUT.parent.mkdir(exist_ok=True)
    write_wav(OUT, x, rng_of("preview", "dither"))
    stored = read_wav(OUT)[0]
    print(f"{OUT}  {len(stored) / SR:.1f} s  {integrated(stored):.1f} LUFS  {true_peak_db(stored):.1f} dBTP")
    for t, text in sorted(mix.cues):
        print(f"{int(t // 60)}:{t % 60:04.1f}  {text}")
    if shutil.which("ffmpeg"):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(OUT), "-b:a", "192k", str(OUT.with_suffix(".mp3"))], check=True)
    return 0


def fade_ends(x: np.ndarray) -> np.ndarray:
    return x * fade(np.ones(len(x)), 0.05, 0.3)[:, None]


if __name__ == "__main__":
    sys.exit(main())
