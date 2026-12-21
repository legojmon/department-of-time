# tools/assets: third-party asset pipeline

Turns a reviewed list of CC0 assets into game-ready files under `game/assets/`, reproducibly.
Design and evidence: `docs/tech/research/assets.md` (sections 4-5 and its Verification section).

```
manifest.yaml  --fetch.py --resolve-->  manifest.lock.json  --fetch.py --sync-->  .cache/assets/ (raw, git-ignored)
                                                                                        |
game/assets/<kind>/<id>/  <--process.py --all-- (resize, ORM pack, glTF patch, sidecars, .tres, asset.json)
game/assets/CREDITS.md, tools/assets/licenses/provenance.json  <-- generated with every --all run
```

## Reproduce game/assets from the lock

```powershell
py -3.12 -m venv .venv
.venv\Scripts\pip install -r tools\assets\requirements.txt
.venv\Scripts\python tools\assets\fetch.py --sync
.venv\Scripts\python tools\assets\process.py --all
```

`--sync` reads only the lock, so it downloads exactly the bytes that were reviewed (about 640 MB for the first
batch, of which 327 MB are the two character input archives) and checks size, upstream md5 (Poly Haven) and our sha256 for every file. Interrupted downloads resume with
HTTP Range requests. `process.py` is incremental (stamps in the cache); `--force` rebuilds.

## Layout

| Path | What |
|---|---|
| `manifest.yaml` | Human-authored list: id, source, API id, licence, kind, role per file, target, steps, texture policy. The header documents every field |
| `manifest.lock.json` | Generated: per asset the page, title, authors and per file the URL, size, upstream md5 and our sha256 |
| `fetch.py` | `--check` (offline), `--resolve`, `--sync`, `--verify`; `--only <glob>`, `--jobs N` |
| `process.py` | `--all` / `--only <glob>` / `--credits` / `--audit`; `--jobs N` worker processes, `--force`, `--prune`, `--out DIR` |
| `review.py` | Imports `game/assets` into a throwaway Godot project, checks it, renders review captures |
| `review/` | `inspect_assets.gd` (headless checks) and `review_scene.gd` (look-dev captures) |
| `dot_assets/` | The library: `manifest`, `lock`, `sources/` (Poly Haven, ambientCG, direct URL), `download`, `textures`, `sidecars`, `gltf`, `pipeline`, `character`, `credits`, `config` |
| `licenses/` | CC0 legal code, source licence statements, generated `provenance.json` |
| `tests/` | pytest suite (synthetic fixtures, no network) |

Output under `game/assets/` (only third-party CC0 files placed by this pipeline, plus `_review/` captures;
`generated/` belongs to `tools/imagegen`):

```
materials/<id>/<id>_albedo.jpg  <id>_normal.jpg  <id>_orm.jpg  <id>.tres  asset.json   (+ .import sidecars)
models/<id>/<id>.gltf  <id>.bin  textures/*.jpg  asset.json                            (+ .import sidecars)
hdri/<id>/<id>.hdr  asset.json                                                          (+ .import sidecar)
characters/<id>/<id>.gltf  <id>.bin  textures/*  asset.json                            (+ .import sidecars)
```

`asset.json` records the source, authors, licence, texture roles and sizes, real-world size (materials), node and
material names, triangle count and what the glTF patch changed. Read it instead of guessing.

## What processing does

| Step | Kind | Effect |
|---|---|---|
| `extract_zip` | ambientCG materials | Reads only the listed maps (`*_Color`, `*_NormalGL`, ...) from the zip; NormalDX, `.blend`, `.usdc`, `.tres` are dropped |
| `pack_orm` | ambientCG materials | AO / Roughness / Metalness -> one ORM JPEG (R=AO, G=roughness, B=metal; missing AO = white, missing metal = black) |
| `resize` | all | Longest edge limited by the texture policy; never upscales; untouched maps are byte copies (no JPEG re-encode). Resized model textures are renamed (`_2k` -> `_1k`) and the glTF URIs remapped |
| `gltf_patch` | models | Adds `occlusionTexture` from the `_arm` map, turns `doubleSided` off on opaque materials (thin paper/leaves/cloth stay double-sided, whole-word match), tags glass (`extras.dot_material = "glass"`, case-insensitive) and makes opaque glass BLEND so it never imports as a solid slab, renames the buffer to `<id>.bin` |
| `sidecars` | all | Writes Godot `.import` sidecars by role **before the first import** (see below) |
| `scene_sidecar` | models | Scene import options: tangents, LODs, shadow meshes, `light_baking` (static lightmaps = UV2 for world props, dynamic for registered props) |
| `material_tres` | materials | An `ORMMaterial3D` with world triplanar mapping at the real-world tile size, for look-dev and greyboxing |
| `clean_header` | HDRIs | Drops `GAMMA=`/`PRIMARIES=` lines from the Radiance header (Godot warns on them); pixel data untouched |
| `build_character` | characters | Builds the skinned glTF with `dot_assets/character.py` (see below); then `resize`, `gltf_patch`, `sidecars`, `scene_sidecar` as for models. `import.loop_animations` writes Godot `_subresources` so the listed animations import looping |

