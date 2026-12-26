# tools/audiogen

Renders the bureau's announcements from text, on this machine, for free: a pinned local speech
model speaks each line, ffmpeg makes it sound like an old ceiling speaker, and every file gets a
provenance sidecar that CI audits. Full description: `docs/tech/audiogen-pipeline.md`.
Decision record: `docs/tech/adr/00XX-audio-provenance.md`.

```
python tools/audiogen/audiogen.py validate              # registry and manifests
python tools/audiogen/audiogen.py plan prologue_ko      # segments, seeds, target files; renders nothing
python tools/audiogen/audiogen.py render prologue_ko    # speak, master, process, encode (only what changed)
python tools/audiogen/audiogen.py render prologue_ko --only pa.edu01.enter --force
python tools/audiogen/audiogen.py presets               # the ffmpeg chains and loudness targets
python tools/audiogen/audiogen.py disclosure --write    # docs/legal/ai-disclosure-audio.md
python tools/audiogen/audit.py                          # offline gate (CI runs this)
python -m pytest tools/audiogen/tests -q                # no engine, no network
```

| Path | What it is |
|---|---|
| `engines.yaml` | The engines that may run: package pins, checkpoint revision and sha256 of every file, voices, licences. `cleared: true` is required to ship. |
| `workers/<engine>_worker.py` | Runs inside the engine's own environment. The pipeline process never imports a model. |
| `envs/<engine>.txt` | Pinned packages of that environment. |
| `dot_audiogen/manifest.py`, `reading.py` | Script manifests and the rules for the `reading` field (R1 to R6). |
| `dot_audiogen/ffmpeg.py` | Presets `ceiling_pa` and `intercom_close`, loudness targets, every ffmpeg command. |
| `dot_audiogen/pipeline.py` | Plan and render; writes masters, shipped files, `.import` and sidecars. |
| `dot_audiogen/audit.py` | Rules A1 to A12. |
| `qa/listen.py` | Optional: speech-recognition round trip and pitch statistics (environment `envs/asr.txt`). |

Requirements: Python 3.12 with `requirements.txt` (PyYAML only), `ffmpeg` on `PATH` (built with
libvorbis and libsoxr; 9.1 was used), and for rendering the engine environment and checkpoint
under `.tools/audiogen/` (ignored by git) or named by `DOT_AUDIOGEN_PYTHON_<ENGINE>` and
`DOT_AUDIOGEN_MODEL_<ENGINE>`. Validation, tests and the audit need neither ffmpeg nor an engine.

Never committed: virtual environments, model weights, anything under `.tools/` or `build/`.
