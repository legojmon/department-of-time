# Voice pipeline (`tools/audiogen`)

How the bureau's announcements are made: free, local, reproducible, and traceable.
Decision record: `docs/tech/adr/00XX-audio-provenance.md`. Licences read: `audio/licences/README.md`.

```
audio/vo/scripts/<script>.yaml          what is said (text, reading, speaker, preset)
        |  speech engine, in its own environment, pinned by hash
        v
audio/vo/dry/<lang>/<id path>.wav       dry master, 48 kHz 24-bit mono, -23 LUFS   (LFS, never shipped)
        |  ffmpeg preset (ceiling_pa, intercom_close), logged
        v
game/assets/audio/vo/<lang>/<id path>.ogg    Ogg Vorbis q5, -18 LUFS, peak <= -1.5 dBTP   (LFS, shipped)
        + .ogg.import (Godot, loop=false)    + .prov.json next to both files
```

A line id is the subtitle key and the path: `pa.edu01.enter` is the row `pa.edu01.enter` in
`game/loc/vo.csv` and the file `game/assets/audio/vo/ko/pa/edu01/enter.ogg`
(`res://assets/audio/vo/ko/pa/edu01/enter.ogg`).

## 1. Setup (once per machine)

The pipeline process needs Python 3.12, PyYAML and `ffmpeg` on `PATH` (built with libvorbis and
libsoxr; version 9.1 was used). The speech engine runs in its own environment so its packages
never mix with the tools':

```
uv venv --python 3.12 .tools/audiogen/supertonic3/venv
uv pip install --python .tools/audiogen/supertonic3/venv -r tools/audiogen/envs/supertonic3.txt
.tools/audiogen/supertonic3/venv/Scripts/hf download Supertone/supertonic-3 \
    --revision 724fb5abbf5502583fb520898d45929e62f02c0b --local-dir .tools/audiogen/supertonic3/model
```

(`bin/hf` instead of `Scripts/hf` outside Windows. This download is the only step that uses the
network.)

