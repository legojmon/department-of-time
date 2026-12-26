"""Every signal operation after synthesis, as ffmpeg commands built by pure functions.

Nothing here touches samples in Python. A command is a list of arguments; the pipeline runs it,
and the same list (with repository-relative paths) is written into the provenance sidecar, so a
shipped file can be rebuilt from its dry master by pasting the commands.

Stages:

1. ``assemble``  engine segments -> one mono 48 kHz float file: trim silence, splice with pauses.
2. ``master``    gain to ``MASTER_LUFS`` -> dry master, 48 kHz 24-bit WAV (``audio/vo/dry``).
3. ``chain``     the speaker-character preset (``ceiling_pa``, ``intercom_close``) -> float file.
4. ``encode``    gain to ``SHIP_LUFS`` under ``PEAK_CEILING_DBTP`` -> Ogg Vorbis (``game/assets``).

Loudness is measured with ffmpeg's EBU R128 meter (``loudnorm`` in analysis mode) and applied as
a plain gain, so normalising never changes the character of the sound. Output is bit-exact
(``-bitexact``): the same input and the same ffmpeg build give the same bytes.
"""

from __future__ import annotations

import hashlib
import json
import math
import re
import subprocess
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path

from .wavinfo import wav_info

MASTER_RATE = 48000
MASTER_BITS = 24
MASTER_LUFS = -23.0  # dry masters: EBU R128 programme level, leaves headroom for any later chain
SHIP_LUFS = -18.0  # shipped dialogue, integrated, before the in-game bus
PEAK_CEILING_DBTP = -1.5
LIMITER_MARGIN_DB = 1.0  # the limiter works on samples; inter-sample and codec overshoot need room
LOUDNESS_TOLERANCE_LU = 1.0
HEAD_MS = 60
TAIL_MS = 220
VORBIS_QUALITY = 5
TRIM_THRESHOLD_DB = -50

_BASE = ("ffmpeg", "-hide_banner", "-nostdin", "-nostats", "-y")
_BITEXACT = ("-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact")


class FfmpegError(RuntimeError):
    """ffmpeg failed or printed something the pipeline cannot use."""


# ------------------------------------------------------------------------------------ presets
@dataclass(frozen=True)
class Preset:
    """A named, versioned filter chain. Change a filter -> raise ``version``; the audit then
    reports every shipped file that was processed with the old chain."""

    id: str
    version: int
    summary: str
    stages: tuple[tuple[str, str], ...]  # (what the stage is for, ffmpeg filter)

    @property
    def graph(self) -> str:
        return ",".join(f for _, f in self.stages)

    @property
    def digest(self) -> str:
        return hashlib.sha256(f"{self.id}/{self.version}\n{self.graph}".encode()).hexdigest()


