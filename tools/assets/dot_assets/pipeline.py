"""Per-asset processing: raw cache -> game-ready files under game/assets/<kind>/<id>/.

Each asset is built in a private staging directory and then synchronised into its target directory:
content files are copied only when their bytes differ, Godot sidecars are merged (an existing sidecar that already
has our params, including the `uid` Godot added, is left untouched) and files no longer produced are removed.
A stamp per asset (input sha256 + manifest digest + pipeline version) makes re-runs incremental.

Output layout:
    materials/<id>/<id>_albedo.jpg  <id>_normal.jpg  <id>_orm.jpg  <id>.tres  asset.json  (+ *.import)
    models/<id>/<id>.gltf  <id>.bin  textures/*.jpg  asset.json                             (+ *.import)
    hdri/<id>/<id>.hdr  asset.json                                                           (+ *.import)
    characters/<id>/<id>.gltf  <id>.bin  textures/*  asset.json                              (+ *.import)
"""

from __future__ import annotations

import json
import logging
import re
import shutil
import time
import zipfile
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath
from typing import Any

from . import gltf as gltf_mod
from . import sidecars, textures
from .config import Paths
from .lock import LockedAsset, LockedFile, hash_file
from .manifest import TEXTURE_ROLES, AssetEntry

log = logging.getLogger(__name__)

PIPELINE_VERSION = "5"
RES_ROOT = "res://assets"
# Files Godot writes next to imported sources; the pipeline never deletes them (`<scene>.unwrap_cache` holds the
# lightmap UV2 unwrap and makes re-imports fast and the UV2 stable).
GODOT_COMPANIONS = (".unwrap_cache", ".uid")


class ProcessError(RuntimeError):
    pass


@dataclass(frozen=True)
class SidecarSpec:
    importer: str
    resource_type: str
    params: dict[str, str]
    importer_version: int | None = None


@dataclass
class Staged:
    """What a stage function produced: files under `root` plus the sidecars to merge into the target."""

    root: Path
    sidecars: dict[str, SidecarSpec] = field(default_factory=dict)
    info: dict[str, Any] = field(default_factory=dict)


@dataclass
class AssetResult:
    asset_id: str
    status: str                      # built | unchanged | skipped
    written: list[str] = field(default_factory=list)
    removed: list[str] = field(default_factory=list)
    sidecars_written: list[str] = field(default_factory=list)
    bytes: int = 0
    seconds: float = 0.0
    notes: list[str] = field(default_factory=list)


# --------------------------------------------------------------------------------------------- helpers

def _cache_file(locked: LockedAsset, paths: Paths, asset_id: str, f: LockedFile) -> Path:
    p = locked.cache_dir(paths.cache, asset_id) / f.path
    if not p.exists():
        raise ProcessError(f"{asset_id}: {f.path} is not in the cache (run fetch.py --sync)")
    return p


def _res_label(px: int) -> str:
    return f"{px // 1024}k" if px % 1024 == 0 else f"{px}px"


def renamed_for_size(name: str, longest: int) -> str:
    """`desk_diff_2k.jpg` resized to 1024 px -> `desk_diff_1k.jpg`; names without a size token get one appended."""
    label = _res_label(longest)
    stem, dot, ext = name.rpartition(".")
    m = re.search(r"_(\d+k|\d+px)$", stem)
    if m:
        stem = stem[: m.start()]
    return f"{stem}_{label}{dot}{ext}"


def texture_sidecar_spec(role: str) -> SidecarSpec:
    """Sidecar the pipeline writes for a texture of `role` (also what `audit` expects to find)."""
    return SidecarSpec("texture", "CompressedTexture2D", sidecars.texture_params(role))


def scene_sidecar_spec(entry: AssetEntry) -> SidecarSpec:
    """Scene sidecar for a model or character entry (also what `audit` expects to find)."""
    overrides = dict(entry.scene_import)
    if entry.registered:
        overrides.setdefault("light_baking", "dynamic")   # registered props move and change; no lightmap UV2
    return SidecarSpec("scene", "PackedScene", sidecars.scene_params(overrides), importer_version=1)