Texture policy (`texture_policy` in the manifest):

| Policy | Albedo | Normal / ORM / data | Used for |
|---|---|---|---|
| `world` | 1K | 2K | world materials and set dressing (hue is discarded, detail lives in normal/ORM) |
| `registered` | 2K | 2K | time-bearing coloured props (`registered: true`): drawer cabinet, wall clock, cake, green enamel |
| `small` | 1K | 1K | props under about 0.5 m (cups, clipboard, notepads) |

Sidecar presets (verified in Godot 4.8, `docs/tech/research/assets.md` 4.5):

| Role | Params | GPU format |
|---|---|---|
| albedo, emission, ORM, roughness/AO/metal | `compress/mode=2`, `mipmaps/generate=true`, `compress/normal_map=2`, `detect_3d/compress_to=0` | DXT1 / BC1 |
| normal | same, `compress/normal_map=1` | RGTC_RG / BC5 |
| HDRI | `compress/mode=2`, `compress/high_quality=true`, mipmaps | BPTC_RGBFU / BC6H |

Godot 4 has no per-texture sRGB flag; linear vs sRGB comes from the material hint (ORM is read as linear by
`ORMMaterial3D` and our shaders). "Optimized" channel packing is deliberately not used: it turns red-only maps into
RGTC_R, which samples G as zero, and Poly Haven glTFs read roughness from G.

Re-running the pipeline never churns committed sidecars: a sidecar that already has our params is left untouched
(including the `uid` Godot added), and a rewritten one keeps its `uid`. Godot's `<scene>.gltf.unwrap_cache`
companions are never deleted.

`<scene>.gltf.unwrap_cache` is the lightmap UV2 unwrap Godot computes for `light_baking=2` models. Godot's
LightmapGI docs say not to ignore these files in version control (they keep UV2 identical across machines and engine
versions, which baked lightmaps depend on), so they are committed: `review.py import --write-back` copies them back
with the sidecars, and `game/assets/.gitattributes` routes `*.unwrap_cache` to LFS (6.6 MB for this batch; two clean
imports on the dev machine produced byte-identical files).

## Audit (CI)

```powershell
python tools\assets\process.py --audit
```

Offline and read-only; needs neither the cache nor LFS content (works with `GIT_LFS_SKIP_SMUDGE=1`). It fails when
game/assets is not exactly what the pipeline produces: a file or folder no manifest entry explains (a hand-dropped
texture, an unlisted model), a licence outside the allow-list in the lock or an `asset.json`, an unpinned lock file,
a sidecar that lost its preset (for example `compress/mode=0` or a normal map without `compress/normal_map=1`), a
glTF that points at undeclared images, or a stale `CREDITS.md` / `licenses/provenance.json`. The pytest suite runs
the same audit on the repository, and also checks that every binary under `game/assets` is routed to LFS.

## Player body (`characters/player_body`)

Built by `dot_assets/character.py` with numpy only, deterministically (a forced rebuild is byte-identical):

| Step | Source (all CC0) |
|---|---|
| Base mesh hm08, macro targets (male, 31 years, Asian, average muscle/weight, height slider 0.56 -> 1.72 m) | `data/` of the MPFB 2.0.18 archive, read as data |
| Suit `male_elegantsuit01`, shoes `shoes04`, hair `short04`, eyes `high-poly` (brown), brows `eyebrow001`, lashes `eyelashes01`, skin `young_asian_male` | MakeHuman system asset pack |
| 53-bone `game_engine` rig (Unreal-style names: `pelvis`, `spine_01..03`, `upperarm_l`, `thigh_l`, ...), joints at the joint-cube centres, MakeHuman weights; proxies inherit weights through their `.mhclo` bindings | MPFB `data/rigs/standard/` |
| `idle` (4 s) and `walk` (1 s, in place, about 1.4 m/s stride), 30 fps, looping | procedural, authored in `character.py` |

