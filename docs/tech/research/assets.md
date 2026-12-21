# Assets: CC0 sourcing and acquisition pipeline

Research report for *Department of Time* (Godot 4.8-stable, Forward+).
Date of research: 2026-12-21. All API calls, downloads and imports described here were executed on the dev machine
(Windows 11, Ryzen 5 4500U, 6 logical cores, Godot `4.8.stable.official.6b1d9928d`, Blender 5.3.0, Python 3.12.10).

**Claim marking.** `[V-local]` = verified by a local test or a live API call made during this study.
`[V-url]` = verified by reading the linked primary page. `[U]` = unverified (could not reach a primary source, or not tested).
Every license, API, version-specific and measurement claim carries one of these tags. Untagged sentences are design proposals or general
background, not findings.

Scratch material (throwaway Godot project, prototype scripts, cached API responses, logs) lives in the session scratch directory
(`<scratchpad>/assets/`, outside the repository). Nothing was written to the repository except this file.

---

## 0. Summary and decisions

| # | Decision | Confidence | Evidence |
|---|---|---|---|
| D1 | **Primary sources are Poly Haven and ambientCG.** Both are plain CC0, both have a key-less JSON API, both serve files from Backblaze B2 behind Cloudflare with HTTP Range support. | high | sections 1.1, 1.2, 6 |
| D2 | **Excluded:** ShareTextures (its "Custom CC0" forbids redistribution and automated downloads), Mixamo, Fab/Megascans, textures.com, BlenderKit royalty-free items. Sketchfab CC0 is manual-only (download needs an account token) and thin for our theme. | high (ShareTextures, Sketchfab) / medium (others) | section 1.3 |
| D3 | **Manifest (YAML, human-authored) + lock file (JSON: URL, size, upstream md5, our sha256).** Raw downloads live in a git-ignored cache; only processed, game-ready files go to Git LFS. | high | prototype ran end-to-end, section 4 |
| D4 | **Do not use Blender for LODs, lightmap UV2, tangents, shadow meshes, texture compression/mipmaps, downscaling or simple collision.** Godot 4.8's importer does all of these, driven by `.import` sidecars that our tool writes. Blender is only for heavy decimation, re-origin, OBJ/.blend conversion and characters. | high | section 4.4 (each row tested) |
| D5 | **The pipeline must write texture `.import` sidecars explicitly.** In `--headless --import`, Godot's "Detect 3D" never fires: textures stay Lossless without mipmaps and normal maps are not detected. | high | section 4.5 |
| D6 | **Patch every Poly Haven glTF**: add `occlusionTexture` (the ARM texture's R channel is otherwise ignored) and set `doubleSided:false`. | high | section 4.6 (18/18 files probed) |
| D7 | **Texture policy: albedo 1K, normal 2K, ORM 2K** for world materials; hero props may keep 2K albedo; HDRIs 1K-2K `.hdr` only. | high | sections 4.5, 5 |
| D8 | **Do not convert albedo to single-channel luminance.** Godot 4.8 compresses a grayscale source to the same DXT1 as an RGB one (no VRAM gain) and we would lose the ability to raise chroma on that object at runtime. | high | section 5 |
| D9 | **Character base: MPFB2 (MakeHuman) with CC0-only asset packs and the "GameEngine" rig; animations from Quaternius Universal Animation Library (CC0)** retargeted through `SkeletonProfileHumanoid`. | medium | section 3 (licenses verified; the Blender 5.3 + Godot retarget round trip was not run) |
| D10 | **Model in-house what CC0 libraries do not have:** lockers, metal filing cabinets, interior doors, elevator, sinks/toilets, hourglass, ice, swivel task chair, CRT terminal. | high | section 2.10 |

Numbers worth remembering (all `[V-local]`):

- The 70 Poly Haven model candidates total **181 MB at 1k, 526 MB at 2k, 1.82 GB at 4k** (glTF variant) and 1.23 M triangles.
- One 2K material set costs **9.1 MB VRAM** as 1K albedo (BC1) + 2K normal (BC5) + 2K ORM (BC1); 11.2 MB if the albedo is also 2K.
- A fresh Godot import costs about **0.16 s per 2K texture** (BC1/BC5), **about 3 s per 2K BC7** texture and **about 20 s per 2K BC6H HDRI** on the 6-core laptop, plus about 4 s of editor start-up per run.
  Corrected by verifier: this line originally read 0.45 s, 8 s and 70-100 s. Those figures did not reproduce (they were 2.5-4x too high, probably measured while other jobs were using the cores); see the Verification section.
- The prototype fetcher pulled 10 files / 30 MB from both CDNs in 4.3 s with 8 threads, resumed a truncated file with a Range request, and re-verified all hashes.

---

## 1. Sources

### 1.0 Overview

| Source | License (as stated by the source) | Automation | Content / fidelity | Fit for a realistic monochrome brutalist interior | Verdict |
|---|---|---|---|---|---|
| **Poly Haven** | CC0 for all assets `[V-url]` | Open JSON API, no key `[V-local]` | 522 models, 877 textures, 1004 HDRIs; scanned / hand-made realistic PBR, real-world scale `[V-local]` | Excellent: worn industrial props, modular pipes and ducts, clocks, concrete, indoor HDRIs | **Primary** |
| **ambientCG** | CC0 1.0 for all assets; "You can include the raw files in your project, for example a video game" `[V-url]` | Open JSON API v2/v3, no key `[V-local]` | 2072 materials, 440 HDRIs, 127 decals, 61 atlases, 34 3D models (food scans) `[V-local]` | Excellent for materials (concrete, plaster, tiles, office ceiling, metal), leak decals | **Primary** |
| cgbookcase | CC0 1.0 `[V-url]` | No API `[V-url]` | 582 PBR textures, 1K-8K `[V-url]` | Good secondary texture source | Manual, when a gap appears |
| 3dtextures.me | CC0, redistribution allowed, "can't claim to be the author" `[V-url]` | Manual per-texture download; bulk via Ko-fi, 4K via Patreon `[V-url]` | Mostly procedural/stylized | Low | Skip unless needed |
| **ShareTextures** | "Custom CC0 ... with specific restrictions": **no redistribution without written permission, no automated downloads** `[V-url]` | Forbidden | - | - | **Excluded** (cannot sit in a public repo) |
| Sketchfab (CC0 filter) | Per model; `license=cc0` filter exists `[V-local]` | Search API is open; **download returns HTTP 401 without a token** `[V-local]` | Mostly museum scans at 100k+ faces | Thin: "filing cabinet" 1 hit, "locker" 2 hits (96-face padlocks), "fluorescent light" 0 `[V-local]` | Manual, case by case |
| Smithsonian Open Access 3D | CC0 for open-access items `[U]` (FAQ page returned 403) | `3d-api.si.edu` works without a key `[V-local]` | 21,460 GLB file rows; museum objects | Poor: clock / watch / hourglass / typewriter / lamp returned 0 GLB results `[V-local]` | Skip |
| NASA 3D Resources | "free and without copyright", plus separate usage guidelines `[V-url]`; insignia rules `[U]` | Git repo | Spacecraft | None | Skip |
| Quaternius | CC0 on the kits used here; the FAQ says *each kit uses either CC0 or the QAL License* `[V-url]` | Manual (site dialog / itch.io) | Stylized low-poly; rigged humanoids and animations | Only for the character rig/animations (section 3) | Character animations |
| Kenney | "public domain licensed (CC0)" `[V-url]` | Manual zip | Low-poly stylized (Furniture Kit: 140 assets) `[V-url]` | Visual mismatch | Greybox/blockout only |
| The Base Mesh | CC0 `[V-url]` | Manual | Untextured base meshes | Starting geometry for in-house models | Optional |
| Blender Studio Human Base Meshes | CC0 `[U]` (official page returned 403; CG Channel and the Blender wiki index say CC0) | Direct zip | Unrigged realistic/stylized bodies and body parts, `.blend` | Sculpt base only | Optional |
| Microsoft Rocketbox | **MIT** (not CC0: the copyright notice must ship) `[V-url]` | Git repo | 115 rigged avatars, FBX, facial blendshapes `[V-url]` | Realistic office-type characters | NPC fallback |
| Mixamo | `[U]` (Adobe FAQ returned 403) | Account | Characters + animations | - | **Excluded** from a public repo until the terms are read first-hand |
| Fab / Megascans, textures.com, BlenderKit RF | `[U]` here; none are CC0 libraries | - | - | - | **Excluded** |

The project's own quality bar (`AGENTS.md` in the previous repo: no angular placeholder models, no uniform plastic look) is the reason
low-poly libraries (Kenney, most of Quaternius) are ruled out for final visuals even though their licences are fine.

### 1.1 Poly Haven

**License.** https://polyhaven.com/license states that all assets are CC0, usable for any purpose including commercial work, with no
credit required and redistribution allowed `[V-url]`. Only the assets are CC0: the website's own content (logos, renders, avatars)
is not, and the website terms forbid scraping the site, which is why the pipeline talks to the API only `[V-url]`.

**API terms** (https://github.com/Poly-Haven/Public-API, `README.md` and `ToS.md`) `[V-url]`:

- Free for any purpose, commercial included; no key, no payment.
- Every request should carry a `User-Agent` naming the project (ToS 2.4). A request with an empty User-Agent still returned HTTP 200
  in my test `[V-local]`, but we send `department-of-time-asset-fetcher/<version>` anyway.
- The "Powered by Poly Haven" credit applies to products built on the *live API*. Self-hosted CC0 files carry no attribution duty.
- No rate limit is documented; the ToS forbids degrading the service. The API is "as available" and may change without notice,
  which is the reason for the lock file and the optional mirror in section 4.11.

**Endpoints** (from `https://api.polyhaven.com/api-docs/swagger.json`, title "Poly Haven API 1.0.0") `[V-local]`:

| Endpoint | Purpose | Notes from live calls |
|---|---|---|
| `GET /types` | `["hdris","textures","models"]` | |
| `GET /assets?t=models\|textures\|hdris&c=<category>` | Full metadata dictionary keyed by slug | 550 KB / 863 KB / 1.08 MB responses. Fields: `name`, `categories`, `category`, `tags`, `authors`, `max_resolution`, `polycount`, `dimensions` (mm), `texel_density`, `files_hash`, `description`, `download_count`. `t=models&c=office` returned 12 slugs. |
| `GET /categories/{type}` | Category histogram | models: props 176, industrial 98, furniture 85, lighting 30, office 12, food 19, potted plants 6 |
| `GET /info/{id}` | Metadata for one asset | |
| `GET /files/{id}` | **Every file with `url`, `size`, `md5`** | See structure below |
| `GET /search?q=&t=&limit=&min=` | Hybrid semantic + keyword search | Returns `results` with scores; used in section 2.10 to confirm gaps |
| `GET /author/{id}`, `/taxonomy` | Author info, category tree | |
| `/v2/*` | Key-based API that includes early-access assets | Not needed |

**`/files/{id}` structure** `[V-local]`:

```
models:   { "gltf"|"blend"|"fbx"|"usd": { "1k"|"2k"|"4k"|"8k": { "<fmt>": { url, size, md5,
              include: { "textures/x_diff_2k.jpg": {url,size,md5}, "x.bin": {url,size,md5}, ... } } } },
            "Diffuse"|"nor_gl"|"nor_dx"|"arm"|"Rough"|"Metal"|"AO"|...: { "<res>": { "jpg"|"png"|"exr": {url,size,md5} } } }
textures: same per-map entries (+ "Displacement"), plus "blend", "gltf", "mtlx" packages
hdris:    { "hdri": { "1k".."16k"(+"24k"): { "hdr": {...}, "exr": {...} } }, "tonemapped": ..., optional "backplates", "colorchart" }
```

- The **glTF variant** is a 13 KB `.gltf`, one `.bin` and three JPGs per material: `*_diff`, `*_nor_gl`, `*_arm`
  (AO/Roughness/Metal packed in R/G/B). The `.bin` is identical for every resolution (its URL always points into `gltf/8k/`).
- The `.blend`, `.fbx` and `.usd` variants reference EXR normal/roughness/metal maps and are several times larger. **Use glTF.**
- Sizes of the 70 model candidates: 0.3-9.5 MB at 1k (median 2.1), 0.8-31.7 MB at 2k (median 6.7), 2.3-115 MB at 4k (median 23.1);
  per-asset numbers are in section 2. A texture's JPG set (diff + nor_gl + arm) is 0.4-3.1 MB at 1k and 1.6-12.8 MB at 2k. An HDRI `.hdr` is about 1.7 MB at 1k, 6.6 MB at 2k, 26 MB at 4k.
- Files come from `dl.polyhaven.org` (Cloudflare in front of Backblaze B2). A `Range: bytes=0-99` request returned `206` with
  `content-range` and an `x-bz-content-sha1` header `[V-local]`, so downloads are resumable and independently checkable.

**What the glTF files actually contain** (18 models probed, generator "Khronos glTF Blender I/O" v1.6-v5.1) `[V-local]`:

| Property | Finding | Consequence |
|---|---|---|
| `occlusionTexture` | absent in 18/18, although the ARM texture has AO in R | Godot imports `ao_enabled=false`; patch the glTF (section 4.6) |
| `doubleSided` | `true` on 36 of 37 materials (17 of 18 files entirely; the exception is `korean_fire_extinguisher_01_paper`) | Godot sets `cull_mode=CULL_DISABLED`; patch to `false` for closed meshes |
| Vertex attributes | `POSITION, NORMAL, TEXCOORD_0` only | Tangents and UV2 are generated by Godot on import |
| Glass | 6/18 files have a glass material. 5 of them use `alphaMode: BLEND`; 3 carry `KHR_materials_transmission` (`wall_clock`, `pocket_watch`, `hanging_industrial_lamp`); only 2 have both. `hanging_industrial_lamp_glass` is transmission-only with the default OPAQUE alpha mode | BLEND glass imports as alpha with depth pre-pass, `refraction_enabled=false` (tested on `wall_clock`). Transmission-only glass imports **fully opaque** (`transparency=0`), because Godot ignores the extension. Replace glass materials with our own, matching the name case-insensitively (`alarm_clock_01_Glass`) |
| Moving parts | separate nodes (desk drawers, clock hands, cabinet drawers, 20 books, 8 pipe pieces) | Directly usable for interaction and time-driven animation |
| Scale | metres; `wall_clock` imported with a 0.320 m AABB, API says 320 mm | No rescaling |

Corrected by verifier: the `doubleSided` row originally read "`true` on every material" and the Glass row "`alphaMode: BLEND` + `KHR_materials_transmission` (5/18)".
A recount of the same 18 files gave the figures now in the table. The opaque import of transmission-only glass was tested in Godot 4.8 by adding
`KHR_materials_transmission` to an OPAQUE material of the desk glTF: no warning, `transparency=0`.

### 1.2 ambientCG

**License.** https://docs.ambientcg.com/license/ : "All ambientCG assets are provided under the Creative Commons CC0 1.0 Universal License",
you may "copy, modify, distribute and perform the assets, even for commercial purposes", and "You can include the raw files in your
project, for example a video game" `[V-url]`. Credit is optional; the suggested line is used in our generated credits file.

**API** (https://docs.ambientcg.com/api/) `[V-url]` `[V-local]`:

- v3: `GET https://ambientcg.com/api/v3/assets` with `type` (`material`, `hdri`, `decal`, `atlas`, `3d-model`, `substance`, `plain-image`,
  `terrain`, `brush`, `hdri-element`), `q`, `technique`, `sort` (`popular|latest|downloads|oldest|random|alphabet`), `id` (comma list),
  `date`, `limit` (1-500, default 100), `offset`, `include` (`type,title,tags,technique,downloads,dimensions,maps,...`).
  Response: `{ totalResults, nextPageHttp, assets: [ { id, type, title, tags, technique, maps, dimensions, downloads: [ {attributes, extension, url, size} ] } ] }`.
- v2: `GET https://ambientcg.com/api/v2/full_json` with `type` (`Material`, `HDRI`, `3DModel`, ...), `q`, `method`, `sort`, `id`, `limit` (1-250), `offset`, `include`.
- No key. The docs warn that it is a one-person service and not built for enterprise reliability. I hit that once: a v2 call with
  `limit=250&include=downloadData,tagData,dimensionsData` timed out after 120 s. **Use v3, small pages, cache every response.**
- Asset counts on 2026-12-21: material 2072, hdri 440, substance 213, decal 127, atlas 61, 3d-model 34, plain-image 9, terrain 5, brush 5, hdri-element 4.

**Downloads.** `https://ambientcg.com/get?file=<AssetId>_<ATTR>.zip` answers `302` to
`acg-download.struffelproductions.com/file/ambientCG-Web/download/...` (again Cloudflare + B2: Range works, `x-bz-content-sha1` present) `[V-local]`.
The API gives sizes but **no hash**, so the lock file records our own sha256 on first download.

Attributes are `1K|2K|4K|8K(|12K|16K)-JPG|PNG` for materials, `1K..16K` for HDRIs, and `LQ|SQ|HQ-<res>-<fmt>` for 3D models.

**What is inside a zip** `[V-local]`:

| `Concrete034_2K-JPG.zip` (10.6 MB) | bytes | Keep? |
|---|---:|---|
| `_Color.jpg` (2048x1024 RGB) | 1,156,573 | yes |
| `_NormalGL.jpg` | 3,325,261 | yes |
| `_NormalDX.jpg` | 3,329,071 | **no** (duplicate with flipped Y) |
| `_Roughness.jpg` (grayscale) | 879,275 | yes, packed into ORM |
| `_Displacement.jpg` | 572,145 | only if parallax is wanted |
| `.blend`, `.usdc`, `.mtlx`, preview `.png` | 1,333,737 | no |
| `Concrete034_2K-JPG.tres` | 816 | no (see below) |

- The zip ships a **Godot `StandardMaterial3D` `.tres`**. It loads in Godot 4.8 `[V-local]`, but it turns on height mapping at scale 1.0,
  uses separate roughness instead of ORM, and has non-standard UID strings. We generate our own material resources instead.
- **3D models are OBJ + MTL + USDC + `.blend`, not glTF.** `3DApple003_LQ-1K-JPG.zip` (5.76 MB) holds a 998-face OBJ.
  Godot 4.8 imported it directly as an `ArrayMesh` at correct metric scale (AABB 0.096 x 0.110 x 0.098 m) with albedo and normal wired from the MTL
  and one warning ("Ambient light ... is ignored in PBR") `[V-local]`. Roughness and AO are not wired by the OBJ importer.
- `technique` matters for realism: prefer `surface-photogrammetry` and good `surface-fully-procedural` sets; `surface-approximated` is fine for flat walls.

### 1.3 Other sources: details behind the verdicts

- **ShareTextures** (https://www.sharetextures.com/p/license): the license page now describes a custom CC0-based license under which
  posting the assets elsewhere, bundling them into collections and automated downloading require written permission `[V-url]`.
  A public Git repository with the raw maps is redistribution. Do not use.
- **Sketchfab**: `GET https://api.sketchfab.com/v3/search?type=models&downloadable=true&license=cc0&q=...` works anonymously and returns
  `license.label = "CC0 Public Domain"`, face counts and archive sizes; `GET /v3/models/{uid}/download` returned
  `401 {"detail":"Authentication credentials were not provided."}` `[V-local]`. Formats offered by the download API are glTF, GLB and USDZ `[V-url]`.
  The license is asserted by the uploader, so each pick needs a human provenance check. Usable finds were sparse (see table 1.0).
- **Smithsonian**: `https://3d-api.si.edu/api/v1.0/content/file/search?q=chair&file_type=glb` returned 47 rows without a key, with quality
  tiers Thumb/Low/Medium/High/AR `[V-local]`. Content is museum artefacts; nothing office or industrial.
- **Quaternius**: the FAQ says kits are CC0 *or* "QAL" (QAL forbids direct reselling) and that the license is in a `.txt` inside each
  download `[V-url]`. The two kits we care about state CC0 on their pages (section 3). Check the `.txt` when downloading.
- **Kenney** (https://kenney.nl/support): "all game assets on the asset pages are public domain licensed (CC0)"; the Kenney logo itself must not be used separately `[V-url]`.
- **Microsoft Rocketbox** (https://github.com/microsoft/Microsoft-Rocketbox): `LICENSE.md` is the MIT license, "Copyright (c) 2020 Microsoft" `[V-url]`.
  MIT allows redistribution but requires the notice in all copies, so it is not attribution-free.

---

## 2. Verified candidate list

**153 candidates, every one confirmed to exist on 2026-12-21** by a live call to `api.polyhaven.com/files/<slug>` or
`ambientcg.com/api/v3/assets?id=<id>` `[V-local]`. License is **CC0 1.0** for every row (sections 1.1, 1.2).
Sizes are the exact byte totals reported by the APIs, shown in MB (10^6 bytes).

- Poly Haven page: `https://polyhaven.com/a/<slug>`; glTF file: `https://dl.polyhaven.org/file/ph-assets/Models/gltf/<res>/<slug>/<slug>_<res>.gltf` (always resolve through `/files/<slug>`).
- ambientCG page: `https://ambientcg.com/a/<id>`; download: `https://ambientcg.com/get?file=<id>_<ATTR>.zip`.

Poly Haven "glTF 1k / 2k / 4k" is the complete download for that resolution (`.gltf` + `.bin` + all JPG textures).

### 2.1 PBR materials: Poly Haven (20)

| Slug (page: `https://polyhaven.com/a/<slug>`) | Real size (m) | Max res | JPG set diff+nor_gl+arm 1k / 2k (MB) | Metal map | Author(s) | Use |
|---|---|---|---|---|---|---|
| [`concrete_floor_worn_001`](https://polyhaven.com/a/concrete_floor_worn_001) | 3.0 | 16k | 0.38 / 2.00 | no | Dimitrios Savva, Rico Cilliers | Default polished/worn floor; tiny files; great under wet-floor SSR. |
| [`concrete_wall_008`](https://polyhaven.com/a/concrete_wall_008) | 2.7 | 8k | 1.80 / 7.59 | no | Dario Barresi, Charlotte Baglioni | Bare cast wall. Imported in Godot 4.8 in this study. |
| [`concrete_slab_wall_02`](https://polyhaven.com/a/concrete_slab_wall_02) | 2.1 | 8k | 1.75 / 7.37 | no | Amal Kumar | Board-form/panel concrete = brutalist signature. |
| [`ribbed_concrete_wall`](https://polyhaven.com/a/ribbed_concrete_wall) | 2.0 | 8k | 2.62 / 9.95 | no | Charlotte Baglioni | Ribbed (fluted) brutalist concrete. |
| [`concrete_block_wall`](https://polyhaven.com/a/concrete_block_wall) | 2.0 | 8k | 2.53 / 9.90 | no | Charlotte Baglioni | CMU service corridors. |
| [`painted_concrete`](https://polyhaven.com/a/painted_concrete) | 2.0 | 8k | 2.42 / 10.81 | no | Dario Barresi, Dimitrios Savva | Painted concrete (indoor). |
| [`grey_plaster`](https://polyhaven.com/a/grey_plaster) | 1.0 | 8k | 1.41 / 6.17 | no | Rob Tuytel | Bare grey plaster, 1 m field. |
| [`plastered_wall`](https://polyhaven.com/a/plastered_wall) | 2.0 | 16k | 2.31 / 9.32 | no | Amal Kumar | Bare plaster. |
| [`interior_tiles`](https://polyhaven.com/a/interior_tiles) | 1.9 | 16k | 1.67 / 7.28 | no | Charlotte Baglioni | Glazed wall tiles (washroom, lab). |
| [`worn_tile_floor`](https://polyhaven.com/a/worn_tile_floor) | 2.0 | 8k | 2.29 / 9.65 | no | Dimitrios Savva | Worn glazed floor tiles. |
| [`terrazzo_tiles`](https://polyhaven.com/a/terrazzo_tiles) | 2.0 | 16k | 1.72 / 7.09 | no | Amal Kumar | Institutional terrazzo floor. |
| [`old_linoleum_flooring_01`](https://polyhaven.com/a/old_linoleum_flooring_01) | 2.0 | 16k | 1.56 / 6.56 | no | Charlotte Baglioni | Bureaucratic linoleum. |
| [`dirty_carpet`](https://polyhaven.com/a/dirty_carpet) | 0.6 | 8k | 3.12 / 12.77 | no | Rohit Seervi | Office carpet. |
| [`metal_plate`](https://polyhaven.com/a/metal_plate) | 0.5 | 8k | 2.47 / 9.11 | yes | Rob Tuytel | Diamond/checker plate catwalks. |
| [`rusty_metal_04`](https://polyhaven.com/a/rusty_metal_04) | 2.0 | 16k | 2.62 / 9.99 | yes | Amal Kumar | Rusted sheet. |
| [`green_metal_rust`](https://polyhaven.com/a/green_metal_rust) | 1.0 | 8k | 0.44 / 1.62 | no | Rob Tuytel | Painted metal with rust (lockers, cabinets). |
| [`metal_grate_rusty`](https://polyhaven.com/a/metal_grate_rusty) | 0.5 | 8k | 2.77 / 11.17 | yes | Rob Tuytel, Dimitrios Savva | Floor grating. |
| [`dark_wood`](https://polyhaven.com/a/dark_wood) | 2.0 | 8k | 1.72 / 7.10 | no | Dario Barresi, Dimitrios Savva, Rico Cilliers | Veneer for executive desks/panels. |
| [`wood_cabinet_worn_long`](https://polyhaven.com/a/wood_cabinet_worn_long) | 1.0 | 16k | 1.23 / 5.07 | no | Dimitrios Savva, Rico Cilliers | Worn cabinet wood. |
| [`laminate_floor_02`](https://polyhaven.com/a/laminate_floor_02) | 1.7 | 8k | 1.83 / 8.44 | no | Dario Barresi, Charlotte Baglioni | Laminate office floor. |

"Real size" is the physical width covered by one tile, from the API's `dimensions` field; use it to set UV scale so texel density is
consistent (a 2K map over 2.7 m is 756 px/m). Total for these 20 sets: 38.7 MB at 1k, 159.0 MB at 2k, 115.5 MB with 1k albedo + 2k normal/ARM.

### 2.2 PBR materials: ambientCG (35)

| Asset ID (page: `https://ambientcg.com/a/<id>`) | Type | Technique | Maps | Zip 1K / 2K (MB) | Use |
|---|---|---|---|---|---|
| [`Concrete034`](https://ambientcg.com/a/Concrete034) | material | approximated | color,disp,normal,rough | 3.7 (1K-JPG) / 10.6 (2K-JPG) | Smooth cast concrete, 110x55 cm. Downloaded + imported in this study (2K zip). |
| [`Concrete046`](https://ambientcg.com/a/Concrete046) | material | approximated | color,disp,normal,rough | 6.0 (1K-JPG) / 23.2 (2K-JPG) | Large-format 2.4 m concrete. |
| [`Concrete045`](https://ambientcg.com/a/Concrete045) | material | photogrammetry | color,disp,normal,rough,ao | 5.6 (1K-JPG) / 20.3 (2K-JPG) | Photogrammetry 2 m slab. |
| [`Concrete040`](https://ambientcg.com/a/Concrete040) | material | photogrammetry | color,disp,normal,rough,ao | 9.1 (1K-JPG) / 33.9 (2K-JPG) | Photogrammetry concrete, 1.4 m. |
| [`Concrete048`](https://ambientcg.com/a/Concrete048) | material | photogrammetry | color,disp,normal,rough,ao,metal | 7.5 (1K-JPG) / 29.0 (2K-JPG) | Photogrammetry, has metalness+AO. |
| [`Plaster007`](https://ambientcg.com/a/Plaster007) | material | photogrammetry | color,disp,normal,rough,ao | 8.1 (1K-JPG) / 27.9 (2K-JPG) | Photogrammetry plaster. |
| [`PaintedPlaster017`](https://ambientcg.com/a/PaintedPlaster017) | material | photogrammetry | color,disp,normal,rough | 4.7 (1K-JPG) / 14.9 (2K-JPG) | Painted plaster, up to 16K. |
| [`PaintedMetal004`](https://ambientcg.com/a/PaintedMetal004) | material | fully-procedural | color,disp,normal,rough,opacity,metal | 8.5 (1K-JPG) / 25.7 (2K-JPG) | Painted metal, has an opacity map. |
| [`Metal027`](https://ambientcg.com/a/Metal027) | material | fully-procedural | color,disp,normal,rough,metal | 6.3 (1K-JPG) / 24.9 (2K-JPG) | Top hit for "painted metal"; lockers, cabinets, door leaves. |
| [`Metal009`](https://ambientcg.com/a/Metal009) | material | fully-procedural | color,disp,normal,rough,metal | 4.8 (1K-JPG) / 16.7 (2K-JPG) | Brushed steel for fixtures, elevator panels. |
| [`Rust009`](https://ambientcg.com/a/Rust009) | material | fully-procedural | color,disp,normal,rough,ao | 7.7 (1K-JPG) / 27.8 (2K-JPG) | Rust surface. |
| [`MetalPlates006`](https://ambientcg.com/a/MetalPlates006) | material | fully-procedural | color,disp,normal,rough,metal | 5.2 (1K-JPG) / 13.1 (2K-JPG) | Metal plates (most downloaded of the family). |
| [`DiamondPlate009`](https://ambientcg.com/a/DiamondPlate009) | material | photogrammetry | color,disp,normal,rough,ao,metal | 9.8 (1K-JPG) / 32.1 (2K-JPG) | Photogrammetry tread plate. |
| [`MetalWalkway014`](https://ambientcg.com/a/MetalWalkway014) | material | photogrammetry | color,disp,normal,rough,opacity,ao,metal | 8.6 (1K-JPG) / 28.4 (2K-JPG) | Rusty grating with opacity. |
| [`SheetMetal001`](https://ambientcg.com/a/SheetMetal001) | material | fully-procedural | color,disp,normal,rough,opacity,metal | 6.5 (1K-JPG) / 15.7 (2K-JPG) | Perforated sheet (vents) with opacity. |
| [`Tiles107`](https://ambientcg.com/a/Tiles107) | material | fully-procedural | color,disp,normal,rough,ao | 3.2 (1K-JPG) / 6.7 (2K-JPG) | Tiles, 1 m field. |
| [`Tiles074`](https://ambientcg.com/a/Tiles074) | material | fully-procedural | color,disp,normal,rough | 3.7 (1K-JPG) / 11.1 (2K-JPG) | 2.1 m tile field. |
| [`Tiles138`](https://ambientcg.com/a/Tiles138) | material | photogrammetry | color,disp,normal,rough,ao | 6.1 (1K-JPG) / 23.0 (2K-JPG) | Photogrammetry tiles. |
| [`Tiles110`](https://ambientcg.com/a/Tiles110) | material | fully-procedural | color,disp,normal,rough,ao | 5.5 (1K-JPG) / 16.6 (2K-JPG) | Terrazzo tiles. |
| [`WoodFloor051`](https://ambientcg.com/a/WoodFloor051) | material | fully-procedural | color,disp,normal,rough,ao | 5.1 (1K-JPG) / 16.4 (2K-JPG) | Wood floor, 1.8 m field. |
| [`WoodFloor043`](https://ambientcg.com/a/WoodFloor043) | material | approximated | color,disp,normal,rough,ao,metal | 3.4 (1K-JPG) / 10.3 (2K-JPG) | Wood floor, up to 16K. |
| [`OfficeCeiling001`](https://ambientcg.com/a/OfficeCeiling001) | material | fully-procedural | color,disp,normal,rough,emission,ao,metal | 7.2 (1K-JPG) / 26.2 (2K-JPG) | **Suspended office ceiling grid with emission map** (light panels). |
| [`OfficeCeiling004`](https://ambientcg.com/a/OfficeCeiling004) | material | fully-procedural | color,disp,normal,rough,emission,ao,metal | 4.3 (1K-JPG) / 13.2 (2K-JPG) | Ceiling grid variant. |
| [`Carpet012`](https://ambientcg.com/a/Carpet012) | material | fully-procedural | color,disp,normal,rough,ao | 10.9 (1K-JPG) / 36.6 (2K-JPG) | Dark plain carpet. |
| [`Carpet016`](https://ambientcg.com/a/Carpet016) | material | photogrammetry | color,disp,normal,rough,ao | 9.4 (1K-JPG) / 31.2 (2K-JPG) | Photogrammetry wool carpet. |
| [`Plastic010`](https://ambientcg.com/a/Plastic010) | material | fully-procedural | color,disp,normal,rough | 3.5 (1K-JPG) / 12.6 (2K-JPG) | Smooth white plastic (phones, housings). |
| [`Rubber004`](https://ambientcg.com/a/Rubber004) | material | fully-procedural | color,disp,normal,rough | 8.4 (1K-JPG) / 30.5 (2K-JPG) | Rubber, 75 cm field (mats, gaskets). |
| [`Leather026`](https://ambientcg.com/a/Leather026) | material | fully-procedural | color,disp,normal,rough | 6.8 (1K-JPG) / 24.0 (2K-JPG) | Black leather for chairs. |
| [`Paper001`](https://ambientcg.com/a/Paper001) | material | approximated | color,disp,normal,rough | 5.0 (1K-JPG) / 16.2 (2K-JPG) | White paper. |
| [`Paper003`](https://ambientcg.com/a/Paper003) | material | approximated | color,disp,normal,rough | 2.5 (1K-JPG) / 7.7 (2K-JPG) | Creased white paper - documents. |
| [`Cardboard002`](https://ambientcg.com/a/Cardboard002) | material | fully-procedural | color,disp,normal,rough | 6.0 (1K-JPG) / 23.3 (2K-JPG) | Clean cardboard. |
| [`Ice002`](https://ambientcg.com/a/Ice002) | material | fully-procedural | color,disp,normal,rough | 6.1 (1K-JPG) / 19.8 (2K-JPG) | Ice surface for melt/freeze puzzles (procedural). |
| [`Porcelain001`](https://ambientcg.com/a/Porcelain001) | material | fully-procedural | color,disp,normal,rough | 3.1 (1K-JPG) / 8.2 (2K-JPG) | Sinks, cups. |
| [`Marble016`](https://ambientcg.com/a/Marble016) | material | fully-procedural | color,disp,normal,rough | 4.4 (1K-JPG) / 11.9 (2K-JPG) | Black polished marble for director-level floors (mirror-like). |
| [`Fingerprints009`](https://ambientcg.com/a/Fingerprints009) | material | fully-procedural | color,disp,normal,rough,opacity | 4.6 (1K-JPG) / 13.5 (2K-JPG) | Smudge overlay (opacity) for mirrors/glass. |

Zip sizes include files we discard (NormalDX, `.blend`, `.usdc`, `.mtlx`, preview); the kept maps are roughly half of the zip.
There is no linoleum on ambientCG (`q=linoleum` returned 0) and Poly Haven has two (`old_linoleum_flooring_01` above, `linoleum_brown`).

### 2.3 Office furniture and office props: Poly Haven (21)

| Slug (page: `https://polyhaven.com/a/<slug>`) | Tris | Size (mm, X×Y×Z) | glTF 1k / 2k / 4k (MB) | Author(s) | Why / notes |
|---|---:|---|---|---|---|
| [`metal_office_desk`](https://polyhaven.com/a/metal_office_desk) | 6,898 | 2000×947×788 | 1.6 / 5.2 / 19.1 | Ulan Cabanilla | **Hero desk.** Worn grey steel, 6 drawers + 2 trays as separate nodes (openable). Imported in Godot 4.8 in this study. |
| [`SchoolDesk_01`](https://polyhaven.com/a/SchoolDesk_01) | 4,162 | 712×546×883 | 0.4 / 1.1 / 4.1 | Ethan Place | Small clerk desk, very light. |
| [`SchoolChair_01`](https://polyhaven.com/a/SchoolChair_01) | 5,072 | 566×675×1006 | 0.5 / 1.6 / 6.0 | Ethan Place | Plastic/tube chair for waiting rooms and clerk rows. |
| [`modern_arm_chair_01`](https://polyhaven.com/a/modern_arm_chair_01) | 8,916 | 820×987×1023 | 2.7 / 9.2 / 32.9 | Vibrant Nordic | Oak armchair with black leather cushions - director's office / waiting lounge. (No swivel task chair was found on Poly Haven via `/search`.) |
| [`plastic_monobloc_chair_01`](https://polyhaven.com/a/plastic_monobloc_chair_01) | 3,356 | 642×628×880 | 2.0 / 6.7 / 26.0 | Kuutti Siitonen | Break-room chair. |
| [`metal_stool_01`](https://polyhaven.com/a/metal_stool_01) | 8,334 | 352×355×883 | 2.3 / 8.5 / 34.1 | Ulan Cabanilla | Workshop/lab stool. |
| [`drawer_cabinet`](https://polyhaven.com/a/drawer_cabinet) | 26,406 | 1141×488×1881 | 1.1 / 2.1 / 5.7 | Ulan Cabanilla | Closest thing to a filing cabinet: 4 drawers as separate nodes; wood+black frame (retexture to painted metal). |
| [`steel_frame_shelves_01`](https://polyhaven.com/a/steel_frame_shelves_01) | 4,348 | 1097×502×2141 | 1.6 / 5.6 / 20.3 | James Ray Cock | Steel-frame shelving for archives. |
| [`steel_frame_shelves_03`](https://polyhaven.com/a/steel_frame_shelves_03) | 8,396 | 2351×721×2312 | 3.6 / 13.2 / 53.2 | Ulan Cabanilla | Shelving with 3 drawer nodes. |
| [`worn_metal_rack`](https://polyhaven.com/a/worn_metal_rack) | 6,372 | 915×600×1900 | 2.0 / 6.8 / 24.6 | Luca B | Green painted metal rack with rust; archive/storage rooms. |
| [`metal_tool_chest`](https://polyhaven.com/a/metal_tool_chest) | 14,576 | 685×407×652 | 2.4 / 7.7 / 29.2 | Yann Kervran, John Hutcheson | Steel chest with rigged lid/drawers; stand-in for lockable storage until lockers are modeled. |
| [`industrial_storage_cart`](https://polyhaven.com/a/industrial_storage_cart) | 18,902 | 1603×1103×1377 | 2.6 / 8.1 / 28.0 | Jule Bielitz | Riveted steel cart with double doors. |
| [`metal_trash_can`](https://polyhaven.com/a/metal_trash_can) | 13,960 | 1847×556×906 | 5.0 / 17.5 / 63.3 | GurJas Studios | Office/corridor dressing. |
| [`cardboard_box_01`](https://polyhaven.com/a/cardboard_box_01) | 16,952 | 387×516×342 | 2.2 / 6.7 / 22.8 | Rahul Chaudhary | Archive boxes. |
| [`classic_laptop`](https://polyhaven.com/a/classic_laptop) | 14,450 | 652×486×543 | 2.2 / 5.9 / 19.0 | Arrangemonk | Retro beige laptop with DOS screen - bureau terminal. |
| [`Television_01`](https://polyhaven.com/a/Television_01) | 1,918 | 600×471×457 | 0.5 / 1.6 / 5.1 | Gabriel Radić | Vintage tabletop CRT TV - monitor stand-in for surveillance/terminals. |
| [`CashRegister_01`](https://polyhaven.com/a/CashRegister_01) | 9,927 | 600×624×621 | 1.0 / 2.4 / 6.1 | Joe Seabuhr | Vintage cash register with open drawer - the bureau's time-teller counter. |
| [`korean_public_payphone_01`](https://polyhaven.com/a/korean_public_payphone_01) | 48,132 | 401×301×740 | 5.6 / 6.5 / 9.7 | UM JOORIN | Korean payphone - fits the setting. |
| [`vintage_radio_transceiver`](https://polyhaven.com/a/vintage_radio_transceiver) | 42,350 | 618×418×434 | 6.3 / 18.4 / 63.3 | Mateusz Sadek | Military radio with desk mic and Morse key - control room. |
| [`filmstrip_projector_8mm`](https://polyhaven.com/a/filmstrip_projector_8mm) | 32,697 | 254×603×345 | 3.1 / 7.6 / 23.5 | PeterM | Briefing-room prop. |
| [`WetFloorSign_01`](https://polyhaven.com/a/WetFloorSign_01) | 228 | 300×359×630 | 0.3 / 0.8 / 2.3 | Fran Calvente | 228 tris; wet-floor (reflective floor) dressing. |

### 2.4 Industrial pieces: Poly Haven (12)

| Slug (page: `https://polyhaven.com/a/<slug>`) | Tris | Size (mm, X×Y×Z) | glTF 1k / 2k / 4k (MB) | Author(s) | Why / notes |
|---|---:|---|---|---|---|
| [`modular_industrial_pipes_01`](https://polyhaven.com/a/modular_industrial_pipes_01) | 12,340 | 1403×308×1955 | 4.8 / 16.6 / 61.0 | Jorge Camacho | **Core kit.** 8 modular pieces: flanges, elbows, tees, crosses, straight runs and a red-handled valve with gauge. |
| [`modular_pipes`](https://polyhaven.com/a/modular_pipes) | 47,428 | 4187×458×2435 | 5.8 / 18.5 / 72.6 | Kuutti Siitonen | Metal + PVC pipes, fittings and valves; rusted finish. |
| [`modular_airduct_circular_01`](https://polyhaven.com/a/modular_airduct_circular_01) | 14,280 | 4171×1463×1324 | 2.0 / 5.9 / 21.1 | Riley Queen | Round HVAC duct kit (vents). |
| [`modular_airduct_rectangular_01`](https://polyhaven.com/a/modular_airduct_rectangular_01) | 45,090 | 7664×2587×1256 | 2.8 / 4.8 / 11.2 | James Ray Cock | Rectangular duct kit, 18 pieces. |
| [`modular_electric_cables`](https://polyhaven.com/a/modular_electric_cables) | 42,078 | 2077×215×757 | 6.0 / 17.7 / 60.4 | Kuutti Siitonen | Cable runs + junction boxes. |
| [`power_box_01`](https://polyhaven.com/a/power_box_01) | 21,272 | 377×418×503 | 2.7 / 8.4 / 30.2 | Rico Cilliers, Yann Kervran | Breaker box, rigged switches. |
| [`utility_box_01`](https://polyhaven.com/a/utility_box_01) | 4,404 | 520×432×1120 | 2.0 / 7.1 / 26.9 | James Ray Cock | Weathered metal utility cabinet with high-voltage stickers. |
| [`fire_alarm`](https://polyhaven.com/a/fire_alarm) | 2,705 | 99×26×144 | 1.9 / 6.7 / 23.9 | Slinc | Red fire-alarm pull station. |
| [`korean_fire_extinguisher_01`](https://polyhaven.com/a/korean_fire_extinguisher_01) | 9,913 | 280×367×659 | 1.6 / 5.5 / 19.5 | UM JOORIN | Korean extinguisher with label and glass gauge. |
| [`security_camera_01`](https://polyhaven.com/a/security_camera_01) | 13,571 | 170×554×286 | 1.8 / 5.1 / 16.7 | Alexander Otterbeck, Yann Kervran | Surveillance (bureau watches everything). |
| [`rollershutter_door`](https://polyhaven.com/a/rollershutter_door) | 1,104 | 3080×300×2400 | 2.3 / 8.7 / 32.2 | MP | Only modern door-like asset; 1,104 tris. |
| [`ceiling_fan`](https://polyhaven.com/a/ceiling_fan) | 16,356 | 1463×1463×516 | 1.9 / 5.2 / 17.4 | Ulan Cabanilla | Matte-black ceiling fan with light diffuser; a rotating fan is a readable time-direction cue. |

### 2.5 Light fixtures: Poly Haven (6)

| Slug (page: `https://polyhaven.com/a/<slug>`) | Tris | Size (mm, X×Y×Z) | glTF 1k / 2k / 4k (MB) | Author(s) | Why / notes |
|---|---:|---|---|---|---|
| [`mounted_fluorescent_lights`](https://polyhaven.com/a/mounted_fluorescent_lights) | 17,820 | 912×645×35 | 1.9 / 5.2 / 17.2 | Ulan Cabanilla | **Core fixture.** 7 strip-light variants (a-g), emission map. |
| [`hanging_industrial_lamp`](https://polyhaven.com/a/hanging_industrial_lamp) | 9,530 | 550×550×1355 | 3.2 / 12.0 / 46.6 | Kuutti Siitonen | Chain-hung metal pendant with wire cage, chipped green paint; glass + emissive maps. |
| [`caged_hanging_light`](https://polyhaven.com/a/caged_hanging_light) | 22,893 | 1162×315×750 | 3.1 / 9.0 / 30.7 | Ulan Cabanilla | Chain-hung **fluorescent** light with cage guard; emissive map. Service tunnels. |
| [`industrial_wall_lamp`](https://polyhaven.com/a/industrial_wall_lamp) | 4,446 | 273×140×430 | 3.8 / 14.0 / 53.6 | Kuutti Siitonen | Rusted bunker-style wall lamp with cage and frosted ribbed glass; emissive. |
| [`desk_lamp_arm_01`](https://polyhaven.com/a/desk_lamp_arm_01) | 25,710 | 617×408×879 | 2.9 / 8.5 / 29.8 | Yann Kervran, Kuutti Siitonen | Clamp-mounted articulated (rigged) desk lamp arm - movable dynamic key light. |
| [`lightbulb_01`](https://polyhaven.com/a/lightbulb_01) | 4,372 | 60×60×100 | 1.0 / 3.2 / 10.7 | Josh Dean | Bare bulb, emissive + alpha. |

### 2.6 Puzzle-relevant props: Poly Haven (26)

| Slug (page: `https://polyhaven.com/a/<slug>`) | Tris | Size (mm, X×Y×Z) | glTF 1k / 2k / 4k (MB) | Author(s) | Why / notes |
|---|---:|---|---|---|---|
| [`wall_clock`](https://polyhaven.com/a/wall_clock) | 3,658 | 320×47×320 | 1.6 / 4.9 / 17.1 | PierreB3D | **Hour/minute/second hands are separate nodes** -> can be driven by the object's time value. |
| [`alarm_clock_01`](https://polyhaven.com/a/alarm_clock_01) | 13,006 | 228×168×174 | 1.7 / 4.7 / 14.9 | Yann Kervran, James Ray Cock | Separate hour/minute/second hand nodes. |
| [`pocket_watch`](https://polyhaven.com/a/pocket_watch) | 15,615 | 58×16×76 | 2.1 / 6.5 / 22.9 | PierreB3D | 6 nodes incl. three hands, button, ring; glass material. |
| [`vintage_pocket_watch`](https://polyhaven.com/a/vintage_pocket_watch) | 4,200 | 62×14×80 | 2.0 / 6.2 / 23.8 | Tal Swicegood | Simpler, 4.2k tris; inventory/held item. |
| [`mantel_clock_01`](https://polyhaven.com/a/mantel_clock_01) | 29,742 | 484×251×161 | 2.4 / 7.0 / 23.8 | Yann Kervran, Rico Cilliers | Office mantel clock. |
| [`vintage_grandfather_clock_01`](https://polyhaven.com/a/vintage_grandfather_clock_01) | 12,604 | 997×795×2191 | 2.4 / 7.1 / 23.6 | Yann Kervran, James Ray Cock | Landmark prop for a hub room. |
| [`digital_wrist_watch`](https://polyhaven.com/a/digital_wrist_watch) | 10,390 | 36×217×8 | 2.2 / 6.2 / 20.9 | Adrian C | Player wrist / HUD diegetic clock. |
| [`wooden_candlestick`](https://polyhaven.com/a/wooden_candlestick) | 3,328 | 98×100×220 | 8.4 / 14.8 / 39.1 | Josh Dean | **Partially melted candle with charred wick** on a turned wooden stick (SSS map) - burn-down/rewind puzzle. |
| [`brass_candleholders`](https://polyhaven.com/a/brass_candleholders) | 41,936 | 1053×365×835 | 9.5 / 31.7 / 115.1 | Tina | 3 brass holders with lit taper candles + flame material (13 textures; heavy, use 1k). |
| [`vintage_oil_lamp`](https://polyhaven.com/a/vintage_oil_lamp) | 7,208 | 220×220×802 | 2.1 / 6.6 / 23.3 | Monsta3D | Victorian oil lamp; separate flame and glass nodes. |
| [`carrot_cake`](https://polyhaven.com/a/carrot_cake) | 13,790 | 225×225×98 | 3.4 / 11.2 / 37.7 | Greg Zaal, James Ray Cock | Cake (fresh state). |
| [`strawberry_chocolate_cake`](https://polyhaven.com/a/strawberry_chocolate_cake) | 27,054 | 244×240×79 | 3.3 / 10.0 / 35.8 | Kuutti Siitonen | Cake with SSS map. |
| [`croissant`](https://polyhaven.com/a/croissant) | 1,990 | 200×76×62 | 2.1 / 6.9 / 21.6 | Greg Zaal, Dario Barresi | Small food item, 1,990 tris. |
| [`food_apple_01`](https://polyhaven.com/a/food_apple_01) | 7,012 | 98×96×85 | 0.5 / 1.2 / 3.6 | Oliver Harries | Fresh apple; pair with ambientCG `3DApple003` (rotten) for a rewind/advance pair. |
| [`potted_plant_01`](https://polyhaven.com/a/potted_plant_01) | 96,030 | 589×637×1351 | 6.3 / 9.0 / 19.3 | Rico Cilliers | 96k tris - decimate in Blender or use LODs; alpha-tested leaves. |
| [`potted_plant_02`](https://polyhaven.com/a/potted_plant_02) | 69,806 | 701×657×841 | 2.6 / 4.9 / 13.7 | Rico Cilliers | 70k tris, alpha leaves. |
| [`potted_plant_04`](https://polyhaven.com/a/potted_plant_04) | 6,097 | 170×186×268 | 2.1 / 6.3 / 19.0 | James Ray Cock | Small zebra haworthia in ceramic pot, 6k tris - cheapest desk plant. |
| [`pachira_aquatica_01`](https://polyhaven.com/a/pachira_aquatica_01) | 76,914 | 6869×997×1904 | 5.1 / 12.4 / 36.3 | Rob Tuytel, Rico Cilliers | Office money tree. |
| [`calathea_orbifolia_01`](https://polyhaven.com/a/calathea_orbifolia_01) | 16,688 | 2492×1194×424 | 1.9 / 5.7 / 20.3 | Rob Tuytel, Rico Cilliers | Leafy office plant, 17k tris. |
| [`book_encyclopedia_set_01`](https://polyhaven.com/a/book_encyclopedia_set_01) | 67,306 | 551×163×237 | 3.3 / 4.7 / 9.9 | John Malcolm | 20 separate book nodes. |
| [`binder_notebook`](https://polyhaven.com/a/binder_notebook) | 18,077 | 584×200×25 | 1.9 / 5.1 / 14.2 | DaDrood | Ring binder. |
| [`clipboard`](https://polyhaven.com/a/clipboard) | 6,176 | 229×337×42 | 1.8 / 6.8 / 28.3 | ProgrammerOnCoffee | Forms/paperwork carrier. |
| [`office_notepads`](https://polyhaven.com/a/office_notepads) | 666 | 1103×660×22 | 1.3 / 5.7 / 25.4 | Ulan Cabanilla | 666 tris of paper pads. |
| [`stationery_supplies`](https://polyhaven.com/a/stationery_supplies) | 4,412 | 302×84×164 | 2.0 / 7.3 / 28.9 | Mateusz Sadek | Desk stationery set. |
| [`vintage_stapler`](https://polyhaven.com/a/vintage_stapler) | 4,370 | 208×47×95 | 2.3 / 8.4 / 31.8 | Mateusz Sadek | Desk dressing. |
| [`postcard_set_01`](https://polyhaven.com/a/postcard_set_01) | 2,720 | 677×0×545 | 0.5 / 1.7 / 6.3 | James Ray Cock, Jurita Burger | Scatter-ready postcards with weathered paper edges (loose paper stand-in). |

### 2.7 Mirrors, frames, glass: Poly Haven (5)

| Slug (page: `https://polyhaven.com/a/<slug>`) | Tris | Size (mm, X×Y×Z) | glTF 1k / 2k / 4k (MB) | Author(s) | Why / notes |
|---|---:|---|---|---|---|
| [`ornate_mirror_01`](https://polyhaven.com/a/ornate_mirror_01) | 14,246 | 486×26×744 | 0.7 / 1.3 / 3.3 | James Ray Cock | Only mirror model; frame usable, replace the glass quad with our planar-reflection material. |
| [`hanging_picture_frame_01`](https://polyhaven.com/a/hanging_picture_frame_01) | 2,586 | 594×16×841 | 0.4 / 1.2 / 4.4 | James Ray Cock | Frame + artwork slot (swap artwork with bureau notices). |
| [`standing_picture_frame_01`](https://polyhaven.com/a/standing_picture_frame_01) | 1,634 | 201×100×250 | 0.4 / 1.4 / 5.1 | James Ray Cock | Desk frame with artwork slot and alpha map. |
| [`magnifying_glass_01`](https://polyhaven.com/a/magnifying_glass_01) | 7,240 | 132×27×272 | 0.5 / 1.2 / 3.8 | Nazar Borodavka | Lens prop (refraction test). |
| [`wine_bottles_01`](https://polyhaven.com/a/wine_bottles_01) | 28,848 | 676×81×331 | 3.9 / 12.3 / 43.5 | Rico Cilliers, Jurita Burger | Four glass bottles (12 textures). |

Real mirrors in the game are our own planar-reflection surfaces; these assets only supply frames and glass-bearing props.
For dirty glass and mirrors, the ambientCG `Fingerprints009` opacity/roughness overlay (2.2) is the useful part.

### 2.8 Decals, atlases, HDRIs, scanned food: ambientCG (16)

| Asset ID (page: `https://ambientcg.com/a/<id>`) | Type | Technique | Maps | Zip 1K / 2K (MB) | Use |
|---|---|---|---|---|---|
| [`Leaking012A`](https://ambientcg.com/a/Leaking012A) | decal | fully-procedural | color,disp,normal,rough,metal | 2.2 (1K-JPG) / 4.0 (2K-JPG) | Leak streak decal (has ANIMATED variants) under pipes. |
| [`Door001`](https://ambientcg.com/a/Door001) | decal | photogrammetry | color,disp,normal,rough,opacity,ao,metal | 2.6 (1K-JPG) / 6.3 (2K-JPG) | Photogrammetry door decal 80x200 cm - flat door faces. |
| [`Door002`](https://ambientcg.com/a/Door002) | decal | photogrammetry | color,disp,normal,rough,opacity,metal | 5.4 (1K-JPG) / 16.7 (2K-JPG) | Second door decal. |
| [`Tape001`](https://ambientcg.com/a/Tape001) | atlas | fully-procedural | color,disp,normal,rough,opacity | 1.7 (1K-JPG) / 2.5 (2K-JPG) | Tape atlas. |
| [`CardboardSet001`](https://ambientcg.com/a/CardboardSet001) | atlas | photogrammetry | color,disp,normal,rough,opacity,ao | 4.1 (1K-JPG) / 11.4 (2K-JPG) | Cardboard scraps atlas. |
| [`ScrewSet001`](https://ambientcg.com/a/ScrewSet001) | atlas | fully-procedural | color,disp,normal,rough,opacity,ao,metal | 4.7 (1K-JPG) / 13.3 (2K-JPG) | Screw/bolt atlas for panel details. |
| [`IndoorEnvironmentHDRI003`](https://ambientcg.com/a/IndoorEnvironmentHDRI003) | hdri | bracketed-panorama | - | 3.3 (1K) / 8.6 (2K) | Computer lab/office. |
| [`IndoorEnvironmentHDRI015`](https://ambientcg.com/a/IndoorEnvironmentHDRI015) | hdri | bracketed-panorama | - | 3.4 (1K) / 9.0 (2K) | Parking garage. |
| [`IndoorEnvironmentHDRI010`](https://ambientcg.com/a/IndoorEnvironmentHDRI010) | hdri | bracketed-panorama | - | 3.8 (1K) / 10.5 (2K) | Factory/bus hall. |
| [`DayEnvironmentHDRI106`](https://ambientcg.com/a/DayEnvironmentHDRI106) | hdri | bracketed-panorama | - | 4.1 (1K) / 11.2 (2K) | Concrete industrial garage. |
| [`3DApple002`](https://ambientcg.com/a/3DApple002) | 3d-model | photogrammetry | color,normal,rough,ao | 4.6 (LQ-1K-JPG) / 11.0 (LQ-2K-JPG) | Fresh apple (photogrammetry, OBJ). |
| [`3DApple003`](https://ambientcg.com/a/3DApple003) | 3d-model | photogrammetry | color,normal,rough,ao | 5.8 (LQ-1K-JPG) / 15.0 (LQ-2K-JPG) | **Rotten apple** - aged state of the same kind of object. OBJ imported in Godot 4.8 in this study. |
| [`3DCake001`](https://ambientcg.com/a/3DCake001) | 3d-model | photogrammetry | color,normal,ao | 4.6 (LQ-1K-JPG) / 14.0 (LQ-2K-JPG) | Cupcake/muffin. |
| [`3DPastry001`](https://ambientcg.com/a/3DPastry001) | 3d-model | photogrammetry | color,normal,ao | 4.1 (LQ-1K-JPG) / 13.4 (LQ-2K-JPG) | Croissant. |
| [`3DBread003`](https://ambientcg.com/a/3DBread003) | 3d-model | photogrammetry | color,normal,ao | 5.6 (LQ-1K-JPG) / 15.4 (LQ-2K-JPG) | Bread loaf. |
| [`3DCookie001`](https://ambientcg.com/a/3DCookie001) | 3d-model | photogrammetry | color,normal,ao | 5.5 (LQ-1K-JPG) / 19.5 (LQ-2K-JPG) | Cookie. |

### 2.9 Indoor HDRIs: Poly Haven (12)

| Slug (page: `https://polyhaven.com/a/<slug>`) | Max res | .hdr 1k / 2k / 4k (MB) | .exr 2k (MB) | Author(s) | Notes |
|---|---|---|---|---|---|
| [`empty_warehouse_01`](https://polyhaven.com/a/empty_warehouse_01) | 16k | 1.7 / 6.6 / 25.7 | 6.0 | Sergej Majboroda | Empty warehouse, cool fluorescent ceiling light. Imported in Godot 4.8 in this study. |
| [`boiler_room`](https://polyhaven.com/a/boiler_room) | 16k | 1.7 / 6.7 / 26.3 | 6.2 | Oliksiy Yakovlyev | Boiler room: high windows + cool lamps, low contrast. |
| [`industrial_pipe_and_valve_01`](https://polyhaven.com/a/industrial_pipe_and_valve_01) | 16k | 1.7 / 6.7 / 26.6 | 6.3 | Philip Modin | Dim industrial hall, strong warm overhead lamps, high contrast. |
| [`unfinished_office_night`](https://polyhaven.com/a/unfinished_office_night) | 16k | 1.4 / 5.8 / 23.7 | 3.4 | Sergej Majboroda | Bare white office at night, cool diffuse ceiling lights. |
| [`subway_entrance`](https://polyhaven.com/a/subway_entrance) | 16k | 1.7 / 6.9 / 27.3 | 6.5 | Greg Zaal | Subway entrance: cool fluorescents, tiled floor, stairs. |
| [`small_empty_room_3`](https://polyhaven.com/a/small_empty_room_3) | 16k | 1.5 / 6.1 / 24.5 | 4.4 | Sergej Majboroda | Small empty office: curtained window + cool LED panels. |
| [`garage`](https://polyhaven.com/a/garage) | 16k | 1.6 / 6.4 / 25.3 | 5.4 | Greg Zaal | Garage with warm fluorescent light, high contrast. |
| [`mosaic_tunnel`](https://polyhaven.com/a/mosaic_tunnel) | 16k | 1.7 / 6.6 / 26.0 | 6.2 | Greg Zaal, Rico Cilliers | Tiled tunnel, cool fluorescent ceiling glow. |
| [`dresden_station_night`](https://polyhaven.com/a/dresden_station_night) | 16k | 1.7 / 6.8 / 26.4 | 6.7 | Greg Zaal | Station hall at night, cool fluorescent lines. |
| [`hospital_room`](https://polyhaven.com/a/hospital_room) | 16k | 1.3 / 5.3 / 21.8 | 3.6 | Oliksiy Yakovlyev | Treatment room: cool clinical overhead lights. |
| [`workshop`](https://polyhaven.com/a/workshop) | 24k | 1.8 / 6.9 / 27.0 | 23.0 | Dimitrios Savva, Jarod Guest | Workshop: harsh fluorescent strips + warm lamps, high contrast. |
| [`vintage_measuring_lab`](https://polyhaven.com/a/vintage_measuring_lab) | 16k | 1.6 / 6.5 / 25.8 | 5.3 | Oliksiy Yakovlyev | Old measuring lab: skylight + cool fluorescent fill. |

The facility is underground, so an HDRI is never seen as sky. It is used for look-dev scenes and as the fallback reflection/ambient
source where no ReflectionProbe covers the camera. Ship **at most 3-4 HDRIs at 1k-2k**. Poly Haven has 114 indoor + artificial-light,
non-studio HDRIs in total `[V-local]`.

### 2.10 Gaps: not available as realistic CC0, to be modeled in-house

Checked with Poly Haven's `/search` endpoint, tag scans of all 522 models, and Sketchfab's CC0 filter `[V-local]`:

| Needed | Best CC0 match found | Plan |
|---|---|---|
| Lockers | Poly Haven `/search?q=locker` top hits are plastic crates (score 0.53); Sketchfab CC0: two 96-face padlocks | Model in Blender (box + bevels + vent louvres), texture with `green_metal_rust` / `PaintedMetal004` |
| Metal filing cabinet | `drawer_cabinet` (wood + black frame), `metal_office_desk` pedestals | Model; reuse the desk's drawer-front language and material |
| Interior doors (steel office door, fire door, hatch) | `rollershutter_door`, `large_castle_door`; ambientCG `Door001/002` are flat decals | Model; door leaf + frame + handle kit |
| Valves as separate interactables | Valve is one piece inside `modular_industrial_pipes_01` and `modular_pipes` | Split the valve mesh out in Blender; add wheel variants |
| Vents / grilles | Duct kits include "square inlet grilles" | Split out; `SheetMetal001` for perforated panels |
| Ice | ambientCG `Ice001-004` are lake-ice surfaces; Poly Haven has none | Procedural mesh + custom refraction shader (ice is a registered, colored object anyway) |
| Hourglass, sand timer | none (`/search?q=hourglass` best score 0.46, a lamp) | Model; signature prop, worth hand work |
| Swivel task chair, CRT terminal, sink, toilet, elevator, radiator | none | Model as needed |
| Loose paper sheets, forms, posters, signage | `office_notepads`, `clipboard`, `postcard_set_01`; ambientCG `Paper003` | Quads with `Paper003` + our own printed textures (image-generation pipeline, out of scope here) |

Brutalist architecture itself (walls, slabs, stairs, columns) is authored as modular geometry and tiled with the materials in 2.1/2.2;
no library sells that as CC0 in the quality we need.

---

## 3. Player / NPC character base

### 3.1 Options and exact license terms

| Option | License terms (source) | What you get | Realistic proportions | Verdict |
|---|---|---|---|---|
| **MPFB2** (MakeHuman Plugin for Blender) | Code GPL-3.0-or-later; **bundled assets CC0** (base mesh, proxies, targets, textures, clothes, rigs, poses); **output**: "the MakeHuman team makes no claim whatsoever over output such as: Exports to files (FBX, OBJ, DAE, MHX2...) ... We regard these things as your data" (https://github.com/makehumancommunity/mpfb2/blob/master/LICENSE.md) `[V-url]`. Same statement for core assets at https://static.makehumancommunity.org/about/license.html `[V-url]` | Parametric human, skins, clothes, several rigs, in Blender | **Yes** (anthropometric sliders) | **Recommended** |
| Quaternius Universal Base Characters | "Free to use in personal, educational and commercial projects. (CC0 License)" `[V-url]`. Free "Standard" zip (122 MB): 2 base models + 5 hairstyles; paid "Source" ($19.99): all base models, 20 hairstyles, rigged `.blend`, Godot 4.3 project `[V-url]` | ~13k-tri rigged humanoids, FBX/glTF | Tagged "Stylized" on itch.io `[V-url]`; "Regular" proportions are human-like but the surface style is clean/stylized `[U]` (not inspected) | Fallback / animation test dummy |
| Quaternius Universal Animation Library | CC0 `[V-url]`. Free "Standard": **45 animations** (15 MB); Pro/Source: 120+ `[V-url]`. Also listed on the Godot Asset Store (beta) as CC0 1.0, 14.54 MB `[V-url]` | Humanoid locomotion (8-way, root motion since v3.0), sitting, push, emotes; FBX/GLB | n/a | **Recommended animation source** |
| Microsoft Rocketbox | MIT `[V-url]` | 115 rigged avatars with visemes/FACS blendshapes, FBX | Yes | NPC fallback; needs the MIT notice |
| Blender Studio Human Base Meshes | CC0 `[U]` (secondary sources only) | Unrigged sculpt bases | Yes | Not a shortcut: no rig, no skin |
| Mixamo | `[U]` | - | - | Excluded from the repo |

**MakeHuman asset packs are not all CC0** (https://static.makehumancommunity.org/assets/assetpacks.html) `[V-url]`:

- **CC0, allowed:** MakeHuman system assets, Skins 01 (female), Skins 02 (male), Skins 03, System clothes materials 01, System hair materials 01,
  **Suits 01 (formal suits)**, Shirts 01, Pants 01, Shoes 01, Gloves 01, Glasses 01, Hats 01, Hair 01, Eyebrows 01, Eyelashes 01,
  Bodyparts 04 (nails) / 05 (beards), Arms 01 / Hands 01 targets, Poses 01-02, Visemes 01-02, Faceunits 01 (ARKit).
- **CC-BY, forbidden in this repo:** Shirts 02-03, Pants 02-03, Shoes 02-03, Suits 03, Hair 02-03, Dress 02-03, Skirts 02, Hats 03-04,
  Glasses 02, Equipment 02-03, Masks 02, Underwear 02-03, Bodyparts 02/03/06, Animal 02-04.

A bureaucrat in a suit can be dressed entirely from CC0 packs (Suits 01 + Shirts 01 + Pants 01 + Shoes 01 + Gloves 01 + Glasses 01).

### 3.2 Recommendation

**One MPFB2 body, used twice.**

1. Build the player body in MPFB2: CC0 skin (Skins 01/02), Suits 01 clothing, the **GameEngine** rig. MPFB's docs recommend that rig for
   export to external applications and note full Unity Mecanim compatibility for the variant without breast bones `[V-url]`, which means
   conventional humanoid bone names for Godot's auto-mapper.
2. Export glTF (`.glb`) from Blender. In Godot's import dialog set a `BoneMap` with `SkeletonProfileHumanoid`; enable
   *Rename Bones*, *Unique Node*, and *Overwrite Axis* (Godot 4.8 docs: this is the key option for sharing animations; use *Fix Silhouette* for
   A-pose rigs) `[V-url]` https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html
3. Import the Quaternius Universal Animation Library GLB with the same profile to get a shared `AnimationLibrary`.
4. **Full body** (third-person mesh): rendered only into mirror/planar-reflection passes and shadow passes, using a visibility layer the main camera culls.
5. **First-person arms**: the same mesh with the head, torso and legs deleted in Blender (keep clavicle to fingers, including the suit sleeve and
   glove/hand), on the same skeleton, drawn on a first-person layer. Because both meshes share one skeleton and one material set, the mirror image
   always matches the arms the player sees, including the chroma state of the T-01 tool in the hand.

Why not Quaternius as the body: its style is stylized, and the project renders a photographic monochrome image where skin and cloth shading
carry the realism. Why not Rocketbox: it needs the MIT notice and has a fixed look we do not control. Both remain useful as test dummies.

Unverified parts of this recommendation, to be closed by a one-hour spike before committing to it:

- MPFB 2.0.18 on Blender 5.3 `[U]`: extensions.blender.org lists `blender_version_min: 4.2.0`, no maximum, 45.9 MB, GPL-3.0-or-later `[V-local]`
  (read from `https://extensions.blender.org/api/v1/extensions/`). I did not install it, because installing third-party add-on code was outside this task.
- Godot auto-mapping of the GameEngine rig names `[U]`, and animation quality after retargeting UAL onto MPFB proportions `[U]`.
- MPFB base mesh polygon count and which proxy to use for the game mesh `[U]`.

---

## 4. Pipeline design

### 4.1 Layout

```
department-of-time/
├─ tools/assets/
│  ├─ manifest/                 # human-authored YAML, one file per domain (materials.yaml, props_office.yaml, ...)
│  ├─ manifest.lock.json        # generated: exact URLs, sizes, md5 (upstream), sha256 (ours)
│  ├─ fetch_assets.py           # resolve / fetch / verify / credits
│  ├─ process_assets.py         # runs the per-asset step list (below), parallel
│  ├─ steps/gltf_patch.py  steps/tex_process.py  steps/blender_process.py  steps/godot_import_presets.py
│  └─ README.md
├─ .asset-cache/                # git-ignored raw downloads (or $DOT_ASSET_CACHE, shared between worktrees)
├─ game/                        # Godot project
│  ├─ assets/
│  │  ├─ materials/<family>/<id>/   albedo.jpg normal.jpg orm.jpg  + <id>.tres  + *.import
│  │  ├─ props/<family>/<id>/       <id>.gltf <id>.bin textures/*.jpg          + *.import
│  │  ├─ env/hdri/                  *.hdr                                       + *.import
│  │  └─ characters/
│  └─ tools/import/post_import_prop.gd
├─ CREDITS.md                   # generated from the lock file
└─ .gitattributes               # LFS rules
```

Two rules keep the hierarchy honest: (1) nothing under `game/assets/` is edited by hand if it came from the manifest, it is regenerated;
(2) every third-party file under `game/assets/` is traceable to a lock entry (CI check: `fetch_assets.py audit`).

### 4.2 Manifest and lock file

Manifest entries (YAML; this is the schema proposed for the project):

```yaml
schema: 1
defaults:
  license: CC0-1.0
assets:
  - id: ph.model.metal_office_desk        # stable project-wide id: <source>.<kind>.<source_id>
    source: polyhaven                     # polyhaven | ambientcg | manual
    source_id: metal_office_desk
    kind: model                           # model | material | hdri | character
    variant: { format: gltf, resolution: 2k }
    target: props/office/metal_office_desk         # relative to game/assets/
    process: [gltf_patch, albedo_1k, import_presets]
    import: { light_baking: static_lightmaps, lightmap_texel_size: 0.05, collision: { metal_office_desk: convex } }
    chroma: runtime                       # runtime = keeps colour albedo and gets the chroma shader; never = pure set dressing
  - id: ph.tex.concrete_wall_008
    source: polyhaven
    source_id: concrete_wall_008
    kind: material
    variant: { format: jpg, resolution: 2k, maps: [Diffuse, nor_gl, arm] }
    target: materials/concrete/concrete_wall_008
    process: [albedo_1k, import_presets, make_material]
  - id: acg.mat.Concrete034
    source: ambientcg
    source_id: Concrete034
    kind: material
    variant: { attribute: 2K-JPG }
    target: materials/concrete/acg_concrete034
    keep_maps: [Color, NormalGL, Roughness, AmbientOcclusion, Metalness]   # everything else in the zip is dropped
    process: [unzip, pack_orm, albedo_1k, import_presets, make_material]
  - id: manual.model.locker_a             # in-house or hand-downloaded assets use the same schema
    source: manual
    kind: model
    files: [{ path: locker_a.glb, sha256: "<filled by `fetch_assets.py add`>" }]
    license: CC0-1.0
    authors: ["Department of Time team"]
    target: props/office/locker_a
```

Corrected by verifier: this block was originally introduced as "this exact file drove the test downloads in section 6". It is not that file.
The manifest kept in the scratch directory has five entries (desk, wall clock, `empty_warehouse_01`, `concrete_wall_008`, `Concrete034`) with the same
`id`/`source`/`source_id`/`kind`/`variant`/`target` fields, different `process` lists, no `import`, `chroma` or `keep_maps` keys and no `manual` entry.
The fetcher reads none of `process`, `import`, `chroma` or `keep_maps`, and has no code path for `source: manual` yet.

Lock entry as actually produced by the prototype (truncated to two files) `[V-local]`:

```json
"ph.model.metal_office_desk": {
  "source": "polyhaven", "source_id": "metal_office_desk", "kind": "model",
  "variant": {"format": "gltf", "resolution": "2k"},
  "license": "CC0-1.0", "title": "Metal Office Desk", "authors": ["Ulan Cabanilla"],
  "page": "https://polyhaven.com/a/metal_office_desk", "target": "props/office/metal_office_desk",
  "files": [
    {"path": "metal_office_desk_2k.gltf", "size": 13510,
     "md5": "f8b7985eb522e5c3508ccff43c05d922",
     "sha256": "4323f2e6cae9abb82146449b45445ee9446068c5a9b2ca23e018503b3b0af035",
     "url": "https://dl.polyhaven.org/file/ph-assets/Models/gltf/2k/metal_office_desk/metal_office_desk_2k.gltf"},
    {"path": "textures/metal_office_desk_nor_gl_2k.jpg", "size": 490814,
     "md5": "b4bd4cd202f44d16a26e70c3fb6e611c",
     "sha256": "25392e7682c43ca07abbbbe717388b9e6d40bbca663836916204f99ac0378d34",
     "url": "https://dl.polyhaven.org/file/ph-assets/Models/jpg/2k/metal_office_desk/metal_office_desk_nor_gl_2k.jpg"}
  ]
}
```

Why two files: the manifest is what a person reviews in a pull request ("we add a desk at 2k"); the lock pins bytes. Poly Haven supplies an
md5 per file, which the fetcher checks on first download; ambientCG supplies none, so the first download is trust-on-first-use and
every later one is checked against our sha256. Upstream replacing a file (Poly Haven's `files_hash` changes) shows up as a checksum failure
instead of a silent content change.

### 4.3 Fetcher (parallel, resumable, checksum-verified)

Prototype, run for real in this study (`resolve` -> `fetch` -> `verify` -> `credits`). Requires `requests` and `PyYAML` (both present on the dev machine).

```python
#!/usr/bin/env python3
"""Department of Time - asset fetcher (prototype).

  python fetch_assets.py resolve  manifest.yaml            # manifest -> manifest.lock.json (queries source APIs)
  python fetch_assets.py fetch    manifest.yaml --cache D  # parallel, resumable, checksum-verified download
  python fetch_assets.py verify   manifest.yaml --cache D  # re-hash everything in the cache
  python fetch_assets.py credits  manifest.yaml            # -> CREDITS.md

Cache layout: <cache>/<source>/<source_id>/<relative path as given by the source>.
"""
from __future__ import annotations
import argparse, concurrent.futures as cf, hashlib, json, os, sys, threading, time
from pathlib import Path
import requests, yaml

UA = "department-of-time-asset-fetcher/0.1"
PH_API = "https://api.polyhaven.com"
ACG_API = "https://ambientcg.com/api/v3/assets"
_tls = threading.local()

def session() -> requests.Session:
    if not hasattr(_tls, "s"):
        _tls.s = requests.Session()
        _tls.s.headers["User-Agent"] = UA
    return _tls.s

def get_json(url: str, **params):
    for attempt in range(5):
        try:
            r = session().get(url, params=params or None, timeout=60)
            r.raise_for_status()
            return r.json()
        except (requests.RequestException, ValueError):
            if attempt == 4:
                raise
            time.sleep(2 ** attempt)

# ---------------------------------------------------------------- resolvers
def resolve_polyhaven(a: dict) -> dict:
    sid, v = a["source_id"], a["variant"]
    files_api = get_json(f"{PH_API}/files/{sid}")
    info = get_json(f"{PH_API}/info/{sid}")
    res, fmt = v["resolution"], v["format"]
    out = []
    def add(path, node):
        out.append({"path": path, "url": node["url"], "size": node["size"], "md5": node["md5"]})
    if a["kind"] == "model":
        node = files_api[fmt][res][fmt]
        add(os.path.basename(node["url"]), node)
        for rel, inc in node.get("include", {}).items():
            add(rel, inc)
    elif a["kind"] == "hdri":
        node = files_api["hdri"][res][fmt]
        add(os.path.basename(node["url"]), node)
    elif a["kind"] == "material":
        for m in v["maps"]:
            node = files_api[m][res][fmt]
            add(os.path.basename(node["url"]), node)
    return {"page": f"https://polyhaven.com/a/{sid}", "title": info["name"],
            "authors": sorted(info.get("authors", {})), "files": out}

def resolve_ambientcg(a: dict) -> dict:
    sid, attr = a["source_id"], a["variant"]["attribute"]
    d = get_json(ACG_API, id=sid, include="title,downloads")
    asset = d["assets"][0]
    dl = next(x for x in asset["downloads"] if x["attributes"] == attr)
    return {"page": f"https://ambientcg.com/a/{sid}", "title": asset["title"], "authors": ["ambientCG (Lennart Demes)"],
            "files": [{"path": f"{sid}_{attr}.{dl['extension']}", "url": dl["url"], "size": dl["size"]}]}

RESOLVERS = {"polyhaven": resolve_polyhaven, "ambientcg": resolve_ambientcg}

# ---------------------------------------------------------------- download
def hash_file(p: Path, algos=("sha256", "md5")) -> dict:
    hs = {a: hashlib.new(a) for a in algos}
    with open(p, "rb") as f:
        while chunk := f.read(1 << 20):
            for h in hs.values():
                h.update(chunk)
    return {a: h.hexdigest() for a, h in hs.items()}

def download(f: dict, dest: Path) -> str:
    """Returns 'cached' | 'downloaded'. Resumes dest.part with an HTTP Range request."""
    if dest.exists() and dest.stat().st_size == f["size"]:
        h = hash_file(dest)
        if (not f.get("sha256") or h["sha256"] == f["sha256"]) and (not f.get("md5") or h["md5"] == f["md5"]):
            f.setdefault("sha256", h["sha256"])
            return "cached"
        dest.unlink()
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    for attempt in range(5):
        have = part.stat().st_size if part.exists() else 0
        if have > f["size"]:
            part.unlink(); have = 0
        try:
            if have < f["size"]:
                hdr = {"Range": f"bytes={have}-"} if have else {}
                with session().get(f["url"], headers=hdr, stream=True, timeout=120) as r:
                    if have and r.status_code != 206:   # server ignored Range -> restart
                        have = 0
                    r.raise_for_status()
                    with open(part, "ab" if have else "wb") as out:
                        for chunk in r.iter_content(1 << 18):
                            out.write(chunk)
            if part.stat().st_size != f["size"]:
                raise IOError(f"size mismatch {part.stat().st_size} != {f['size']}")
            h = hash_file(part)
            if f.get("md5") and h["md5"] != f["md5"]:
                part.unlink(); raise IOError("md5 mismatch vs source API")
            if f.get("sha256") and h["sha256"] != f["sha256"]:
                part.unlink(); raise IOError("sha256 mismatch vs lock file")
            f["sha256"] = h["sha256"]
            os.replace(part, dest)
            return "downloaded"
        except (requests.RequestException, IOError) as e:
            if attempt == 4:
                raise
            time.sleep(2 ** attempt)

# ---------------------------------------------------------------- commands
def load(manifest: Path):
    m = yaml.safe_load(manifest.read_text(encoding="utf-8"))
    lock_path = manifest.with_suffix(".lock.json")
    lock = json.loads(lock_path.read_text(encoding="utf-8")) if lock_path.exists() else {"schema": 1, "assets": {}}
    return m, lock, lock_path

def save_lock(lock, lock_path):
    lock_path.write_text(json.dumps(lock, indent=2, sort_keys=True) + "\n", encoding="utf-8")

def cmd_resolve(args):
    m, lock, lock_path = load(args.manifest)
    todo = [a for a in m["assets"] if args.force or a["id"] not in lock["assets"]
            or lock["assets"][a["id"]].get("variant") != a["variant"]]
    def work(a):
        r = RESOLVERS[a["source"]](a)
        r.update(source=a["source"], source_id=a["source_id"], kind=a["kind"], variant=a["variant"],
                 license=a.get("license", m["defaults"]["license"]), target=a["target"])
        return a["id"], r
    with cf.ThreadPoolExecutor(args.jobs) as ex:
        for aid, r in ex.map(work, todo):
            lock["assets"][aid] = r
            print(f"resolved {aid}: {len(r['files'])} files, {sum(f['size'] for f in r['files'])/1e6:.2f} MB")
    for stale in set(lock["assets"]) - {a["id"] for a in m["assets"]}:
        del lock["assets"][stale]
    save_lock(lock, lock_path)

def cmd_fetch(args):
    m, lock, lock_path = load(args.manifest)
    jobs = []
    for aid, a in lock["assets"].items():
        for f in a["files"]:
            jobs.append((aid, f, args.cache / a["source"] / a["source_id"] / f["path"]))
    t0 = time.time(); stats = {"cached": 0, "downloaded": 0}; nbytes = 0
    with cf.ThreadPoolExecutor(args.jobs) as ex:
        futs = {ex.submit(download, f, dest): (aid, f) for aid, f, dest in jobs}
        for fut in cf.as_completed(futs):
            aid, f = futs[fut]
            st = fut.result()          # raises -> non-zero exit, .part files are kept for resume
            stats[st] += 1
            nbytes += f["size"] if st == "downloaded" else 0
    save_lock(lock, lock_path)        # now carries sha256 for every file
    print(f"{stats} bytes_downloaded={nbytes/1e6:.2f}MB in {time.time()-t0:.1f}s")

def cmd_verify(args):
    m, lock, _ = load(args.manifest)
    bad = 0
    for aid, a in lock["assets"].items():
        for f in a["files"]:
            p = args.cache / a["source"] / a["source_id"] / f["path"]
            ok = p.exists() and hash_file(p, ("sha256",))["sha256"] == f.get("sha256")
            bad += not ok
            if not ok:
                print("BAD", aid, f["path"])
    print("verify:", "OK" if not bad else f"{bad} bad files")
    sys.exit(1 if bad else 0)

def cmd_credits(args):
    m, lock, _ = load(args.manifest)
    lines = ["# Third-party assets", "",
             "Generated by `tools/assets/fetch_assets.py credits` - do not edit by hand.", "",
             "| Asset | Source | Author(s) | License | Link |", "|---|---|---|---|---|"]
    for aid, a in sorted(lock["assets"].items(), key=lambda kv: (kv[1]["source"], kv[1]["title"])):
        lines.append(f"| {a['title']} | {a['source']} | {', '.join(a['authors'])} | {a['license']} | {a['page']} |")
    out = args.manifest.with_name("CREDITS.md")
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("wrote", out)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["resolve", "fetch", "verify", "credits"])
    ap.add_argument("manifest", type=Path)
    ap.add_argument("--cache", type=Path, default=Path(".asset-cache"))
    ap.add_argument("--jobs", type=int, default=8)
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()
    {"resolve": cmd_resolve, "fetch": cmd_fetch, "verify": cmd_verify, "credits": cmd_credits}[args.cmd](args)

if __name__ == "__main__":
    main()
```

Measured behaviour `[V-local]`:

| Run | Result |
|---|---|
| `resolve` (4 assets) | 10 files, 30.02 MB planned |
| `fetch --jobs 8`, cold | `{'cached': 0, 'downloaded': 10}`, 30.02 MB in 4.3 s |
| `fetch` again | `{'cached': 10, 'downloaded': 0}` in 0.0 s (size + md5 + sha256 re-checked) |
| Truncate a 6.58 MB `.hdr` to a 3.0 MB `.part`, `fetch` | `{'cached': 9, 'downloaded': 1}`; resumed with `Range: bytes=3000000-`, final sha256 matched |
| `verify` | `verify: OK` |

Still to add for production: `audit` (every binary under `game/assets` maps to a lock entry), `--only <id-glob>`, a polite global
rate limit (2-4 requests/s to the APIs; file downloads go to the CDN), and `add` for manual assets.

### 4.4 Who does which processing step

Everything in the "Godot importer" rows was produced by `Godot_v4.8-stable_win64_console.exe --headless --path <dir> --import` on the
downloaded Poly Haven desk and inspected from GDScript `[V-local]`.

| Step | Done by | How it is switched on | Result measured on `metal_office_desk` (6,898 tris, 9 meshes) |
|---|---|---|---|
| Tangents | **Godot importer** | `meshes/ensure_tangents=true` (default) | `ARRAY_FORMAT_TANGENT` present on all surfaces |
| Mesh LODs | **Godot importer** | `meshes/generate_lods=true` (default) | main mesh 4,186 -> 2,092 -> 1,046 -> 522 tris (3 LODs); drawers 368 -> 184 -> 92 -> 44 |
| Shadow meshes | **Godot importer** | `meshes/create_shadow_meshes=true` (default) | `shadow_mesh != null` on all 9 meshes |
| Lightmap UV2 | **Godot importer** | `meshes/light_baking=2` (Static Lightmaps) + `meshes/lightmap_texel_size` | default `light_baking=1` gave **no UV2**; with `2` and texel size 0.05: UV2 present, `lightmap_size_hint` 118x118 (main), 46x42 (drawer). Verifier addition: the unwrap also re-splits the mesh, so counts differ from the other rows: main mesh 4,122 tris / 3,551 vertices instead of 4,186 / 3,134, LODs 2,060 / 1,030 / 490, scene total 6,834 tris |
| Collision shapes | **Godot importer** | `_subresources.nodes["PATH:<node>"] = {"generate/physics": true, "physics/shape_type": N}` | `shape_type 1` -> `StaticBody3D` + `ConvexPolygonShape3D`; `shape_type 3` -> `BoxShape3D` |
| Post-import logic | **Godot importer** | `import_script/path="res://tools/import/post_import_prop.gd"` (`EditorScenePostImport`) | hook ran in headless import, set metadata on 9 meshes |
| Texture VRAM compression + mipmaps | **Godot importer** | `compress/mode=2`, `mipmaps/generate=true` in the texture sidecar | DXT1 / RGTC_RG / BPTC_RGBFU as expected (4.5) |
| Texture downscale | **Godot importer** (`process/size_limit`) or our tool | `process/size_limit=1024` | 2K diffuse imported as 1024x1024 DXT1, 699,064 bytes. We still downscale before commit so the repo does not carry the 2K file |
| DirectX -> OpenGL normals | **Godot importer** | `process/normal_map_invert_y=true` | not needed: both sources ship GL normals |
| glTF fix-ups (AO slot, culling) | **our `gltf_patch.py`** | JSON edit | `ao_enabled` false -> true, `cull_mode` 2 (disabled) -> 0 (back) |
| ORM packing for ambientCG | **our `tex_process.py`** | Pillow | 2048x1024 ORM JPG in 0.12 s |
| Material resources (`.tres`) | **our tool** (text template) | - | one `ORMMaterial3D`/shader material per material id |
| Heavy decimation (photoscans > ~30k tris), re-origin, splitting valves/grilles, OBJ -> GLB, characters | **Blender headless** | `blender --background --factory-startup --python ...` | 6,898 -> 3,448 tris, re-origin, GLB export: 1.3 s script, 4.1 s wall (corrected by verifier: originally 8.0 s / 23 s, not reproduced) |
| Lightmap **baking** itself | Godot `LightmapGI` | editor, needs a GPU | out of scope here (lighting report) |

Other facts established on the way `[V-local]`:

- A **partial `.import` file** (only `[remap] importer=...` and the `[params]` we care about) is accepted; Godot fills in the rest and adds the `uid`.
- `[importer_defaults]` in `project.godot` works in headless import, for both `texture={...}` and `scene={...}`. It is a good safety net
  (VRAM compression + mipmaps for anything dropped into the project), but it cannot mark normal maps.
- Godot's own LOD generation only reduces index counts; it never touches textures or materials. A 96k-tri potted plant is still 96k at LOD0, so
  props above ~30k tris get a Blender decimation pass first.

### 4.5 Texture import presets (the part that is easy to get wrong)

**Finding.** After a headless import with no sidecars, every texture had `compress/mode=0` (Lossless), `mipmaps/generate=false`,
`compress/normal_map=0` (Detect) `[V-local]`. The documented "Detect 3D" behaviour (https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html, Godot 4.8)
re-imports a texture as VRAM-compressed with mipmaps once it is *seen in a 3D scene*, which only happens when the editor renders it `[V-url]`.
On a server or in CI that never happens. And with VRAM compression forced by `[importer_defaults]` but normal-map detection left on "Detect",
the desk's normal map came out as **DXT1 (format 17) instead of RGTC_RG (format 21)** `[V-local]`.

So the pipeline writes the sidecar for every texture, by filename role:

| Role (filename pattern) | Sidecar parameters | Resulting GPU format | 2K bytes incl. mips | 1K bytes |
|---|---|---|---:|---:|
| albedo (`_diff`, `_Color`) | `compress/mode=2`, `mipmaps/generate=true`, `compress/normal_map=2`, `detect_3d/compress_to=0` | DXT1 / BC1 (17) | 2,796,216 | 699,064 |
| normal (`_nor_gl`, `_NormalGL`) | as above but `compress/normal_map=1` | RGTC_RG / BC5 (21) | 5,592,432 | ~1,398,000 (calc.) |
| ORM / ARM (`_arm`, `_orm`) | as albedo | DXT1 / BC1 (17) | 2,796,216 | 699,064 |
| hero albedo, opt-in | `compress/high_quality=true` | BPTC_RGBA / BC7 (22) | 5,592,432 | 1,398,128 |
| HDRI (`.hdr`) | `compress/mode=2`, `mipmaps/generate=true` | BPTC_RGBFU / BC6H (24) | 2,796,240 (2048x1024) | - |
| HDRI while iterating | `compress/mode=3` | RGBE9995 (16), uncompressed | 11,184,812 (2048x1024) | - |

All byte counts were read back with `Texture2D.get_image().get_data().size()` in Godot 4.8 except the one marked "calc." `[V-local]`.

Per material set: **1K albedo + 2K normal + 2K ORM = 9.09 MB**; all-2K = 11.19 MB; all-1K = 2.80 MB.
Assuming a 1.5 GB texture budget on the integrated GPU (an assumption, the iGPU shares the 20 GB system RAM), that is about 160 unique 2K sets
in memory at once, far more than one level needs. The limit that matters is the repository, not VRAM.

Import time on the 6-core laptop `[V-local]`: editor start with nothing to import 4.1 s; 24 x 2K textures (12 BC5 + 12 BC1) 7.8 s including that start-up, i.e.
**~0.16 s each**; one 2K BC7 texture ~3 s (6.9 s wall); **one 2K BC6H HDRI ~20 s** (23.7, 23.9 and 26.6 s wall in three runs); the same HDRI as RGBE9995 ~1.6 s
(5.7 s wall). The HDR import prints two harmless
warnings (`Ignoring unsupported header information in HDR: GAMMA=1.` and `PRIMARIES=0 0 0 0 0 0 0 0.`).

Corrected by verifier: this paragraph originally gave 9.4 s start-up, 20.0 s for the 24 textures (~0.45 s each), ~8 s for BC7, 70-100 s for the BC6H HDRI
and ~3 s for RGBE9995. None of those reproduced. The values above were re-measured on the same laptop with Godot 4.8-stable at about 12% background CPU load;
the originals were probably taken while other jobs held the cores. The ranking is unchanged: BC6H is still by far the slowest import step.

Sidecar writer (prototype; it rewrote 12 sidecars in the test project and the re-import produced the formats above):

```python
"""Rewrite Godot texture .import sidecars by filename role (prototype of tools/assets/godot_import_presets.py)."""
import re, sys
from pathlib import Path
ROLE_RULES = [  # (regex on file name, role)
    (r"(_nor_gl|_NormalGL)", "normal"),
    (r"(_nor_dx|_NormalDX)", "normal_dx"),
    (r"(_diff|_Color|_albedo|_basecolor)", "albedo"),
    (r"(_arm|_orm)", "orm"),
    (r"(_rough|_Roughness|_metal|_Metalness|_ao|_AmbientOcclusion|_disp|_Displacement|_opacity|_Opacity)", "mask"),
    (r"\.(hdr|exr)$", "hdri"),
]
PRESETS = {
    "albedo":    {"compress/mode": 2, "mipmaps/generate": "true", "compress/normal_map": 2, "detect_3d/compress_to": 0},
    "orm":       {"compress/mode": 2, "mipmaps/generate": "true", "compress/normal_map": 2, "detect_3d/compress_to": 0},
    "mask":      {"compress/mode": 2, "mipmaps/generate": "true", "compress/normal_map": 2, "detect_3d/compress_to": 0, "compress/channel_pack": 1},
    "normal":    {"compress/mode": 2, "mipmaps/generate": "true", "compress/normal_map": 1, "detect_3d/compress_to": 0},
    "normal_dx": {"compress/mode": 2, "mipmaps/generate": "true", "compress/normal_map": 1, "detect_3d/compress_to": 0, "process/normal_map_invert_y": "true"},
    "hdri":      {"compress/mode": 2, "compress/high_quality": "true", "mipmaps/generate": "true", "detect_3d/compress_to": 0},
}
def role_of(name):
    for rx, role in ROLE_RULES:
        if re.search(rx, name):
            return role
    return None
root = Path(sys.argv[1]); size_limit_albedo = int(sys.argv[2]) if len(sys.argv) > 2 else 0
for imp in root.rglob("*.import"):
    src = imp.name[:-len(".import")]
    role = role_of(src)
    if not role or 'importer="texture"' not in imp.read_text(encoding="utf-8"):
        continue
    txt = imp.read_text(encoding="utf-8")
    params = dict(PRESETS[role])
    if role == "albedo" and size_limit_albedo:
        params["process/size_limit"] = size_limit_albedo
    for k, v in params.items():
        txt, n = re.subn(rf"^{re.escape(k)}=.*$", f"{k}={v}", txt, flags=re.M)
        assert n == 1, (imp, k)
    imp.write_text(txt, encoding="utf-8", newline="\n")
    print(f"{role:9s} {imp.relative_to(root)}")
```

Commit the `.import` files (they are small text and contain the stable `uid`); never commit `game/.godot/`.

### 4.6 glTF patch step

All 18 probed Poly Haven glTFs lack `occlusionTexture`, and 36 of their 37 materials are double-sided (corrected by verifier: originally "every material").
The fix is a JSON edit, no Blender:

```python
import json, sys
def patch_gltf(path, keep_double_sided=("leaves", "cloth", "paper", "flame", "cable")):
    g = json.load(open(path, encoding="utf-8"))
    for m in g.get("materials", []):
        mr = m.get("pbrMetallicRoughness", {}).get("metallicRoughnessTexture")
        if mr and "occlusionTexture" not in m:          # ARM texture: R = AO, G = roughness, B = metal
            m["occlusionTexture"] = {"index": mr["index"]}
        if not any(k in m.get("name", "").lower() for k in keep_double_sided) and m.get("alphaMode", "OPAQUE") == "OPAQUE":
            m["doubleSided"] = False
    json.dump(g, open(path, "w", encoding="utf-8"), separators=(",", ":"))
if __name__ == "__main__":
    for p in sys.argv[1:]: patch_gltf(p)
```

Effect measured in Godot 4.8 `[V-local]`: before `ao=false, cull=2`; after `ao=true, ao_texture_channel=0 (R), cull=0`.
Roughness (G) and metallic (B) were already read from the ARM texture. Keep `.gltf` + `.bin` + external JPGs rather than `.glb`: text diffs
of the patch are reviewable and the textures get their own sidecars.

Materials named `*_glass` are replaced at post-import by our glass material (imported glass is plain alpha: `transparency=4`,
`albedo.a=0.4`, no refraction).

Corrected by verifier: "plain alpha" holds for 5 of the 6 glass materials in the probe set. The match must be case-insensitive
(`alarm_clock_01_Glass`), and for transmission-only glass (`hanging_industrial_lamp_glass`) the replacement is mandatory rather than cosmetic: it has no
`alphaMode`, so Godot imports it opaque, and the patch above also switches its `doubleSided` off because it only exempts non-OPAQUE materials.

### 4.7 Blender headless step

Only for the cases in 4.4. Verified on Blender 5.3.0 (`bpy.ops.import_scene.gltf`, `DECIMATE` modifier, `bpy.ops.export_scene.gltf` with
`export_format="GLB"`, `export_image_format="NONE"`) `[V-local]`:

```python
"""Headless Blender step (prototype).  Usage:
  blender --background --factory-startup --python blender_process.py -- <in.gltf> <out.glb> [--decimate 0.5] [--weld 0.0001] [--origin bottom]
Only does what Godot's importer cannot: destructive cleanup, heavy decimation, re-origin, GLB repack.
LODs / UV2 / tangents / shadow meshes / texture compression are left to Godot.
"""
import bpy, sys, time, argparse, bmesh
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
ap = argparse.ArgumentParser()
ap.add_argument("src"); ap.add_argument("dst")
ap.add_argument("--decimate", type=float, default=1.0)
ap.add_argument("--weld", type=float, default=0.0)
ap.add_argument("--origin", choices=["keep", "bottom"], default="keep")
ap.add_argument("--embed-images", action="store_true")
a = ap.parse_args(argv)

t0 = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a.src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
tris_before = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
for o in meshes:
    bpy.context.view_layer.objects.active = o
    if a.weld > 0:
        bm = bmesh.new(); bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=a.weld)
        bm.to_mesh(o.data); bm.free()
    if a.decimate < 1.0:
        m = o.modifiers.new("dot_decimate", "DECIMATE")
        m.ratio = a.decimate
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
    for mat in o.data.materials:
        if mat:
            mat.use_backface_culling = True          # -> glTF doubleSided:false
if a.origin == "bottom" and meshes:
    lo = Vector((min((o.matrix_world @ Vector(c)).x for o in meshes for c in o.bound_box),
                 min((o.matrix_world @ Vector(c)).y for o in meshes for c in o.bound_box),
                 min((o.matrix_world @ Vector(c)).z for o in meshes for c in o.bound_box)))
    hi = Vector((max((o.matrix_world @ Vector(c)).x for o in meshes for c in o.bound_box),
                 max((o.matrix_world @ Vector(c)).y for o in meshes for c in o.bound_box), lo.z))
    shift = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for o in bpy.context.scene.objects:
        if o.parent is None:
            o.location -= shift
tris_after = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
bpy.ops.export_scene.gltf(filepath=a.dst, export_format="GLB" if a.dst.endswith(".glb") else "GLTF_SEPARATE",
                          export_image_format="AUTO" if a.embed_images else "NONE",
                          export_apply=True, export_yup=True, export_tangents=False, export_animations=True)
print(f"[blender_process] {a.src} tris {tris_before} -> {tris_after} in {time.time()-t0:.2f}s (Blender {bpy.app.version_string})")
```

```
blender.exe --background --factory-startup --python blender_process.py -- in.gltf out.glb --decimate 0.5 --origin bottom
[blender_process] ...metal_office_desk_2k.gltf tris 6898 -> 3448 in 7.98s (Blender 5.3.0)      # wall time 23 s incl. start-up
```

Corrected by verifier: the script as printed above runs unchanged on Blender 5.3.0 and gives the same 6898 -> 3448, but in 1.30 s (4.1 s wall
including start-up), not 7.98 s / 23 s.

Collapse decimation damages UV seams on hard-surface props; use it for organic scans (plants, food, cloth). For hard-surface kits prefer the
shipped topology plus Godot's LODs. ambientCG OBJ models are small enough (998 faces at LQ) to import into Godot directly.

### 4.8 Texture step (Pillow + numpy)

```python
"""Texture steps that are cheaper outside Godot/Blender (Pillow + numpy). Prototype.
  resize       : Lanczos downscale (albedo 2K -> 1K)
  luminance    : linear-light Rec.709 luminance, re-encoded to sRGB, saved as 8-bit single channel
  pack_orm     : (AO, Roughness, Metalness) -> one RGB image (glTF/Godot ORM convention: R=AO G=rough B=metal)
"""
import sys, time
from pathlib import Path
import numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS = None

def srgb_to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def linear_to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)

def resize(src, dst, size, quality=90):
    im = Image.open(src); im = im.resize((size, size * im.height // im.width), Image.LANCZOS)
    im.save(dst, quality=quality, subsampling=0) if str(dst).endswith(".jpg") else im.save(dst, optimize=True)

def luminance(src, dst, size=None, quality=90):
    im = Image.open(src).convert("RGB")
    if size: im = im.resize((size, size * im.height // im.width), Image.LANCZOS)
    a = srgb_to_linear(np.asarray(im, dtype=np.float32) / 255.0)
    y = a @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    out = Image.fromarray(np.clip(linear_to_srgb(y) * 255.0 + 0.5, 0, 255).astype(np.uint8), "L")
    out.save(dst, quality=quality) if str(dst).endswith(".jpg") else out.save(dst, optimize=True)

def pack_orm(dst, rough, ao=None, metal=None, quality=92):
    r = Image.open(rough).convert("L")
    o = Image.open(ao).convert("L").resize(r.size) if ao else Image.new("L", r.size, 255)
    m = Image.open(metal).convert("L").resize(r.size) if metal else Image.new("L", r.size, 0)
    Image.merge("RGB", (o, r, m)).save(dst, quality=quality, subsampling=0)

if __name__ == "__main__":
    c = Path(sys.argv[1]); out = Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
    t = time.time()
    d = c / "polyhaven/concrete_wall_008/concrete_wall_008_diff_2k.jpg"
    resize(d, out / "concrete_wall_008_diff_1k.jpg", 1024)
    luminance(d, out / "concrete_wall_008_lum_1k.jpg", 1024)
    luminance(d, out / "concrete_wall_008_lum_2k.jpg")
    luminance(d, out / "concrete_wall_008_lum_1k.png", 1024)
    print(f"4 albedo variants in {time.time()-t:.2f}s")
    for p in sorted(out.iterdir()):
        im = Image.open(p); print(f"  {p.name}: {im.size} mode={im.mode} {p.stat().st_size/1e6:.3f} MB")
    print(f"  (source) {d.name}: {d.stat().st_size/1e6:.3f} MB")
```

Measured `[V-local]`: four albedo variants from a 2K JPG in 2.1 s; 2K -> 1K Lanczos re-encode at quality 90 / 4:4:4 turned the
2,666,189-byte Poly Haven diffuse into 227 KB.

### 4.9 Using the 32-core server

The work is embarrassingly parallel per asset. Realistic division of labour:

| Stage | Bound by | On the server |
|---|---|---|
| `fetch` | network; CDN-friendly | `--jobs 16`; hours of 4K/8K source material can be cached there without touching the repo |
| `tex_process`, `gltf_patch` | CPU, 1 core per image | `ProcessPoolExecutor(max_workers=30)` over assets |
| `blender_process` | CPU, one process per asset | ~28 Blender processes in parallel (`--background --factory-startup`); RAM per process not measured |
| Godot `--headless --import` | CPU; imports run in parallel inside one editor process (24 x 2K textures added 3.7 s on 6 cores; corrected by verifier, originally "one 2K texture added 1.2-2.1 s, 24 of them added 10.6 s") `[V-local]` | one process per project; BC6H/BC7 encodes are where the cores pay off |
| Baking in Blender (high->low normal bakes for decimated scans, AO) | Cycles CPU | well suited; submit per asset |
| Godot `LightmapGI` bake | GPU compute | **not** a CPU-server job unless a software Vulkan driver works `[U]`; treat as a workstation task (see lighting report) |
| Export (`--export-release` / `--export-pack`) | CPU | fine headless `[U]` (not run here) |

Driver sketch: `process_assets.py --jobs 30 --only 'ph.model.*'` builds a DAG per asset from its `process:` list, hashes
(inputs' sha256 + step version + parameters) into a stamp file and skips up-to-date steps, so re-runs on the laptop are incremental and the
server's output matches a local run as long as tool versions are pinned (design intent, not tested). The server pushes processed files as a normal LFS commit (or a PR), nothing more exotic.
Do not copy `.godot/imported/` between machines as a matter of course; it is a cache. Re-importing the whole candidate set from scratch is
roughly three minutes on the laptop by the measured rates (about 450 textures at 0.16 s plus four BC6H HDRIs at about 20 s; scene imports not counted).
Corrected by verifier: originally "roughly ten minutes" from 0.45 s per texture and 70-100 s per HDRI.

### 4.10 Credits

CC0 needs no attribution, but both libraries ask for credit and a public repo should show provenance. `fetch_assets.py credits` writes
`CREDITS.md` from the lock (output of the prototype) `[V-local]`:

```
| Asset | Source | Author(s) | License | Link |
|---|---|---|---|---|
| Concrete 034 | ambientcg | ambientCG (Lennart Demes) | CC0-1.0 | https://ambientcg.com/a/Concrete034 |
| Concrete Wall 008 | polyhaven | Charlotte Baglioni, Dario Barresi | CC0-1.0 | https://polyhaven.com/a/concrete_wall_008 |
| Empty Warehouse 01 | polyhaven | Sergej Majboroda | CC0-1.0 | https://polyhaven.com/a/empty_warehouse_01 |
| Metal Office Desk | polyhaven | Ulan Cabanilla | CC0-1.0 | https://polyhaven.com/a/metal_office_desk |
```

Poly Haven author names come from `/info/<slug>.authors`. The same data should feed an in-game credits screen, and any non-CC0 item
(e.g. MIT Rocketbox, fonts) gets its full notice in `THIRD_PARTY_LICENSES/`. A CI job fails if a lock entry has a license outside an allow-list
(`CC0-1.0`, `MIT`, `OFL-1.1`) or if `CREDITS.md` is stale.

### 4.11 Repository size strategy

Facts `[V-url]`:

- GitHub blocks files over 100 MiB, warns over 50 MiB, recommends repositories under 1 GB and "strongly" under 5 GB
  (https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github).
- Git LFS on GitHub Free/Pro (and free organizations): **10 GiB storage and 10 GiB bandwidth per month**. Every LFS download counts, including
  GitHub Actions and source archives, and **forks and their pulls count against the parent repository**. When bandwidth runs out with no payment
  method, LFS is disabled for the account until the next month (https://docs.github.com/en/billing/concepts/product-billing/git-lfs).

For a public repo the bandwidth line is the real limit: at 1 GB of LFS content, ten full clones in a month (people, forks, CI) exhaust it.

**Recommendation: three tiers.**

| Tier | Content | Where | Size target |
|---|---|---|---|
| A. Game-ready | What Godot needs to open and run: patched glTF + bin, 1K/2K JPG maps, `.hdr` at 1-2k, `.tres`, `.import` | **Git LFS** under `game/assets/` (text files `.gltf`, `.tres`, `.import` in plain git) | <= 1.5 GiB for the whole game; CI fails above 2 GiB |
| B. Raw upstream | Zips, 4K/8K maps, `.blend`, anything rebuildable | **Not in git.** `.asset-cache/` rebuilt by `fetch_assets.py fetch` from the lock | unlimited, local/server |
| C. Insurance mirror | A `tar.zst` of tier B for the current lock | GitHub Release asset or the server; refreshed when the lock changes | whatever B is (bandwidth for release assets is not part of the LFS quota `[U]`) |

Estimated tier A if every candidate in section 2 were shipped: 70 models as served at 1k albedo / 2k normal+ARM are 419 MB, the 20 Poly Haven
materials 116 MB, the 35 ambientCG materials about 350 MB (their 2K zips total 703 MB and the kept maps were 50.6% of the one zip measured),
four 2k HDRIs 26 MB: roughly **0.9 GB before any re-encoding**.
Re-encoding albedo to 1K q90 and normals/ORM to q92 will roughly halve it `[U]` (only the albedo case was measured: 2.67 MB -> 0.23 MB).
Resolution policy keeps it there: nothing above 2K in git, 1K for small props (anything under ~0.5 m: clocks, stationery, food).

`.gitattributes`:

```
game/assets/**/*.jpg   filter=lfs diff=lfs merge=lfs -text
game/assets/**/*.png   filter=lfs diff=lfs merge=lfs -text
game/assets/**/*.hdr   filter=lfs diff=lfs merge=lfs -text
game/assets/**/*.exr   filter=lfs diff=lfs merge=lfs -text
game/assets/**/*.bin   filter=lfs diff=lfs merge=lfs -text
game/assets/**/*.glb   filter=lfs diff=lfs merge=lfs -text
game/assets/**/*.gltf  text eol=lf
game/assets/**/*.tres  text eol=lf
game/assets/**/*.import text eol=lf
```

Bandwidth hygiene: CI checks out with `lfs: false` unless the job renders or exports, and caches `.git/lfs` between runs; contributors who only
touch code or docs can clone with `GIT_LFS_SKIP_SMUDGE=1`; replaced binaries are new LFS objects forever, so re-encode settings should be decided
once (changing JPEG quality later re-uploads everything).

Rejected alternative: "commit nothing, always rebuild from the manifest". It keeps the repo tiny but makes `git clone` + open-in-Godot fail without
Python, network access and (for some assets) Blender, and it makes every checkout depend on two third-party services being up.

---

## 5. Consequences of the monochrome look

The world is rendered in grayscale and only registered objects carry colour. Three questions follow: which assets still read well without
hue, how much albedo resolution we need, and whether albedo should be stored as luminance.

### 5.1 How much albedo detail survives desaturation

I converted the 1K diffuse map of 40 candidates to Oklab and split the image-gradient energy into the lightness channel and the two chroma
channels. "Retained" is the share of local contrast that is still there after removing hue; "L std" is how much lightness contrast the albedo has
at all (script: `tools/mono_metric.py` in the scratch directory) `[V-local]`.

| Asset | Retained | Mean chroma | L std | Reading |
|---|---:|---:|---:|---|
| `metal_office_desk` | 99.5% | 0.005 | 0.128 | already gray; loses nothing |
| `concrete_block_wall` | 99.4% | 0.021 | 0.039 | |
| `interior_tiles` | 99.3% | 0.035 | 0.072 | |
| `wall_clock` | 98.9% | 0.015 | 0.270 | dial contrast is pure luminance; only the red second hand loses its cue |
| `concrete_floor_worn_001` | 98.8% | 0.004 | **0.012** | almost no albedo contrast at all: the look comes from normal + roughness |
| `concrete_wall_008` | 98.3% | 0.033 | **0.015** | same |
| `plastered_wall` | 98.1% | 0.019 | **0.013** | same |
| `rusty_metal_04` | 98.0% | 0.038 | 0.119 | rust reads as dark blotches, fine |
| `carrot_cake` | 97.8% | 0.065 | 0.147 | |
| `modular_industrial_pipes_01` | 97.2% | 0.014 | 0.102 | pipe bodies are fine; the red valve handle loses its colour cue |
| `dark_wood` | 96.3% | 0.080 | 0.048 | grain is luminance; reads as wood |
| `old_linoleum_flooring_01` | 96.0% | 0.088 | 0.057 | |
| `calathea_orbifolia_01` | 95.6% | 0.064 | 0.088 | leaf stripes survive |
| `green_metal_rust` | 95.3% | 0.044 | **0.016** | very little lightness contrast: paint and rust separate mainly by hue, so it turns flat in gray |
| `fire_alarm` | 95.0% | 0.086 | 0.175 | the red housing loses the cue that makes it read as "alarm" |
| `strawberry_chocolate_cake` | 94.6% | 0.096 | 0.158 | fruit/chocolate separation is partly hue |
| `metal_plate` | 94.5% | 0.040 | 0.048 | |
| `metal_grate_rusty` | 91.6% | 0.078 | 0.042 | rust pattern partly lost |
| `food_apple_01` | 90.6% | 0.086 | 0.215 | red/green blush is hue |
| `desk_lamp_arm_01` | 84.7% | 0.083 | 0.122 | lowest of the set: a sixth of its texture detail is chroma |

All 40 measured maps retained between 84.7% and 99.7%; 27 of them retained 97% or more. The table shows 20 of the 40.

**What this means for selection.**

- **Convincing without colour (use freely as unregistered world dressing):** concrete, plaster, tiles, terrazzo, bare and brushed metal, steel
  furniture, shelving, ducts, pipes, fluorescent fixtures, books, paper, clocks. Their identity is shape, specular response and luminance wear.
- **Weaker in gray, fix with value not hue:** rust-on-paint materials (`green_metal_rust`, `metal_grate_rusty`), wood veneer, linoleum.
  They stay recognisable but lose their "dirty vs clean" separation. Prefer variants where rust is darker than the paint, or push the
  roughness difference (rust matte, paint glossy) so the lighting separates them.
- **Depends on colour to be read at all:** food, plants, flames, warning red (alarm, extinguisher, valve handles), wax candles. This is
  convenient rather than a problem: these are exactly the time-bearing objects that the game shows in colour. A gray cake is unappetising and
  ambiguous; a cake whose chroma rises as it "gets younger" is the mechanic.
- **Safety colour cannot be the affordance.** A red valve wheel or pull station is mid-gray in this world. Interactable world objects need a
  value/shape/emissive cue instead (white stencilled marking, a lit indicator), or they must be registered objects.
- **Emissive and HDRI colour:** fluorescent tubes and HDRIs carry colour temperature. If the grayscale conversion happens after lighting, warm
  and cool lights only differ in luminance; choose HDRIs for their contrast structure (section 2.9 descriptions), not their palette.

### 5.2 Albedo resolution

For the materials that make up most of the screen (concrete, plaster), lightness standard deviation in the albedo is 0.012-0.05: the albedo
is close to a flat value and nearly all visible detail comes from the normal and roughness maps under lighting. Hue, which is the other thing
albedo resolution buys, is discarded. So:

- **World materials: albedo 1K, normal 2K, ORM 2K.** Saves 2.1 MB VRAM per set (19%) and about 2.4 MB of JPEG per set in the repo (measured:
  2.67 MB -> 0.23 MB for `concrete_wall_008`).
- **Registered (coloured) props: keep albedo at the normal-map resolution**, since their hue detail is on screen and they are inspected up close.
  Small ones are 1K across the board anyway.
- A 2K map over a 2.7 m tile is 756 px/m. At 1280x720 with a ~75 degree horizontal FOV one screen pixel covers about 0.6 mm at 0.5 m, so
  wall textures are magnified whenever the player stands closer than about 1.1 m. The fix for that is a small tiling **detail normal/roughness
  map** in the world shader, not 4K base maps (derived by calculation, not tested in engine `[U]`).

### 5.3 Should albedo be stored as one channel?

No. Test `[V-local]`: a true single-channel JPEG and PNG (linear-light Rec. 709 luminance re-encoded to sRGB) were imported with VRAM compression,
with `compress/channel_pack` set to both "sRGB Friendly" and "Optimized".

| Source | Import setting | GPU format | Bytes (1024x1024 with mips) |
|---|---|---|---:|
| RGB JPEG | VRAM compressed | DXT1 (17) | 699,064 |
| Grayscale JPEG | VRAM compressed, sRGB Friendly | DXT1 (17) | 699,064 |
| Grayscale JPEG | VRAM compressed, Optimized | DXT1 (17) | 699,064 |
| Grayscale PNG | VRAM compressed, Optimized | DXT1 (17) | 699,064 |
| Grayscale PNG | + High Quality | BPTC_RGBA (22) | 1,398,128 |

Godot 4.8 does not pick a one-channel block format (RGTC_R) for a grayscale albedo, so there is no memory saving; the file on disk is only
1-8% smaller (208 KB vs 211 KB for an RGB JPEG with 4:2:0 chroma subsampling, 227 KB with 4:4:4, at 1K).
Verifier addition: there would be no saving even with a one-channel format. A red-only PNG imported with Channel Pack = Optimized does become RGTC_R
(format 20), and it is the same 699,064 bytes, because BC4 and BC1 are both 4 bits per pixel. In exchange we would lose the ability to give any object colour later, which the story may want
(a wall that regains colour when time is returned to it). **Keep RGB albedo everywhere and desaturate in the shader** by the per-object
chroma level.

One real artefact to watch: BC1 stores colour endpoints as 5:6:5 bits, so smooth near-gray gradients can show faint green/magenta banding.
With chroma at 0 the shader's luminance conversion hides the tint, but the 4-level steps remain. If banding shows on large smooth surfaces
(polished floors, painted walls under a grazing light), set `compress/high_quality=true` on that one albedo (BC7, twice the memory, ~3 s import at 2K; corrected by verifier, originally ~8 s).

---

## 6. Test log

All files are under the scratch directory. Godot printed no errors in any run; exit code 0 every time.

### 6.1 Downloads

| # | Asset | Via | Files | Bytes | sha256 (first 16 hex) |
|---|---|---|---|---:|---|
| 1 | Poly Haven model `metal_office_desk`, glTF 2k | `fetch_assets.py` | `.gltf` 13,510 + `.bin` 229,700 + diff 1,787,420 + nor_gl 490,814 + arm 2,724,325 | 5,245,769 | gltf `4323f2e6cae9abb8`, bin `65b558f41a75ad48` |
| 2 | ambientCG material `Concrete034`, `2K-JPG` | `fetch_assets.py` | one zip, 10 members | 10,598,720 | `fafd7cd3aee2b703` |
| 3 | Poly Haven texture `concrete_wall_008`, 2k JPG diff/nor_gl/arm | `fetch_assets.py` | 3 | 7,594,470 | diff `a3eb7b24c5cf6f11` |
| 4 | Poly Haven HDRI `empty_warehouse_01`, 2k `.hdr` | `fetch_assets.py` | 1 | 6,581,920 | `9734d30c83fe480a` |
| 5 | Poly Haven model `wall_clock`, glTF 1k | `fetch_assets.py` | 6 | 1,564,880 | gltf `4e67385443e808bc` |
| 6 | ambientCG 3D model `3DApple003`, `LQ-1K-JPG` | `curl -L` | one zip: OBJ, MTL, USDC, .blend, 5 maps | 5,755,277 | `db6dc22d1732abc1` |

Poly Haven md5 values from the API matched for every file. Additionally 18 Poly Haven `.gltf` JSON files (13 KB each) and 40 1K diffuse maps
were fetched for the structure probe and the monochrome metric.

### 6.2 Godot 4.8 import results

Command: `Godot_v4.8-stable_win64_console.exe --headless --path <project> --import`.

| Run | Content | Wall time | Messages |
|---|---|---|---|
| 1 | desk glTF + 3 maps, Concrete034 (5 maps), concrete_wall_008 (3 maps), 1 HDRI; no sidecars | 19.4 s | 2 warnings: `Ignoring unsupported header information in HDR: GAMMA=1.` / `PRIMARIES=0 0 0 0 0 0 0 0.` |
| 2 | same after writing VRAM-compression sidecars for the 12 textures (incl. BC6H HDRI) | 142 s | same 2 HDR warnings |
| 3 | patched desk glTF with `light_baking=2` | 10.2 s | none |
| 4 | + `_subresources` collision + post-import script | not timed | `[post_import_prop] ... meshes=9` (our own print) |
| 5 | grayscale-albedo format test (5 x 1K) | 15.3 s | none |
| 6 | `3DApple003` OBJ | not timed | 1 warning: `OBJ: Ambient light for material '3DApple003_LQ-1K-JPG' is ignored in PBR` |
| 7 | `wall_clock` glTF 1k | not timed | none |
| 8 | 24 x 2K textures (parallelism test) | 20.0 s | none |

Corrected by verifier: the wall times in this table are the first author's and are kept as a record, but they did not reproduce. With the cores free,
an empty project imports in 4.1 s, the desk scene (UV2 unwrap, two collision shapes, post-import script) plus 11 sidecar-driven textures (two of them BC7) in 9.3 s, and one 2K BC6H HDRI in 24-27 s,
so the content of run 2 should take roughly 30 s by these rates, not 142 s (run 2 itself was not repeated as one run).

Loaded and inspected from GDScript (`--headless --script`): the desk scene (9 `MeshInstance3D`, 6,898 triangles, `StandardMaterial3D`, albedo +
normal + roughness(G) + metallic(B) wired), the ambientCG `.tres` material, the OBJ mesh, a `PanoramaSkyMaterial` using the HDR, and the clock
(three hand nodes with their origins at the clock centre; glass surface imported as alpha).

Imported sizes for the first project: source assets 28 MB on disk; `.godot/imported` 34 MB with lossless defaults.

### 6.3 Not tested

Rendering (everything was headless, so no visual check of the materials was made, and per the project's quality rules a visual check in the real
game view is still required before any asset is accepted); MPFB2 and the character round trip; lightmap baking with the generated UV2; Godot
export; Sketchfab downloads; the FBX, `.blend` and USD variants of Poly Haven assets.

---

## 7. Risks and open questions

1. **Headless import silently produces poor textures** (lossless, no mipmaps, DXT1 normals) unless sidecars are written. Mitigation: sidecar writer
   plus `[importer_defaults]`, plus a CI check that no `.import` under `game/assets` has `compress/mode=0` or an undetected normal map.
2. **Upstream drift or outage.** Both APIs are "as available"; ambientCG is run by one person and timed out once during this study. Mitigation: lock
   file, cache, release-asset mirror of the raw cache.
3. **LFS bandwidth** (10 GiB/month, forks and CI count against us) is the tightest constraint of a public asset-heavy repo.
4. **Licence contamination by lookalikes**: ShareTextures' modified CC0, MakeHuman CC-BY packs, Quaternius QAL kits, uploader-asserted CC0 on
   Sketchfab, and anything from Mixamo/Fab. Mitigation: licence allow-list enforced on the lock file, manual assets need a provenance note.
5. **Library gaps** (lockers, filing cabinets, doors, hourglass, ice, task chair) are central to a bureaucratic setting and must be modeled;
   budget art time for a "bureau furniture kit".
6. **Visual consistency**: Poly Haven props are worn/vintage, some Victorian (`vintage_oil_lamp`, `mantel_clock_01`). In monochrome this is less
   visible, but silhouettes still need curating to stay mid-century institutional.
7. **Glass and transmission** from glTF are not usable as imported; a project glass material is required before any clock or lamp looks right.
8. **Character plan is unverified end to end** (MPFB on Blender 5.3, retargeting quality). Run the spike in 3.2 before building on it.
9. **JPEG sources for normal maps**: both libraries serve PNG too (about 3x larger at 2K for the desk: 1.43 MB vs 0.49 MB). I did not compare
   quality after BC5 compression; if banding appears on smooth metal, switch that asset's normal to PNG in the manifest.
10. **Heavy scans**: `potted_plant_01` (96k tris), `brass_candleholders` (13 textures, 115 MB at 4k). Use 1k and decimate, or pick lighter siblings.

---

## 8. Sources

Primary pages read during this study:

- Poly Haven license: https://polyhaven.com/license
- Poly Haven API README and Terms of Service: https://github.com/Poly-Haven/Public-API (`README.md`, `ToS.md`); Swagger: https://api.polyhaven.com/api-docs/swagger.json
- Poly Haven API live endpoints: https://api.polyhaven.com/types , `/assets?t=models` , `/categories/models` , `/files/metal_office_desk` , `/info/wall_clock` , `/search?q=locker&t=models`
- ambientCG license: https://docs.ambientcg.com/license/
- ambientCG API docs: https://docs.ambientcg.com/api/ , https://docs.ambientcg.com/api/v2/full_json/ , https://docs.ambientcg.com/api/v3/assets/
- ambientCG live API: https://ambientcg.com/api/v3/assets?type=3d-model&limit=500&include=type,title,tags,technique,downloads,dimensions
- ShareTextures license: https://www.sharetextures.com/p/license
- 3dtextures.me: https://3dtextures.me/about/
- cgbookcase: https://www.cgbookcase.com/textures
- Sketchfab Download API: https://sketchfab.com/developers/download-api ; live: https://api.sketchfab.com/v3/search?type=models&downloadable=true&license=cc0&q=locker
- Smithsonian 3D API (live): https://3d-api.si.edu/api/v1.0/content/file/search?q=chair&file_type=glb
- NASA 3D Resources: https://github.com/nasa/NASA-3D-Resources
- Kenney: https://kenney.nl/support , https://kenney.nl/assets/furniture-kit
- The Base Mesh FAQ: https://www.thebasemesh.com/faq
- Quaternius: https://quaternius.com/faq.html , https://quaternius.com/packs/universalbasecharacters.html , https://quaternius.com/packs/universalanimationlibrary.html , https://quaternius.itch.io/universal-base-characters , https://quaternius.itch.io/universal-animation-library , https://store.godotengine.org/asset/quaternius/universal-animation-library/
- MakeHuman / MPFB: https://static.makehumancommunity.org/about/license.html , https://github.com/makehumancommunity/mpfb2/blob/master/LICENSE.md , https://static.makehumancommunity.org/assets/assetpacks.html , https://static.makehumancommunity.org/mpfb/docs/characters/rig.html , https://extensions.blender.org/add-ons/mpfb/
- Microsoft Rocketbox: https://github.com/microsoft/Microsoft-Rocketbox (`LICENSE.md`)
- Blender Human Base Meshes (secondary): https://www.cgchannel.com/2023/06/download-blender-studios-free-human-base-meshes
- Godot 4.8 docs: https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html , https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/import_configuration.html , https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html , https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html
- GitHub limits: https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github , https://docs.github.com/en/billing/concepts/product-billing/git-lfs

Pages that could not be read (HTTP 403/404) and are therefore marked `[U]` where relied on: Smithsonian Open Access FAQ, Adobe Mixamo FAQ,
Blender demo-files and developer-docs pages for the Human Base Meshes, cgbookcase license page (the texture index page states CC0), MPFB licence FAQ page
(the repository `LICENSE.md` was read instead).

---

## Verification

Adversarial re-check by a second agent on 2026-12-21, on the same laptop (Godot `4.8.stable.official.6b1d9928d`, Blender 5.3.0, Python 3.12).
Fresh Godot projects were built under `<scratchpad>/assets-verify/` from the cached raw downloads, whose md5 values match the Poly Haven API.
Every API figure below comes from a new call, not from the first author's cached responses. Timings were taken at about 12% background CPU load.
Nothing was rendered here either: visual quality remains unchecked.

Eight claims the architecture depends on most:

| # | Claim | Verdict | Evidence |
|---|---|---|---|
| 1 | Poly Haven assets are plain CC0 with redistribution allowed; the API needs no key; `/files/<slug>` gives `url`, `size` and `md5` per file; the CDN supports resume. | **confirmed** (VERIFIED) | https://polyhaven.com/license ("Our assets are all licensed as CC0", "You can redistribute them"). `ToS.md` in https://github.com/Poly-Haven/Public-API: clauses 2.1-2.5 (free, no key ever, User-Agent or Referer naming the software, credit only for live-API products). Live `GET https://api.polyhaven.com/files/metal_office_desk` returned the three fields; the `.bin` URL sits under `gltf/8k/`. `Range: bytes=0-99` on `dl.polyhaven.org` returned `206` with `content-range: bytes 0-99/13510` and `x-bz-content-sha1`. |
| 2 | ambientCG assets are CC0 1.0 and raw files may ship in a game; the v3 API needs no key and returns download size but no hash; downloads redirect to a resumable CDN. | **confirmed** (VERIFIED) | https://docs.ambientcg.com/license/ (both quoted sentences are on the page). Live `GET https://ambientcg.com/api/v3/assets?id=Concrete034,3DApple002,3DApple003&include=...`: download objects carry exactly `attributes, extension, url, size`. `limit=501` is clamped to 500. `get?file=Concrete034_1K-JPG.zip` answers `302` to `acg-download.struffelproductions.com`, which honours `Range` (`206`) and sends `x-bz-content-sha1`. Totals today: 2072 materials, 34 3D models. |
| 3 | After `--headless --import` with no sidecars, textures are Lossless without mipmaps and normal maps are not detected; with VRAM compression forced by `[importer_defaults]` the normal map becomes DXT1; sidecars by role give DXT1 / RGTC_RG / BC7 / BC6H at the stated sizes. | **confirmed** (VERIFIED) | Fresh project, desk glTF + 6 textures: every `.import` had `compress/mode=0`, `mipmaps/generate=false`, `compress/normal_map=0`, `detect_3d/compress_to=1`; textures read back as `FORMAT_RGB8`, 12,582,912 B, no mipmaps. With `[importer_defaults] texture={"compress/mode": 2, "mipmaps/generate": true}` all six became format 17, the normal map included. With sidecars: 17 (2,796,216 B at 2K, 699,064 B at 1K), 21 (5,592,432 B), 22 (5,592,432 B at 2K), 24 for the HDRI (2,796,240 B), 16 for `compress/mode=3` (11,184,812 B); `process/size_limit=1024` gave 1024x1024. A partial `.import` written before the first import (only `importer` and the wanted `[params]`) was accepted and completed with a `uid`. Enum values were printed from the binary: DXT1 17, RGTC_R 20, RGTC_RG 21, BPTC_RGBA 22, BPTC_RGBFU 24, RGBE9995 16. The option meanings match https://docs.godotengine.org/en/4.8/tutorials/assets_pipeline/importing_images.html . |
| 4 | Godot's importer produces tangents, 3 LODs and shadow meshes by default; lightmap UV2 only with `meshes/light_baking=2`; collision shapes through `_subresources`; a post-import script runs headless. | **confirmed** (VERIFIED), one nuance added | Default import of the desk: 4,186 -> 2,092 -> 1,046 -> 522 tris on the main mesh, 368 -> 184 -> 92 -> 44 on drawers, total 6,898, `shadow_mesh` on all 9 meshes, tangents on all, no UV2, default `meshes/light_baking=1`. With `light_baking=2` and texel size 0.05: UV2 present, `lightmap_size_hint` (118, 118) and (46, 42). `physics/shape_type` 1 gave `StaticBody3D` + `ConvexPolygonShape3D`, 3 gave `BoxShape3D`. The `EditorScenePostImport` hook printed `meshes=9`. `[importer_defaults] scene={...}` was honoured. Nuance: the UV2 unwrap changes the mesh (section 4.4 now says so). |
| 5 | All 18 probed Poly Haven glTFs lack `occlusionTexture` and are double-sided; a JSON patch fixes both in Godot; imported glass is plain alpha without refraction. | **confirmed** on the main point, **two details refuted** and corrected | Recount of the same 18 files: 0 of 37 materials have `occlusionTexture`; 36 of 37 are double-sided, not all. The glass row was wrong: 6 files have glass, 5 with `alphaMode: BLEND`, 3 with `KHR_materials_transmission`, 2 with both. The report's patch script, run verbatim, changed the desk from `ao_enabled=false, cull_mode=2` to `ao_enabled=true, ao_texture_channel=0, cull_mode=0`. `wall_clock_glass` imported with `transparency=4`, alpha 0.4, `refraction_enabled=false`. New finding: transmission-only glass imports fully opaque. The desk ARM map's red channel averages 0.84 and the wall's 0.97, consistent with AO. |
| 6 | Storing albedo as grayscale saves no VRAM in Godot 4.8; 1K albedo + 2K normal + 2K ORM is 9.1 MB per set against 11.2 MB at all-2K. | **confirmed** (VERIFIED), strengthened | Grayscale JPEG and PNG (`L` mode) with Channel Pack 0 and 1 all became format 17 at 699,064 B, the same as the RGB JPEG; High Quality gave format 22 at 1,398,128 B. A red-only PNG with Channel Pack = Optimized did become RGTC_R (20), also 699,064 B, so no one-channel route saves memory. 699,064 + 5,592,432 + 2,796,216 = 9,087,712 B; all-2K = 11,184,864 B; saving 18.75%. |
| 7 | A 2K BC6H HDRI takes 70-100 s to import on the laptop; BC1/BC5 textures take about 0.45 s each; BC7 about 8 s; Blender decimation 8 s (23 s wall). | **refuted** as numbers, corrected | Three isolated runs of the same `empty_warehouse_01_2k.hdr` with `compress/mode=2`: 23.9, 23.7 (with `compress/high_quality=true`) and 26.6 s wall (clean `.godot`), against 4.1 s for an empty project, so about 20 s for the encode. 24 x 2K textures (12 BC5 + 12 BC1): 7.8 s wall, about 0.16 s each. One 2K BC7: 6.9 s wall, about 3 s. The Blender script from 4.7: 1.30 s, 4.1 s wall. The original figures are 2.5-4x higher across the board, which points to a loaded machine rather than a different code path. The qualitative conclusion stands: BC6H is the slow step and HDRIs should stay few and small. |
| 8 | GitHub Free gives 10 GiB of LFS storage and 10 GiB of LFS bandwidth per month; forks and CI downloads count against the parent repository; files over 100 MiB are blocked. | **confirmed** (VERIFIED) | https://docs.github.com/en/billing/concepts/product-billing/git-lfs : Free, Pro and free organizations 10 GiB / 10 GiB, Team and Enterprise Cloud 250 GiB / 250 GiB; "Forking and pulling a repository counts against the parent repository's bandwidth usage"; without a payment method "Git LFS support is disabled on your account until the next month". https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github : warning above 50 MiB, block above 100 MiB, "ideally less than 1 GB, and less than 5 GB is strongly recommended". |

Further checks made along the way:

| Claim | Verdict | Evidence |
|---|---|---|
| 153 candidates exist; 70 models total 181 MB / 526 MB / 1.82 GB at 1k / 2k / 4k and 1.23 M triangles | confirmed (VERIFIED) | 70 fresh `/files/<slug>` calls: 181.1 / 525.5 / 1,817.0 MB, 1,227,013 tris, medians 2.1 / 6.7 / 23.1 MB. All 20 texture slugs and 12 HDRI slugs are in today's `/assets` responses (522 models, 877 textures, 1004 HDRIs); all 12 HDRIs carry the `indoor` category. All 51 ambientCG ids were returned by v3 (35 material, 6 3d-model, 4 hdri, 3 decal, 3 atlas). The 419 MB mixed-resolution figure in 4.11 recomputes to 418.5 MB. |
| Hand and drawer nodes; fresh and rotten apple | confirmed (VERIFIED) | `wall_clock`, `alarm_clock_01` and `pocket_watch` each have three separate hand nodes; the desk has 6 drawer and 2 tray nodes. ambientCG tags: `3DApple002` "apple, food, fruit, red"; `3DApple003` adds "rotten, spoiled, old, damaged, wrinkles". |
| ShareTextures uses a custom CC0 that forbids redistribution and automated downloads | confirmed (VERIFIED) | https://www.sharetextures.com/p/license : "Custom CC0 ... with specific restrictions", "No asset redistribution on other websites, in plugins, or as part of collections without our written permission", "No automated downloads". |
| Sketchfab CC0 downloads need a token; locker search is nearly empty | confirmed (VERIFIED) | `GET /v3/models/<uid>/download` returned 401 "Authentication credentials were not provided."; the CC0 search for "locker" returned two 96-face padlocks. |
| Library gaps (locker, hourglass, sink, elevator, swivel chair) | confirmed (VERIFIED) | `/search?q=locker&t=models` top hit `plastic_crate_03` at 0.526; `q=hourglass` top hit `modern_ceiling_lamp_01` at 0.462; a name and tag scan of all 522 models found no locker, hourglass, sink, elevator or swivel chair. `television_02` carries a `crt` tag, which is a television, not a terminal. |
| Fetcher prototype: lock with size, md5, sha256; resume; verify; credits | confirmed (VERIFIED) | The code in 4.3, extracted from this file and run unchanged: `verify: OK` on 16 files; after truncating the desk `.gltf` to a 6,000-byte `.part`, `fetch` reported `{'cached': 15, 'downloaded': 1}` and the file's md5 again matched the API; `credits` produced the table in 4.10 plus the wall clock. The 30 MB cold download and the 4.3 s figure were not re-run. |
| Blender 5.3 headless step | confirmed (VERIFIED) | The script in 4.7 ran unchanged: 6898 -> 3448 tris, GLB written. |
| MPFB2: bundled assets CC0, no claim over exports; several MakeHuman packs are CC-BY | confirmed (VERIFIED) for the licences | `LICENSE.md` in https://github.com/makehumancommunity/mpfb2 : source GPLv3, assets "released under CC0 1.0 Universal", "makes no claim whatsoever over output". The pack list at https://static.makehumancommunity.org/assets/assetpacks.html matches the CC0 and CC-BY lists in 3.1 item for item. The rig page says GameEngine "is suitable when exporting to external applications". extensions.blender.org lists MPFB 2.0.18, `blender_version_min` 4.2.0, no maximum, 45,956,992 B. |
| Quaternius Universal Animation Library is CC0 with 45 free animations | confirmed (VERIFIED) | https://quaternius.itch.io/universal-animation-library : "Creative Commons Zero v1.0 Universal", "45 completely free animations", Standard 15 MB, Pro $9.99 and Source $14.99 with 120+ animations, root-motion and in-place versions. |
| Godot 4.8 retarget options and classes | confirmed (VERIFIED) for names only | https://docs.godotengine.org/en/4.8/tutorials/assets_pipeline/retargeting_3d_skeletons.html lists Rename Bones, Unique Node, Overwrite Axis and Fix Silhouette. `SkeletonProfileHumanoid` (56 bones), `BoneMap`, `ORMMaterial3D`, `EditorScenePostImport` and `LightmapGI` exist in the binary. |

Still UNVERIFIED after this pass:

- MPFB 2.0.18 running on Blender 5.3, the GameEngine rig auto-mapping in Godot, and animation quality after retargeting. Nothing was installed or exported.
- Mixamo, Fab and Smithsonian licence terms (not re-attempted), and the Blender Studio base-mesh licence.
- The estimate that re-encoding halves the tier A size; the 1.5 GiB target rests on it.
- A lightmap bake using the generated UV2, a Godot export, and any on-screen check of the materials.
- Whether the first author's timings were distorted by load: this is an inference from the uniform 2.5-4x gap, not something observed.

Corrections made in the body of this report are marked "Corrected by verifier" at each site: section 0 (import-time bullet), 1.1 (double-sided and glass
rows), 4.2 (the manifest block is not the file that was run), 4.4 (Blender timing, UV2 nuance), 4.5 (import times), 4.6 (double-sided count, glass
replacement rule), 4.7 (Blender timing), 4.9 (batch timing and full re-import estimate), 5.3 (JPEG size range, BC7 import time, one-channel format) and 6.2
(run wall times).
