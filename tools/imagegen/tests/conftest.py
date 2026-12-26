"""Shared fixtures. No test touches the network or a paid endpoint: the OpenAI adapter is driven
through a fake transport, and every image is synthetic."""

from __future__ import annotations

import base64
import io
import json
import os
import sys
from collections.abc import Callable, Iterator, Mapping
from pathlib import Path
from typing import Any

import numpy as np
import pytest
import yaml
from PIL import Image

TOOL_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = TOOL_DIR.parents[1]
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

from dot_imagegen.manifest import Batch, load_batch  # noqa: E402
from dot_imagegen.openai_api import HttpResponse  # noqa: E402
from dot_imagegen.paths import RepoPaths  # noqa: E402
from dot_imagegen.pipeline import plan_batch, run_batch  # noqa: E402
from dot_imagegen.style import Style, load_style  # noqa: E402

HANGUL_SAMPLE = "시간 관리국 주머니는 횡령의 시작입니다"


# ------------------------------------------------------------------------------------- basics
@pytest.fixture(scope="session")
def real_paths() -> RepoPaths:
    return RepoPaths(root=REPO_ROOT, tool_dir=TOOL_DIR)


@pytest.fixture(scope="session")
def style(real_paths: RepoPaths) -> Style:
    return load_style(real_paths.style_dir)


@pytest.fixture
def repo(tmp_path: Path) -> RepoPaths:
    """An empty repository tree that uses the real templates and style blocks."""
    (tmp_path / "art" / "requests").mkdir(parents=True)
    (tmp_path / "game" / "assets" / "generated").mkdir(parents=True)
    return RepoPaths(root=tmp_path, tool_dir=TOOL_DIR)


def png_bytes(width: int, height: int, *, alpha: bool = False, seed: int = 0) -> bytes:
    rng = np.random.default_rng(seed)
    arr = rng.integers(40, 216, size=(height, width, 4 if alpha else 3), dtype=np.uint8)
    if alpha:
        arr[..., 3] = 0
        arr[height // 4: 3 * height // 4, width // 4: 3 * width // 4, 3] = 255
    buf = io.BytesIO()
    Image.fromarray(arr).save(buf, format="PNG")
    return buf.getvalue()


def texture_request(rid: str = "tx001", **over: Any) -> dict[str, Any]:
    req = {"id": rid, "use": "texture", "subject": "concrete-test", "template": "T07_tileable_surface",
           "variant": "concrete", "tier": "explore", "ship_intent": "candidate", "slots": {}}
    req.update(over)
    return req


def poster_request(rid: str = "ps001", **over: Any) -> dict[str, Any]:
    req = {"id": rid, "use": "poster_plate", "subject": "test-poster", "template": "T03_poster_plate",
           "tier": "explore", "ship_intent": "candidate",
           "slots": {"subject": "a gloved hand holding a level balance scale", "message": "fairness"}}
    req.update(over)
    return req


def write_manifest(repo: RepoPaths, requests: list[Mapping[str, Any]], name: str = "test_batch",
                   **top: Any) -> Path:
    data = {"schema": "dot.imagegen.batch/1", "batch": name, "title": "test", "owner": "test",
            "requests": list(requests), **top}
    path = repo.requests_dir / f"{name}.yaml"
    path.write_text(yaml.safe_dump(data, sort_keys=False, allow_unicode=True), encoding="utf-8")
    return path


class FakeTransport:
    """Stands in for HTTP. Records calls; answers with synthetic images of the requested size."""

    def __init__(self, status: int = 200, error: Mapping[str, Any] | None = None, alpha: bool = False) -> None:
        self.calls: list[tuple[str, dict[str, str], dict[str, Any]]] = []
        self.status, self.error, self.alpha = status, error, alpha

    def __call__(self, url: str, headers: Mapping[str, str], body: bytes, timeout: float) -> HttpResponse:
        payload = json.loads(body)
        self.calls.append((url, dict(headers), payload))
        if self.status != 200:
            return HttpResponse(self.status, {}, json.dumps({"error": self.error or {}}).encode())
        w, h = (int(v) for v in payload["size"].split("x"))
        data = [{"b64_json": base64.b64encode(png_bytes(w, h, alpha=self.alpha, seed=i)).decode()}
                for i in range(payload["n"])]
        usage = {"input_tokens": 900, "output_tokens": 1449 * payload["n"], "total_tokens": 900 + 1449 * payload["n"]}
        return HttpResponse(200, {"x-request-id": "req_test_123"},
                            json.dumps({"created": 0, "data": data, "usage": usage, "model": payload["model"]}).encode())


@pytest.fixture
def fake_transport() -> FakeTransport:
    return FakeTransport()


QueueFn = Callable[..., list[Path]]


@pytest.fixture
def queue_api(repo: RepoPaths, style: Style) -> QueueFn:
    """Generate synthetic 'API' images for requests through the real pipeline and a fake transport."""

    def _queue(requests: list[Mapping[str, Any]], name: str = "test_batch", alpha: bool = False) -> list[Path]:
        path = write_manifest(repo, requests, name)
        batch: Batch = load_batch(path, repo, style)
        return run_batch(plan_batch(batch, repo), repo, api_key="sk-test-not-real",
                         transport=FakeTransport(alpha=alpha), assume_yes=True)

    return _queue


# ---------------------------------------------------------------------------------- fonts
def _font_candidates() -> Iterator[Path]:
    env = os.environ.get("DOT_TEST_HANGUL_FONT")
    if env:
        yield Path(env)
    project_fonts = REPO_ROOT / "game" / "ui" / "fonts"
    if project_fonts.is_dir():
        yield from sorted(project_fonts.rglob("*.ttf"))
        yield from sorted(project_fonts.rglob("*.otf"))
    local = os.environ.get("LOCALAPPDATA")
    if local:  # per-user fonts on Windows (Pretendard and Noto are OFL)
        yield from sorted((Path(local) / "Microsoft" / "Windows" / "Fonts").glob("Pretendard*.ttf"))
    windir = os.environ.get("WINDIR")
    if windir:
        for name in ("NotoSansKR-VF.ttf", "NotoSerifKR-VF.ttf", "malgun.ttf"):
            yield Path(windir) / "Fonts" / name
    yield Path("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc")
    yield Path("/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc")
    yield Path("/usr/share/fonts/truetype/nanum/NanumGothic.ttf")
    yield Path("/System/Library/Fonts/AppleSDGothicNeo.ttc")


@pytest.fixture(scope="session")
def hangul_font() -> Path:
    """A real font file with Hangul. Set DOT_REQUIRE_HANGUL_FONT=1 (CI) to fail instead of skipping."""
    import post
    from PIL import ImageFont

    for path in _font_candidates():
        if not path.is_file():
            continue
        try:
            font = ImageFont.truetype(str(path), 40)
        except OSError:
            continue
        if not post.missing_glyphs(font, HANGUL_SAMPLE):
            return path
    message = "no font with Hangul found; set DOT_TEST_HANGUL_FONT to an OFL font such as Pretendard or Noto Sans KR"
    if os.environ.get("DOT_REQUIRE_HANGUL_FONT") == "1":
        pytest.fail(message)
    pytest.skip(message)


@pytest.fixture(scope="session")
def latin_only_font() -> Path:
    windir = os.environ.get("WINDIR")
    candidates = [Path(windir) / "Fonts" / "arial.ttf"] if windir else []
    candidates += [Path("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"),
                   Path("/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"),
                   Path("/System/Library/Fonts/Supplemental/Arial.ttf")]
    for path in candidates:
        if path.is_file():
            return path
    pytest.skip("no Latin-only system font found")
