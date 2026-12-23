"""Loading and validation of the human-authored asset manifest (tools/assets/manifest.yaml).

The manifest says *what* we want ("the Poly Haven desk at 2k, albedo at 1K"); the lock file pins the exact bytes.
Validation is strict: an unknown key, kind, source, role, step or licence is an error, so a typo cannot silently
drop a processing step.
"""

from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import yaml

SCHEMA_VERSION = 1

KINDS: dict[str, str] = {"material": "materials", "model": "models", "hdri": "hdri", "character": "characters"}
SOURCES = ("polyhaven", "ambientcg", "url")
LICENSE_ALLOW = ("CC0-1.0",)

# Texture roles understood by the sidecar writer (see sidecars.ROLE_PRESET).
TEXTURE_ROLES = ("albedo", "normal", "orm", "roughness", "ao", "metallic", "emission", "opacity", "hdri")
# Non-texture roles for files that are copied or consumed by a step.
OTHER_ROLES = ("scene", "buffer", "archive", "addon", "pack")
ROLES = TEXTURE_ROLES + OTHER_ROLES

# Maximum edge length in pixels per texture role, by policy. Sources are never upscaled.
TEXTURE_POLICIES: dict[str, dict[str, int]] = {
    # World materials and set dressing: hue is discarded by the monochrome shader, detail comes from normal/ORM.
    "world": {"albedo": 1024, "emission": 1024, "normal": 2048, "orm": 2048, "roughness": 2048, "ao": 2048,
              "metallic": 2048, "opacity": 2048, "hdri": 2048},
    # Registered (coloured, time-bearing) props: their hue is on screen and inspected up close.
    "registered": {"albedo": 2048, "emission": 2048, "normal": 2048, "orm": 2048, "roughness": 2048, "ao": 2048,
                   "metallic": 2048, "opacity": 2048, "hdri": 2048},
    # Small props (under ~0.5 m): 1K across the board.
    "small": {"albedo": 1024, "emission": 1024, "normal": 1024, "orm": 1024, "roughness": 1024, "ao": 1024,
              "metallic": 1024, "opacity": 1024, "hdri": 1024},
}

# Processing steps allowed per kind. The pipeline runs them in this order.
STEPS: dict[str, tuple[str, ...]] = {
    "material": ("extract_zip", "pack_orm", "resize", "sidecars", "material_tres"),
    "model": ("resize", "gltf_patch", "sidecars", "scene_sidecar"),
    "hdri": ("clean_header", "sidecars"),
    "character": ("build_character", "resize", "gltf_patch", "sidecars", "scene_sidecar"),
}

# Scene import parameters a manifest may set (Godot 4.8 scene importer option names, see sidecars.py).
SCENE_IMPORT_KEYS = ("light_baking", "lightmap_texel_size", "generate_lods", "create_shadow_meshes",
                     "ensure_tangents", "import_animation", "animation_fps", "loop_animations")

ID_RE = re.compile(r"^[a-z][a-z0-9_]{1,63}$")
ENTRY_KEYS = {"id", "source", "api_id", "kind", "title", "use", "authors", "page", "urls", "license", "variant",
              "files", "target", "process", "texture_policy", "registered", "import", "params", "notes"}


class ManifestError(ValueError):
    """Raised when the manifest is invalid; `errors` lists every problem found."""

    def __init__(self, errors: list[str]) -> None:
        super().__init__("invalid manifest:\n  " + "\n  ".join(errors))
        self.errors = errors


@dataclass(frozen=True)
class FileRule:
    """Selects upstream files and assigns them a role.

    `select` is source-specific: a Poly Haven map name (`Diffuse`, `nor_gl`, `arm`) for textures, an fnmatch
    pattern on the file name for models (`*_diff_*`), a map suffix for ambientCG zips (`Color`, `NormalGL`),
    or a file name for direct URLs.
    """

    select: str
    role: str


@dataclass(frozen=True)
class UrlSpec:
    """A direct download for `source: url` entries."""

    url: str
    path: str
    sha256: str | None = None
    size: int | None = None
    role: str = "archive"


@dataclass(frozen=True)
class AssetEntry:
    id: str
    source: str
    kind: str
    target: str
    license: str
    process: tuple[str, ...]
    texture_policy: str
    registered: bool = False
    api_id: str | None = None
    title: str | None = None
    use: str = ""
    authors: tuple[str, ...] = ()
    page: str | None = None
    urls: tuple[UrlSpec, ...] = ()
    variant: dict[str, Any] = field(default_factory=dict)
    files: tuple[FileRule, ...] = ()
    scene_import: dict[str, Any] = field(default_factory=dict)
    params: dict[str, Any] = field(default_factory=dict)
    notes: str = ""

    @property
    def max_sizes(self) -> dict[str, int]:
        return TEXTURE_POLICIES[self.texture_policy]

    def fetch_digest(self) -> str:
        """Digest of the fields that decide which upstream bytes are fetched; stored in the lock to detect drift."""
        payload = {
            "source": self.source,
            "api_id": self.api_id,
            "variant": self.variant,
            "files": [[r.select, r.role] for r in self.files],
            "urls": [[u.url, u.path, u.sha256] for u in self.urls],
        }
        blob = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode()
        return hashlib.sha256(blob).hexdigest()

    def process_digest(self) -> str:
        """Digest of everything that influences processing output (used by stamps)."""
        payload = {
            "fetch": self.fetch_digest(),
            "kind": self.kind,
            "target": self.target,
            "process": list(self.process),
            "texture_policy": self.texture_policy,
            "registered": self.registered,
            "import": self.scene_import,
            "params": self.params,
        }
        blob = json.dumps(payload, sort_keys=True, separators=(",", ":"), default=str).encode()
        return hashlib.sha256(blob).hexdigest()


