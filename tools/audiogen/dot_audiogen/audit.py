"""Offline gate for voice files. No engine, no ffmpeg, no network: it reads files and hashes.

Rules (each finding names the rule it breaks):

A1  every script manifest validates against the engine registry and the preset list;
A2  every manifest line has a shipped ``.ogg`` and a dry master, each with a valid sidecar;
A3  a sidecar describes the bytes next to it (sha256; Git LFS pointers are read without download);
A4  a sidecar answers the manifest as it is now (request digest: text, reading, voice, seeds, preset);
A5  the engine is in the registry, cleared, and pinned exactly as the sidecar records it; the voice
    is built in or designed from text, never cloned; the licence fields equal the registry's;
A6  the shipped loudness is within tolerance of the target;
A7  every shipped ``.ogg`` has a Godot ``.import`` with ``loop=false``;
A8  nothing else lives under ``game/assets/audio/vo`` or ``audio/vo/dry`` (no orphans);
A9  ``game/loc/vo.csv`` has a row for every line, the row's text equals the manifest's, and every
    other language column is filled; no row without a line;
A10 every shipped file is listed in ``docs/legal/ai-disclosure-audio.md``;
A11 the licence evidence files named by the registry exist;
A12 every export preset excludes ``*.prov.json`` (when ``game/export_presets.cfg`` exists).
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from . import SIDECAR_SUFFIX
from . import ffmpeg as ff
from .engines.base import EngineError, Registry, load_registry
from .godot_import import import_path, import_problems
from .loc import LocError, read_table
from .manifest import ManifestError, Script, find_scripts, load_script
from .naming import MASTER_EXT, SHIP_EXT
from .paths import RepoPaths
from .pipeline import Pipeline
from .provenance import file_sha256, read_sidecar, sidecar_path, validate

IGNORED_NAMES = frozenset({".gitkeep", ".gdignore", "README.md"})
EXCLUDE_TOKEN = "*.prov.json"
_SECTION = re.compile(r"^\[([^\]]+)\]\s*$")
_KEY = re.compile(r"^([A-Za-z0-9_/.\-]+)\s*=\s*(.*)$")
_PRESET = re.compile(r"^preset\.\d+$")


@dataclass(frozen=True)
class Finding:
    path: str
    rule: str
    problem: str


def _no_engine(_spec: Any) -> Any:
    raise EngineError("the audit never runs an engine")


def _load_sidecar(path: Path, role: str) -> tuple[dict[str, Any] | None, list[tuple[str, str]]]:
    side = sidecar_path(path)
    if not side.is_file():
        return None, [("A2", "no provenance sidecar (only `audiogen.py render` may put files here)")]
    try:
        record = read_sidecar(side)
    except (OSError, ValueError) as exc:
        return None, [("A2", f"sidecar is not valid JSON: {exc}")]
    problems = [("A2", f"invalid sidecar: {p}") for p in validate(record)]
    if problems:
        return None, problems
    if record["role"] != role:
        problems.append(("A2", f"sidecar role is {record['role']!r}, expected {role!r}"))
    if record["file"] != path.name:
        problems.append(("A2", f"sidecar describes {record['file']!r}, not this file"))
    if file_sha256(path) != record["sha256"]:
        problems.append(("A3", "file changed after it was rendered (sha256 mismatch)"))
    return record, problems


def _engine_problems(record: dict[str, Any], registry: Registry) -> list[tuple[str, str]]:
    engine = record["engine"]
    name = engine["name"]
    if name not in registry.engines:
        return [("A5", f"engine {name!r} is not in the registry")]
    spec = registry.engines[name]
    problems: list[tuple[str, str]] = []
    if not spec.cleared:
        problems.append(("A5", f"engine {name!r} is not cleared for shipped files"))
    if (engine["package"], engine["package_version"]) != (spec.package, spec.package_version):
        problems.append(("A5", f"made with {engine['package']} {engine['package_version']}, registry pins {spec.package_version}"))
    checkpoint = engine["checkpoint"]
    if (checkpoint["repo"], checkpoint["revision"]) != (spec.checkpoint_repo, spec.checkpoint_revision):
        problems.append(("A5", "checkpoint repo or revision differs from the registry"))
    if dict(checkpoint["sha256"]) != dict(spec.checkpoint_files):
        problems.append(("A5", "checkpoint file hashes differ from the registry"))
    voice = engine["voice"]
    if voice["id"] not in spec.voices:
        problems.append(("A5", f"voice {voice['id']!r} is not a registered voice of {name}"))
    else:
        entry = spec.voices[voice["id"]]
        if voice["kind"] != entry.kind or voice.get("sha256") != entry.sha256:
            problems.append(("A5", f"voice {voice['id']!r} kind or hash differs from the registry"))
    licence = record["licence"]
    recorded = (licence["code"]["id"], licence["code"]["url"], licence["weights"]["id"], licence["weights"]["url"])
    pinned = (spec.licence_code.id, spec.licence_code.url, spec.licence_weights.id, spec.licence_weights.url)
    if recorded != pinned:
        problems.append(("A5", "licence ids or URLs differ from the registry; review and render again"))
    return problems


def _audit_line(pipeline: Pipeline, script: Script, line_id: str) -> tuple[list[Finding], Path, Path]:
    paths = pipeline.paths
    plan = pipeline.plan(script, script.line(line_id))
    findings: list[Finding] = []

    def add(path: Path, rule: str, problem: str) -> None:
        findings.append(Finding(paths.rel(path), rule, f"{line_id}: {problem}"))

    for path, role in ((plan.shipped, "shipped"), (plan.master, "master")):
        if not path.is_file():
            add(path, "A2", f"no {role} file; run `audiogen.py render {script.id}`")
            continue
        record, problems = _load_sidecar(path, role)
        for rule, problem in problems:
            add(path, rule, problem)
        if record is None:
            continue
        if record["request_digest"] != plan.digest:
            add(path, "A4", "the manifest, engine pins or preset changed since this file was rendered; render again")
        for rule, problem in _engine_problems(record, pipeline.registry):
            add(path, rule, problem)
        if role == "master":
            continue
        master = record["master"]
        if master["path"] != paths.rel(plan.master):
            add(path, "A2", f"sidecar names master {master['path']!r}, expected {paths.rel(plan.master)!r}")
        elif plan.master.is_file() and file_sha256(plan.master) != master["sha256"]:
            add(path, "A3", "the dry master no longer matches the hash recorded in the shipped sidecar")
        processing = record["processing"]
        if abs(float(processing["measured"]["integrated_lufs"]) - ff.SHIP_LUFS) > ff.LOUDNESS_TOLERANCE_LU:
            add(path, "A6", f"loudness {processing['measured']['integrated_lufs']} LUFS is off the {ff.SHIP_LUFS} LUFS target")
        imported = import_path(path)
        if not imported.is_file():
            add(path, "A7", "no Godot .import sidecar")
        else:
            for problem in import_problems(imported.read_text(encoding="utf-8")):
                add(imported, "A7", problem)
    return findings, plan.shipped, plan.master


def _orphans(paths: RepoPaths, root: Path, known: set[Path], ext: str) -> list[Finding]:
    findings: list[Finding] = []
    if not root.exists():
        return findings
    allowed = set(known)
    for path in known:
        allowed.add(sidecar_path(path))
        allowed.add(import_path(path))
    resolved = {a.resolve() for a in allowed}
    for path in sorted(p for p in root.rglob("*") if p.is_file()):
        if path.name in IGNORED_NAMES or path.resolve() in resolved:
            continue
        kind = "file" if path.suffix == ext else "stray file"
        findings.append(Finding(paths.rel(path), "A8", f"orphan {kind}: no manifest line produces it"))
    return findings


def parse_godot_cfg(text: str) -> dict[str, dict[str, str]]:
    """Minimal reader for Godot ``.cfg`` files: sections of ``key=value``, string values unquoted."""
    sections: dict[str, dict[str, str]] = {}
    current: dict[str, str] | None = None
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith(";"):
            continue
        if match := _SECTION.match(line):
            current = sections.setdefault(match[1], {})
        elif (match := _KEY.match(line)) and current is not None:
            value = match[2].strip()
            if len(value) >= 2 and value[0] == value[-1] == '"':
                value = value[1:-1].replace('\\"', '"').replace("\\\\", "\\")
            current[match[1]] = value
    return sections


def audit_export_presets(paths: RepoPaths) -> tuple[list[Finding], int]:
    cfg = paths.export_presets
    if not cfg.is_file():
        return [], 0
    rel = paths.rel(cfg)
    presets = {k: v for k, v in parse_godot_cfg(cfg.read_text(encoding="utf-8")).items() if _PRESET.match(k)}
    findings = []
    for name, keys in sorted(presets.items()):
        label = f"{rel} [{name}] {keys.get('name', '')!s}".rstrip()
        tokens = [t.strip() for t in keys.get("exclude_filter", "").split(",")]
        if EXCLUDE_TOKEN not in tokens:
            findings.append(Finding(label, "A12", f"exclude_filter lacks {EXCLUDE_TOKEN!r}; sidecars would be exported"))
    return findings, len(presets)


def _audit_loc(paths: RepoPaths, scripts: list[Script]) -> list[Finding]:
    csv_path = paths.loc_csv
    rel = paths.rel(csv_path)
    lines = [(script.language, line) for script in scripts for line in script.lines]
    if not lines:
        return []
    if not csv_path.is_file():
        return [Finding(rel, "A9", f"missing while {len(lines)} voice line(s) need subtitles")]
    try:
        languages, table, problems = read_table(csv_path)
    except LocError as exc:
        return [Finding(rel, "A9", str(exc))]
    findings = [Finding(rel, "A9", p) for p in problems]
    seen: set[str] = set()
    for language, line in lines:
        seen.add(line.id)
        row = table.get(line.id)
        if row is None:
            findings.append(Finding(rel, "A9", f"{line.id}: no subtitle row"))
            continue
        if row.get(language) != line.text:
            findings.append(Finding(rel, "A9", f"{line.id}: column {language!r} differs from the manifest text"))
        for other in languages:
            if other != language and not row.get(other, "").strip():
                findings.append(Finding(rel, "A9", f"{line.id}: column {other!r} is empty"))
    findings += [Finding(rel, "A9", f"{key}: subtitle row without a voice line") for key in table if key not in seen]
    return findings


def run_audit(paths: RepoPaths) -> tuple[list[Finding], dict[str, int]]:
    findings: list[Finding] = []
    counts = {"scripts": 0, "lines": 0, "shipped_files": 0, "export_presets": 0}
    try:
        registry = load_registry(paths.engines_file)
    except (OSError, EngineError) as exc:
        return [Finding(paths.engines_name, "A1", str(exc))], counts
    for spec in registry.engines.values():
        if not spec.cleared:
            continue
        for licence in (spec.licence_code, spec.licence_weights):
            if not licence.evidence or not (paths.root / licence.evidence).is_file():
                findings.append(Finding(paths.engines_name, "A11", f"{spec.id}: licence evidence {licence.evidence!r} is missing"))
    pipeline = Pipeline(paths, registry, _no_engine, log=lambda _message: None)
    scripts: list[Script] = []
    for script_path in find_scripts(paths.scripts_dir):
        try:
            scripts.append(load_script(script_path, engines=registry.ids, presets=frozenset(ff.PRESETS)))
        except ManifestError as exc:
            findings += [Finding(paths.rel(script_path), "A1", p) for p in exc.problems]
    counts["scripts"] = len(scripts)
    shipped: set[Path] = set()
    masters: set[Path] = set()
    owners: dict[Path, str] = {}
    for script in scripts:
        for line in script.lines:
            counts["lines"] += 1
            line_findings, ship, master = _audit_line(pipeline, script, line.id)
            if ship in owners:
                findings.append(Finding(paths.rel(ship), "A1", f"{line.id}: also produced by {owners[ship]}"))
                continue
            owners[ship] = f"{script.id}:{line.id}"
            findings += line_findings
            shipped.add(ship)
            masters.add(master)
    counts["shipped_files"] = sum(1 for p in shipped if p.is_file())
    findings += _orphans(paths, paths.ship_root, shipped, SHIP_EXT)
    findings += _orphans(paths, paths.dry_root, masters, MASTER_EXT)
    findings += _audit_loc(paths, scripts)
    present = sorted(paths.rel(p) for p in shipped if p.is_file() and sidecar_path(p).is_file())
    if present:
        doc = paths.disclosure
        fix = "run `python tools/audiogen/audiogen.py disclosure --write` and commit the result"
        if not doc.is_file():
            findings.append(Finding(paths.rel(doc), "A10", f"missing while {len(present)} synthetic voice file(s) ship; {fix}"))
        else:
            text = doc.read_text(encoding="utf-8")
            findings += [Finding(rel, "A10", f"not listed in {paths.rel(doc)}; {fix}") for rel in present if f"`{rel}`" not in text]
    preset_findings, counts["export_presets"] = audit_export_presets(paths)
    return findings + preset_findings, counts


__all__ = ["SIDECAR_SUFFIX", "Finding", "audit_export_presets", "parse_godot_cfg", "run_audit"]
