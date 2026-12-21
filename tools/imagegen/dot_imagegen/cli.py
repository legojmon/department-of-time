"""Command line of the image pipeline: ``python tools/imagegen/imagegen.py --help``."""

from __future__ import annotations

import argparse
import json
import logging
import subprocess
import sys
from collections.abc import Sequence
from pathlib import Path

from . import __version__
from . import openai_api as oa
from .disclosure import render_markdown
from .manifest import Batch, ManifestError, load_all
from .paths import LayoutError, RepoPaths
from .pipeline import DEFAULT_MAX_USD, SOURCES, PlannedRequest, RefusedError, plan_batch, record_files, run_batch, totals
from .promote import PromoteError, compose, promote, texture
from .provenance import CHECKLIST
from .review import ReviewError, approve, human_edit, list_queue, reject
from .sheet import collect, contact_sheet
from .style import StyleError, load_style
from .templates import TemplateError, lint, load_template, template_ids
from .uses import USES

log = logging.getLogger("imagegen")

EXIT_OK, EXIT_FAIL, EXIT_REFUSED, EXIT_API = 0, 1, 2, 3


# --------------------------------------------------------------------------------------- helpers
def _manifest_path(paths: RepoPaths, value: str) -> Path:
    """Resolve a manifest name or path. Manifests are requests of record and must live in art/requests/."""
    found: Path | None = None
    for candidate in (Path(value), paths.root / value, paths.requests_dir / value, paths.requests_dir / f"{value}.yaml"):
        if candidate.is_file():
            found = candidate.resolve()
            break
    if found is None:
        raise FileNotFoundError(f"manifest {value!r} not found (looked in {paths.rel(paths.requests_dir)})")
    if found.parent != paths.requests_dir.resolve() or found.suffix != ".yaml":
        raise ValueError(f"manifest {value!r} must be a .yaml file directly in {paths.rel(paths.requests_dir)}/ "
                         "(the request of record, committed before generating)")
    return found


def _load(paths: RepoPaths, value: str, *, check_references: bool = True) -> Batch:
    style = load_style(paths.style_dir)
    path = _manifest_path(paths, value)
    # Load every manifest so request ids are checked for uniqueness across files.
    others = [p for p in paths.requests_dir.glob("*.yaml") if p.resolve() != path] if paths.requests_dir.exists() else []
    batches = load_all(paths, style, [path, *others], check_references=check_references)
    return next(b for b in batches if b.path.resolve() == path)


def _manifest_committed(paths: RepoPaths, manifest: Path) -> bool | None:
    """True if Git tracks the manifest with no local changes, False if not, None if Git cannot tell."""
    rel = paths.rel(manifest)
    try:
        tracked = subprocess.run(["git", "-C", str(paths.root), "ls-files", "--error-unmatch", "--", rel],
                                 capture_output=True, text=True, timeout=30, check=False)
        if tracked.returncode != 0:
            return False if "did not match" in tracked.stderr else None
        status = subprocess.run(["git", "-C", str(paths.root), "status", "--porcelain", "--", rel],
                                capture_output=True, text=True, timeout=30, check=False)
    except (OSError, subprocess.SubprocessError):
        return None
    return status.returncode == 0 and not status.stdout.strip()


def _confirm(question: str) -> bool:
    if not sys.stdin.isatty():
        log.error("no terminal to confirm on; pass --yes to send without asking")
        return False
    return input(question).strip().lower() == "yes"


def _fmt_usd(value: float | None) -> str:
    return "n/a" if value is None else f"${value:.3f}"


