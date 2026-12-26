"""Listen to rendered lines without ears: speech-recognition round trip, level and pitch statistics.

Optional. Not used by the renderer, the tests or the audit. It runs in its own environment
(``tools/audiogen/envs/asr.txt``) and needs a faster-whisper model in the local cache::

    python tools/audiogen/qa/listen.py prologue_ko                 # dry masters of one script
    python tools/audiogen/qa/listen.py prologue_ko --only pa.edu01.enter --json out.json

For every line it reports

* ``cer``: character error rate between what the recogniser heard and the subtitle or the
  reading (the lower of the two, punctuation and spaces ignored). A recogniser cannot tell
  homophones apart (결재 / 결제), so read the transcript before blaming the voice;
* peak level, clipped samples, leading and trailing silence, pauses of 150 ms or more;
* median pitch, pitch spread in semitones and syllables per second.

It is a screen for mispronounced words and broken files. It does not replace a person listening.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from typing import Any

os.environ.setdefault("OMP_NUM_THREADS", "3")

TOOL_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOL_DIR))

_KEEP = re.compile(r"[^0-9A-Za-z\uac00-\ud7a3]")
_HANGUL = re.compile(r"[^\uac00-\ud7a3]")


def normalise(text: str) -> str:
    return _KEEP.sub("", text).lower()


def edit_distance(a: str, b: str) -> int:
    previous = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        current = [i]
        for j, cb in enumerate(b, 1):
            current.append(min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (ca != cb)))
        previous = current
    return previous[-1]


def cer(reference: str, heard: str) -> float:
    ref = normalise(reference)
    return edit_distance(ref, normalise(heard)) / max(1, len(ref))


def pitch_track(samples: Any, rate: int) -> Any:
    """Normalised autocorrelation pitch per 10 ms; 0 where unvoiced."""
    import numpy as np
    from scipy.signal import resample_poly

    if rate != 16000:
        samples = resample_poly(samples, 16000, rate)
        rate = 16000
    window, hop = int(0.04 * rate), int(0.01 * rate)
    low, high = rate // 400, rate // 60
    gate = 10 ** (-40 / 20) * (np.abs(samples).max() + 1e-9)
    track = []
    for start in range(0, len(samples) - window, hop):
        frame = samples[start : start + window]
        frame = frame - frame.mean()
        if np.sqrt((frame**2).mean()) < gate:
            track.append(0.0)
            continue
        corr = np.correlate(frame, frame, "full")[window - 1 :]
        corr = corr / (corr[0] + 1e-12)
        span = corr[low:high]
        lag = int(span.argmax())
        track.append(rate / (lag + low) if span[lag] > 0.5 else 0.0)
    return np.array(track)


def measure(path: Path) -> dict[str, Any]:
    import numpy as np
    import soundfile as sf

    samples, rate = sf.read(str(path), dtype="float64", always_2d=True)
    samples = samples.mean(axis=1)
    peak = float(np.abs(samples).max())
    hop = int(0.01 * rate)
    count = len(samples) // hop
    envelope = np.sqrt((samples[: count * hop].reshape(count, hop) ** 2).mean(axis=1))
    active = envelope > max(envelope.max() * 10 ** (-40 / 20), 1e-5)
    index = np.flatnonzero(active)
    lead = float(index[0] * 0.01) if len(index) else 0.0
    trail = float((count - 1 - index[-1]) * 0.01) if len(index) else 0.0
    pauses: list[float] = []
    run = 0
    for is_active in active[index[0] : index[-1] + 1] if len(index) else []:
        if not is_active:
            run += 1
            continue
        if run >= 15:
            pauses.append(round(run * 0.01, 2))
        run = 0
    pitch = pitch_track(samples, rate)
    voiced = pitch[pitch > 0]
    semitones = 12 * np.log2(voiced / np.median(voiced)) if len(voiced) else np.array([0.0])
    return {
        "seconds": round(len(samples) / rate, 3),
        "peak_dbfs": round(20 * np.log10(peak + 1e-12), 2),
        "clipped_samples": int((np.abs(samples) >= 0.999).sum()),
        "lead_silence": round(lead, 2),
        "trail_silence": round(trail, 2),
        "speech_seconds": round(len(samples) / rate - lead - trail, 3),
        "pauses": pauses,
        "f0_median_hz": round(float(np.median(voiced)), 1) if len(voiced) else 0.0,
        "f0_sd_semitones": round(float(semitones.std()), 2),
        "f0_range_semitones": round(float(np.percentile(semitones, 95) - np.percentile(semitones, 5)), 2),
    }


def transcribe(model: Any, path: Path) -> str:
    import numpy as np
    import soundfile as sf
    from scipy.signal import resample_poly

    samples, rate = sf.read(str(path), dtype="float32", always_2d=True)
    samples = samples.mean(axis=1)
    if rate != 16000:
        samples = resample_poly(samples, 16000, rate).astype(np.float32)
    segments, _info = model.transcribe(
        samples, language="ko", beam_size=5, condition_on_previous_text=False, temperature=0.0
    )
    return " ".join(segment.text.strip() for segment in segments)


def main(argv: list[str] | None = None) -> int:
    from dot_audiogen import ffmpeg as ff
    from dot_audiogen.engines.base import load_registry
    from dot_audiogen.manifest import load_script
    from dot_audiogen.naming import master_path, ship_path
    from dot_audiogen.paths import RepoPaths
    from dot_audiogen.reading import spoken

    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    parser.add_argument("script", help="script id, e.g. prologue_ko")
    parser.add_argument("--root", type=Path, help="repository root (default: auto-detected)")
    parser.add_argument("--only", action="append", metavar="ID", help="check only this line (repeatable)")
    parser.add_argument("--shipped", action="store_true", help="listen to the processed .ogg, not the dry master")
    parser.add_argument("--model", default=os.environ.get("DOT_AUDIOGEN_WHISPER", "large-v3-turbo"))
    parser.add_argument("--model-dir", type=Path, default=os.environ.get("DOT_AUDIOGEN_WHISPER_DIR"))
    parser.add_argument("--json", type=Path, help="also write the rows as JSON")
    args = parser.parse_args(argv)

    paths = RepoPaths.discover(args.root)
    registry = load_registry(paths.engines_file)
    script = load_script(
        paths.scripts_dir / f"{args.script}.yaml", engines=registry.ids, presets=frozenset(ff.PRESETS)
    )

    from faster_whisper import WhisperModel

    model = WhisperModel(
        args.model,
        device="cpu",
        compute_type="int8",
        cpu_threads=int(os.environ["OMP_NUM_THREADS"]),
        download_root=str(args.model_dir) if args.model_dir else None,
        local_files_only=True,
    )
    rows: list[dict[str, Any]] = []
    for line in script.lines:
        if args.only and line.id not in args.only:
            continue
        path = (
            ship_path(paths.ship_root, script.language, line.id)
            if args.shipped
            else master_path(paths.dry_root, script.language, line.id)
        )
        if not path.is_file():
            print(f"missing  {line.id}: {paths.rel(path)}")
            continue
        heard = transcribe(model, path)
        said = spoken(line.reading)
        row = {"id": line.id, "speaker": line.speaker, "heard": heard, **measure(path)}
        row["cer"] = round(min(cer(line.text, heard), cer(said, heard)), 3)
        syllables = len(_HANGUL.sub("", said))
        row["syllables_per_second"] = round(syllables / max(0.1, row["speech_seconds"] - sum(row["pauses"])), 2)
        rows.append(row)
        print(
            f"{line.id:<30} cer={row['cer']:.3f} {row['seconds']:5.2f} s peak={row['peak_dbfs']:6.1f} dBFS "
            f"f0={row['f0_median_hz']:.0f} Hz sd={row['f0_sd_semitones']:.2f} st "
            f"rate={row['syllables_per_second']:.2f}/s | {heard}",
            flush=True,
        )
    if args.json:
        args.json.write_text(json.dumps(rows, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    if rows:
        mean = sum(row["cer"] for row in rows) / len(rows)
        worst = max(rows, key=lambda row: row["cer"])
        print(f"{len(rows)} line(s), mean CER {mean:.3f}, worst {worst['id']} ({worst['cer']:.3f})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
