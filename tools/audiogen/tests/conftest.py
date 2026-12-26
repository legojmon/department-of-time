"""Shared fixtures: a temporary repository tree, a fake engine and a fake ffmpeg.

No test touches the network, a speech model or (unless marked ``ffmpeg``) the ffmpeg binary.
"""

from __future__ import annotations

import hashlib
import json
import struct
import sys
from collections.abc import Sequence
from pathlib import Path
from typing import Any

import pytest
import yaml

TOOL_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = TOOL_DIR.parent.parent
sys.path.insert(0, str(TOOL_DIR))

from dot_audiogen import ffmpeg as ff
from dot_audiogen.disclosure import render_markdown
from dot_audiogen.engines.base import EngineSpec, Registry, load_registry
from dot_audiogen.engines.fake import FakeEngine
from dot_audiogen.loc import render_table
from dot_audiogen.manifest import Script, load_script
from dot_audiogen.paths import RepoPaths
from dot_audiogen.pipeline import Pipeline

H = "0123456789abcdef" * 4
FIXED_DATE = "2026-12-22"


def registry_data() -> dict[str, Any]:
    def engine(cleared: bool) -> dict[str, Any]:
        return {
            "adapter": "worker",
            "display": "Fake engine",
            "cleared": cleared,
            "cleared_note": "test",
            "package": {"name": "fakepkg", "version": "1.0.0", "runtime": {"fakert": "2.0"}},
            "checkpoint": {"repo": "example/fake", "revision": "abc123", "files": {"model.bin": H}},
            "sample_rate": 22050,
            "languages": {"ko": "ko"},
            "defaults": {"steps": 4},
            "voices": {
                "A": {"kind": "builtin", "file": "voices/A.json", "sha256": H[::-1]},
                "B": {"kind": "designed-from-text"},
            },
            "licence": {
                "code": {"id": "MIT", "url": "https://example.org/code", "evidence": "audio/licences/code.txt"},
                "weights": {"id": "OpenRAIL-M", "url": "https://example.org/weights", "evidence": "audio/licences/weights.txt"},
                "reviewed": FIXED_DATE,
                "obligations": ["say it is machine generated"],
            },
        }

    return {
        "schema": "dot.audiogen.engines/1",
        "reviewed": FIXED_DATE,
        "engines": {"fake1": engine(True), "unclear1": engine(False)},
    }


def script_data(**overrides: Any) -> dict[str, Any]:
    data: dict[str, Any] = {
        "schema": "dot.audiogen.script/1",
        "id": "demo_ko",
        "language": "ko",
        "seed": 1848,
        "defaults": {"speaker": "pa", "preset": "ceiling_pa"},
        "speakers": {"pa": {"engine": "fake1", "voice": "A", "speed": 0.9, "emphasis_gap_ms": 100}},
        "lines": [
            {"id": "pa.demo.enter", "text": "첫 과제입니다. 출구로 나가십시오.", "reading": "첫 과제입니다. <400> 출구로 나가십시오."},
            {"id": "pa.demo.time", "text": "현재 시각은 16시 47분입니다.", "reading": "현재 시각은 *십육 시 사십칠 분*입니다."},
            {"id": "pa.demo.short", "text": "반출 결재."},
        ],
    }
    data.update(overrides)
    return data


