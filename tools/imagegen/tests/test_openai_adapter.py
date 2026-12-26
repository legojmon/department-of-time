"""OpenAI adapter: exact request bodies, dry run by default, refusals, and a faked send.

No test reaches the network: every send goes through ``FakeTransport``.
"""

from __future__ import annotations

import json

import pytest

from conftest import FakeTransport, texture_request, write_manifest
from dot_imagegen import cli
from dot_imagegen import openai_api as oa
from dot_imagegen.manifest import load_batch
from dot_imagegen.paths import RepoPaths
from dot_imagegen.pipeline import RefusedError, plan_batch, run_batch, totals
from dot_imagegen.provenance import read_sidecar, validate
from dot_imagegen.style import Style


def _plans(repo: RepoPaths, style: Style, requests: list[dict], **top):  # type: ignore[no-untyped-def,type-arg]
    return plan_batch(load_batch(write_manifest(repo, requests, **top), repo, style), repo)


def test_generation_body_is_exact(repo: RepoPaths, style: Style) -> None:
    [plan] = _plans(repo, style, [texture_request(tier="final", params={"complexity": "low"})])
    assert plan.endpoint == "/v1/images/generations"
    assert plan.body is not None and plan.request.prompt is not None
    assert plan.body == {
        "model": "gpt-image-2.6-sunburst", "prompt": plan.request.prompt.final_text, "n": 2, "size": "2048x2048",
        "quality": "high", "background": "opaque", "output_format": "png", "complexity": "low", "moderation": "auto",
    }
    assert "seed" not in plan.body
    assert plan.tokens_per_image == 3568 and plan.cost_usd == pytest.approx(0.214)


def test_references_switch_to_the_edits_endpoint(repo: RepoPaths, style: Style) -> None:
    ref = repo.art / "style" / "anchors" / "v1" / "tone.png"
    ref.parent.mkdir(parents=True)
    ref.write_bytes(b"\x89PNG fake")
    [plan] = _plans(repo, style, [texture_request(references=[{"path": "art/style/anchors/v1/tone.png", "role": "tone"}])])
    assert plan.endpoint == "/v1/images/edits"
    assert plan.body["images"][0]["image_url"].startswith("data:image/png;base64,")
    shown = oa.display_body(plan.body)
    assert shown["images"][0]["image_url"].startswith("<data URL,") and "Image 1 is the tone." in shown["prompt"]


def test_dry_run_never_calls_the_transport(repo: RepoPaths, style: Style, monkeypatch: pytest.MonkeyPatch,
                                           capsys: pytest.CaptureFixture[str]) -> None:
    write_manifest(repo, [texture_request()], name="dry")
    called: list[object] = []
    monkeypatch.setattr(oa, "requests_transport", lambda *a: called.append(a))
    monkeypatch.setenv("OPENAI_API_KEY", "sk-test-not-real")
    assert cli.main(["--root", str(repo.root), "run", "dry"]) == 0
    out = capsys.readouterr().out
    assert "DRY RUN" in out and '"model": "gpt-image-2.6-flare"' in out and "POST https://api.openai.com/v1/images/generations" in out
    assert called == []
    assert not repo.review_dir.exists()


def test_send_without_key_refuses_and_sends_nothing(repo: RepoPaths, style: Style) -> None:
    transport = FakeTransport()
    with pytest.raises(RefusedError, match="OPENAI_API_KEY is not set"):
        run_batch(_plans(repo, style, [texture_request()]), repo, api_key=None, transport=transport, assume_yes=True)
    assert transport.calls == []


def test_cli_send_without_key_exits_2(repo: RepoPaths, monkeypatch: pytest.MonkeyPatch) -> None:
    write_manifest(repo, [texture_request()], name="nokey")
    monkeypatch.delenv("OPENAI_API_KEY", raising=False)
    monkeypatch.setattr(oa, "requests_transport", lambda *a: pytest.fail("network must not be touched"))
    assert cli.main(["--root", str(repo.root), "run", "nokey", "--send", "--yes", "--summary"]) == 2


