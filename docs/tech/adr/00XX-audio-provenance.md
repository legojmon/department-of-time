# ADR 00XX: Synthetic voice: local engine, provenance sidecars and what may ship

Status: Proposed, 2026-12-22 (the integrator assigns the number and adds the row to `README.md`)

## Context

The bureau speaks through ceiling speakers: a polite, flat announcer whose lines are, in the
fiction, spliced tape. The lines change often while the stages are being designed, there is no
budget for a voice actor or a paid speech service before the showcase, and waiting on an outside
service stops the work. A speech model can make these lines on the development machine, but
three things can go wrong: a model whose licence forbids commercial use, a voice copied from a
real person, and audio files nobody can trace or reproduce once they are copied around. Steam
also requires generated content to be disclosed.

## Decision

- Announcer lines are rendered by `tools/audiogen/` from YAML script manifests in
  `audio/vo/scripts/`. A line id is the subtitle key and the file path
  (`pa.edu01.enter` -> `game/assets/audio/vo/ko/pa/edu01/enter.ogg`).
- Engines run locally, on the CPU, from pinned packages and checkpoints listed in
  `tools/audiogen/engines.yaml`. An engine may produce shipped audio only after the licence of
  its code and of the exact checkpoint was read and allows commercial use; the text, its
  location and the date are recorded in `audio/licences/`. Unclear counts as no.
- **No voice is cloned from a recording of a real person.** A voice is either built into the
  published checkpoint or designed from a text description. The registry has no other kind,
  and the audit rejects any sidecar that claims one.
- Every line has a `reading`: the exact Hangul to speak, with numbers and symbols spelled out.
  The engine never sees digits, Latin letters or symbols, so it never guesses a pronunciation.
- Rendering is deterministic: seeds derive from the script seed, the line id and the segment
  index; the same manifest, engine pins and machine give the same bytes.
- The dry master (48 kHz, 24-bit WAV, -23 LUFS) is kept in `audio/vo/dry/`, outside the Godot
  project. The speaker character is a logged ffmpeg filter chain applied afterwards
  (`ceiling_pa`, `intercom_close`), so a preset can change without speaking the line again.
  Shipped files are Ogg Vorbis at -18 LUFS with a Godot `.import` (no loop).
- Every master and every shipped file has a provenance sidecar `<file>.prov.json`: engine,
  package and runtime versions, checkpoint revision and sha256, voice, licence, seeds, text,
  reading, preset and filter graph, the exact ffmpeg commands, measured loudness, date, sha256.
- `tools/audiogen/audit.py` runs offline in CI. It fails on a missing or stale sidecar, changed
  bytes, an engine that is not cleared, a missing subtitle row, a file missing from the
  disclosure, or an export preset that does not exclude `*.prov.json`.
- Shipped voice files are declared on Steam as pre-generated AI content
  (`docs/legal/ai-disclosure-audio.md`, regenerated from the sidecars), and the credits say the
  announcer is a synthetic voice. The game synthesises nothing at run time.
- Paid or online speech services, and wrappers around them, are not used.

## Consequences

- Any line can be changed and rendered again in seconds, for free, without a network.
- Every second of voice in the build traces to a manifest line, an engine version and a licence
  that was read.
- The announcer is limited to the stock voices of cleared engines. That fits a voice that is
  meant to sound slightly wrong; it would not fit a character with a face.
- The first engine (Supertonic 3) is no longer developed upstream. The checkpoint is pinned by
  hash, so a private backup of the checkpoint folder is enough to render the same audio later;
  a different engine means a new registry entry, a new licence review and rendering every line
  again.
- A human voice actor can replace any line later: put the recording through the same presets
  and the same file path. The sidecar format would need a `recorded` source for that; it is
  not built yet.

Sources: `audio/licences/README.md` (licences read), `docs/tech/audiogen-pipeline.md`
(bake-off numbers, commands), ADR 0008 (the same approach for images).