Output: Y-up metres, facing +Z, feet at y = 0; seven skinned meshes sharing one skin: `body`, `suit`, `shoes`,
`hair`, `eyes`, `eyebrows`, `eyelashes` (37k triangles). Body faces hidden by clothes are removed. For first-person
arms, hide the head-related meshes or cull by bone in the player module; for retargeting, set a `BoneMap` with
`SkeletonProfileHumanoid` in the scene import (the names auto-map).

Why this route: the research plan (MPFB2 in Blender 5.3) needs the MPFB add-on installed and run, which this
environment does not allow, and Quaternius' CC0 characters and animations are only downloadable through itch.io's
purchase flow, which cannot be pinned in a lock. MakeHuman's CC0 data gives the same body without running any
third-party code. Animation quality is procedural; replace `idle`/`walk` with mocap-quality CC0 clips when a
reproducible source exists (same bone names, so retargeting is a manifest change).

## Godot import check and review captures

```powershell
$env:DOT_GODOT = "<path>\Godot_v4.8-stable_win64_console.exe"   # default: .tools/godot/ of this or the main checkout
python tools\assets\review.py import  --project <scratch>\godot_test --write-back
python tools\assets\review.py capture --project <scratch>\godot_test --out <scratch>\shots
python tools\assets\review.py sheet   --shots <scratch>\shots --out game\assets\_review\models_closeups.png
```

`import` mirrors `game/assets` into `<project>/assets` (same `res://assets/...` paths as the game), runs
`--headless --import`, fails on any `WARNING:`/`ERROR:` line, then `inspect_assets.gd` loads every texture and
scene and checks GPU format, mipmaps, meshes, UV2, AO slot, culling and glass. `--write-back` copies Godot's
completed sidecars (with their `uid`) into `game/assets` so the real project imports without rewriting them.
`capture` renders a neutral grey stage (one white key light, one fill, neutral sky for reflections) in a Vulkan
window: an overview, a close-up per model, the material board, and an HDRI look-dev shot each; overview, board and
close-ups are also saved through a luminance shader (`*_gray.png`) to check that assets survive without colour.

