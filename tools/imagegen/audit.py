#!/usr/bin/env python3
"""CI gate for generated assets. Exits 1 when anything is wrong.

Checks, for every file under ``game/assets/generated/``:

1. it has a ``<file>.prov.json`` sidecar that parses and passes the provenance schema;
2. the sidecar describes these bytes (sha256 matches; Git LFS pointers are read without download);
3. it is approved, cleared, a candidate, with a complete review checklist, generated text ruled
   out, no real-person or IP flag, and reviewed source terms (rules R1-R8);
4. its master in ``art/`` still exists with the recorded hash;
5. it has a Godot ``.import`` sidecar (promotion writes one with explicit compression);

plus: no orphan sidecars or ``.import`` files, and every export preset in
``game/export_presets.cfg`` (when the file exists) has ``*.prov.json`` in its ``exclude_filter``,
because Godot treats sidecars as resources and would otherwise pack them (research L10).

Usage: ``python tools/imagegen/audit.py [--root DIR] [--json]``
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections.abc import Sequence
from dataclasses import asdict, dataclass
from pathlib import Path

from dot_imagegen import SIDECAR_SUFFIX
from dot_imagegen.paths import RepoPaths
from dot_imagegen.provenance import file_sha256, read_sidecar, ship_blockers, validate

IGNORED_NAMES = frozenset({".gitkeep", ".gdignore", "README.md"})
EXCLUDE_TOKEN = "*.prov.json"
_SECTION = re.compile(r"^\[([^\]]+)\]\s*$")
_KEY = re.compile(r"^([A-Za-z0-9_/.\-]+)\s*=\s*(.*)$")
_PRESET = re.compile(r"^preset\.\d+$")


@dataclass(frozen=True)
class Finding:
    path: str
    problem: str


def parse_godot_cfg(text: str) -> dict[str, dict[str, str]]:
    """Minimal reader for Godot ``.cfg`` files: sections of ``key=value``, string values unquoted."""
    sections: dict[str, dict[str, str]] = {}
    current: dict[str, str] | None = None
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith(";"):
            continue
        if m := _SECTION.match(line):
            current = sections.setdefault(m[1], {})
        elif (m := _KEY.match(line)) and current is not None:
            value = m[2].strip()
            if len(value) >= 2 and value[0] == value[-1] == '"':
                value = value[1:-1].replace('\\"', '"').replace("\\\\", "\\")
            current[m[1]] = value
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
        if "exclude_filter" not in keys:
            findings.append(Finding(label, f"no exclude_filter; add {EXCLUDE_TOKEN!r} so sidecars are not exported"))
            continue
        tokens = [t.strip() for t in keys["exclude_filter"].split(",")]
        if EXCLUDE_TOKEN not in tokens:
            findings.append(Finding(label, f"exclude_filter {keys['exclude_filter']!r} lacks {EXCLUDE_TOKEN!r}"))
    return findings, len(presets)


def _audit_file(paths: RepoPaths, f: Path) -> list[str]:
    sp = f.with_name(f.name + SIDECAR_SUFFIX)
    if not sp.is_file():
        return ["no provenance sidecar (only `imagegen.py promote` or `texture` may put files here)"]
    try:
        side = read_sidecar(sp)
    except (OSError, ValueError) as exc:
        return [f"sidecar is not valid JSON: {exc}"]
    problems = [f"invalid sidecar: {p}" for p in validate(side)]
    if problems:
        return problems
    if side["role"] != "shipped":
        problems.append(f"sidecar role is {side['role']!r}, expected 'shipped'")
    if side["file"] != f.name:
        problems.append(f"sidecar describes {side['file']!r}, not this file")
    if file_sha256(f) != side["sha256"]:
        problems.append("file changed after it was cleared (sha256 mismatch)")
    if side["ship"]["clearance"] != "cleared":
        problems.append("not cleared")
    problems += ship_blockers(side)
    master = side.get("master", {})
    master_path = paths.root / master.get("path", "")
    if not master.get("path") or not master_path.is_file():
        problems.append(f"master {master.get('path')!r} is missing from art/")
    elif file_sha256(master_path) != master.get("sha256"):
        problems.append(f"master {master['path']} no longer matches its recorded hash")
    if not f.with_name(f.name + ".import").is_file():
        problems.append("no Godot .import sidecar (promote writes one with explicit compression)")
    return problems


def audit_ship_root(paths: RepoPaths) -> tuple[list[Finding], int]:
    root = paths.ship_root
    if not root.exists():
        return [], 0
    findings: list[Finding] = []
    count = 0
    for f in sorted(p for p in root.rglob("*") if p.is_file()):
        rel = paths.rel(f)
        if f.name in IGNORED_NAMES:
            continue
        if f.name.endswith(SIDECAR_SUFFIX):
            if not f.with_name(f.name[: -len(SIDECAR_SUFFIX)]).is_file():
                findings.append(Finding(rel, "orphan sidecar: the file it describes is missing"))
            continue
        if f.name.endswith(".import"):
            if not f.with_name(f.name[: -len(".import")]).is_file():
                findings.append(Finding(rel, "orphan .import: the file it imports is missing"))
            continue
        count += 1
        findings += [Finding(rel, p) for p in _audit_file(paths, f)]
    return findings, count


def run_audit(paths: RepoPaths) -> tuple[list[Finding], dict[str, int]]:
    ship_findings, files = audit_ship_root(paths)
    preset_findings, presets = audit_export_presets(paths)
    return ship_findings + preset_findings, {"shipped_files": files, "export_presets": presets}


def main(argv: Sequence[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="audit.py", description="CI gate for game/assets/generated and export presets.")
    ap.add_argument("--root", type=Path, help="repository root (default: $DOT_REPO_ROOT or auto-detected)")
    ap.add_argument("--json", action="store_true", help="print findings as JSON")
    args = ap.parse_args(argv)
    paths = RepoPaths.discover(args.root)
    findings, counts = run_audit(paths)
    if args.json:
        print(json.dumps({"ok": not findings, **counts, "findings": [asdict(f) for f in findings]}, indent=2))
    else:
        for f in findings:
            print(f"FAIL {f.path}: {f.problem}")
        status = "clean" if not findings else f"{len(findings)} problem(s)"
        print(f"audit: {status} ({counts['shipped_files']} shipped file(s), {counts['export_presets']} export preset(s) checked)")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