def _write_json(path: Path, data: Any) -> None:
    path.write_text(json.dumps(data, indent=2, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8",
                    newline="\n")


def _base_info(entry: AssetEntry, locked: LockedAsset) -> dict[str, Any]:
    return {
        "id": entry.id,
        "kind": entry.kind,
        "title": locked.title,
        "use": entry.use,
        "source": locked.source,
        "source_id": locked.api_id,
        "page": locked.page,
        "authors": locked.authors,
        "license": locked.license,
        "registered": entry.registered,
        "texture_policy": entry.texture_policy,
        "generated_by": f"tools/assets/process.py (pipeline {PIPELINE_VERSION}) - do not edit",
    }


# --------------------------------------------------------------------------------------------- materials

def _real_size_m(entry: AssetEntry, locked: LockedAsset) -> float:
    if "real_size_m" in entry.params:
        return float(entry.params["real_size_m"])
    dims_mm = locked.meta.get("dimensions_mm")
    if dims_mm and dims_mm[0]:
        return round(float(dims_mm[0]) / 1000.0, 3)
    dims_cm = locked.meta.get("dimensions_cm")
    if dims_cm and dims_cm.get("width"):
        return round(float(dims_cm["width"]) / 100.0, 3)
    raise ProcessError(f"{entry.id}: no real-world size from the API; set params.real_size_m in the manifest")


def _material_tres(entry: AssetEntry, maps: dict[str, str], real_size_m: float) -> str:
    """ORMMaterial3D for look-dev and greybox (world triplanar at real-world scale)."""
    res_dir = f"{RES_ROOT}/{entry.target}"
    order = [r for r in ("albedo", "normal", "orm", "emission") if r in maps]
    lines = [f'[gd_resource type="ORMMaterial3D" load_steps={len(order) + 1} format=3]', ""]
    for i, role in enumerate(order, start=1):
        lines.append(f'[ext_resource type="Texture2D" path="{res_dir}/{maps[role]}" id="{i}_{role}"]')
    lines += ["", "[resource]", f'resource_name = "{entry.id}"']
    ids = {role: f"{i}_{role}" for i, role in enumerate(order, start=1)}
    if "albedo" in ids:
        lines.append(f'albedo_texture = ExtResource("{ids["albedo"]}")')
    if "orm" in ids:
        lines += [f'orm_texture = ExtResource("{ids["orm"]}")', "metallic = 1.0", "ao_enabled = true"]
    if "normal" in ids:
        lines += ["normal_enabled = true", f'normal_texture = ExtResource("{ids["normal"]}")']
    if "emission" in ids:
        lines += ["emission_enabled = true", f'emission_texture = ExtResource("{ids["emission"]}")']
    scale = round(1.0 / real_size_m, 6)
    lines += [f"uv1_scale = Vector3({scale}, {scale}, {scale})", "uv1_triplanar = true",
              "uv1_world_triplanar = true"]
    return "\n".join(lines) + "\n"


def _zip_member(zf: zipfile.ZipFile, select: str) -> zipfile.ZipInfo | None:
    """Find the zip member whose name ends with `_<select>.<jpg|png>` (ambientCG naming)."""
    pattern = re.compile(rf"_{re.escape(select)}\.(jpg|jpeg|png)$", re.IGNORECASE)
    hits = [i for i in zf.infolist() if not i.is_dir() and pattern.search(PurePosixPath(i.filename).name)]
    return hits[0] if len(hits) == 1 else None


def stage_material(entry: AssetEntry, locked: LockedAsset, paths: Paths, root: Path) -> Staged:
    staged = Staged(root)
    work = root.parent / (root.name + "_raw")
    work.mkdir(parents=True, exist_ok=True)
    by_role: dict[str, Path] = {}
    if entry.source == "ambientcg":
        archive = _cache_file(locked, paths, entry.id, locked.files[0])
        with zipfile.ZipFile(archive) as zf:
            for rule in entry.files:
                info = _zip_member(zf, rule.select)
                if info is None:
                    raise ProcessError(f"{entry.id}: {archive.name} has no unique member *_{rule.select}.jpg")
                out = work / (rule.role + Path(info.filename).suffix.lower())
                out.write_bytes(zf.read(info))
                by_role[rule.role] = out
    else:
        for f in locked.files:
            if f.role not in TEXTURE_ROLES:
                raise ProcessError(f"{entry.id}: {f.path} has non-texture role {f.role}")
            by_role[f.role] = _cache_file(locked, paths, entry.id, f)

    sizes = entry.max_sizes
    if "pack_orm" in entry.process:
        if "roughness" not in by_role:
            raise ProcessError(f"{entry.id}: pack_orm needs a roughness map")
        orm = work / "orm_packed.jpg"
        textures.pack_orm(orm, by_role.pop("roughness"), by_role.pop("ao", None), by_role.pop("metallic", None),
                          max_px=sizes["orm"])
        by_role["orm"] = orm
    maps: dict[str, str] = {}
    for role, src in sorted(by_role.items()):
        ext = ".png" if src.suffix.lower() == ".png" else ".jpg"
        name = f"{entry.id}_{role}{ext}"
        dst = root / name
        if "resize" in entry.process:
            w, h = textures.fit(src, dst, sizes[role], role)
        else:
            shutil.copyfile(src, dst)
            w, h = textures.image_size(dst)
        maps[role] = name
        staged.info.setdefault("textures", {})[name] = {"role": role, "size": [w, h]}
        if "sidecars" in entry.process:
            staged.sidecars[name + ".import"] = texture_sidecar_spec(role)
    real_size = _real_size_m(entry, locked)
    if "material_tres" in entry.process:
        (root / f"{entry.id}.tres").write_text(_material_tres(entry, maps, real_size), encoding="utf-8",
                                                newline="\n")
    staged.info["material"] = {"maps": maps, "real_size_m": real_size,
                               "technique": locked.meta.get("technique")}
    shutil.rmtree(work, ignore_errors=True)
    return staged


# --------------------------------------------------------------------------------------------- models

def _stage_gltf_bundle(entry: AssetEntry, root: Path, gltf_src: Path, bin_src: Path | None,
                       texture_files: list[tuple[str, Path, str]]) -> Staged:
    """Shared by models and characters: copy, resize textures by policy, patch, sidecars."""
    staged = Staged(root)
    doc = gltf_mod.load(gltf_src)
    uri_map: dict[str, str] = {}
    sizes = entry.max_sizes
    referenced = set(gltf_mod.image_uris(doc))
    for rel, src, role in texture_files:
        if rel not in referenced:
            staged.info.setdefault("unreferenced_textures", []).append(rel)
            continue
        out_rel = rel
        if "resize" in entry.process:
            w, h = textures.image_size(src)
            new = textures.scaled_size(w, h, sizes[role])
            if new != (w, h):
                out_rel = str(PurePosixPath(rel).with_name(renamed_for_size(PurePosixPath(rel).name, max(new))))
                uri_map[rel] = out_rel
            w, h = textures.fit(src, root / out_rel, sizes[role], role)
        else:
            (root / out_rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, root / out_rel)
            w, h = textures.image_size(src)
        staged.info.setdefault("textures", {})[out_rel] = {"role": role, "size": [w, h]}
        if "sidecars" in entry.process:
            staged.sidecars[out_rel + ".import"] = texture_sidecar_spec(role)
    missing = referenced - {t[0] for t in texture_files}
    if missing:
        raise ProcessError(f"{entry.id}: glTF references images that were not fetched: {sorted(missing)}")
    bin_name = f"{entry.id}.bin" if bin_src is not None else None
    if "gltf_patch" in entry.process:
        report = gltf_mod.patch_document(doc, uri_map=uri_map, buffer_uri=bin_name)
        staged.info["gltf_patch"] = {
            "ao_added": report.ao_added, "single_sided": report.single_sided,
            "kept_double_sided": report.kept_double_sided, "glass": report.glass,
            "glass_made_transparent": report.glass_made_transparent,
        }
        log.info("%s: glTF patch: %s", entry.id, report.summary())
    elif uri_map or bin_name:
        gltf_mod.patch_document(doc, uri_map=uri_map, buffer_uri=bin_name, add_ao=False)
    gltf_mod.save(doc, root / f"{entry.id}.gltf")
    if bin_src is not None and bin_name is not None:
        shutil.copyfile(bin_src, root / bin_name)
    if "scene_sidecar" in entry.process:
        staged.sidecars[f"{entry.id}.gltf.import"] = scene_sidecar_spec(entry)
    staged.info["materials"] = [m.get("name", "") for m in doc.get("materials", [])]
    staged.info["nodes"] = [n.get("name", "") for n in doc.get("nodes", [])]
    staged.info["triangles"] = count_triangles(doc)
    return staged


def count_triangles(doc: dict[str, Any]) -> int:
    """Triangle count from accessor counts (indexed triangle primitives; mode 4 or absent)."""
    total = 0
    accessors = doc.get("accessors", [])
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if prim.get("mode", 4) != 4:
                continue
            if "indices" in prim:
                total += accessors[prim["indices"]]["count"] // 3
            elif "POSITION" in prim.get("attributes", {}):
                total += accessors[prim["attributes"]["POSITION"]]["count"] // 3
    return total


def stage_model(entry: AssetEntry, locked: LockedAsset, paths: Paths, root: Path) -> Staged:
    scene = [f for f in locked.files if f.role == "scene"]
    buffers = [f for f in locked.files if f.role == "buffer"]
    if len(scene) != 1 or len(buffers) > 1:
        raise ProcessError(f"{entry.id}: expected one scene and at most one buffer in the lock")
    tex = [(f.path, _cache_file(locked, paths, entry.id, f), f.role or "") for f in locked.files
           if f.role in TEXTURE_ROLES]
    staged = _stage_gltf_bundle(entry, root, _cache_file(locked, paths, entry.id, scene[0]),
                                _cache_file(locked, paths, entry.id, buffers[0]) if buffers else None, tex)
    for key in ("polycount", "dimensions_mm"):
        if key in locked.meta:
            staged.info[key] = locked.meta[key]
    return staged


# --------------------------------------------------------------------------------------------- hdri

HDR_KEEP_HEADER = ("#", "FORMAT=")


def clean_hdr_header(data: bytes) -> tuple[bytes, list[str]]:
    """Drop Radiance header lines Godot does not understand (it warns on GAMMA= and PRIMARIES=).

    Only the text header before the first empty line is touched; pixel data is copied byte for byte.
    Returns the new bytes and the dropped lines.
    """
    end = data.find(b"\n\n")
    if not data.startswith(b"#?") or end < 0:
        raise ProcessError("not a Radiance HDR file (missing #? signature or header terminator)")
    lines = data[:end].decode("ascii").split("\n")
    kept = [ln for ln in lines if ln.startswith(HDR_KEEP_HEADER)]
    dropped = [ln for ln in lines if not ln.startswith(HDR_KEEP_HEADER)]
    if not any(ln.startswith("FORMAT=") for ln in kept):
        raise ProcessError("Radiance HDR header has no FORMAT line")
    return "\n".join(kept).encode("ascii") + data[end:], dropped


def stage_hdri(entry: AssetEntry, locked: LockedAsset, paths: Paths, root: Path) -> Staged:
    staged = Staged(root)
    (f,) = [x for x in locked.files if x.role == "hdri"]
    src = _cache_file(locked, paths, entry.id, f)
    name = f"{entry.id}{src.suffix.lower()}"
    if "clean_header" in entry.process and src.suffix.lower() == ".hdr":
        data, dropped = clean_hdr_header(src.read_bytes())
        (root / name).write_bytes(data)
        staged.info["header_lines_dropped"] = dropped
    else:
        shutil.copyfile(src, root / name)
    if "sidecars" in entry.process:
        staged.sidecars[name + ".import"] = texture_sidecar_spec("hdri")
    staged.info["hdri"] = {"file": name, "resolution": entry.variant.get("resolution")}
    return staged


# --------------------------------------------------------------------------------------------- character

def stage_character(entry: AssetEntry, locked: LockedAsset, paths: Paths, root: Path) -> Staged:
    from .character import build_character

    inputs = {f.path: _cache_file(locked, paths, entry.id, f) for f in locked.files}
    build_dir = root.parent / (root.name + "_build")
    shutil.rmtree(build_dir, ignore_errors=True)
    build_dir.mkdir(parents=True)
    try:
        gltf_path, report = build_character(entry, inputs, build_dir)
        doc = gltf_mod.load(gltf_path)
        roles = entry.params.get("texture_roles", {})
        tex = [(uri, build_dir / uri, next((r for pat, r in roles.items() if re.search(pat, uri)), "albedo"))
               for uri in gltf_mod.image_uris(doc)]
        bins = [b["uri"] for b in doc.get("buffers", []) if "uri" in b]
        staged = _stage_gltf_bundle(entry, root, gltf_path, build_dir / bins[0] if bins else None, tex)
        staged.info["build"] = report
    finally:
        shutil.rmtree(build_dir, ignore_errors=True)
    return staged


STAGERS = {"material": stage_material, "model": stage_model, "hdri": stage_hdri, "character": stage_character}


# --------------------------------------------------------------------------------------------- sync + stamps

def sync_into(staged: Staged, target: Path) -> AssetResult:
    """Make `target` equal to the staged files plus merged sidecars; returns what changed."""
    result = AssetResult(asset_id=target.name, status="unchanged")
    target.mkdir(parents=True, exist_ok=True)
    wanted: set[str] = set()
    for src in sorted(p for p in staged.root.rglob("*") if p.is_file()):
        rel = src.relative_to(staged.root).as_posix()
        wanted.add(rel)
        dst = target / rel
        if dst.exists() and dst.stat().st_size == src.stat().st_size and dst.read_bytes() == src.read_bytes():
            continue
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
        result.written.append(rel)
    for rel, spec in sorted(staged.sidecars.items()):
        wanted.add(rel)
        dst = target / rel
        existing = dst.read_text(encoding="utf-8") if dst.exists() else None
        text = sidecars.merge_sidecar(existing, spec.importer, spec.resource_type, spec.params,
                                      spec.importer_version)
        if text is not None:
            dst.write_text(text, encoding="utf-8", newline="\n")
            result.sidecars_written.append(rel)
    for p in sorted(target.rglob("*"), reverse=True):
        rel = p.relative_to(target).as_posix()
        if p.is_file() and rel not in wanted and not rel.endswith(GODOT_COMPANIONS):
            p.unlink()
            result.removed.append(rel)
        elif p.is_dir() and not any(p.iterdir()):
            p.rmdir()
    if result.written or result.removed or result.sidecars_written:
        result.status = "built"
    result.bytes = sum((target / r).stat().st_size for r in wanted)
    return result


def _input_digest(entry: AssetEntry, locked: LockedAsset) -> dict[str, Any]:
    return {
        "pipeline": PIPELINE_VERSION,
        "manifest": entry.process_digest(),
        "inputs": {f.path: f.sha256 for f in sorted(locked.files, key=lambda x: x.path)},
    }


def _stamp_ok(stamp_path: Path, digest: dict[str, Any], target: Path) -> bool:
    if not stamp_path.exists():
        return False
    try:
        stamp = json.loads(stamp_path.read_text(encoding="utf-8"))
    except ValueError:
        return False
    if stamp.get("digest") != digest:
        return False
    for rel, sha in stamp.get("outputs", {}).items():
        p = target / rel
        if not p.exists() or hash_file(p, ("sha256",))["sha256"] != sha:
            return False
    for rel in stamp.get("sidecars", []):
        if not (target / rel).exists():
            return False
    return True


def process_asset(entry: AssetEntry, locked: LockedAsset, paths: Paths, *, force: bool = False) -> AssetResult:
    """Build one asset into game/assets. Safe to run in a worker process."""
    t0 = time.monotonic()
    target = paths.game_assets / entry.target
    missing_hash = [f.path for f in locked.files if not f.sha256]
    if missing_hash:
        raise ProcessError(f"{entry.id}: lock has no sha256 for {missing_hash} (run fetch.py --sync first)")
    digest = _input_digest(entry, locked)
    stamp_path = paths.stamps / f"{entry.id}.json"
    if not force and _stamp_ok(stamp_path, digest, target):
        return AssetResult(entry.id, "skipped", seconds=time.monotonic() - t0)
    for f in locked.files:
        p = _cache_file(locked, paths, entry.id, f)
        if p.stat().st_size != f.size or hash_file(p, ("sha256",))["sha256"] != f.sha256:
            raise ProcessError(f"{entry.id}: cached {f.path} does not match the lock (run fetch.py --sync)")
    staging = paths.staging / entry.id
    shutil.rmtree(staging.parent / (staging.name + "_raw"), ignore_errors=True)
    shutil.rmtree(staging, ignore_errors=True)
    staging.mkdir(parents=True)
    try:
        staged = STAGERS[entry.kind](entry, locked, paths, staging)
        info = _base_info(entry, locked)
        info.update(staged.info)
        _write_json(staging / "asset.json", info)
        result = sync_into(staged, target)
    finally:
        shutil.rmtree(staging, ignore_errors=True)
    result.asset_id = entry.id
    outputs = {p.relative_to(target).as_posix(): hash_file(p, ("sha256",))["sha256"]
               for p in sorted(target.rglob("*"))
               if p.is_file() and p.suffix != ".import" and not p.name.endswith(GODOT_COMPANIONS)}
    paths.stamps.mkdir(parents=True, exist_ok=True)
    _write_json(stamp_path, {"digest": digest, "outputs": outputs, "sidecars": sorted(staged.sidecars)})
    result.seconds = time.monotonic() - t0
    return result


def stale_targets(paths: Paths, entries: list[AssetEntry]) -> list[Path]:
    """Asset directories under game/assets/<kind dir>/ that no manifest entry produces."""
    wanted = {(paths.game_assets / e.target).resolve() for e in entries}
    out: list[Path] = []
    for kind_dir in ("materials", "models", "hdri", "characters"):
        base = paths.game_assets / kind_dir
        if base.exists():
            out += [d for d in sorted(base.iterdir()) if d.is_dir() and d.resolve() not in wanted]
    return out