def _print_plan(batch: Batch, plans: list[PlannedRequest], *, bodies: bool, send: bool) -> None:
    out = sys.stdout
    if not send:
        out.write("DRY RUN: nothing is sent. Add --send (with OPENAI_API_KEY set) to generate.\n")
    out.write(f"{batch.path.name}: {batch.title} ({len(plans)} request(s))\n")
    if bodies:
        for p in plans:
            r = p.request
            flag = f"  BLOCKED by {r.blocked_by}" if p.blocked else ""
            out.write(f"\n[{r.id}] {r.use}/{r.tier}  {r.template}{f' ({r.variant})' if r.variant else ''}  "
                      f"{r.provider} {r.model or ''}{flag}\n")
            out.write(f"  {r.n} x {r.size} quality={r.quality} background={r.params['background']} "
                      f"-> {r.out_dir}  ship_intent={r.ship_intent}\n")
            if p.sendable:
                out.write(f"  est. {p.tokens_per_image:,} output tokens/image, {_fmt_usd(p.cost_usd)} image output "
                          f"+ ~${p.prompt_usd:.4f} prompt text\n")
                out.write(f"  POST {oa.base_url()}{p.endpoint}\n")
                body = json.dumps(oa.display_body(p.body or {}), ensure_ascii=False, indent=2)
                out.write("  " + body.replace("\n", "\n  ") + "\n")
            else:
                out.write("  external generation: print the prompt with `imagegen.py prompt`, then "
                          "register the files with `imagegen.py record`\n")
    out.write("\nid          use/tier               model                    n x size        quality   est. image output\n")
    for p in plans:
        r = p.request
        note = f"  [blocked: {r.blocked_by}]" if p.blocked else ""
        out.write(f"{r.id:<11} {r.use + '/' + r.tier:<22} {(r.model or r.provider):<24} "
                  f"{str(r.n) + ' x ' + r.size:<15} {r.quality:<9} {_fmt_usd(p.cost_usd)}{note}\n")
    t_all, t_open = totals(plans), totals(plans, include_blocked=False)
    out.write(f"\nTotal: {t_all['requests']} requests ({t_all['api_requests']} OpenAI, {t_all['record_requests']} record), "
              f"{t_all['images']} images, est. ${t_all['image_output_usd']:.3f} image output "
              f"+ ~${t_all['prompt_text_usd']:.3f} prompt text (OpenAI calculator formula; output tokens only)\n")
    if t_open["requests"] != t_all["requests"]:
        out.write(f"Without blocked requests: {t_open['images']} images, est. ${t_open['image_output_usd']:.3f}\n")
    if batch.budget_usd is not None:
        out.write(f"Manifest budget: ${batch.budget_usd:.2f}\n")


# -------------------------------------------------------------------------------------- commands
def cmd_validate(paths: RepoPaths, a: argparse.Namespace) -> int:
    style = load_style(paths.style_dir)
    problems = [p for tid in template_ids(paths.templates_dir) for p in lint(load_template(paths.templates_dir, tid), style)]
    files = [_manifest_path(paths, m) for m in a.manifests] if a.manifests else None
    try:
        batches = load_all(paths, style, files, check_references=not a.no_reference_check)
    except ManifestError as exc:
        problems += exc.problems
        batches = []
    for p in problems:
        print(f"FAIL {p}")
    n = sum(len(b.requests) for b in batches)
    print(f"validate: {'ok' if not problems else f'{len(problems)} problem(s)'} "
          f"({len(template_ids(paths.templates_dir))} templates, {len(batches)} manifest(s), {n} request(s))")
    return EXIT_FAIL if problems else EXIT_OK


def cmd_templates(paths: RepoPaths, a: argparse.Namespace) -> int:
    style = load_style(paths.style_dir)
    bad = 0
    for tid in template_ids(paths.templates_dir):
        t = load_template(paths.templates_dir, tid)
        problems = lint(t, style)
        bad += bool(problems)
        required = [s for s, spec in t.slots.items() if spec.required]
        print(f"{tid:<32} use={t.use:<16} family={t.family:<9} required slots: {', '.join(required) or '-'}"
              + (f"  variants: {', '.join(t.variants)}" if t.variants else ""))
        for p in problems:
            print(f"  FAIL {p}")
    return EXIT_FAIL if bad else EXIT_OK


def cmd_run(paths: RepoPaths, a: argparse.Namespace) -> int:
    batch = _load(paths, a.manifest)
    plans = plan_batch(batch, paths, a.only)
    if a.json:
        print(json.dumps({"manifest": paths.rel(batch.path), "send": a.send, "totals": totals(plans), "requests": [
            {"id": p.request.id, "use": p.request.use, "tier": p.request.tier, "provider": p.request.provider,
             "model": p.request.model, "blocked_by": p.request.blocked_by, "endpoint": p.endpoint,
             "body": oa.display_body(p.body) if p.body else None, "tokens_per_image": p.tokens_per_image,
             "cost_usd": p.cost_usd, "prompt_usd": p.prompt_usd} for p in plans]}, ensure_ascii=False, indent=2))
    else:
        _print_plan(batch, plans, bodies=not a.summary, send=a.send)
    if not a.send:
        return EXIT_OK
    if _manifest_committed(paths, batch.path) is False:
        log.warning("%s has uncommitted changes: commit the request of record before generating "
                    "(the sidecars store its sha256 either way)", paths.rel(batch.path))
    written = run_batch(plans, paths, api_key=oa.api_key_from_env(), include_blocked=a.include_blocked,
                        max_usd=a.max_usd, assume_yes=a.yes, confirm=_confirm)
    for f in written:
        print(f"queued {paths.rel(f)}")
    print(f"{len(written)} image(s) in {paths.rel(paths.review_dir)}; next: `imagegen.py sheet --queue`, then review")
    return EXIT_OK