@dataclass(frozen=True)
class Manifest:
    schema: int
    assets: tuple[AssetEntry, ...]
    path: Path | None = None

    def by_id(self) -> dict[str, AssetEntry]:
        return {a.id: a for a in self.assets}

    def select(self, patterns: list[str] | None) -> list[AssetEntry]:
        """Return entries whose id matches any fnmatch pattern (all entries when `patterns` is empty)."""
        from fnmatch import fnmatchcase

        if not patterns:
            return list(self.assets)
        chosen = [a for a in self.assets if any(fnmatchcase(a.id, p) for p in patterns)]
        if not chosen:
            raise ManifestError([f"no asset id matches {patterns}"])
        return chosen


def _validate_entry(raw: Any, index: int, defaults: dict[str, Any], errors: list[str]) -> AssetEntry | None:
    where = f"assets[{index}]"
    if not isinstance(raw, dict):
        errors.append(f"{where}: must be a mapping")
        return None
    asset_id = raw.get("id")
    if isinstance(asset_id, str):
        where = f"assets[{index}] ({asset_id})"
    unknown = set(raw) - ENTRY_KEYS
    if unknown:
        errors.append(f"{where}: unknown keys {sorted(unknown)}")
    start = len(errors)

    if not isinstance(asset_id, str) or not ID_RE.match(asset_id):
        errors.append(f"{where}: id must match {ID_RE.pattern}")
    source = raw.get("source")
    if source not in SOURCES:
        errors.append(f"{where}: source must be one of {SOURCES}, got {source!r}")
    kind = raw.get("kind")
    if kind not in KINDS:
        errors.append(f"{where}: kind must be one of {tuple(KINDS)}, got {kind!r}")
    api_id = raw.get("api_id")
    if source in ("polyhaven", "ambientcg") and not (isinstance(api_id, str) and api_id):
        errors.append(f"{where}: api_id is required for source {source}")
    license_id = raw.get("license", defaults.get("license", "CC0-1.0"))
    if license_id not in LICENSE_ALLOW:
        errors.append(f"{where}: license {license_id!r} is not in the allow-list {LICENSE_ALLOW}")

    variant = raw.get("variant", {}) or {}
    if not isinstance(variant, dict):
        errors.append(f"{where}: variant must be a mapping")
        variant = {}
    if source == "polyhaven":
        if not isinstance(variant.get("resolution"), str) or not re.match(r"^\d+k$", variant.get("resolution", "")):
            errors.append(f"{where}: polyhaven variant.resolution must look like '2k'")
        if variant.get("format") not in ("jpg", "png", "gltf", "hdr", "exr"):
            errors.append(f"{where}: polyhaven variant.format must be jpg|png|gltf|hdr|exr")
    if source == "ambientcg" and not re.match(r"^\d+K-(JPG|PNG)$|^\d+K$|^(LQ|SQ|HQ)-\d+K-(JPG|PNG)$",
                                              str(variant.get("attribute", ""))):
        errors.append(f"{where}: ambientcg variant.attribute must look like '2K-JPG'")

    files: list[FileRule] = []
    for j, rule in enumerate(raw.get("files", []) or []):
        if not isinstance(rule, dict) or set(rule) != {"select", "role"}:
            errors.append(f"{where}: files[{j}] must have exactly 'select' and 'role'")
            continue
        if rule["role"] not in ROLES:
            errors.append(f"{where}: files[{j}].role {rule['role']!r} is not one of {ROLES}")
        files.append(FileRule(str(rule["select"]), str(rule["role"])))
    if source in ("polyhaven", "ambientcg") and kind in ("material", "model") and not files:
        errors.append(f"{where}: files (role per file) is required for {source} {kind}s")

    urls: list[UrlSpec] = []
    raw_urls = raw.get("urls", []) or []
    for j, u in enumerate(raw_urls):
        if not isinstance(u, dict) or not isinstance(u.get("url"), str) or not isinstance(u.get("path"), str):
            errors.append(f"{where}: urls[{j}] needs 'url' and 'path'")
            continue
        if not u["url"].startswith("https://"):
            errors.append(f"{where}: urls[{j}].url must be https")
        sha = u.get("sha256")
        if sha is not None and not re.match(r"^[0-9a-f]{64}$", str(sha)):
            errors.append(f"{where}: urls[{j}].sha256 must be 64 lowercase hex digits")
        role = u.get("role", "archive")
        if role not in ROLES:
            errors.append(f"{where}: urls[{j}].role {role!r} is not one of {ROLES}")
        if Path(u["path"]).is_absolute() or ".." in Path(u["path"]).parts:
            errors.append(f"{where}: urls[{j}].path must be relative without '..'")
        urls.append(UrlSpec(u["url"], u["path"], sha, u.get("size"), role))
    if source == "url" and not urls:
        errors.append(f"{where}: source url needs a non-empty urls list")
    if source != "url" and raw_urls:
        errors.append(f"{where}: urls is only valid for source url")

    process = raw.get("process", []) or []
    if not isinstance(process, list):
        errors.append(f"{where}: process must be a list")
        process = []
    allowed = STEPS.get(kind or "", ())
    for step in process:
        if step not in allowed:
            errors.append(f"{where}: step {step!r} is not allowed for kind {kind} (allowed: {allowed})")
    if len(set(process)) != len(process):
        errors.append(f"{where}: process lists a step twice")
    if source == "ambientcg" and kind == "material" and "extract_zip" not in process:
        errors.append(f"{where}: ambientCG materials need the extract_zip step")

    policy = raw.get("texture_policy", "registered" if raw.get("registered") else defaults.get("texture_policy", "world"))
    if policy not in TEXTURE_POLICIES:
        errors.append(f"{where}: texture_policy must be one of {tuple(TEXTURE_POLICIES)}")
    registered = bool(raw.get("registered", False))
    if registered and policy == "world":
        errors.append(f"{where}: registered assets cannot use the world texture policy")

    scene_import = raw.get("import", {}) or {}
    if not isinstance(scene_import, dict) or set(scene_import) - set(SCENE_IMPORT_KEYS):
        errors.append(f"{where}: import keys must be among {SCENE_IMPORT_KEYS}")
        scene_import = {}
    if "light_baking" in scene_import and scene_import["light_baking"] not in (
            "disabled", "static", "static_lightmaps", "dynamic"):
        errors.append(f"{where}: import.light_baking must be disabled|static|static_lightmaps|dynamic")

    target = raw.get("target") or (f"{KINDS[kind]}/{asset_id}" if kind in KINDS and isinstance(asset_id, str) else "")
    target_path = Path(str(target))
    if target_path.is_absolute() or ".." in target_path.parts or not target_path.parts:
        errors.append(f"{where}: target must be a relative path under game/assets")
    elif kind in KINDS and target_path.parts[0] != KINDS[kind]:
        errors.append(f"{where}: target must start with {KINDS[kind]}/ for kind {kind}")

    authors = raw.get("authors", []) or []
    if source == "url" and not authors:
        errors.append(f"{where}: source url entries must name their authors")

    params = raw.get("params", {}) or {}
    if not isinstance(params, dict):
        errors.append(f"{where}: params must be a mapping")
        params = {}

    if len(errors) > start:
        return None
    return AssetEntry(
        id=str(asset_id),
        source=str(source),
        kind=str(kind),
        target=target_path.as_posix(),
        license=license_id,
        process=tuple(process),
        texture_policy=policy,
        registered=registered,
        api_id=api_id,
        title=raw.get("title"),
        use=str(raw.get("use", "")),
        authors=tuple(str(a) for a in authors),
        page=raw.get("page"),
        urls=tuple(urls),
        variant=dict(variant),
        files=tuple(files),
        scene_import=dict(scene_import),
        params=dict(params),
        notes=str(raw.get("notes", "")),
    )