Automated checks and human review are separate: `import` proves formats and zero warnings; only looking at the
captures says whether something looks broken, low-poly or plastic. Current captures: `game/assets/_review/`
(its `.gdignore` keeps Godot from importing them, so the game's all-resources export does not ship them).

## Settings the integrator puts in `game/project.godot`

The per-file sidecars carry everything; the project needs only the safety net the foundation already has:

```ini
[importer_defaults]

texture={
"compress/mode": 2,
"mipmaps/generate": true
}
```

Optional: `scene={"meshes/light_baking": 2, "meshes/lightmap_texel_size": 0.05}` in the same section makes scenes
dropped in without a sidecar get lightmap UV2. Keep the desktop default
`rendering/textures/vram_compression/import_s3tc_bptc=true` (BC1/BC5/BC6H are what the sidecars produce).

For CI (outside this module): `pip install -r tools/assets/requirements.txt` and run
`python tools/assets/process.py --audit` and `python -m pytest tools/assets/tests -q`; both work on a checkout
without LFS content. A fresh `godot --headless --import` of this batch takes about 100 s on the 6-core laptop
(two BC6H HDRIs are most of it).

## Running on the 32-core Linux server

Everything except Godot rendering is CPU-bound and parallel per asset. `process.py --jobs 32` runs 32 worker
processes; `fetch.py --jobs 16` parallelises downloads (they go to the CDNs; API calls are rate-limited to 3/s).

```bash
# once
git clone <repo-url> department-of-time && cd department-of-time      # GIT_LFS_SKIP_SMUDGE=1 is fine, see below
python3.12 -m venv .venv && . .venv/bin/activate && pip install -r tools/assets/requirements.txt
export DOT_ASSET_CACHE=/srv/dot-asset-cache          # persistent cache, reused across runs and checkouts

# every run
python tools/assets/fetch.py --resolve --only 'new_*'   # only when the manifest changed
python tools/assets/fetch.py --sync --jobs 16
python tools/assets/process.py --all --jobs 32
python tools/assets/fetch.py --verify
```

Run `process.py` inside the checkout (not with `--out` into an empty folder) so it can merge with the committed
sidecars and keep their `uid`s. A checkout made with `GIT_LFS_SKIP_SMUDGE=1` works: LFS pointer files differ from
the built bytes, so they are simply rewritten.

Copy back to the workstation (or commit on a branch and open a pull request):

| Copy | Why |
|---|---|
| `game/assets/` (all of it, including `*.import`, `asset.json`, `CREDITS.md`) | the game-ready result |
| `tools/assets/manifest.lock.json` | `--resolve`/`--sync` add URLs and sha256 values |
| `tools/assets/licenses/provenance.json` | regenerated provenance |

Do not copy `$DOT_ASSET_CACHE`, `.cache/` or any `.godot/` folder. Then, on the workstation (GPU), run
`review.py import --write-back` and `review.py capture`, look at the captures, and commit. A Linux Godot 4.8 binary
can also run `review.py import` on the server (headless import and inspection need no GPU; BC6H/BC7 encoding is
where the cores pay off), but `capture` needs a GPU and a window.

## Adding or replacing an asset

1. Check the source API first (`https://api.polyhaven.com/files/<slug>`, `https://ambientcg.com/api/v3/assets?id=<id>`)
   and look at the preview; CC0 only, prefer scanned assets, nothing low-poly.
2. Add the entry to `manifest.yaml`. Give every file a role (`files:`); `--resolve` fails on an unassigned texture.
3. `fetch.py --resolve --only <id>`, `fetch.py --sync`, `process.py --all`.
4. `review.py import --write-back` must report 0 warnings and 0 problems; `review.py capture` and look at it.
5. `process.py --audit` must report OK.
6. Commit the manifest, lock, `game/assets/<kind>/<id>/` (including `*.import` and `*.unwrap_cache`), `CREDITS.md`
   and `provenance.json` together.

## Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `DOT_ASSET_CACHE` | `<repo>/.cache/assets` | raw download cache (share it between worktrees) |
| `DOT_GODOT` | `.tools/godot/Godot_v4.8-stable_win64_console.exe` in this or the main checkout | Godot for `review.py` |

## Tests

```powershell
python -m pytest tools\assets\tests -q
```

Covers manifest validation, lock round-trip and checksum logic, resumable downloads (fake HTTP session),
sidecar presets and merging (including looping `_subresources`), glTF patching, texture policy and ORM packing,
end-to-end processing of synthetic materials, a model and an HDRI, the audit (clean output passes; stray files,
licence drift, sidecar regressions and stale credits fail), `review.py`'s log parsing and write-back, and the
character builder (macro weights, MHCLO fitting, quaternions, skinned glTF writer). Two repository checks run the
audit on the committed `game/assets` and verify the LFS routing of every binary there. One test builds the real
character twice and checks determinism; it runs only when the inputs are in the cache. No test touches the network:
an autouse fixture makes any socket connection fail.

## Known gaps

- No CC0 source has a metal filing cabinet, an interior office door, a swivel task chair or a mug: the drawer
  cabinet (re-skin with `metal_enamel_green`), the steel-tube chair and the tea cups stand in; doors must be modelled.
- `potted_plant` (70k triangles), `books_encyclopedia` (62k) and `tea_cups` (40k) rely on Godot's generated LODs;
  there is no Blender decimation pass yet (research 4.4 suggests one above ~30k triangles). LODs do not reduce the
  close-up cost, so watch them on the integrated GPU, especially books repeated along archive shelves.
- `drawer_cabinet` has a single material for wood and brass pulls, so re-skinning it with `metal_enamel_green`
  also paints the pulls; edu_01's "green enamel, brass handles" cabinet needs a mask or the in-house model
  (research D10).
- Upstream drift: Poly Haven and ambientCG URLs are not content-addressed. If a source replaces a file, `--sync`
  fails its checksum instead of silently changing bytes, but the old bytes are then only in existing caches. The
  research's insurance mirror (a release asset with the raw cache for the current lock) is not set up yet.
- The player body's face is MakeHuman quality: convincing at mirror distance, plainly synthetic in a close-up.