def cmd_prompt(paths: RepoPaths, a: argparse.Namespace) -> int:
    batch = _load(paths, a.manifest, check_references=False)
    req = batch.get(a.request)
    assert req.prompt is not None
    print(req.prompt.final_text)
    print(f"\n# request {req.id}: {req.n} x {req.size}, quality {req.quality}, background {req.params['background']}, "
          f"model {req.model or '(record: name it with --model)'}", file=sys.stderr)
    return EXIT_OK


def cmd_record(paths: RepoPaths, a: argparse.Namespace) -> int:
    batch = _load(paths, a.manifest, check_references=False)
    req = batch.get(a.request)
    typed = a.prompt_file.read_text(encoding="utf-8") if a.prompt_file else None
    for f in record_files(paths, batch, req, a.files, source_key=a.source, model=a.model, job_id=a.job_id,
                          url=a.url, prompt_as_typed=typed, tool=a.tool, terms=a.terms):
        print(f"queued {paths.rel(f)}")
    return EXIT_OK


def cmd_queue(paths: RepoPaths, a: argparse.Namespace) -> int:
    items = list_queue(paths)
    for sp, side in items:
        print(f"{side['asset_id']:<44} {side['request']['use']:<14} {side['width']}x{side['height']:<6} "
              f"{side['source']['kind']:<10} {side['ship']['intent']}")
    print(f"{len(items)} pending in {paths.rel(paths.review_dir)}")
    return EXIT_OK


def cmd_review(paths: RepoPaths, a: argparse.Namespace) -> int:
    if a.action == "approve":
        sp = approve(paths, a.asset, by=a.by, checks=a.check, all_checks=a.all_checks, note=a.note,
                     terms_note=a.terms_note)
    else:
        sp = reject(paths, a.asset, by=a.by, note=a.note)
    print(f"{a.action}d {a.asset}: {paths.rel(sp)}")
    return EXIT_OK


def cmd_human_edit(paths: RepoPaths, a: argparse.Namespace) -> int:
    out = human_edit(paths, a.asset, by=a.by, what=a.what, tool=a.tool, file=a.file)
    print(paths.rel(out))
    return EXIT_OK


def cmd_sheet(paths: RepoPaths, a: argparse.Namespace) -> int:
    sides = collect(paths, request_id=a.request, queue=a.queue, folder=a.dir)
    name = a.request or ("queue" if a.queue else Path(a.dir).name)
    out = a.out or paths.sheets_dir / f"{name}{'_luma' if a.luma else ''}.jpg"
    print(paths.rel(contact_sheet(sides, out, cols=a.cols, cell=a.cell, luma=a.luma)))
    return EXIT_OK


def cmd_promote(paths: RepoPaths, a: argparse.Namespace) -> int:
    for f in promote(paths, a.asset, a.to, role=a.role, replace=a.replace):
        print(f"shipped {paths.rel(f)}")
    return EXIT_OK


def cmd_texture(paths: RepoPaths, a: argparse.Namespace) -> int:
    for f in texture(paths, a.asset, a.to, size=a.size, mono=a.mono, metallic=a.metallic, replace=a.replace):
        print(f"shipped {paths.rel(f)}")
    return EXIT_OK


def cmd_compose(paths: RepoPaths, a: argparse.Namespace) -> int:
    out = compose(paths, a.asset, a.layers, font=a.font, font_dirs=a.font_dir, tag=a.tag)
    print(f"queued {paths.rel(out)} (review it, then promote)")
    return EXIT_OK


def cmd_audit(paths: RepoPaths, a: argparse.Namespace) -> int:
    from .paths import TOOL_DIR

    if str(TOOL_DIR) not in sys.path:
        sys.path.insert(0, str(TOOL_DIR))
    import audit  # tools/imagegen/audit.py

    return audit.main(["--root", str(paths.root)] + (["--json"] if a.json else []))