PRESETS: Mapping[str, Preset] = {
    p.id: p
    for p in (
        Preset(
            id="ceiling_pa",
            version=1,
            summary="Old ceiling horn speaker fed from worn tape, heard across an office.",
            stages=(
                ("band-limit low, 24 dB/oct at 300 Hz", "highpass=f=300:poles=2"),
                ("band-limit low, second section", "highpass=f=300:poles=2"),
                ("band-limit high, 24 dB/oct at 3.8 kHz", "lowpass=f=3800:poles=2"),
                ("band-limit high, second section", "lowpass=f=3800:poles=2"),
                (
                    "gentle compression, 3:1 above -20 dBFS",
                    "acompressor=threshold=0.1:ratio=3:attack=10:release=180:makeup=1.6:knee=3",
                ),
                ("drive into the amplifier", "volume=6dB"),
                ("light saturation (tanh)", "asoftclip=type=tanh:oversample=2"),
                ("horn resonance, throat", "equalizer=f=1250:t=q:w=4:g=5"),
                ("horn resonance, mouth", "equalizer=f=2700:t=q:w=6:g=3"),
                ("short metallic comb of the horn (1.3 and 2.9 ms)", "aecho=1:0.6:1.3|2.9:0.35|0.2"),
                ("tape wow, about +-0.17 % at 0.55 Hz", "vibrato=f=0.55:d=0.2"),
                ("tape flutter, about +-0.09 % at 7.5 Hz", "vibrato=f=7.5:d=0.007"),
                ("a touch of room slap (83 and 147 ms)", "aecho=1:1:83|147:0.16|0.07"),
            ),
        ),
        Preset(
            id="intercom_close",
            version=1,
            summary="Small desk or wall intercom at arm's length: boxy, compressed, no room.",
            stages=(
                ("band-limit low at 220 Hz", "highpass=f=220:poles=2"),
                ("band-limit high, 24 dB/oct at 5.2 kHz", "lowpass=f=5200:poles=2"),
                ("band-limit high, second section", "lowpass=f=5200:poles=2"),
                (
                    "hard compression, 5:1 above -24 dBFS",
                    "acompressor=threshold=0.063:ratio=5:attack=4:release=90:makeup=2.5:knee=2",
                ),
                ("drive into the small amplifier", "volume=8dB"),
                ("saturation (atan)", "asoftclip=type=atan:oversample=2"),
                ("box resonance of the housing", "equalizer=f=1900:t=q:w=2.5:g=4"),
                ("grille presence", "equalizer=f=3400:t=q:w=5:g=2.5"),
                ("comb of the grille cavity (0.7 ms)", "aecho=1:0.7:0.7:0.3"),
                ("faint flutter, about +-0.05 % at 6.8 Hz", "vibrato=f=6.8:d=0.0045"),
            ),
        ),
    )
}


def preset(preset_id: str) -> Preset:
    try:
        return PRESETS[preset_id]
    except KeyError as exc:
        raise FfmpegError(f"unknown preset {preset_id!r}; one of {', '.join(sorted(PRESETS))}") from exc


# ----------------------------------------------------------------------------------- commands
@dataclass(frozen=True)
class Part:
    """One engine segment and the silence spliced after it."""

    path: Path
    pause_after_ms: int = 0


def _trim() -> str:
    """Cut leading and trailing silence of a segment, keep a short breath, fade the cut edges."""
    threshold = f"{TRIM_THRESHOLD_DB}dB"
    return (
        f"silenceremove=start_periods=1:start_threshold={threshold}:start_silence=0.02:detection=peak,"
        "afade=t=in:d=0.005,areverse,"
        f"silenceremove=start_periods=1:start_threshold={threshold}:start_silence=0.04:detection=peak,"
        "afade=t=in:d=0.01,areverse"
    )


def assemble_graph(pauses_ms: Sequence[int], *, head_ms: int = HEAD_MS, tail_ms: int = TAIL_MS) -> str:
    """Filter graph that splices ``len(pauses_ms)`` inputs; ``pauses_ms[i]`` follows input ``i``.

    The pause after the last input is ignored: every line ends with ``tail_ms`` of silence.
    """
    if not pauses_ms:
        raise FfmpegError("nothing to assemble")
    if any(p < 0 for p in pauses_ms) or head_ms < 0 or tail_ms < 0:
        raise FfmpegError("pauses cannot be negative")
    count = len(pauses_ms)
    chains = []
    for index, pause in enumerate(pauses_ms):
        pad_ms = tail_ms if index == count - 1 else pause
        chain = (
            f"[{index}:a]aformat=sample_fmts=flt:channel_layouts=mono,"
            f"aresample={MASTER_RATE}:resampler=soxr:precision=28,{_trim()}"
        )
        if pad_ms:
            chain += f",apad=pad_dur={pad_ms / 1000:.3f}"
        chains.append(chain + f"[s{index}]")
    joined = "".join(f"[s{i}]" for i in range(count))
    tail = f"{joined}concat=n={count}:v=0:a=1" if count > 1 else "[s0]anull"
    if head_ms:
        tail += f",adelay={head_ms}:all=1"
    return ";".join(chains) + ";" + tail + "[out]"


