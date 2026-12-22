"""Department of Time voice generation pipeline.

Local, offline text-to-speech for the PA announcer: a YAML script manifest goes in, a dry master
(48 kHz, 24-bit WAV, kept outside the Godot project) and a processed Ogg Vorbis file with a Godot
``.import`` and a provenance sidecar come out. Engines run in their own virtual environments
behind one interface (``dot_audiogen.engines``); every signal operation after synthesis is an
ffmpeg command that is recorded in the sidecar (``dot_audiogen.ffmpeg``).

User guide: ``docs/tech/audiogen-pipeline.md``. Decision record: ``docs/tech/adr/00XX-audio-provenance.md``.
"""

from __future__ import annotations

__version__ = "1.0.0"

SIDECAR_SUFFIX = ".prov.json"
PROVENANCE_SCHEMA = "dot.audiogen.provenance/1"
SCRIPT_SCHEMA = "dot.audiogen.script/1"
ENGINES_SCHEMA = "dot.audiogen.engines/1"
