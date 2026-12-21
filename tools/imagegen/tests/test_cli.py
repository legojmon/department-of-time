"""Command-line surface: --help everywhere, validate, dry run, prompt, record, sheet, disclosure."""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

import pytest
from PIL import Image

from conftest import TOOL_DIR, QueueFn, png_bytes, poster_request, texture_request, write_manifest
from dot_imagegen import cli
from dot_imagegen.paths import RepoPaths
from dot_imagegen.review import approve

SUBCOMMANDS = ["validate", "templates", "run", "prompt", "record", "queue", "review", "human-edit", "sheet",
               "promote", "texture", "compose", "audit", "disclosure"]


@pytest.mark.parametrize("script, args", [
    ("imagegen.py", ["--help"]),
    *[("imagegen.py", [sub, "--help"]) for sub in SUBCOMMANDS],
    ("imagegen.py", ["review", "approve", "--help"]),
    ("post.py", ["--help"]),
    ("post.py", ["compose", "--help"]),
    ("audit.py", ["--help"]),
])
def test_help(script: str, args: list[str]) -> None:
    result = subprocess.run([sys.executable, str(TOOL_DIR / script), *args], capture_output=True, text=True,
                            encoding="utf-8", timeout=60)
    assert result.returncode == 0, result.stderr
    assert "usage:" in result.stdout


def test_validate_real_repository(real_paths: RepoPaths, capsys: pytest.CaptureFixture[str]) -> None:
    assert cli.main(["--root", str(real_paths.root), "validate"]) == 0
    assert "validate: ok (12 templates" in capsys.readouterr().out


def test_validate_reports_problems(repo: RepoPaths, capsys: pytest.CaptureFixture[str]) -> None:
    write_manifest(repo, [texture_request(params={"size": "777x777"})])
    assert cli.main(["--root", str(repo.root), "validate"]) == 1
    assert "FAIL" in capsys.readouterr().out


def test_vertical_slice_dry_run_summary(real_paths: RepoPaths, capsys: pytest.CaptureFixture[str]) -> None:
    assert cli.main(["--root", str(real_paths.root), "run", "vertical_slice", "--summary"]) == 0
    out = capsys.readouterr().out
    assert out.startswith("DRY RUN")
    assert "Total: 27 requests" in out and "[blocked: O3" in out


def test_prompt_prints_the_rendered_text(real_paths: RepoPaths, capsys: pytest.CaptureFixture[str]) -> None:
    assert cli.main(["--root", str(real_paths.root), "prompt", "vertical_slice", "vs030"]) == 0
    captured = capsys.readouterr()
    assert captured.out.startswith("Seamless tileable texture source: fifty-year-old cast-in-place concrete wall")
    assert "2 x 2048x2048" in captured.err


def test_record_review_sheet_disclosure_flow(repo: RepoPaths, queue_api: QueueFn, tmp_path: Path,
                                             capsys: pytest.CaptureFixture[str]) -> None:
    write_manifest(repo, [poster_request(provider="record")], name="ext")
    f = tmp_path / "chat.png"
    f.write_bytes(png_bytes(1024, 1456))
    root = ["--root", str(repo.root)]
    assert cli.main([*root, "record", "ext", "ps001", str(f), "--source", "chatgpt", "--model", "gpt-image-2.6"]) == 0
    assert cli.main([*root, "queue"]) == 0
    assert "1 pending" in capsys.readouterr().out
    assert cli.main([*root, "sheet", "--queue", "--luma"]) == 0
    sheet = repo.sheets_dir / "queue_luma.jpg"
    assert sheet.is_file() and Image.open(sheet).width > 400
    aid = "pst_test-poster__ps001-01"
    assert cli.main([*root, "review", "approve", aid, "--by", "lead", "--all-checks",
                     "--terms-note", "OpenAI Terms of Use: user owns output"]) == 0
    assert cli.main([*root, "promote", aid, "--to", "game/assets/generated/paper/p.png"]) == 1, "R5: no human pass yet"
    assert "no human pass logged (R5)" in capsys.readouterr().err
    assert cli.main([*root, "human-edit", aid, "--by", "lead", "--what", "plate quad with Label3D text"]) == 0
    assert cli.main([*root, "promote", aid, "--to", "game/assets/generated/paper/p.png"]) == 0
    capsys.readouterr()
    assert cli.main([*root, "audit"]) == 1, "R11: the disclosure list is missing"
    assert "docs/legal/ai-disclosure.md: missing" in capsys.readouterr().out
    assert cli.main([*root, "disclosure"]) == 0
    out = capsys.readouterr().out
    assert "Pre-Generated" in out and "`game/assets/generated/paper/p.png`" in out
    assert "plate quad with Label3D text" in out, "the human pass is listed"
    assert cli.main([*root, "disclosure", "--write"]) == 0
    assert repo.disclosure.read_text(encoding="utf-8") + "\n" == out, "--write stores what is printed"
    assert cli.main([*root, "audit"]) == 0


def test_errors_exit_nonzero(repo: RepoPaths, capsys: pytest.CaptureFixture[str]) -> None:
    root = ["--root", str(repo.root)]
    assert cli.main([*root, "review", "approve", "nope__x-01", "--by", "a"]) == 1
    assert cli.main([*root, "run", "missing_manifest"]) == 1
    assert "not found" in capsys.readouterr().err


def test_manifests_outside_art_requests_are_refused(repo: RepoPaths, tmp_path: Path,
                                                    capsys: pytest.CaptureFixture[str]) -> None:
    """Requests of record live in art/requests; a manifest elsewhere would fail only after paying."""
    inside = write_manifest(repo, [texture_request()], name="stray")
    elsewhere = tmp_path / "stray.yaml"
    elsewhere.write_bytes(inside.read_bytes())
    inside.unlink()
    assert cli.main(["--root", str(repo.root), "run", str(elsewhere)]) == 1
    assert "must be a .yaml file directly in art/requests/" in capsys.readouterr().err


@pytest.mark.skipif(shutil.which("git") is None, reason="needs git")
def test_manifest_commit_state_is_detected(repo: RepoPaths) -> None:
    """`run --send` warns when the request of record is not committed (research 5.2)."""
    git = ["git", "-C", str(repo.root), "-c", "user.name=t", "-c", "user.email=t@example.invalid"]
    subprocess.run([*git, "init", "-q"], check=True)
    manifest = write_manifest(repo, [texture_request()], name="committed")
    assert cli._manifest_committed(repo, manifest) is False, "untracked"
    subprocess.run([*git, "add", "art/requests/committed.yaml"], check=True)
    subprocess.run([*git, "commit", "-q", "-m", "request of record"], check=True)
    assert cli._manifest_committed(repo, manifest) is True
    manifest.write_text(manifest.read_text(encoding="utf-8") + "# edited\n", encoding="utf-8")
    assert cli._manifest_committed(repo, manifest) is False, "modified"


def test_texture_command(repo: RepoPaths, queue_api: QueueFn) -> None:
    [img] = queue_api([texture_request(params={"n": 1})])
    approve(repo, img.stem, by="a", all_checks=True)
    assert cli.main(["--root", str(repo.root), "texture", img.stem, "--to",
                     "game/assets/generated/textures/c/c", "--size", "512"]) == 0
    assert cli.main(["--root", str(repo.root), "disclosure", "--write"]) == 0
    assert cli.main(["--root", str(repo.root), "audit"]) == 0