def cmd_disclosure(paths: RepoPaths, a: argparse.Namespace) -> int:
    text = render_markdown(paths)
    out = paths.disclosure if a.write else a.out
    if out:
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text, encoding="utf-8", newline="\n")
        print(out)
    else:
        print(text)
    return EXIT_OK


# ---------------------------------------------------------------------------------------- parser
def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        prog="imagegen.py",
        description="Department of Time image pipeline: request manifests, OpenAI and record adapters, "
                    "provenance sidecars, review, promotion into the Godot project. Dry run by default.",
        epilog="Guide: docs/tech/imagegen-pipeline.md")
    ap.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    ap.add_argument("--root", type=Path, help="repository root (default: $DOT_REPO_ROOT or auto-detected)")
    ap.add_argument("-v", "--verbose", action="store_true", help="debug logging")
    ap.add_argument("-q", "--quiet", action="store_true", help="warnings and errors only")
    sub = ap.add_subparsers(dest="cmd", required=True, metavar="COMMAND")

    s = sub.add_parser("validate", help="lint templates and validate manifests (all in art/requests by default)")
    s.add_argument("manifests", nargs="*", help="manifest files or names")
    s.add_argument("--no-reference-check", action="store_true", help="do not require reference images to exist")
    s.set_defaults(func=cmd_validate)

    s = sub.add_parser("templates", help="list prompt templates, their slots and lint results")
    s.set_defaults(func=cmd_templates)

    s = sub.add_parser("run", help="print exact request bodies and estimated cost; with --send, generate")
    s.add_argument("manifest", help="manifest path or name in art/requests (e.g. vertical_slice)")
    s.add_argument("--only", nargs="+", metavar="ID", help="restrict to these request ids")
    s.add_argument("--summary", action="store_true", help="cost table only, no request bodies")
    s.add_argument("--json", action="store_true", help="machine-readable plan")
    s.add_argument("--send", action="store_true", help="actually call the OpenAI API (needs OPENAI_API_KEY)")
    s.add_argument("--yes", action="store_true", help="with --send: do not ask for confirmation")
    s.add_argument("--max-usd", type=float, default=DEFAULT_MAX_USD,
                   help=f"with --send: refuse if the estimate exceeds this (default {DEFAULT_MAX_USD})")
    s.add_argument("--include-blocked", action="store_true", help="with --send: also send requests marked blocked_by")
    s.set_defaults(func=cmd_run)

    s = sub.add_parser("prompt", help="print the final prompt of one request (to paste into ChatGPT or a connector)")
    s.add_argument("manifest")
    s.add_argument("request")
    s.set_defaults(func=cmd_prompt)

    s = sub.add_parser("record", help="register images generated elsewhere (connector, ChatGPT, by hand)")
    s.add_argument("manifest")
    s.add_argument("request")
    s.add_argument("files", nargs="+", type=Path)
    s.add_argument("--source", required=True, choices=sorted(SOURCES))
    s.add_argument("--model", help="model the external tool used (required unless --source human)")
    s.add_argument("--job-id", help="job or generation id the tool reported")
    s.add_argument("--url", help="link to the job, if any")
    s.add_argument("--prompt-file", type=Path, help="prompt as actually typed, if it differs from the rendered one")
    s.add_argument("--tool", help="tool name (required for --source other)")
    s.add_argument("--terms", help="licence terms that apply (overrides the source default)")
    s.set_defaults(func=cmd_record)

    s = sub.add_parser("queue", help="list images waiting for review in art/review")
    s.set_defaults(func=cmd_queue)

    s = sub.add_parser("review", help="approve or reject an asset; updates its sidecar and moves it")
    rs = s.add_subparsers(dest="action", required=True)
    r = rs.add_parser("approve", help="approve; moves the asset to its out_dir")
    r.add_argument("asset")
    r.add_argument("--by", required=True)
    r.add_argument("--check", nargs="+", default=[], choices=CHECKLIST, metavar="KEY",
                   help="checklist items that pass: " + ", ".join(CHECKLIST))
    r.add_argument("--all-checks", action="store_true", help="all eight checklist items pass")
    r.add_argument("--note", default="")
    r.add_argument("--terms-note", help="for connector/chat output: which terms were read and what they allow (R8)")
    r = rs.add_parser("reject", help="reject; keeps the sidecar as a record, moves the image aside")
    r.add_argument("asset")
    r.add_argument("--by", required=True)
    r.add_argument("--note", required=True)
    s.set_defaults(func=cmd_review)

    s = sub.add_parser("human-edit", help="log a human pass (R5); with --file, queue the edited file as a derived asset")
    s.add_argument("asset")
    s.add_argument("--by", required=True)
    s.add_argument("--what", required=True)
    s.add_argument("--tool", default="")
    s.add_argument("--file", type=Path)
    s.set_defaults(func=cmd_human_edit)

    s = sub.add_parser("sheet", help="contact sheet of a request, the queue or a folder")
    g = s.add_mutually_exclusive_group(required=True)
    g.add_argument("--request", metavar="ID")
    g.add_argument("--queue", action="store_true")
    g.add_argument("--dir", type=Path)
    s.add_argument("--out", type=Path)
    s.add_argument("--luma", action="store_true", help="render tiles in Rec. 709 luma")
    s.add_argument("--cols", type=int, default=4)
    s.add_argument("--cell", type=int, default=420)
    s.set_defaults(func=cmd_sheet)

    s = sub.add_parser("promote", help="copy an approved, cleared image into game/assets/generated")
    s.add_argument("asset")
    s.add_argument("--to", required=True, help="destination file under game/assets/generated/")
    s.add_argument("--role", choices=("albedo", "normal", "orm", "decal", "plate", "matte", "ui"),
                   help="Godot import preset (default from the use)")
    s.add_argument("--replace", action="store_true")
    s.set_defaults(func=cmd_promote)

    s = sub.add_parser("texture", help="ship albedo + normal + ORM derived from an approved texture master")
    s.add_argument("asset")
    s.add_argument("--to", required=True, help="destination stem, e.g. game/assets/generated/textures/concrete_a/concrete_a")
    s.add_argument("--size", type=int, default=2048, choices=(512, 1024, 2048))
    s.add_argument("--mono", action="store_true", help="luminance-only albedo for sealed surfaces")
    s.add_argument("--metallic", type=float, default=0.0)
    s.add_argument("--replace", action="store_true")
    s.set_defaults(func=cmd_texture)

    s = sub.add_parser("compose", help="typeset real text onto an approved text-free plate (queued for review)")
    s.add_argument("asset")
    s.add_argument("--layers", type=Path, required=True, help="YAML layer list (text, font, size, color, box, ...)")
    s.add_argument("--font", type=Path, help="default font file for layers that name none")
    s.add_argument("--font-dir", type=Path, action="append", default=[], help="font folder (repeatable); "
                   "game/ui/fonts and $DOT_FONT_DIRS are searched too")
    s.add_argument("--tag", default="ko", help="suffix of the derived asset id, e.g. ko or en")
    s.set_defaults(func=cmd_compose)

    s = sub.add_parser("audit", help="CI gate (same as tools/imagegen/audit.py)")
    s.add_argument("--json", action="store_true")
    s.set_defaults(func=cmd_audit)

    s = sub.add_parser("disclosure", help="markdown list of shipped generated assets for the Steam AI disclosure")
    g = s.add_mutually_exclusive_group()
    g.add_argument("--write", action="store_true", help="write docs/legal/ai-disclosure.md (checked by the audit, R11)")
    g.add_argument("--out", type=Path, help="write to this file instead of printing")
    s.set_defaults(func=cmd_disclosure)
    return ap


def main(argv: Sequence[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    a = build_parser().parse_args(argv)
    logging.basicConfig(level=logging.DEBUG if a.verbose else logging.WARNING if a.quiet else logging.INFO,
                        format="%(levelname)s %(name)s: %(message)s", stream=sys.stderr)
    try:
        paths = RepoPaths.discover(a.root)
        return int(a.func(paths, a))
    except ManifestError as exc:
        for p in exc.problems:
            print(f"FAIL {p}", file=sys.stderr)
        return EXIT_FAIL
    except RefusedError as exc:
        print(f"imagegen: refused: {exc}", file=sys.stderr)
        return EXIT_REFUSED
    except oa.OpenAIError as exc:
        print(f"imagegen: {exc}. Nothing was written for this request.", file=sys.stderr)
        return EXIT_API
    except (ReviewError, PromoteError, TemplateError, StyleError, LayoutError, LookupError, FileNotFoundError,
            ValueError) as exc:
        print(f"imagegen: {exc}", file=sys.stderr)
        return EXIT_FAIL


__all__ = ["main", "build_parser", "USES"]
