"""Measures every generated sound: `python tools/sfx/qa.py`. Exits 1 if any limit is broken.

Nobody heard these files while they were made, so this is what stands in for ears: level and
peak, clean ends, closed loops, variants that really differ, and the marks that give
synthesis away (glassy smooth tails, a silent floor, pure tones, a full bright band, rumble).
`--sheets DIR` also draws every file as waveform and spectrogram, one PNG per folder.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from scipy.signal import get_window, stft

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

from dotsfx.catalog import SOUNDS, Sound, file_name  # noqa: E402
from dotsfx.dsp import EPS, SR, read_wav, samples, true_peak_db  # noqa: E402
from dotsfx.master import measure  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "game" / "audio" / "sfx"
PEAK_LIMIT = -1.0
DC_LIMIT = 0.0008
#: First and last sample of a one-shot, relative to its peak (-50 dB).
END_LIMIT = 0.0032
#: Two variants of one sound must not line up better than this as waveforms ...
MAX_WAVE_LIKENESS = 0.85
#: ... nor lie closer than this as band levels over time, in dB.
MIN_BAND_DISTANCE = 1.2
#: Roughness of a decay: rms distance of its 10 ms levels from a straight line, in dB.
MIN_TAIL_ROUGHNESS = 0.45


def mono_of(x: np.ndarray) -> np.ndarray:
    return x if x.ndim == 1 else x.mean(axis=1)


def levels(x: np.ndarray, step_s: float) -> np.ndarray:
    size = samples(step_s)
    count = max(len(x) // size, 1)
    x = np.pad(x, (0, max(count * size - len(x), 0)))[: count * size]
    return 10.0 * np.log10(np.mean(x.reshape(count, size) ** 2, axis=1) + 1e-12)


def spectrum(x: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    size = max(len(x), 4096)
    power = np.abs(np.fft.rfft(x * np.hanning(len(x)), size)) ** 2 + 1e-20
    return np.fft.rfftfreq(size, 1.0 / SR), power


def loudest(x: np.ndarray, seconds: float = 0.2) -> np.ndarray:
    size = min(samples(seconds), len(x))
    total = np.concatenate([[0.0], np.cumsum(x * x)])
    at = int(np.argmax(total[size:] - total[:-size]))
    return x[at : at + size]


def share(freqs: np.ndarray, power: np.ndarray, low: float, high: float) -> float:
    inside = power[(freqs >= low) & (freqs < high)].sum()
    return float(10.0 * np.log10(inside / power.sum() + 1e-12))


def decay_time(x: np.ndarray, drop: float = 40.0) -> float:
    level = levels(x, 0.01)
    top = int(np.argmax(level))
    loud = np.nonzero(level[top:] > level[top] - drop)[0]
    return float(loud[-1] + 1) * 0.01


def tail_roughness(x: np.ndarray) -> float:
    """How far the dying part wanders from a perfect exponential."""
    level = levels(x, 0.01)
    top = int(np.argmax(level))
    alive = np.nonzero(level[top:] > level[top] - 40.0)[0]
    part = level[top + 1 : top + int(alive[-1]) + 1]
    if len(part) < 5:
        return float("nan")
    t = np.arange(len(part))
    return float(np.std(part - np.polyval(np.polyfit(t, part, 1), t)))


def tone_db(x: np.ndarray) -> float:
    """Highest spectral line over its surroundings (a third of an octave), above 200 Hz."""
    freqs, power = spectrum(x)
    keep = (freqs > 200) & (freqs < 12000)
    freqs, power = freqs[keep], power[keep]
    grid = np.geomspace(200, 12000, 72)
    best = 0.0
    for low, high in zip(grid[:-4], grid[4:]):
        band = power[(freqs >= low) & (freqs < high)]
        if len(band) > 8 and band.sum() > 0.02 * power.sum():
            best = max(best, 10.0 * np.log10(band.max() / np.mean(band)))
    return best


def bands(x: np.ndarray, count: int = 24) -> np.ndarray:
    _, _, z = stft(x, SR, nperseg=1024, noverlap=768)
    power = np.abs(z) ** 2
    freqs = np.fft.rfftfreq(1024, 1.0 / SR)
    edges = np.geomspace(90, 14000, count + 1)
    rows = [power[(freqs >= a) & (freqs < max(b, a + 48))].mean(axis=0) for a, b in zip(edges, edges[1:])]
    table = 10.0 * np.log10(np.array(rows) + 1e-12)
    return np.maximum(table, table.max() - 60.0)


def likeness(a: np.ndarray, b: np.ndarray) -> tuple[float, float]:
    size = len(a) + len(b)
    cross = np.fft.irfft(np.fft.rfft(a, size) * np.conj(np.fft.rfft(b, size)), size)
    wave = float(np.max(np.abs(cross)) / (np.linalg.norm(a) * np.linalg.norm(b) + EPS))
    left, right = bands(a), bands(b)
    width = min(left.shape[1], right.shape[1])
    gap = left[:, :width] - right[:, :width]
    return wave, float(np.sqrt(np.mean((gap - gap.mean()) ** 2)))


def seam(x: np.ndarray) -> tuple[float, float]:
    """The join of a loop against the rest of it: sample step over the usual largest step,
    and the change of spectrum there as a percentile of all such changes."""
    around = np.concatenate([x[-samples(0.5) :], x[: samples(0.5)]])
    middle = samples(0.5)
    usual = np.quantile(np.abs(np.diff(x)), 0.999) + EPS
    step = float(np.max(np.abs(np.diff(around[middle - 2 : middle + 2])))) / usual
    tripled = np.concatenate([x, x[: samples(0.2)]])
    table = bands(tripled)
    flux = np.sqrt(np.mean(np.diff(table, axis=1) ** 2, axis=0))
    at = len(x) // 256
    return step, float(np.mean(flux <= np.max(flux[at - 2 : at + 3])))


def check(sound: Sound, variant: int, folder: Path) -> tuple[dict, list[str]]:
    x, rate, chunks = read_wav(folder / file_name(sound, variant))
    mono = mono_of(x)
    wrong: list[str] = []
    row = {"file": file_name(sound, variant), "seconds": len(x) / SR}
    row["lufs"] = measure(sound, x)
    row["peak"] = true_peak_db(x)
    row["dc"] = float(np.max(np.abs(np.atleast_1d(x.mean(axis=0)))))
    part = mono if sound.loop else loudest(mono)
    freqs, power = spectrum(part)
    audible = freqs > 30
    row["centroid"] = float((freqs[audible] * power[audible]).sum() / power[audible].sum())
    row["sub"] = share(freqs, power, 0, 50)
    row["air"] = share(freqs, power, 10000, 24000)
    row["tone"] = tone_db(mono)
    if rate != SR:
        wrong.append(f"rate {rate}")
    if ("smpl" in chunks) != sound.loop:
        wrong.append("loop chunk missing or not wanted")
    if (x.ndim == 2) != (sound.folder == "beds"):
        wrong.append("channels")
    if row["peak"] > PEAK_LIMIT:
        wrong.append(f"true peak {row['peak']:.2f}")
    if abs(row["lufs"] - sound.level) > sound.tolerance:
        wrong.append(f"loudness {row['lufs']:.1f}, wanted {sound.level:.1f}")
    if row["dc"] > DC_LIMIT:
        wrong.append(f"dc {row['dc']:.5f}")
    if not sound.seconds[0] <= row["seconds"] <= sound.seconds[1]:
        wrong.append(f"length {row['seconds']:.2f}")
    if not sound.centroid[0] <= row["centroid"] <= sound.centroid[1]:
        wrong.append(f"centroid {row['centroid']:.0f}")
    if row["sub"] > -10.0:
        wrong.append(f"rumble {row['sub']:.1f} dB")
    if row["air"] > -9.0:
        wrong.append(f"bright {row['air']:.1f} dB")
    if sound.loop:
        row["seam_step"], row["seam_rank"] = seam(mono)
        if row["seam_step"] > 1.5:
            wrong.append(f"seam step {row['seam_step']:.2f}")
        if row["seam_rank"] > 0.995:
            wrong.append(f"seam spectrum {row['seam_rank']:.3f}")
        return row, wrong
    peak = float(np.max(np.abs(mono)))
    row["ends"] = float(max(abs(mono[0]), abs(mono[-1])) / peak)
    row["decay"] = decay_time(mono)
    row["rough"] = tail_roughness(mono)
    row["floor"] = float(levels(mono, 0.01)[-4:-1].mean())
    if row["ends"] > END_LIMIT:
        wrong.append(f"ends {row['ends']:.4f}")
    if not sound.decay[0] <= row["decay"] <= sound.decay[1]:
        wrong.append(f"decay {row['decay']:.2f}")
    if row["rough"] < MIN_TAIL_ROUGHNESS:
        wrong.append(f"tail too smooth {row['rough']:.2f} dB")
    if not -100.0 < row["floor"] < -40.0:
        wrong.append(f"floor {row['floor']:.0f}")
    return row, wrong


def check_family(sound: Sound, folder: Path) -> tuple[float, float, list[str]]:
    waves = [mono_of(read_wav(folder / file_name(sound, v))[0]) for v in range(sound.variants)]
    worst_wave, worst_gap, wrong = 0.0, 99.0, []
    for i in range(len(waves)):
        for j in range(i + 1, len(waves)):
            wave, gap = likeness(waves[i], waves[j])
            worst_wave, worst_gap = max(worst_wave, wave), min(worst_gap, gap)
            if wave > MAX_WAVE_LIKENESS or gap < MIN_BAND_DISTANCE:
                wrong.append(f"{sound.id}: {i + 1} and {j + 1} alike (wave {wave:.2f}, bands {gap:.2f} dB)")
    return worst_wave, worst_gap, wrong


def check_manifest(folder: Path) -> list[str]:
    entries = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))["files"]
    wanted = {file_name(s, v) for s in SOUNDS for v in range(s.variants)}
    wrong = [f"manifest: {name}" for name in sorted(wanted ^ {e["file"] for e in entries})]
    wrong += [f"not in the catalogue: {p.relative_to(folder).as_posix()}" for p in folder.glob("*/*.wav") if p.relative_to(folder).as_posix() not in wanted]
    for entry in entries:
        path = folder / entry["file"]
        if path.exists() and hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
            wrong.append(f"hash differs: {entry['file']}")
    return wrong


def picture(x: np.ndarray) -> tuple[np.ndarray, float]:
    """Levels in dB on 160 logarithmic rows from 60 Hz to 20 kHz and at most 400 columns."""
    size = 1024 if len(x) < 8 * SR else 4096
    hop = max(size // 8, len(x) // 400)
    _, t, z = stft(x, SR, window=get_window("hann", size), nperseg=size, noverlap=size - min(hop, size))
    rows = np.round(np.geomspace(60, 20000, 160) * size / SR).astype(int)
    return 20 * np.log10(np.abs(z[rows]) + 1e-9), float(t[-1])


def draw(folder: Path, out: Path, only: str) -> None:
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    groups: dict[str, list[Sound]] = {}
    for sound in SOUNDS:
        if only in f"{sound.folder}/{sound.id}":
            groups.setdefault(sound.folder, []).append(sound)
    out.mkdir(parents=True, exist_ok=True)
    for name, sounds in groups.items():
        for page in range(0, len(sounds), 6):
            batch = sounds[page : page + 6]
            fig, axes = plt.subplots(2 * len(batch), 4, figsize=(17, 3.3 * len(batch)), squeeze=False, height_ratios=[1, 3] * len(batch))
            for row, sound in enumerate(batch):
                for column in range(4):
                    top, low = axes[2 * row][column], axes[2 * row + 1][column]
                    if column >= sound.variants:
                        top.axis("off")
                        low.axis("off")
                        continue
                    x = mono_of(read_wav(folder / file_name(sound, column))[0])
                    top.plot(np.arange(len(x)) / SR, x, lw=0.4, color="k")
                    top.set_xlim(0, len(x) / SR)
                    top.set_title(f"{sound.id} {column + 1}", fontsize=8)
                    top.set_xticks([])
                    image, length = picture(x)
                    low.imshow(image, origin="lower", aspect="auto", vmin=image.max() - 75, vmax=image.max(), cmap="magma", extent=(0, length, 0, 160))
                    low.set_yticks([int(160 * np.log(f / 60) / np.log(20000 / 60)) for f in (100, 1000, 10000)], ["100", "1k", "10k"])
                    low.tick_params(labelsize=6)
                    top.tick_params(labelsize=6)
            fig.tight_layout(pad=0.4)
            fig.savefig(out / f"{name}_{page // 6 + 1}.png", dpi=80)
            plt.close(fig)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dir", default=str(OUT))
    parser.add_argument("--only", default="")
    parser.add_argument("--sheets", default="", help="folder for the spectrogram pages")
    parser.add_argument("--json", default="", help="write every measurement here")
    args = parser.parse_args()
    sys.stdout.reconfigure(line_buffering=True)
    folder = Path(args.dir)
    rows, wrong = [], []
    print(f"{'sound':22} n  LUFS        TP max  centroid     sub  air tone decay      rough floor wave gap")
    for sound in SOUNDS:
        if args.only not in f"{sound.folder}/{sound.id}":
            continue
        mine = []
        for variant in range(sound.variants):
            row, bad = check(sound, variant, folder)
            mine.append(row)
            wrong += [f"{row['file']}: {text}" for text in bad]
        wave, gap, bad = check_family(sound, folder)
        wrong += [] if sound.loop and sound.variants == 1 else bad
        rows += mine

        def span(key: str, fmt: str) -> str:
            values = [r[key] for r in mine]
            return f"{min(values):{fmt}}..{max(values):{fmt}}"

        end = f"seam {mine[0]['seam_step']:.2f} rank {mine[0]['seam_rank']:.2f}" if sound.loop else (
            f"{span('decay', '.2f')} {min(r['rough'] for r in mine):5.2f} {max(r['floor'] for r in mine):5.0f}")
        print(f"{sound.id:22} {sound.variants}  {span('lufs', '.1f')} {max(r['peak'] for r in mine):5.1f}  {span('centroid', '.0f'):>10} "
              f"{max(r['sub'] for r in mine):5.0f} {max(r['air'] for r in mine):4.0f} {max(r['tone'] for r in mine):4.0f} {end} {wave:.2f} {gap:.1f}")
    if not args.only:
        wrong += check_manifest(folder)
    if args.json:
        Path(args.json).write_text(json.dumps(rows, indent=1), encoding="utf-8")
    if args.sheets:
        draw(folder, Path(args.sheets), args.only)
    print(f"{len(rows)} files, {len(wrong)} problems")
    for text in wrong:
        print("  " + text)
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
