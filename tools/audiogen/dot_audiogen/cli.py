"""Command line of the voice pipeline. ``python tools/audiogen/audiogen.py --help``."""

from __future__ import annotations

import argparse
import json
import sys
from collections.abc import Sequence
from dataclasses import asdict
from pathlib import Path

from . import ffmpeg as ff
from .audit import run_audit
from .disclosure import render_markdown
from .engines.base import Engine, EngineError, EngineSpec, Registry, load_registry
from .engines.worker import WorkerEngine
from .manifest import ManifestError, Script, find_scripts, load_script
from .paths import LayoutError, RepoPaths
from .pipeline import Pipeline, PipelineError
from .reading import spoken


def _registry(paths: RepoPaths) -> Registry:
    return load_registry(paths.engines_file)


def _script_path(paths: RepoPaths, name: str) -> Path:
    candidate = Path(name)
    if candidate.suffix == ".yaml" and candidate.is_file():
        return candidate.resolve()
    return paths.scripts_dir / f"{name}.yaml"


def _load(paths: RepoPaths, registry: Registry, name: str) -> Script:
    path = _script_path(paths, name)
    if not path.is_file():
        raise ManifestError(path, ["no such script manifest"])
    return load_script(path, engines=registry.ids, presets=frozenset(ff.PRESETS))


def _factory(paths: RepoPaths):  # type: ignore[no-untyped-def]
    def make(spec: EngineSpec) -> Engine:
        if spec.adapter != "worker":
            raise EngineError(f"{spec.id}: unknown adapter {spec.adapter!r}")
        return WorkerEngine(
            spec, workers_dir=paths.workers_dir, tools_dir=paths.tools_dir, work_dir=paths.work_dir / "engine" / spec.id
        )

    return make


def cmd_validate(paths: RepoPaths, _args: argparse.Namespace) -> int:
    registry = _registry(paths)
    scripts = find_scripts(paths.scripts_dir)
    failed = 0
    for path in scripts:
        try:
            script = load_script(path, engines=registry.ids, presets=frozenset(ff.PRESETS))
        except ManifestError as exc:
            failed += 1
            for problem in exc.problems:
                print(f"FAIL {paths.rel(path)}: {problem}")
            continue
        print(f"ok   {paths.rel(path)}: {len(script.lines)} line(s), {len(script.speakers)} speaker(s)")
    cleared = sum(1 for spec in registry.engines.values() if spec.cleared)
    print(f"validate: {len(scripts) - failed}/{len(scripts)} manifest(s) valid, {cleared}/{len(registry.engines)} engine(s) cleared")
    return 1 if failed else 0


def cmd_plan(paths: RepoPaths, args: argparse.Namespace) -> int:
    registry = _registry(paths)
    script = _load(paths, registry, args.script)
    pipeline = Pipeline(paths, registry, _factory(paths))
    for line in script.lines:
        plan = pipeline.plan(script, line)
        state = "current" if pipeline.is_current(plan) else "to render"
        print(f"{line.id}  [{state}]  {line.preset}  -> {paths.rel(plan.shipped)}")
        print(f"    text    {line.text}")
        print(f"    spoken  {spoken(line.reading)}")
        for seg in plan.segments:
            mark = " *" if seg.emphasis else ""
            print(f"    seg {seg.index}: seed {seg.seed} speed {seg.speed} pause {seg.pause_after_ms} ms{mark}  {seg.text}")
    return 0


def cmd_render(paths: RepoPaths, args: argparse.Namespace) -> int:
    registry = _registry(paths)
    script = _load(paths, registry, args.script)
    pipeline = Pipeline(paths, registry, _factory(paths))
    print(f"render {script.id}: {len(script.lines)} line(s)")
    done = pipeline.render(script, only=args.only or None, force=args.force)
    fresh = sum(1 for d in done if not d.skipped)
    total = sum(d.seconds for d in done)
    print(f"render: {fresh} rendered, {len(done) - fresh} already current, {total:.1f} s of speech")
    if fresh:
        print("next: python tools/audiogen/audiogen.py disclosure --write && python tools/audiogen/audit.py")
    return 0


def cmd_presets(_paths: RepoPaths, _args: argparse.Namespace) -> int:
    for chain in ff.PRESETS.values():
        print(f"{chain.id} v{chain.version}: {chain.summary}")
        for purpose, flt in chain.stages:
            print(f"    {flt:<78} # {purpose}")
    print(f"master {ff.MASTER_LUFS} LUFS, shipped {ff.SHIP_LUFS} LUFS integrated, ceiling {ff.PEAK_CEILING_DBTP} dBTP")
    return 0


def cmd_disclosure(paths: RepoPaths, args: argparse.Namespace) -> int:
    text = render_markdown(paths)
    if args.write:
        paths.disclosure.parent.mkdir(parents=True, exist_ok=True)
        paths.disclosure.write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {paths.rel(paths.disclosure)}")
    else:
        sys.stdout.write(text)
    return 0


def cmd_audit(paths: RepoPaths, args: argparse.Namespace) -> int:
    findings, counts = run_audit(paths)
    if args.json:
        print(json.dumps({"ok": not findings, **counts, "findings": [asdict(f) for f in findings]}, indent=2, ensure_ascii=False))
    else:
        for finding in findings:
            print(f"FAIL [{finding.rule}] {finding.path}: {finding.problem}")
        status = "clean" if not findings else f"{len(findings)} problem(s)"
        print(
            f"audit: {status} ({counts['scripts']} script(s), {counts['lines']} line(s), "
            f"{counts['shipped_files']} shipped file(s), {counts['export_presets']} export preset(s) checked)"
        )
    return 1 if findings else 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="audiogen.py", description="Department of Time voice pipeline.")
    parser.add_argument("--root", type=Path, help="repository root (default: $DOT_REPO_ROOT or auto-detected)")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("validate", help="check the engine registry and every script manifest").set_defaults(func=cmd_validate)
    plan = sub.add_parser("plan", help="print segments, seeds and target files of a script (renders nothing)")
    plan.add_argument("script")
    plan.set_defaults(func=cmd_plan)
    render = sub.add_parser("render", help="synthesise, master, process and encode the lines of a script")
    render.add_argument("script")
    render.add_argument("--only", action="append", metavar="LINE_ID", help="render only this line (repeatable)")
    render.add_argument("--force", action="store_true", help="render even when the files are current")
    render.set_defaults(func=cmd_render)
    sub.add_parser("presets", help="print the processing presets and loudness targets").set_defaults(func=cmd_presets)
    disclosure = sub.add_parser("disclosure", help="list shipped synthetic voice files for the Steam survey")
    disclosure.add_argument("--write", action="store_true", help="write docs/legal/ai-disclosure-audio.md")
    disclosure.set_defaults(func=cmd_disclosure)
    audit = sub.add_parser("audit", help="offline gate: sidecars, hashes, licences, subtitles, disclosure")
    audit.add_argument("--json", action="store_true")
    audit.set_defaults(func=cmd_audit)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    args = build_parser().parse_args(argv)
    try:
        paths = RepoPaths.discover(args.root)
        return int(args.func(paths, args))
    except (ManifestError, EngineError, PipelineError, ff.FfmpegError, LayoutError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
