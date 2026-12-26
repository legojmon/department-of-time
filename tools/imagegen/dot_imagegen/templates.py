"""Prompt templates: loading, linting and rendering.

A template is a YAML file in ``tools/imagegen/templates/`` with slots (the only free text),
a prompt body, negative constraints, and the style blocks it needs. Prompt assembly follows
``docs/tech/research/imagegen.md`` section 4.3:

    <template body with slots filled>
    <style block, look family only>
    <named blocks: template's, then the request's>
    Reference images: Image 1 is the <role>. ...
    Constraints: <template negatives> <style always>
"""

from __future__ import annotations

import hashlib
import re
from collections.abc import Mapping, Sequence
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

import yaml

from .style import Style
from .uses import USES

FAMILIES: tuple[str, ...] = ("look", "asset", "sketch", "reference")
PROMPT_MAX_CHARS = 32_000
PLACEHOLDER = re.compile(r"\{([a-z_][a-z0-9_]*)\}")
# Hangul jamo, compatibility jamo and syllables. A word the model can read is a word it may draw.
HANGUL = re.compile("[\u1100-\u11ff\u3130-\u318f\uac00-\ud7a3]")
_TEMPLATE_ID = re.compile(r"^T\d{2}_[a-z0-9_]+$")


class TemplateError(ValueError):
    """A template is malformed or a request does not fit it."""


@dataclass(frozen=True)
class SlotSpec:
    name: str
    desc: str
    default: str | None = None

    @property
    def required(self) -> bool:
        return self.default is None


@dataclass(frozen=True)
class Template:
    id: str
    version: int
    use: str
    family: str
    summary: str
    style_block: bool
    blocks: tuple[str, ...]
    slots: Mapping[str, SlotSpec]
    variants: Mapping[str, Mapping[str, str]]
    prompt: str
    negative: tuple[str, ...]
    notes: str
    path: Path
    sha256: str


@dataclass
class PromptRecord:
    """Everything needed to reproduce the prompt text; stored in each provenance sidecar."""

    template: str
    template_version: int
    template_sha256: str
    variant: str | None
    style_version: int
    style_block_used: bool
    style_block_sha256: str | None
    blocks: list[str]
    slots: dict[str, str]
    references: list[dict[str, str]] = field(default_factory=list)
    final_text: str = ""

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