class FakeRunner:
    """Stands in for ffmpeg: writes plausible files and answers loudness measurements."""

    def __init__(self, *, ship_lufs: float = -18.1, ship_peak: float = -2.2) -> None:
        self.calls: list[list[str]] = []
        self.loudness: dict[str, tuple[float, float]] = {}
        self.ship_lufs = ship_lufs
        self.ship_peak = ship_peak

    def __call__(self, args: Sequence[str]) -> ff.RunResult:
        argv = list(args)
        self.calls.append(argv)
        if "-version" in argv:
            return ff.RunResult(0, "", "ffmpeg version 9.9-test Copyright\n")
        inputs = [argv[i + 1] for i, a in enumerate(argv) if a == "-i"]
        if argv[-3:] == ["-f", "null", "-"]:
            lufs, peak = self.loudness.get(inputs[0], (-30.0, -10.0))
            report = {"input_i": f"{lufs:.2f}", "input_tp": f"{peak:.2f}", "input_lra": "1.00", "input_thresh": "-40.00"}
            return ff.RunResult(0, "[Parsed_loudnorm_0 @ 0x0]\n" + json.dumps(report, indent=1) + "\n")
        out = Path(argv[-1])
        digest = hashlib.sha256()
        for arg in argv:
            if arg not in inputs and arg != argv[-1]:
                digest.update(arg.encode())
        for src in inputs:
            if not Path(src).is_file():
                return ff.RunResult(1, f"{src}: No such file or directory")
            digest.update(Path(src).read_bytes())
        codec = argv[argv.index("-c:a") + 1]
        out.parent.mkdir(parents=True, exist_ok=True)
        if codec == "libvorbis":
            out.write_bytes(b"OggS" + digest.digest() * 8)
            self.loudness[str(out)] = (self.ship_lufs, self.ship_peak)
        else:
            frames = digest.digest() * 300  # 9600 bytes = 4800 16-bit frames = 0.1 s at 48 kHz
            header = b"RIFF" + struct.pack("<I", 36 + len(frames)) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 1, 1, 48000, 96000, 2, 16)
            out.write_bytes(header + b"data" + struct.pack("<I", len(frames)) + frames)
            if "-filter_complex" in argv:
                self.loudness[str(out)] = (-26.0, -8.0)
            elif codec == "pcm_s24le":
                self.loudness[str(out)] = (ff.MASTER_LUFS, -5.0)
            else:
                self.loudness[str(out)] = (-29.5, -9.0)
        return ff.RunResult(0, "")


class Repo:
    """A temporary repository with its own engine registry, fake engine and fake ffmpeg."""

    def __init__(self, root: Path) -> None:
        self.root = root
        tool_dir = root / "tools" / "audiogen"
        tool_dir.mkdir(parents=True)
        (root / "docs").mkdir()
        self.paths = RepoPaths(root=root, tool_dir=tool_dir)
        self.write_registry(registry_data())
        for name in ("code.txt", "weights.txt"):
            target = self.paths.licences_dir / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("licence text\n", encoding="utf-8")
        self.runner = FakeRunner()
        self.engines: list[FakeEngine] = []
        self.log: list[str] = []

    def write_registry(self, data: dict[str, Any]) -> None:
        self.paths.engines_file.write_text(yaml.safe_dump(data, allow_unicode=True), encoding="utf-8")

    @property
    def registry(self) -> Registry:
        return load_registry(self.paths.engines_file)

    def write_script(self, data: dict[str, Any] | None = None) -> Path:
        data = data or script_data()
        path = self.paths.scripts_dir / f"{data['id']}.yaml"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(yaml.safe_dump(data, allow_unicode=True, sort_keys=False), encoding="utf-8")
        return path

    def load(self, path: Path) -> Script:
        return load_script(path, engines=self.registry.ids, presets=frozenset(ff.PRESETS))

    def _engine(self, spec: EngineSpec) -> FakeEngine:
        engine = FakeEngine(spec)
        self.engines.append(engine)
        return engine

    def pipeline(self) -> Pipeline:
        return Pipeline(
            self.paths, self.registry, self._engine, runner=self.runner, date=lambda: FIXED_DATE, log=self.log.append
        )

    def write_loc(self, script: Script, *, english: str = "translation") -> None:
        rows = {line.id: {"ko": line.text, "en": english} for line in script.lines}
        self.paths.loc_csv.parent.mkdir(parents=True, exist_ok=True)
        self.paths.loc_csv.write_text(render_table(["ko", "en"], rows), encoding="utf-8", newline="\n")

    def write_disclosure(self) -> None:
        self.paths.disclosure.parent.mkdir(parents=True, exist_ok=True)
        self.paths.disclosure.write_text(render_markdown(self.paths), encoding="utf-8", newline="\n")

    def render_all(self, data: dict[str, Any] | None = None) -> Script:
        """A complete, audit-clean tree: manifest, rendered files, subtitles and disclosure."""
        script = self.load(self.write_script(data))
        self.pipeline().render(script)
        self.write_loc(script)
        self.write_disclosure()
        return script


@pytest.fixture
def repo(tmp_path: Path) -> Repo:
    return Repo(tmp_path / "repo")