def assemble_command(parts: Sequence[Part], out: Path, *, head_ms: int = HEAD_MS, tail_ms: int = TAIL_MS) -> list[str]:
    args = list(_BASE)
    for part in parts:
        args += ["-i", str(part.path)]
    graph = assemble_graph([p.pause_after_ms for p in parts], head_ms=head_ms, tail_ms=tail_ms)
    args += ["-filter_complex", graph, "-map", "[out]", *_BITEXACT]
    args += ["-ar", str(MASTER_RATE), "-ac", "1", "-c:a", "pcm_f32le", str(out)]
    return args


def measure_command(src: Path) -> list[str]:
    """EBU R128 analysis only; the numbers arrive as JSON on stderr."""
    analysis = f"loudnorm=I={SHIP_LUFS}:TP={PEAK_CEILING_DBTP}:LRA=11:print_format=json"
    return [*_BASE, "-i", str(src), "-map", "0:a:0", "-af", analysis, "-f", "null", "-"]


def master_command(src: Path, out: Path, gain_db: float) -> list[str]:
    return [
        *_BASE, "-i", str(src), "-map", "0:a:0", "-af", f"volume={gain_db:.2f}dB", *_BITEXACT,
        "-ar", str(MASTER_RATE), "-ac", "1", "-c:a", "pcm_s24le", str(out),
    ]  # fmt: skip


def chain_command(src: Path, out: Path, chain: Preset) -> list[str]:
    return [
        *_BASE, "-i", str(src), "-map", "0:a:0", "-af", chain.graph, *_BITEXACT,
        "-ar", str(MASTER_RATE), "-ac", "1", "-c:a", "pcm_f32le", str(out),
    ]  # fmt: skip


def encode_filters(gain_db: float, *, limit: bool) -> str:
    filters = [f"volume={gain_db:.2f}dB"]
    if limit:
        ceiling = 10 ** ((PEAK_CEILING_DBTP - LIMITER_MARGIN_DB) / 20)
        filters.append(f"alimiter=limit={ceiling:.4f}:attack=2:release=60:level=false")
    return ",".join(filters)


def encode_command(src: Path, out: Path, gain_db: float, *, limit: bool) -> list[str]:
    return [
        *_BASE, "-i", str(src), "-map", "0:a:0", "-af", encode_filters(gain_db, limit=limit), *_BITEXACT,
        "-ar", str(MASTER_RATE), "-ac", "1", "-c:a", "libvorbis", "-q:a", str(VORBIS_QUALITY), str(out),
    ]  # fmt: skip


def mp3_command(src: Path, out: Path) -> list[str]:
    """Listening copies for review outside the repository (never shipped)."""
    return [*_BASE, "-i", str(src), "-map", "0:a:0", *_BITEXACT, "-c:a", "libmp3lame", "-q:a", "2", str(out)]


def concat_command(sources: Sequence[Path], out: Path, *, gap_ms: int) -> list[str]:
    """Join listening copies with ``gap_ms`` of silence between them."""
    if not sources:
        raise FfmpegError("nothing to join")
    args = list(_BASE)
    for src in sources:
        args += ["-i", str(src)]
    chains = []
    for index in range(len(sources)):
        chain = f"[{index}:a]aformat=sample_fmts=flt:channel_layouts=mono,aresample={MASTER_RATE}"
        if index < len(sources) - 1 and gap_ms:
            chain += f",apad=pad_dur={gap_ms / 1000:.3f}"
        chains.append(chain + f"[c{index}]")
    joined = "".join(f"[c{i}]" for i in range(len(sources)))
    graph = ";".join(chains) + f";{joined}concat=n={len(sources)}:v=0:a=1[out]"
    return [*args, "-filter_complex", graph, "-map", "[out]", *_BITEXACT, "-c:a", "libmp3lame", "-q:a", "2", str(out)]