def _as_text(value: Any, where: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise TemplateError(f"{where} must be a non-empty string")
    return " ".join(value.split())


def load_template(templates_dir: Path, template_id: str) -> Template:
    path = templates_dir / f"{template_id}.yaml"
    if not path.is_file():
        raise TemplateError(f"unknown template {template_id!r} (no {path.name} in {templates_dir})")
    raw = path.read_bytes()
    data = yaml.safe_load(raw.decode("utf-8"))
    if not isinstance(data, dict):
        raise TemplateError(f"{path.name}: not a mapping")
    if data.get("id") != template_id:
        raise TemplateError(f"{path.name}: id {data.get('id')!r} does not match the file name")
    try:
        slots = {}
        for name, spec in (data.get("slots") or {}).items():
            default = None if spec.get("default") is None else _as_text(spec["default"], f"{template_id}.slots.{name}.default")
            # A slot without a default is required and must say what it wants; a slot with one may omit `desc`.
            desc = _as_text(spec.get("desc"), f"{template_id}.slots.{name}.desc") if default is None or spec.get("desc") \
                else "optional"
            slots[name] = SlotSpec(name=name, desc=desc, default=default)
        variants = {
            str(vname): {str(k): _as_text(v, f"{template_id}.variants.{vname}.{k}") for k, v in (vslots or {}).items()}
            for vname, vslots in (data.get("variants") or {}).items()
        }
        template = Template(
            id=template_id,
            version=int(data.get("version", 0)),
            use=str(data.get("use")),
            family=str(data.get("family")),
            summary=_as_text(data.get("summary"), f"{template_id}.summary"),
            style_block=bool(data.get("style_block", False)),
            blocks=tuple(data.get("blocks") or ()),
            slots=slots,
            variants=variants,
            prompt=str(data.get("prompt") or "").strip(),
            negative=tuple(_as_text(n, f"{template_id}.negative") for n in (data.get("negative") or ())),
            notes=" ".join(str(data.get("notes") or "").split()),
            path=path,
            sha256=hashlib.sha256(raw).hexdigest(),
        )
    except (AttributeError, TypeError) as exc:
        raise TemplateError(f"{path.name}: malformed ({exc})") from exc
    return template


def template_ids(templates_dir: Path) -> list[str]:
    return sorted(p.stem for p in templates_dir.glob("T*.yaml"))


def lint(template: Template, style: Style) -> list[str]:
    """Problems with a template file, or an empty list."""
    problems: list[str] = []
    tid = template.id
    if not _TEMPLATE_ID.match(tid):
        problems.append(f"{tid}: id must look like T01_snake_case")
    if template.version < 1:
        problems.append(f"{tid}: version must be a positive integer")
    if template.use not in USES:
        problems.append(f"{tid}: unknown use {template.use!r}")
    if template.family not in FAMILIES:
        problems.append(f"{tid}: family must be one of {FAMILIES}")
    if template.style_block and template.family != "look":
        problems.append(f"{tid}: only look-family templates attach the style-bible block")
    for block in template.blocks:
        if block not in style.blocks:
            problems.append(f"{tid}: unknown style block {block!r}")
    used = set(PLACEHOLDER.findall(template.prompt))
    declared = set(template.slots)
    if used - declared:
        problems.append(f"{tid}: prompt uses undeclared slots {sorted(used - declared)}")
    if declared - used:
        problems.append(f"{tid}: slots never used in the prompt {sorted(declared - used)}")
    if not template.prompt:
        problems.append(f"{tid}: empty prompt")
    if not template.negative:
        problems.append(f"{tid}: needs at least one negative constraint")
    for vname, vslots in template.variants.items():
        unknown = set(vslots) - declared
        if unknown:
            problems.append(f"{tid}: variant {vname!r} sets undeclared slots {sorted(unknown)}")
    for text in [template.prompt, *template.negative, *(s.default or "" for s in template.slots.values())]:
        if HANGUL.search(text):
            problems.append(f"{tid}: Hangul in template text; keep prompts in English")
            break
    return problems


def resolve_slots(template: Template, given: Mapping[str, Any], variant: str | None) -> dict[str, str]:
    """Merge defaults, the variant preset and the request's slots, and check them."""
    if variant is not None and variant not in template.variants:
        raise TemplateError(
            f"{template.id}: unknown variant {variant!r}; choose one of {sorted(template.variants) or 'none'}"
        )
    unknown = set(given) - set(template.slots)
    if unknown:
        raise TemplateError(f"{template.id}: unknown slots {sorted(unknown)}")
    preset = template.variants.get(variant, {}) if variant else {}
    values: dict[str, str] = {}
    for name, spec in template.slots.items():
        if name in given:
            values[name] = _as_text(given[name], f"slot {name!r}")
        elif name in preset:
            values[name] = preset[name]
        elif spec.default is not None:
            values[name] = spec.default
        else:
            raise TemplateError(f"{template.id}: missing required slot {name!r} ({spec.desc})")
        if HANGUL.search(values[name]):
            raise TemplateError(
                f"{template.id}: slot {name!r} contains Hangul; describe things in English "
                "(a word the model can read is a word it may try to draw)"
            )
    return values


def render(
    template: Template,
    style: Style,
    slots: Mapping[str, Any],
    *,
    variant: str | None = None,
    extra_blocks: Sequence[str] = (),
    references: Sequence[Mapping[str, str]] = (),
) -> PromptRecord:
    values = resolve_slots(template, slots, variant)
    blocks = list(dict.fromkeys([*template.blocks, *extra_blocks]))
    for block in blocks:
        if block not in style.blocks:
            raise TemplateError(f"unknown style block {block!r}")
    body = PLACEHOLDER.sub(lambda m: values[m[1]], template.prompt)
    body = "\n".join(line.rstrip() for line in body.splitlines()).strip()
    parts = [body]
    if template.style_block:
        parts.append(style.style_block)
    parts += [style.blocks[b] for b in blocks]
    if references:
        parts.append(
            "Reference images: " + " ".join(f"Image {i} is the {r['role']}." for i, r in enumerate(references, 1))
        )
    parts.append("Constraints: " + " ".join([*template.negative, *style.always]))
    text = "\n\n".join(parts)
    if len(text) > PROMPT_MAX_CHARS:
        raise TemplateError(f"{template.id}: prompt is {len(text):,} characters; the API limit is {PROMPT_MAX_CHARS:,}")
    return PromptRecord(
        template=template.id,
        template_version=template.version,
        template_sha256=template.sha256,
        variant=variant,
        style_version=style.version,
        style_block_used=template.style_block,
        style_block_sha256=style.style_block_sha256 if template.style_block else None,
        blocks=blocks,
        slots=values,
        references=[{"path": r["path"], "role": r["role"]} for r in references],
        final_text=text,
    )
