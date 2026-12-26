"""Use types, their fixed sizes, and the API's size rules.

Sizes come from ``docs/tech/research/imagegen.md`` section 4.4 (all verified against the
documented GPT-Image-2.5/2.6 rules, verifier claim 2). One use was added here: ``badge``
(ID badge plates, CR80 card proportions), because the report's ``sign_plate`` sizes are 3:1
strips. Its sizes obey the same rules and are covered by the tests.
"""

from __future__ import annotations

import re
from collections.abc import Mapping
from dataclasses import dataclass

# Documented limits for custom sizes on gpt-image-2.5 / 2.6 (report section 1.4).
EDGE_MULTIPLE = 16
MAX_EDGE = 3840
MIN_PIXELS = 655_360
MAX_PIXELS = 8_294_400
MAX_ASPECT = 3.0

QUALITIES: tuple[str, ...] = ("low", "medium", "high", "xhigh", "max", "auto")
OUTPUT_FORMATS: tuple[str, ...] = ("png", "webp", "jpeg")
BACKGROUNDS: tuple[str, ...] = ("opaque", "transparent")

MODEL_EXPLORE = "gpt-image-2.6-flare"
MODEL_FINAL = "gpt-image-2.6-sunburst"
MODELS: tuple[str, ...] = (
    "gpt-image-2.6-sunburst",
    "gpt-image-2.6-flare",
    "gpt-image-2.5-sunburst",
    "gpt-image-2.5-flare",
)
RETIRED_MODELS: Mapping[str, str] = {
    "gpt-image-2": "deprecated 2026-11-10, shuts down 2027-02-10",
    "gpt-image-2-2026-04-21": "deprecated 2026-11-10, shuts down 2027-02-10",
    "gpt-image-1.5": "shut down 2026-12-01",
    "gpt-image-1-mini": "shut down 2026-12-01",
    "chatgpt-image-latest": "shut down 2026-12-01",
    "gpt-image-1": "shut down 2026-10-23",
    "dall-e-3": "shut down 2026-05-12",
    "dall-e-2": "shut down 2026-05-12",
}

_SIZE_RE = re.compile(r"^(\d+)x(\d+)$")


class SizeError(ValueError):
    """A size string breaks the API rules."""


def parse_size(size: str) -> tuple[int, int]:
    """Parse ``WIDTHxHEIGHT`` and enforce the four documented rules. Returns ``(width, height)``."""
    match = _SIZE_RE.fullmatch(str(size))
    if not match:
        raise SizeError(f"size must be WIDTHxHEIGHT, got {size!r}")
    w, h = int(match[1]), int(match[2])
    if w % EDGE_MULTIPLE or h % EDGE_MULTIPLE:
        raise SizeError(f"{size}: both edges must be multiples of {EDGE_MULTIPLE}")
    if max(w, h) > MAX_EDGE:
        raise SizeError(f"{size}: no edge may exceed {MAX_EDGE} px")
    if not MIN_PIXELS <= w * h <= MAX_PIXELS:
        raise SizeError(f"{size}: pixel count must be {MIN_PIXELS:,}..{MAX_PIXELS:,}")
    if max(w, h) / min(w, h) > MAX_ASPECT:
        raise SizeError(f"{size}: aspect ratio must be within 1:3..3:1")
    return w, h


@dataclass(frozen=True)
class Tier:
    size: str
    quality: str
    n: int


@dataclass(frozen=True)
class UseSpec:
    """A use type: naming prefix, fixed sizes per tier, background, and whether it may ship."""

    name: str
    prefix: str
    tiers: Mapping[str, Tier]
    background: str
    ships: bool
    import_role: str | None
    out_pattern: str
    note: str = ""

    @property
    def sizes(self) -> frozenset[str]:
        return frozenset(t.size for t in self.tiers.values())

    def default_out_dir(self, subject: str) -> str:
        return self.out_pattern.format(subject=subject)


def _tiers(**kw: tuple[str, str, int]) -> dict[str, Tier]:
    return {k: Tier(*v) for k, v in kw.items()}


USES: Mapping[str, UseSpec] = {
    "concept": UseSpec(
        "concept", "con",
        _tiers(explore=("1536x864", "medium", 4), final=("2560x1440", "high", 2), key=("3840x2160", "xhigh", 1)),
        "opaque", False, None, "art/concept/{subject}", "style frames and sketches; never ships"),
    "poster_plate": UseSpec(
        "poster_plate", "pst",
        _tiers(explore=("1024x1456", "medium", 4), final=("1440x2048", "high", 2)),
        "opaque", True, "plate", "art/source/paper/{subject}", "text-free poster illustration"),
    "paper": UseSpec(
        "paper", "ppr",
        _tiers(explore=("1024x1456", "medium", 4), final=("1440x2048", "high", 2)),
        "opaque", True, "plate", "art/source/paper/{subject}", "blank forms, documents, calendars"),
    "badge": UseSpec(
        "badge", "bdg",
        _tiers(explore=("1024x1632", "medium", 4), final=("1360x2160", "high", 2)),
        "transparent", True, "plate", "art/source/paper/{subject}",
        "blank ID badge carrier; CR80 proportions; added to the report's table"),
    "emblem": UseSpec(
        "emblem", "emb",
        _tiers(explore=("1024x1024", "medium", 4), final=("1024x1024", "high", 2)),
        "transparent", False, None, "art/concept/emblem/{subject}", "exploration only; redrawn as SVG by hand"),
    "sign_plate": UseSpec(
        "sign_plate", "sgn",
        _tiers(explore=("1536x512", "medium", 4), final=("2304x768", "high", 2)),
        "transparent", True, "plate", "art/source/paper/{subject}", "blank sign, door plate or tag"),
    "texture": UseSpec(
        "texture", "tex",
        _tiers(explore=("1024x1024", "medium", 4), final=("2048x2048", "high", 2)),
        "opaque", True, "albedo", "art/source/textures/{subject}", "stochastic surface colour master"),
    "decal": UseSpec(
        "decal", "dcl",
        _tiers(explore=("1024x1024", "medium", 4), final=("1024x1024", "high", 2), tall=("1024x2048", "high", 2)),
        "transparent", True, "decal", "art/source/decals/{subject}", "grime, leaks, stains with real alpha"),
    "matte": UseSpec(
        "matte", "mat",
        _tiers(explore=("1536x512", "medium", 4), final=("3840x1280", "xhigh", 2), equirect=("3840x1920", "xhigh", 1)),
        "opaque", True, "matte", "art/source/matte/{subject}", "surface city backdrop cards"),
    "ui_icon": UseSpec(
        "ui_icon", "ico",
        _tiers(explore=("1024x1024", "medium", 4), final=("1024x1024", "high", 2)),
        "transparent", False, None, "art/concept/ui/{subject}", "sketch sheet only; icons are redrawn as SVG"),
    "ui_illustration": UseSpec(
        "ui_illustration", "uil",
        _tiers(explore=("1536x1024", "medium", 4), final=("1536x1024", "high", 2)),
        "opaque", True, "ui", "art/source/ui/{subject}", "spot illustration for document screens"),
    "turnaround": UseSpec(
        "turnaround", "ref",
        _tiers(explore=("1536x768", "medium", 4), final=("3072x1536", "high", 2)),
        "opaque", False, None, "art/reference/turnaround/{subject}", "modelling reference; never ships"),
}


def default_model(tier: str, has_references: bool) -> str:
    """Flare to explore, Sunburst for finals and for edits with reference images."""
    return MODEL_EXPLORE if tier == "explore" and not has_references else MODEL_FINAL