def test_budget_cap_refuses(repo: RepoPaths, style: Style) -> None:
    transport = FakeTransport()
    plans = _plans(repo, style, [texture_request(tier="final")])  # $0.214
    with pytest.raises(RefusedError, match="exceeds the cap"):
        run_batch(plans, repo, api_key="sk-test", transport=transport, assume_yes=True, max_usd=0.10)
    plans = _plans(repo, style, [texture_request(tier="final")], budget_usd=0.2)
    with pytest.raises(RefusedError, match="exceeds the cap"):
        run_batch(plans, repo, api_key="sk-test", transport=transport, assume_yes=True, max_usd=5)
    assert transport.calls == []


def test_budget_cap_counts_prompt_text(repo: RepoPaths, style: Style) -> None:
    [plan] = _plans(repo, style, [texture_request(tier="final")])
    assert plan.cost_usd is not None and plan.prompt_usd is not None and plan.prompt_usd > 0
    transport = FakeTransport()
    with pytest.raises(RefusedError, match=r"image output \+ prompt text\) exceeds the cap"):
        run_batch([plan], repo, api_key="sk-test", transport=transport, assume_yes=True,
                  max_usd=plan.cost_usd + plan.prompt_usd / 2)
    assert transport.calls == []


def test_preflight_refuses_lfs_pointer_and_unreadable_references(repo: RepoPaths, style: Style) -> None:
    """A checkout without LFS content would otherwise upload the pointer text as a 'picture'."""
    anchors = repo.art / "style" / "anchors" / "v1"
    anchors.mkdir(parents=True)
    (anchors / "tone.png").write_text("version https://git-lfs.github.com/spec/v1\noid sha256:" + "a" * 64
                                      + "\nsize 123\n", encoding="utf-8")
    (anchors / "board.png").write_bytes(b"not an image")
    refs = [{"path": "art/style/anchors/v1/tone.png", "role": "tone"},
            {"path": "art/style/anchors/v1/board.png", "role": "materials"}]
    transport = FakeTransport()
    with pytest.raises(RefusedError) as info:
        run_batch(_plans(repo, style, [texture_request(references=refs)]), repo, api_key="sk-test",
                  transport=transport, assume_yes=True)
    assert "is a Git LFS pointer" in str(info.value) and "is not a readable image" in str(info.value)
    assert transport.calls == []


def test_preflight_refuses_manifests_outside_art_requests(repo: RepoPaths, style: Style, tmp_path) -> None:  # type: ignore[no-untyped-def]
    path = write_manifest(repo, [texture_request()])
    moved = tmp_path / "elsewhere" / path.name
    moved.parent.mkdir()
    path.rename(moved)
    plans = plan_batch(load_batch(moved, repo, style), repo)
    transport = FakeTransport()
    with pytest.raises(RefusedError, match="requests of record live in art/requests"):
        run_batch(plans, repo, api_key="sk-test", transport=transport, assume_yes=True)
    assert transport.calls == [] and not repo.review_dir.exists()


def test_valid_references_are_sent_as_data_urls(repo: RepoPaths, style: Style) -> None:
    from conftest import png_bytes

    ref = repo.art / "style" / "anchors" / "v1" / "tone.png"
    ref.parent.mkdir(parents=True)
    ref.write_bytes(png_bytes(64, 64))
    transport = FakeTransport()
    written = run_batch(_plans(repo, style, [texture_request(
        params={"n": 1}, references=[{"path": "art/style/anchors/v1/tone.png", "role": "tonal range"}])]),
        repo, api_key="sk-test", transport=transport, assume_yes=True)
    url, _, body = transport.calls[0]
    assert url.endswith("/v1/images/edits") and body["model"] == "gpt-image-2.6-sunburst"
    assert body["images"][0]["image_url"].startswith("data:image/png;base64,")
    side = read_sidecar(written[0].with_name(written[0].stem + ".prov.json"))
    assert side["references"][0]["path"] == "art/style/anchors/v1/tone.png" and len(side["references"][0]["sha256"]) == 64


def test_unconfirmed_send_refuses(repo: RepoPaths, style: Style) -> None:
    transport = FakeTransport()
    with pytest.raises(RefusedError, match="not confirmed"):
        run_batch(_plans(repo, style, [texture_request()]), repo, api_key="sk-test", transport=transport,
                  confirm=lambda q: False)
    assert transport.calls == []


