"""Supertonic 3 worker. Runs inside the engine's own virtual environment, never inside the pipeline's.

Usage: ``python supertonic3_worker.py JOB.json STAMP.json``

``JOB.json``::

    {"model_dir": "...", "voice_file": "voice_styles/M2.json", "language": "ko", "threads": 3,
     "params": {"steps": 12, "natural_speed": 1.0},
     "segments": [{"text": "...", "seed": 123, "speed": 0.94, "out": "seg_000.wav"}]}

``STAMP.json`` reports what actually ran (package and runtime versions, sample rate, one entry per
segment). The pipeline compares it with ``engines.yaml`` and refuses a mismatch.

Determinism: the only random input of the model is the starting latent, drawn with
``numpy.random.randn``. The worker seeds numpy before every segment, synthesises one segment at a
time and runs ONNX Runtime with a fixed thread count, so the same job gives the same samples on
the same machine. Nothing is downloaded: ``auto_download`` is off and the Hub is set offline.
"""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import Any


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    job: dict[str, Any] = json.loads(Path(argv[1]).read_text(encoding="utf-8"))
    threads = int(job.get("threads", 3))
    os.environ["OMP_NUM_THREADS"] = str(threads)
    os.environ["HF_HUB_OFFLINE"] = "1"

    import numpy as np
    import onnxruntime
    import soundfile as sf
    import supertonic
    from supertonic import TTS

    model_dir = Path(job["model_dir"])
    params = job.get("params", {})
    steps = int(params.get("steps", 12))
    natural = float(params.get("natural_speed", 1.0))
    tts = TTS(
        model="supertonic-3",
        model_dir=model_dir,
        auto_download=False,
        intra_op_num_threads=threads,
        inter_op_num_threads=1,
    )
    style = tts.get_voice_style_from_path(model_dir / job["voice_file"])
    done = []
    for segment in job["segments"]:
        np.random.seed(int(segment["seed"]))
        wav, _ = tts.synthesize(
            segment["text"],
            voice_style=style,
            total_steps=steps,
            speed=natural * float(segment["speed"]),
            max_chunk_length=100_000,  # never let the engine split: the pipeline owns every splice
            lang=job["language"],
        )
        samples = np.asarray(wav, dtype=np.float32).reshape(-1)
        if not np.isfinite(samples).all():
            raise RuntimeError(f"non-finite samples for {segment['text']!r}")
        out = Path(segment["out"])
        out.parent.mkdir(parents=True, exist_ok=True)
        sf.write(out, samples, tts.sample_rate, subtype="FLOAT")
        done.append({"out": str(out), "samples": int(samples.size), "seconds": samples.size / tts.sample_rate})
    stamp = {
        "package": "supertonic",
        "package_version": supertonic.__version__,
        "runtime": {"onnxruntime": onnxruntime.__version__, "numpy": np.__version__},
        "python": ".".join(str(v) for v in sys.version_info[:3]),
        "sample_rate": int(tts.sample_rate),
        "threads": threads,
        "segments": done,
    }
    Path(argv[2]).write_text(json.dumps(stamp, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