`.tools/` is ignored by git. Environments and weights are never committed. To keep them
elsewhere, set `DOT_AUDIOGEN_PYTHON_SUPERTONIC3` (the environment's Python) and
`DOT_AUDIOGEN_MODEL_SUPERTONIC3` (the checkpoint folder). Before speaking, the pipeline hashes
every checkpoint file and the voice file against `tools/audiogen/engines.yaml` and stops on any
difference; afterwards it compares the package versions the worker reports with the pins.

The engine uses 3 threads (`DOT_AUDIOGEN_THREADS` to change it; the sidecar records the count).

## 2. Commands

```
python tools/audiogen/audiogen.py validate              # registry and manifests
python tools/audiogen/audiogen.py plan prologue_ko      # segments, seeds, target files; renders nothing
python tools/audiogen/audiogen.py render prologue_ko    # renders only lines that changed
python tools/audiogen/audiogen.py render prologue_ko --only pa.edu01.enter --force
python tools/audiogen/audiogen.py presets               # the filter chains and loudness targets
python tools/audiogen/audiogen.py disclosure --write    # docs/legal/ai-disclosure-audio.md
python tools/audiogen/audit.py                          # offline gate; CI runs it
python -m pytest tools/audiogen/tests -q                # fake engine, no network
```

After changing a line: `render`, then `disclosure --write`, then `audit.py`, then commit the
manifest, `game/loc/vo.csv`, the audio, the `.import` files and the sidecars together.

## 3. Script manifest

`audio/vo/scripts/prologue_ko.yaml`:

```yaml
schema: dot.audiogen.script/1
id: prologue_ko            # equals the file name
language: ko
seed: 1848                 # every segment seed derives from this, the line id and the segment index
defaults: {speaker: pa, preset: ceiling_pa}
speakers:
  pa: {engine: supertonic3, voice: M2, speed: 0.86, steps: 12}
lines:
  - id: pa.bureau.time_check
    text: "현재 시각은 16시 47분입니다. 반납 조회까지 1시간 13분 남았습니다."
    reading: "현재 시각은 *십육 시 사십칠 분*입니다. <400> 반납 조회까지 한 시간 십삼 분 남았습니다."
    source: "..."          # where the line comes from in the design or story documents
    note: "..."            # direction for whoever edits it next
```

Per line, optional: `speaker`, `preset`, `speed`, `reading_free` (with a `note`).

### The `reading` field

`text` is the subtitle. `reading` is the exact Hangul the engine speaks. An engine is never
allowed to guess how a number, a symbol or a Latin letter is pronounced.

| Rule | |
|---|---|
| R1 | A reading holds Hangul, spaces and `. , ? !` only, plus the two markers. |
| R2 | No digit, Latin letter, Hanja or symbol outside a marker. |
| R3 | A line whose text has digits, Latin letters or symbols must give a reading; otherwise the reading is the text. |
| R4 | Every Hangul syllable of the text appears in the reading in the same order: a reading only adds the spelled-out parts. To respell Hangul on purpose, set `reading_free: true` and say why in `note`. |
| R5 | A reading ends with `.`, `?` or `!`. |
| R6 | No separately spoken part is longer than 110 characters. |

Markers:

- `<400>`: cut here, speak both sides separately, splice them with 400 ms of silence (40 to 3000).
- `*words*`: speak these words as their own slower part (`emphasis_speed`, default 0.9 of the
  line's speed) with a short gap on both sides (`emphasis_gap_ms`).

**Use markers sparingly.** A part spoken on its own is faster and higher than the same words
inside a whole line. Measured with voice M2 at speed 0.86 on `pa.edu01.enter`: spoken whole,
6.3 syllables per second at a median pitch of 92 Hz; cut into its four sentences, 7.3 syllables
per second at 118 Hz. The whole-line version is the calm announcer; the cut version is useful
only where the tape should sound edited (the time that is always 16:47, the 24 days that never
count down). Numerals: sino-Korean for times, dates and ranks (`십육 시`, `이십사 일`, `일 위`),
native for counted hours and items (`한 시간`); `dot_audiogen/reading.py` has helpers
(`sino`, `native`, `digits`) for scripts that generate lines.

## 4. Processing

All signal processing is ffmpeg, called with fixed arguments and `-bitexact`; each command is
written into the sidecar with repository-relative paths.

1. **Assemble.** Each part is resampled to 48 kHz (soxr), trimmed of silence below -50 dB at
   both ends, and joined with the requested pauses; 60 ms of silence in front, 220 ms behind.
2. **Master.** Loudness is measured (`loudnorm` in analysis mode) and a plain gain brings the
   line to **-23 LUFS** integrated. Result: the dry master, 24-bit WAV. No other processing.
3. **Chain.** The preset's filter graph runs on the dry master.
4. **Encode.** Measured again; a plain gain brings it to **-18 LUFS**, a limiter holds peaks
   below **-1.5 dBTP**, and the result is Ogg Vorbis quality 5, 48 kHz mono. The encoded file is
   measured once more; if the limiter cost more than 0.3 LU the gain is corrected (at most three
   passes). The render fails if the file is not within 1 LU of the target.

-18 LUFS is the level of a line as a file. How loud the speaker is in a room is the job of the
in-game bus and the 3D attenuation of the `AudioStreamPlayer3D`.

### Presets

`python tools/audiogen/audiogen.py presets` prints the exact graphs. Changing a graph requires
raising the preset's `version`; the audit then reports every file made with the old one as stale.

`ceiling_pa` v1: an old ceiling horn speaker fed from worn tape, heard across an office.

| Stage | ffmpeg filter |
|---|---|
| Band-limit, 24 dB/oct at 300 Hz and 3.8 kHz | `highpass=f=300:poles=2` twice, `lowpass=f=3800:poles=2` twice |
| Gentle compression, 3:1 above -20 dBFS | `acompressor=threshold=0.1:ratio=3:attack=10:release=180:makeup=1.6:knee=3` |
| Light saturation of the amplifier | `volume=6dB,asoftclip=type=tanh:oversample=2` |
| Horn resonance | `equalizer=f=1250:t=q:w=4:g=5`, `equalizer=f=2700:t=q:w=6:g=3` |
| Short metallic comb of the horn (1.3 and 2.9 ms) | `aecho=1:0.6:1.3\|2.9:0.35\|0.2` |
| Tape wow, about ±0.17 % at 0.55 Hz | `vibrato=f=0.55:d=0.2` |
| Tape flutter, about ±0.09 % at 7.5 Hz | `vibrato=f=7.5:d=0.007` |
| A touch of room slap (83 and 147 ms) | `aecho=1:1:83\|147:0.16\|0.07` |

Measured on a test line: energy below 150 Hz -36 dB, 3.8 to 6 kHz -30 dB, above 6 kHz -41 dB
relative to the passband. Wow and flutter depths were measured from the pitch of a processed
sine, not taken from the filter's parameters.

`intercom_close` v1: a small desk or wall intercom at arm's length: 220 Hz to 5.2 kHz, hard
compression (5:1), more saturation, a box resonance near 1.9 kHz, faint flutter, no room.

## 5. Provenance and the audit

Every master and every shipped file has `<file>.prov.json` (schema `dot.audiogen.provenance/1`):
line (id, text, reading, speaker, source), script seed and per-part seeds, speeds and pauses,
engine (package and runtime versions, checkpoint repository, revision and sha256 of every file,
voice and its sha256, parameters, thread count), licence (ids, URLs, review date, obligations),
tool versions, the ffmpeg commands, preset id, version, digest and graph, measured loudness and
peak, date, sha256 and size of the file, and a digest of the request. `render` skips a line whose
files match their sidecars and whose request digest is unchanged.

`tools/audiogen/audit.py` needs no engine, no ffmpeg and no network. It reads Git LFS pointers
when the audio is not checked out. It fails when:

| Rule | |
|---|---|
| A1 | a manifest or the registry does not validate |
| A2 | a line has no shipped file, no master, or no valid sidecar |
| A3 | a file's bytes differ from its sidecar's sha256 |
| A4 | a sidecar no longer answers the manifest (text, reading, voice, speed, seed or preset changed) |
| A5 | the engine is not in the registry, not cleared, pinned differently, or the voice is not built in or designed from text |
| A6 | the shipped loudness is outside the tolerance |
| A7 | a shipped file has no Godot `.import`, or it loops |
| A8 | a file under `game/assets/audio/vo` or `audio/vo/dry` belongs to no manifest line |
| A9 | `game/loc/vo.csv` lacks a row, its Korean differs from the manifest, or a translation is empty; or a row has no line |
| A10 | a shipped file is missing from `docs/legal/ai-disclosure-audio.md` |
| A11 | a licence evidence file named in the registry is missing |
| A12 | an export preset does not exclude `*.prov.json` |

CI: `.github/workflows/audiogen-audit.yml` (validate, tests, audit).

Determinism: the engine's only random input is its starting noise, which the worker seeds per
part. Rendering the same line twice on this machine gave identical bytes for the master and the
shipped file. Across machines or onnxruntime builds the floating-point results may differ in
the last bits; the sidecar records what was used, and the audit checks hashes, not re-renders.

## 6. Engine choice (bake-off of 2026-12-21 and 2026-12-22)

Machine: Ryzen 5 4500U (6 cores), 20 GB RAM, no GPU, 3 threads. Eight Korean test lines, the
same for every engine. Checked by program, not by ear: duration, clipping, silence, a
speech-recognition round trip (faster-whisper large-v3-turbo; character error rate, CER),
pitch statistics and the real-time factor (synthesis time divided by audio time; the machine
was shared with other jobs, so the factors are upper bounds).

| Engine, voice | Mean CER | Median pitch | Pitch spread | Syllables/s | Real-time factor | Result |
|---|---|---|---|---|---|---|
| Supertonic 3, M2 | 0.031 | 108 Hz | 4.5 st | 6.5 | 0.7 to 2.5 | **chosen** |
| Supertonic 3, M3 | 0.036 | 114 Hz | 3.5 st | 7.3 | about 3 | finalist: flattest, fastest |
| Supertonic 3, F3 | 0.031 | 187 Hz | 4.3 st | 5.1 | about 1.7 | finalist: female announcer |
| Supertonic 3, F1 / M1 / M4 / M5 | 0.031 to 0.036 | 92 to 206 Hz | 3.5 to 4.3 st | 5.8 to 6.1 | 1.8 to 4.5 | usable, less fitting |
| MeloTTS-Korean | 0.113 | 221 Hz | 3.3 st | 5.2 | about 2.3 | rejected: four wrong words in eight lines, and a dependency without a licence |
| Qwen3-TTS 0.6B CustomVoice, Sohee | not measured | | | | 41 to 103 | not practical on this CPU; three of four lines rendered |

Every Supertonic "error" in that table is 결재 heard as 결제, which sound the same, plus one
dropped digit in a six-digit number for M3, M4 and M5. No file clipped.

The three finalists were then rendered at announcer speed (M2 0.86, M3 0.80, F3 0.96) on six
lines of the game: M2 and F3 were recognised without a wrong word (again only 결재/결제); M3's
잘하셨습니다 was heard as 잘 아셨습니다. M2 is the deep, calm, serious stock voice of the model
and the closest to a middle-aged civil servant; it is the announcer. Listening copies of all
three were given to the owner outside the repository.

Engines that were considered and not run, with the reason for each, are in
`audio/licences/README.md`. The rule that decided most of them: no voice cloned from a
recording of a person.

To check new lines the same way (optional, needs `tools/audiogen/envs/asr.txt` and a local
faster-whisper model): `python tools/audiogen/qa/listen.py prologue_ko`.

## 7. Adding things

- **A line:** add it to a manifest and to `game/loc/vo.csv` (`keys,ko,en`), render, regenerate
  the disclosure, audit.
- **A language:** a new manifest (`prologue_en.yaml`, `language: en`) with the same ids; files
  land in `game/assets/audio/vo/en/`.
- **A preset:** add it to `PRESETS` in `dot_audiogen/ffmpeg.py` with a purpose for each stage.
- **An engine:** read the licence of the code and of the exact checkpoint first and record it in
  `audio/licences/README.md`; add the registry entry with every file's sha256, a
  `workers/<id>_worker.py` that seeds its noise per part, and `envs/<id>.txt`. Voices cloned
  from a recording cannot be registered.

## 8. Known limits

- Quality was judged by speech recognition and pitch numbers. A person has to listen before a
  line is final; a recogniser cannot hear a wrong intonation.
- The stock voice is the same for every player and every studio that uses this model.
- The model's upstream repository is archived. The checkpoint is pinned by hash; keep a private
  backup of `.tools/audiogen/supertonic3/model`.
- `game/project.godot` must list `vo.ko.translation` and `vo.en.translation` under
  `locale/translations` before the subtitle keys resolve in the game, and Godot writes
  `game/loc/vo.csv.import` on its first import. Both are outside this tool's paths.
- The credits must say that the announcer's voice is synthetic (licence obligation, and the
  Steam disclosure).
