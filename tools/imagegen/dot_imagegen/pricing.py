"""Cost estimates with OpenAI's own calculator formula.

Corrected formula from ``docs/tech/research/imagegen.md`` section 1.5 and appendix A (verifier
claim 4, local check L9). The arithmetic deliberately mirrors the calculator script, including
its floating-point division, so results match it exactly.

The figure covers image output tokens only. Prompt text and reference images are billed on top;
``prompt_usd`` gives a rough text estimate. The real number is ``usage`` in each API response,
which the provenance sidecar stores.
"""

from __future__ import annotations

import math

from .uses import parse_size

TOKEN_BASE: dict[str, int] = {"low": 16, "medium": 24, "high": 48, "auto": 48, "xhigh": 64, "max": 96}
TOKEN_MULT_26: dict[str, float] = {"low": 4.2, "medium": 3.3}
USD_PER_MTOK_IMAGE_OUT = 30.0
USD_PER_MTOK_IMAGE_IN = 8.0
USD_PER_MTOK_TEXT_IN = 5.0
CHARS_PER_TEXT_TOKEN = 4.0  # rough English average; only used for the prompt-text estimate


def output_tokens(size: str, quality: str, model: str = "gpt-image-2.6-sunburst") -> int:
    """Image output tokens for one image (port of the calculator in OpenAI's image generation guide)."""
    if quality not in TOKEN_BASE:
        raise ValueError(f"unknown quality {quality!r}")
    w, h = parse_size(size)
    base = TOKEN_BASE[quality]
    s = base / (max(w, h) / min(w, h))  # token-grid length of the short edge
    c = math.floor(s)
    short = c + c % 2 if s - c == 0.5 else math.floor(s + 0.5)  # round half to even
    tokens = math.ceil(base * short * (2_000_000 + w * h) / 4_000_000)
    if "2.6" in model:
        tokens = math.ceil(tokens * TOKEN_MULT_26.get(quality, 1))
    return tokens


def estimate_usd(size: str, quality: str, n: int = 1, model: str = "gpt-image-2.6-sunburst") -> float:
    """Image output cost of ``n`` images, rounded to a tenth of a cent."""
    return round(output_tokens(size, quality, model) * n * USD_PER_MTOK_IMAGE_OUT / 1e6, 3)


def prompt_usd(prompt_chars: int) -> float:
    """Rough text-input cost of one prompt (sent once per request, whatever ``n`` is)."""
    return round(math.ceil(prompt_chars / CHARS_PER_TEXT_TOKEN) * USD_PER_MTOK_TEXT_IN / 1e6, 4)