def parse_manifest(data: Any, path: Path | None = None) -> Manifest:
    """Validate parsed YAML data and return a Manifest, or raise ManifestError listing every problem."""
    errors: list[str] = []
    if not isinstance(data, dict):
        raise ManifestError(["top level must be a mapping"])
    if data.get("schema") != SCHEMA_VERSION:
        errors.append(f"schema must be {SCHEMA_VERSION}")
    unknown = {k for k in data if not str(k).startswith("x-")} - {"schema", "defaults", "assets"}
    if unknown:
        errors.append(f"unknown top-level keys {sorted(unknown)}")
    defaults = data.get("defaults", {}) or {}
    raw_assets = data.get("assets")
    if not isinstance(raw_assets, list) or not raw_assets:
        errors.append("assets must be a non-empty list")
        raw_assets = []
    entries: list[AssetEntry] = []
    for i, raw in enumerate(raw_assets):
        entry = _validate_entry(raw, i, defaults, errors)
        if entry is not None:
            entries.append(entry)
    seen: dict[str, int] = {}
    targets: dict[str, str] = {}
    for e in entries:
        seen[e.id] = seen.get(e.id, 0) + 1
        if e.target in targets:
            errors.append(f"{e.id}: target {e.target} is also used by {targets[e.target]}")
        targets[e.target] = e.id
    errors.extend(f"duplicate id {i}" for i, n in seen.items() if n > 1)
    if errors:
        raise ManifestError(errors)
    return Manifest(schema=SCHEMA_VERSION, assets=tuple(entries), path=path)


def load_manifest(path: Path) -> Manifest:
    """Read and validate a manifest file."""
    with path.open(encoding="utf-8") as fh:
        data = yaml.safe_load(fh)
    return parse_manifest(data, path)