def test_blocked_requests_are_skipped(repo: RepoPaths, style: Style) -> None:
    plans = _plans(repo, style, [texture_request(blocked_by="O3")])
    assert totals(plans)["images"] == 4 and totals(plans, include_blocked=False)["images"] == 0
    with pytest.raises(RefusedError, match="nothing to send"):
        run_batch(plans, repo, api_key="sk-test", transport=FakeTransport(), assume_yes=True)


def test_fake_send_queues_images_with_valid_sidecars(repo: RepoPaths, style: Style) -> None:
    transport = FakeTransport()
    written = run_batch(_plans(repo, style, [texture_request()]), repo, api_key="sk-test", transport=transport,
                        assume_yes=True)
    assert len(transport.calls) == 1
    url, headers, body = transport.calls[0]
    assert url == "https://api.openai.com/v1/images/generations"
    assert headers["Authorization"] == "Bearer sk-test"
    assert body["size"] == "1024x1024" and body["n"] == 4
    assert [p.name for p in written] == [f"tex_concrete-test__tx001-0{i}.png" for i in range(1, 5)]
    side = read_sidecar(written[0].with_name(written[0].stem + ".prov.json"))
    assert validate(side) == []
    assert side["ai_generated"] is True
    assert side["review"]["status"] == "pending"
    assert side["generator"]["request_id"] == "req_test_123"
    assert side["generator"]["params_verified"] is True
    assert side["generator"]["usage"]["output_tokens"] == 1449 * 4
    assert side["generator"]["cost_usd_est"] == pytest.approx(0.043)
    assert side["source"]["kind"] == "api" and side["license"]["terms_reviewed"] is True
    assert side["prompt"]["final_text"] == body["prompt"]
    assert side["request"]["manifest"] == "art/requests/test_batch.yaml"
    assert "sk-test" not in json.dumps(side), "the key never reaches a file"


def test_api_errors_write_nothing(repo: RepoPaths, style: Style) -> None:
    transport = FakeTransport(status=400, error={"code": "moderation_blocked", "message": "blocked"})
    with pytest.raises(oa.OpenAIError, match="moderation_blocked"):
        run_batch(_plans(repo, style, [texture_request()]), repo, api_key="sk-test", transport=transport,
                  assume_yes=True)
    assert not repo.review_dir.exists() or not any(repo.review_dir.iterdir())


def test_base_url_and_org_headers_from_env(repo: RepoPaths, style: Style, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("OPENAI_BASE_URL", "http://localhost:9/")
    monkeypatch.setenv("OPENAI_PROJECT_ID", "proj_test")
    transport = FakeTransport()
    run_batch(_plans(repo, style, [texture_request()]), repo, api_key="sk-test", transport=transport, assume_yes=True)
    url, headers, _ = transport.calls[0]
    assert url == "http://localhost:9/v1/images/generations" and headers["OpenAI-Project"] == "proj_test"


def test_dry_run_shows_the_effective_base_url(repo: RepoPaths, monkeypatch: pytest.MonkeyPatch,
                                               capsys: pytest.CaptureFixture[str]) -> None:
    write_manifest(repo, [texture_request()], name="proxy")
    monkeypatch.setenv("OPENAI_BASE_URL", "https://proxy.example.test/")
    assert cli.main(["--root", str(repo.root), "run", "proxy"]) == 0
    assert "POST https://proxy.example.test/v1/images/generations" in capsys.readouterr().out


def test_timeouts_warn_that_the_request_may_be_billed(monkeypatch: pytest.MonkeyPatch) -> None:
    import requests

    def slow(*args: object, **kwargs: object) -> None:
        raise requests.ReadTimeout("read timed out")

    monkeypatch.setattr(requests, "post", slow)
    with pytest.raises(oa.OpenAIError, match="may still have been processed and billed"):
        oa.requests_transport("https://api.invalid/v1/images/generations", {}, b"{}", 1.0)


def test_network_errors_become_api_errors(monkeypatch: pytest.MonkeyPatch) -> None:
    import requests

    def boom(*args: object, **kwargs: object) -> None:
        raise requests.ConnectionError("unreachable")

    monkeypatch.setattr(requests, "post", boom)
    with pytest.raises(oa.OpenAIError, match="network_error"):
        oa.requests_transport("https://api.invalid/v1/images/generations", {}, b"{}", 1.0)