# ----------------------------------------------------------------------------------- loudness
@dataclass(frozen=True)
class Loudness:
    integrated_lufs: float
    true_peak_dbtp: float
    range_lu: float

    def to_json(self) -> dict[str, float]:
        return {
            "integrated_lufs": round(self.integrated_lufs, 2),
            "true_peak_dbtp": round(self.true_peak_dbtp, 2),
            "range_lu": round(self.range_lu, 2),
        }


_JSON_BLOCK = re.compile(r"\{[^{}]*\"input_i\"[^{}]*\}", re.DOTALL)


def parse_loudness(stderr: str) -> Loudness:
    """Read the JSON block ``loudnorm`` prints at the end of an analysis pass."""
    blocks = _JSON_BLOCK.findall(stderr)
    if not blocks:
        raise FfmpegError("no loudness report in the ffmpeg output")
    data = json.loads(blocks[-1])
    try:
        values = [float(data[key]) for key in ("input_i", "input_tp", "input_lra")]
    except (KeyError, ValueError) as exc:
        raise FfmpegError(f"unreadable loudness report: {blocks[-1]}") from exc
    if not all(math.isfinite(v) for v in values):
        raise FfmpegError("the file is silent or too short to measure (loudness is not finite)")
    return Loudness(integrated_lufs=values[0], true_peak_dbtp=values[1], range_lu=values[2])


def gain_to(measured: Loudness, target_lufs: float, *, ceiling_dbtp: float = PEAK_CEILING_DBTP) -> tuple[float, bool]:
    """Gain in dB that brings ``measured`` to ``target_lufs`` and whether peaks then need the limiter."""
    gain = round(target_lufs - measured.integrated_lufs, 2)
    return gain, measured.true_peak_dbtp + gain > ceiling_dbtp


# ------------------------------------------------------------------------------------- runner
@dataclass(frozen=True)
class RunResult:
    returncode: int
    stderr: str
    stdout: str = ""


Runner = Callable[[Sequence[str]], RunResult]


def run_ffmpeg(args: Sequence[str]) -> RunResult:
    try:
        proc = subprocess.run(
            list(args), capture_output=True, text=True, encoding="utf-8", errors="replace", check=False
        )
    except FileNotFoundError as exc:
        raise FfmpegError("ffmpeg is not on PATH") from exc
    return RunResult(returncode=proc.returncode, stderr=proc.stderr, stdout=proc.stdout)


def checked(runner: Runner, args: Sequence[str]) -> RunResult:
    result = runner(args)
    if result.returncode != 0:
        tail = "\n".join(result.stderr.strip().splitlines()[-8:])
        raise FfmpegError(f"ffmpeg exited with {result.returncode}: {' '.join(args[:1])} ... {args[-1]}\n{tail}")
    return result


def measure(runner: Runner, src: Path) -> Loudness:
    return parse_loudness(checked(runner, measure_command(src)).stderr)


def wav_duration(path: Path) -> float:
    return wav_info(path).seconds


_VERSION = re.compile(r"ffmpeg version (\S+)")


def ffmpeg_version(runner: Runner = run_ffmpeg) -> str:
    result = checked(runner, ["ffmpeg", "-hide_banner", "-version"])
    match = _VERSION.search(result.stdout) or _VERSION.search(result.stderr)
    if match is None:
        raise FfmpegError("cannot read the ffmpeg version")
    return match[1]


def display(args: Sequence[str], replacements: Mapping[str, str]) -> str:
    """One shell-like line for the provenance log; absolute paths become the given short names."""
    out = []
    for arg in args:
        shown = replacements.get(arg, arg)
        out.append(f'"{shown}"' if any(ch in shown for ch in " ;[]|") else shown)
    return " ".join(out)
