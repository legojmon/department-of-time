"""OpenAI Images API adapter (``POST /v1/images/generations`` and ``/v1/images/edits``).

Request shape from the API reference as recorded in ``docs/tech/research/imagegen.md`` sections
1.3-1.4 (verifier claim 3): JSON bodies, ``images`` as data-URL items for edits, base64 output,
no ``seed``. The HTTP call goes through a ``Transport`` callable so tests can exercise the whole
path without a network connection. Nothing in this module runs unless the caller passes
``send=True`` and an API key (see ``pipeline.run_batch``).
"""

from __future__ import annotations

import base64
import hashlib
import json
import mimetypes
import os
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any

KEY_ENV = "OPENAI_API_KEY"
BASE_URL_ENV = "OPENAI_BASE_URL"
ORG_ENV = "OPENAI_ORG_ID"
PROJECT_ENV = "OPENAI_PROJECT_ID"
DEFAULT_BASE_URL = "https://api.openai.com"
TIMEOUT_S = 600.0  # "complex prompts may take up to 2 minutes"; generous margin
DATA_URL_LIMIT = 20_971_520  # maxLength of images[].image_url in the API schema
ENDPOINT_GENERATIONS = "/v1/images/generations"
ENDPOINT_EDITS = "/v1/images/edits"


@dataclass(frozen=True)
class HttpResponse:
    status: int
    headers: Mapping[str, str]
    body: bytes


Transport = Callable[[str, Mapping[str, str], bytes, float], HttpResponse]


class OpenAIError(RuntimeError):
    """The API refused a request. ``code`` is ``error.code`` when present (e.g. moderation_blocked)."""

    def __init__(self, status: int, code: str | None, message: str) -> None:
        self.status, self.code = status, code
        super().__init__(f"OpenAI HTTP {status}" + (f" [{code}]" if code else "") + f": {message}")


def build_request(
    *,
    model: str,
    prompt_text: str,
    params: Mapping[str, Any],
    references: list[Path],
) -> tuple[str, dict[str, Any]]:
    """Endpoint and exact JSON body. Text only -> generations; with reference images -> edits."""
    body: dict[str, Any] = {"model": model, "prompt": prompt_text}
    for key in ("n", "size", "quality", "background", "output_format", "complexity"):
        if key in params:
            body[key] = params[key]
    body["moderation"] = "auto"
    if not references:
        return ENDPOINT_GENERATIONS, body
    images = []
    for path in references:
        mime = mimetypes.guess_type(path.name)[0] or "image/png"
        url = f"data:{mime};base64," + base64.b64encode(path.read_bytes()).decode("ascii")
        if len(url) > DATA_URL_LIMIT:
            raise ValueError(f"{path}: reference is too large for a data URL ({len(url):,} > {DATA_URL_LIMIT:,})")
        images.append({"image_url": url})
    body["images"] = images
    return ENDPOINT_EDITS, body


def display_body(body: Mapping[str, Any]) -> dict[str, Any]:
    """The body as it will be sent, with reference data URLs summarised (they can be megabytes)."""
    shown = dict(body)
    if "images" in shown:
        shown["images"] = [
            {"image_url": f"<data URL, {len(i['image_url']):,} chars, sha256 "
                          f"{hashlib.sha256(i['image_url'].encode()).hexdigest()[:16]}...>"}
            for i in shown["images"]
        ]
    return shown


def requests_transport(url: str, headers: Mapping[str, str], body: bytes, timeout: float) -> HttpResponse:
    """Real HTTP transport. ``requests`` is imported here so offline commands never need it."""
    import requests

    try:
        resp = requests.post(url, data=body, headers=dict(headers), timeout=timeout)
    except requests.Timeout as exc:  # the server may still finish (and bill) the request
        raise OpenAIError(0, "timeout", f"no answer within {timeout:.0f} s ({exc}); the request may still have "
                          "been processed and billed: check the usage page before sending it again") from exc
    except requests.RequestException as exc:  # connection or TLS failure before an answer
        raise OpenAIError(0, "network_error", f"{type(exc).__name__}: {exc}") from exc
    return HttpResponse(resp.status_code, dict(resp.headers), resp.content)


def base_url() -> str:
    """API base URL: ``$OPENAI_BASE_URL`` (for a proxy) or the public endpoint. The key is sent there."""
    return os.environ.get(BASE_URL_ENV, "").strip().rstrip("/") or DEFAULT_BASE_URL


def api_key_from_env() -> str | None:
    key = os.environ.get(KEY_ENV, "").strip()
    return key or None


def send(
    endpoint: str,
    body: Mapping[str, Any],
    *,
    api_key: str,
    transport: Transport,
    timeout: float = TIMEOUT_S,
) -> tuple[dict[str, Any], Mapping[str, str]]:
    """POST one request. Returns ``(response_json, headers)`` or raises ``OpenAIError``. No retries."""
    if not api_key:
        raise OpenAIError(0, "no_api_key", f"{KEY_ENV} is not set")
    base = base_url()
    headers = {"Authorization": f"Bearer {api_key}", "Content-Type": "application/json"}
    if os.environ.get(ORG_ENV):
        headers["OpenAI-Organization"] = os.environ[ORG_ENV]
    if os.environ.get(PROJECT_ENV):
        headers["OpenAI-Project"] = os.environ[PROJECT_ENV]
    resp = transport(base + endpoint, headers, json.dumps(body).encode("utf-8"), timeout)
    try:
        payload = json.loads(resp.body.decode("utf-8") or "{}")
    except (UnicodeDecodeError, json.JSONDecodeError):
        payload = {}
    if resp.status != 200:
        err = payload.get("error") if isinstance(payload, dict) else None
        code = err.get("code") if isinstance(err, dict) else None
        message = err.get("message") if isinstance(err, dict) else resp.body[:600].decode("utf-8", "replace")
        raise OpenAIError(resp.status, code, str(message))
    if not isinstance(payload, dict) or not isinstance(payload.get("data"), list) or not payload["data"]:
        raise OpenAIError(resp.status, "bad_response", "response has no image data")
    return payload, resp.headers


def decode_images(payload: Mapping[str, Any]) -> list[bytes]:
    out = []
    for item in payload["data"]:
        if not isinstance(item, dict) or "b64_json" not in item:
            raise OpenAIError(200, "bad_response", "image item without b64_json")
        out.append(base64.b64decode(item["b64_json"]))
    return out
