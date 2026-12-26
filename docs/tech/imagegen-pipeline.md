# Image generation pipeline: user guide

How generated images are requested, paid for, reviewed, shipped and disclosed in Department of Time.
Design, sources and verified facts: [research/imagegen.md](research/imagegen.md) (including its verifier
corrections). Code: [`tools/imagegen/`](../../tools/imagegen/README.md). Art tree: [`art/`](../../art/README.md).

**Status (2026-12-21).** The pipeline is built and tested offline. No image has been generated, no paid
endpoint has been called and no credits have been spent. The live HTTP call is written against the API
reference and exercised only through a fake transport in the tests; the first real request is the test
described in "Running a real batch", step 3.

---

## 1. The rules that shape everything

| # | Rule | Enforced by |
| --- | --- | --- |
| R1 | Nothing reaches `game/assets/generated/` except through `promote` or `texture` | `audit.py` (CI) |
| R2 | **Generated images never contain text** of any kind: no Hangul, no Latin, no numerals, no pseudo-writing | style block, templates, `always` constraints, review item `no_baked_text`, audit |
| R3 | No real people, logos, flags, real agencies' emblems, branded products or named artists' styles | style block, `always`, review item, audit IP flags |
| R4 | References are our own renders and photos, recorded CC0 material, or approved outputs; at most 3 per request | manifest validator (repository-relative images under `art/`, not the review queue or inbox), `run --send` preflight (no LFS pointers), `art/style/anchors/README.md` |
| R5 | Every shipped asset has had a human pass (edit, tiling, grading, composition), logged in its sidecar | `promote` refuses an AI-generated asset with no `human_edits` entry and no `texture_set`, `bake_luminance` or `compose_text` step; audit |
| R6 | Identity assets are made by people: logo, seal, key art, characters and faces, UI icons, the T-01 design. Generated sketches only inform them | uses `concept`, `turnaround`, `emblem`, `ui_icon` can never ship |
| R7 | Concept-only requests can never be promoted. To ship something, write a new `candidate` request | validator, `promote` |
| R8 | Connector or chat output may ship only after its terms are read and noted | `review approve --terms-note`, `promote`, audit |
| R9 | Provider bytes are kept unmodified in `art/` (they carry C2PA metadata). Edits become derived assets | `store_asset`, `human-edit --file`; `review approve`, `promote` and `texture` refuse bytes whose sha256 changed |
| R10 | The game makes no generative-AI calls at run time | (architecture) |
| R11 | `docs/legal/ai-disclosure.md` lists every shipped generated file, updated in the same change that ships it | `imagegen.py disclosure --write`; audit (CI) fails on a missing or stale list |
| R12 | A prompt blocked by moderation is changed, never reworded to get around the filter | (people) |

### Why generated images carry no text

Hangul headlines from the model are often right, but forms, numbers and stamps are not reliably right, and
one broken syllable on a wall is the most recognisable AI tell there is. Text also keeps changing, numbers
are this game's subject and must be exact in the instrument font, one plate serves Korean and English, and
the project already has its type system ([20-ui-typography](../design/20-ui-typography.md)).

Text gets onto plates in one of two ways:

1. **In the engine (default).** A prop scene is a quad with the plate texture plus `Label3D` children
   (`shaded = true`), with text from the localisation table. Use this for anything the player can walk up to.
2. **Baked composite.** `imagegen.py compose ASSET --layers layers.ko.yaml` sets real type with the project's
   OFL font files onto an approved text-free plate. It refuses a line that does not fit its box and a font
   that lacks a glyph, so a broken syllable can never be baked silently. The layer file lives in the repo and
   is re-run per language. The composite is a derived asset that goes through review like any other.
   Fonts are looked up in `--font-dir`, `$DOT_FONT_DIRS` and `game/ui/fonts/`; until the fonts are in the
   project, pass `--font PATH`.

---

## 2. Setup

```powershell
python -m venv .venv                              # or any Python 3.11+ environment
.venv\Scripts\python -m pip install -r tools\imagegen\requirements-dev.txt   # exact pins, as CI uses
python tools\imagegen\imagegen.py validate         # templates + every manifest in art\requests
python -m pytest tools\imagegen\tests -q
```

Every command has `--help`. The repository root is detected automatically (or `--root`, or `$DOT_REPO_ROOT`).

---

## 3. Running a real batch

1. **Write or extend a request manifest** in `art/requests/` and commit it before generating: it is the
   request of record. Manifests anywhere else are refused, and `--send` warns when the manifest has
   uncommitted changes. See `art/requests/vertical_slice.yaml` for the format and section 6 for what each use
   produces. Slot values are English physical descriptions; the validator rejects Hangul in slots, unknown or
   missing slots, sizes outside the use's fixed table, `candidate` for uses that never ship, retired models,
   and more.
2. **Dry run** (the default; nothing is sent):

   ```powershell
   python tools\imagegen\imagegen.py run vertical_slice --summary     # cost table
   python tools\imagegen\imagegen.py run vertical_slice --only vs001  # exact request body of one request
   ```

   The full output prints, for every request, the endpoint and the exact JSON body that would be sent
   (reference images are summarised as data-URL length and hash), and the estimated cost.
3. **Set the key yourself**, in your own terminal session only. It is read from the environment and never
   written anywhere by the tool:

   ```powershell
   $env:OPENAI_API_KEY = "<your key>"     # optional: $env:OPENAI_PROJECT_ID, $env:OPENAI_ORG_ID
   ```

   Do not put the key in a file in the repository. For the first paid request, send one explore request to
   confirm the adapter and read real `usage` numbers (about $0.11 for four images):

   ```powershell
   python tools\imagegen\imagegen.py run vertical_slice --only vs001 --send
   ```

   `--send` shows the image count, the estimated cost and the endpoint, and asks you to type `yes` (`--yes`
   skips the question). It refuses when the key is missing, when the estimate (image output plus prompt text)
   exceeds `--max-usd` (default $5) or the manifest's `budget_usd`, when a reference is not a readable image
   under `art/` (for example a Git LFS pointer in a checkout without LFS content), and it skips requests
   marked `blocked_by` unless `--include-blocked`. All of these are checked before the first request is sent.
   There are no automatic retries. A moderation block or any HTTP error stops the run; images already
   received stay queued. A timeout is reported as such: the request may still have been billed, so check the
   usage page before sending it again. `$OPENAI_BASE_URL` (a proxy) receives the key; the dry run prints the
   URL that will be used.
4. **Review.** New images wait in `art/review/` with `review.status = pending`:

   ```powershell
   python tools\imagegen\imagegen.py queue
   python tools\imagegen\imagegen.py sheet --queue            # art\_sheets\queue.jpg
   python tools\imagegen\imagegen.py sheet --queue --luma     # same sheet in Rec. 709 luma
   python tools\imagegen\imagegen.py review approve ASSET --by NAME --check matches_style_bible no_baked_text ...
   python tools\imagegen\imagegen.py review approve ASSET --by NAME --all-checks --note "..."
   python tools\imagegen\imagegen.py review reject  ASSET --by NAME --note "pseudo-writing on the tag"
   ```

   Approve moves the image and sidecar to the request's `out_dir`; reject keeps the sidecar as the record of
   what was tried (in `<out_dir>/rejected/`) and sets the image aside in `art/review/rejected/` (git-ignored).
   Approve refuses an image whose bytes no longer match its sidecar: edit a copy and register it with
   `human-edit --file` instead (R9).
   The checklist (all eight must be true to ship):

   | Key | The reviewer checks | Help |
   | --- | --- | --- |
   | `matches_style_bible` | Era, materials, fixtures, nothing modern; composition and key light as briefed | sheet |
   | `no_baked_text` | At 100% zoom: no glyphs or pseudo-writing anywhere, including dials and tags | |
   | `no_real_person_logo_or_ip` | No recognisable face, logo, flag, real emblem, branded object | |
   | `no_ai_artifacts_at_100pct` | Pipes that go nowhere, melted joints, impossible reflections, repeats | |
   | `luminance_reads_in_grayscale` | Reads at 25% size in luma; look frames: no chroma outside the mask | `sheet --luma`, `post.py measure` |
   | `correct_size_and_alpha` | Size as requested; real alpha (transparent corners, soft edges, does not touch the frame) | `post.py measure` |
   | `tileable_or_na` | Seam metric at most 1.2 **and** a 2x2 tiling looks clean by eye; gradient at most 0.10 | `post.py tile --preview`, `measure` |
   | `human_pass_done_or_na` | Something that ships was edited, tiled, graded or composed by a person | `human-edit` |

   Tool metrics and the reviewer's judgement are recorded separately; a passing metric is not a pass. For
   anything that ships, the review continues in the game: capture the same camera before and after, at the
   closest reachable distance and at normal play distance (AGENTS.md, graphics quality standard).
5. **Ship.**

   ```powershell
   # plates, matte strips, UI illustrations: copied unchanged, after a logged human pass (R5)
   python tools\imagegen\imagegen.py human-edit ASSET --by NAME --what "dress-check prop: plate quad + Label3D slogan"
   python tools\imagegen\imagegen.py promote ASSET --to game\assets\generated\paper\dress_check.png
   # decals: baked to Rec. 709 luminance with the alpha kept (grime is never coloured; research 3.2)
   python tools\imagegen\imagegen.py promote ASSET --to game\assets\generated\decals\water_stain_a.png
   # surfaces: flatten + make tileable + normal + ORM, all tileable; --mono for sealed (never coloured) surfaces
   python tools\imagegen\imagegen.py texture ASSET --to game\assets\generated\textures\concrete_a\concrete_a --size 1024 --mono
   # baked Korean text on an approved plate (queued for review, then promote)
   python tools\imagegen\imagegen.py compose ASSET --layers art\source\paper\x\layers.ko.yaml --font C:\path\MaruBuri-Bold.ttf
   python tools\imagegen\imagegen.py disclosure --write      # docs\legal\ai-disclosure.md (R11)
   python tools\imagegen\imagegen.py audit
   ```

   Every ship command first checks the master's bytes against the reviewed sha256 and refuses an
   AI-generated asset without a logged human pass: a `human-edit` entry, or the tiling (`texture`), decal
   bake or typesetting (`compose`) step itself.

   Each shipped file gets `<file>.prov.json` (role `shipped`, pointing at its master) and a partial Godot
   `<file>.import` with explicit compression (section 7). The master sidecar lists every shipped copy.
6. **Commit by explicit path**: the manifest, approved images and their sidecars under `art/`, rejected
   sidecars, under `game/assets/generated/` each file with its `.prov.json` and `.import`, and
   `docs/legal/ai-disclosure.md`. Images go to Git LFS automatically. The audit fails if the disclosure list
   does not name every shipped AI-generated file (section 8).

### Images made elsewhere (connectors, ChatGPT, by hand)

```powershell
python tools\imagegen\imagegen.py prompt vertical_slice vs030 > prompt.txt   # paste into the other tool
# save the result into art\_inbox\ (git-ignored), then:
python tools\imagegen\imagegen.py record vertical_slice vs030 art\_inbox\img.png --source higgsfield --model gpt_image_2_6 --job-id <id>
```

Sources: `chatgpt`, `codex`, `higgsfield`, `elevenlabs`, `human`, `other --tool NAME`. Only PNG, JPEG and WebP
files are accepted (the formats `.gitattributes` sends to Git LFS; the bytes are stored unmodified), and a batch
of files is recorded whole or not at all. The sidecar records
`params_verified: false` and the observed size (the tool cannot know what was typed elsewhere; pass
`--prompt-file` when the typed prompt differed). Connector and chat output is concept-quality until its terms
are read: approve with `--terms-note "which terms, what they allow"` before it can ship (R8). `--source human`
records `ai_generated: false`.

---

## 4. Cost control

- **Estimates** use OpenAI's own calculator formula (research 1.5, verifier claim 4), image output only:
  `tokens = ceil(base * short * (2,000,000 + w*h) / 4,000,000)`, x4.2 at `low` and x3.3 at `medium` for the
  2.6 models, $30 per million output tokens. Prompt text (about half a cent for a 4,000-character prompt)
  is shown separately; reference images are extra. The tests pin the ten published price points and the
  project's unit costs.
- **Nothing is sent by default.** `--send` needs the key in the environment, a confirmation, and an estimate
  (image output plus prompt text) under both `--max-usd` (default $5) and the manifest's `budget_usd`.
  Reference images are billed as image input ($8 per million tokens) on top; the estimate does not include
  them, so keep `--max-usd` tight for edit requests.
- **Explore cheaply, finish deliberately.** Explore with Flare at `medium` and the small size (n = 4), finalise
  with Sunburst at `high` (n = 2). Use `--only` to send one request at a time.
- **Real numbers.** Each sidecar stores the API's `usage` and `x-request-id`, plus `cost_usd_from_usage`.
  Compare it with the estimate after the first paid request.
- **Review time is the real budget.** The whole vertical slice is about $3; reviewing 70 images is the work.

Dry-run total of `art/requests/vertical_slice.yaml` (27 requests, 70 images):

| Group | Requests | Images | Est. image output |
| --- | --- | --- | --- |
| edu_01 concept frames (entry explore + final, mirror wall) | vs001-vs003 | 8 | $0.277 |
| registered props and the port (prop concepts with selective colour) | vs010-vs013 | 16 | $0.444 |
| T-01 sketches, protagonist turnaround, HUD icon sketch | vs020-vs022 | 8 | $0.314 |
| surface masters: concrete, terrazzo, plaster, rust | vs030-vs033 | 8 | $0.856 |
| decals: water stain, floor scuff, dust ghost | vs040-vs042 | 6 | $0.247 |
| paper: two posters, work order, approval sheet, calendar, badge | vs050-vs055 | 12 | $0.712 |
| title screen lobby (explore + final), surface city matte (explore + final) | vs060-vs063 | 12 | $0.414 |
| **Total** | 27 | 70 | **$3.264** (+ about $0.085 prompt text); $3.125 without the blocked matte |

The final matte card (`vs063`) is marked `blocked_by: O3` until the look and era of the surface city are
decided ([DECISIONS.md](../DECISIONS.md) O3); its explore request is not blocked because it helps decide O3.

---

## 5. Prompts: templates and style blocks

Prompt = template body with slots filled + style block (look family only) + named blocks + numbered
reference roles + `Constraints:` (template negatives + `always`). Slots are the only free text.

- `tools/imagegen/style/style_block.txt`: the paragraph from [style-bible §6](../art/style-bible.md) with three
  amendments for R2 and R3 ("blank brass tags", "No text: ...", "never real or recognisable people, real logos
  or emblems"). A test re-derives it from the Markdown file, so the two cannot drift. Only look-family templates
  attach it (asset prompts would otherwise be forced into a monochrome perspective scene).
- `tools/imagegen/style/blocks.yaml`: versioned named blocks (`look_light`, `set_bureau_detail`,
  `set_time_hardware`, `set_people`, `asset_flat_albedo`, `asset_transparent`, `asset_flat_scan`,
  `sketch_design`, `reference_sheet`) and the `always` negative constraints. Bump `version` on any change;
  every sidecar records it.

| Template | Use | Family | Ships |
| --- | --- | --- | --- |
| `T01_location_concept` | concept | look | never |
| `T02_prop_concept_selective` | concept | look | never |
| `T03_poster_plate` (text-free) | poster_plate | asset | after review |
| `T04_document_plate` (forms, work orders, approval sheets) | paper | asset | after review |
| `T05_id_badge_plate` | badge | asset | after review |
| `T06_calendar_plate` | paper | asset | after review |
| `T07_tileable_surface` (variants concrete, terrazzo, plaster, rust) | texture | asset | via `texture` |
| `T08_grime_decal` | decal | asset | after review |
| `T09_matte_surface_city` (3840x1280 card) | matte | look | after review; blocked by O3 |
| `T10_character_turnaround` | turnaround | reference | never (R6) |
| `T11_ui_icon_sheet` | ui_icon | sketch | never; redrawn as SVG (R6) |
| `T12_t01_tool_sketch` | concept | sketch | never (R6) |

Look frames that will be shown to anyone are graded offline with `post.py grade --mask --level L`, which
mirrors the runtime rule (Rec. 709 luma; chroma = `lerp(0.15, 1, level^0.6)` for level > 0, as in
[CONTRACTS](CONTRACTS.md) section 3) and adds the style bible's 2% warm or cool cast to the gray only.

---

## 6. Uses and fixed sizes

Sizes are fixed per use and tier (research 4.4; every one obeys the API rules: edges multiples of 16, no edge
above 3840, ratio within 3:1, 655,360 to 8,294,400 pixels). `badge` is an addition for CR80 card proportions.

| Use | Explore | Final (other tiers) | Background | Ships | Godot import role |
| --- | --- | --- | --- | --- | --- |
| concept | 1536x864 medium | 2560x1440 high (key 3840x2160 xhigh) | opaque | no | - |
| poster_plate, paper | 1024x1456 medium | 1440x2048 high | opaque | yes | plate |
| badge | 1024x1632 medium | 1360x2160 high | transparent | yes | plate |
| emblem | 1024x1024 medium | 1024x1024 high | transparent | no (SVG by hand) | - |
| sign_plate | 1536x512 medium | 2304x768 high | transparent | yes | plate |
| texture | 1024x1024 medium | 2048x2048 high | opaque | yes | albedo, normal, orm |
| decal | 1024x1024 medium | 1024x1024 high (tall 1024x2048) | transparent | yes | decal |
| matte | 1536x512 medium | 3840x1280 xhigh (equirect 3840x1920) | opaque | yes | matte |
| ui_icon | 1024x1024 medium | 1024x1024 high | transparent | no (SVG by hand) | - |
| ui_illustration | 1536x1024 medium | 1536x1024 high | opaque | yes | ui |
| turnaround | 1536x768 medium | 3072x1536 high | opaque | no | - |

Models: `gpt-image-2.6-flare` explores, `gpt-image-2.6-sunburst` finalises and edits (requests with reference
images go to `/v1/images/edits`). `gpt-image-2` is deprecated (shutdown 2027-02-10) and refused, as are the
retired models.

---

## 7. Provenance, Godot and CI

**Sidecar** (`dot.imagegen.provenance/1`, one per image): `ai_generated`, `role` (master, derived, shipped),
`asset_id`, `file`, `sha256`, size and alpha, `created_utc`; `request` (batch, id, manifest and its sha256,
use, tier, ship intent, out_dir); `generator` (adapter, endpoint, model requested and returned, exact params,
`params_verified`, request id, `usage`, cost estimate); `source` (kind, tool, terms, job id, URL);
`prompt` (template and its sha256 and version, style version and block hash, blocks, slots, `final_text`);
`references` with hashes; `derived_from`, `post` steps, `human_edits`; `review` (status, by, date, checklist,
notes, history); `license` (status, terms, `terms_reviewed`, `contains_generated_text`, `typeset_text`, IP
flags); `ship` (intent, clearance, `steam_disclosure`, `shipped_as`). Shipped sidecars describe the shipped
bytes and carry `master` (asset id, path, sha256).

**Godot.** In a headless import Godot never detects 3D use, so textures would stay Lossless without mipmaps
and normal maps undetected ([research/assets.md](research/assets.md) 4.5). Promotion writes a partial
`.import`; Godot 4.8 accepts it and adds the uid. Verified on this machine with the 4.8 binary in a throwaway
project (2026-12-21): albedo and ORM imported as DXT1 (699,064 bytes at 1024²), normal as RGTC_RG
(1,398,128 bytes), decal with alpha as DXT5, plates as DXT1, all with mipmaps.

| Role | Parameters |
| --- | --- |
| albedo, plate, matte | `compress/mode=2`, `compress/normal_map=2`, `mipmaps/generate=true`, `detect_3d/compress_to=0` |
| normal | as albedo with `compress/normal_map=1` |
| orm | as albedo with `roughness/mode=3` (G) and `roughness/src_normal` set to the set's normal map |
| decal | as albedo with `process/fix_alpha_border=true` |
| ui | `compress/mode=0`, `mipmaps/generate=false` |

Godot treats `*.prov.json` inside the project as resources and exports them under "all resources" unless the
preset excludes them (research L10, and `ResourceLoader.exists()` was true again in the check above). **Every
export preset needs `*.prov.json` in `exclude_filter`.** The Windows Desktop preset on `main`
(`game/export_presets.cfg`) has it; the audit keeps it that way for every future preset.

**CI** (`.github/workflows/imagegen-audit.yml`): validates templates and manifests, prints the vertical-slice
dry run, runs the pytest suite (with Noto CJK installed so the Hangul test cannot be skipped), and runs
`tools/imagegen/audit.py`, which fails when any file under `game/assets/generated/` lacks a valid, approved,
cleared, hash-matching sidecar with a logged human pass, or a `.import`, when its master is missing, when a
sidecar or `.import` is orphaned, when a shipped AI-generated file is not listed in
`docs/legal/ai-disclosure.md`, or when an export preset lacks `*.prov.json` in `exclude_filter`. Hashes are read from Git LFS
pointers, so CI needs no LFS bandwidth.

---

## 8. Steam: "Pre-Generated" AI content

Valve's content survey asks about AI-generated content that ships with the game and is consumed by players
([research 6.3](research/imagegen.md#63-steam)). Anything this pipeline ships is **Pre-Generated** (made during
development). Because the game generates nothing at run time (R10), the **Live-Generated** section, which also
asks for guardrails, does not apply. Concept art, turnarounds and sketches that never ship are not in scope,
but any generated image used on the store page or in a trailer is marketing material and must be consistent
with the disclosure.

```powershell
python tools\imagegen\imagegen.py disclosure --write      # docs\legal\ai-disclosure.md
```

writes the list of shipped generated files (use, model, source, licence status, human pass, master) and the
draft statement below. Commit it in the same change that ships an asset (R11); the audit fails when a shipped
AI-generated file is missing from it.

> Some background surface textures, grime decals, blank poster and form illustrations and distant background
> plates were generated with OpenAI GPT Image models during development, then edited, tiled and graded by the
> developers. All text and typography, UI, logos, characters, 3D models, level design and writing are made by
> people. The game does not generate any content with AI while it runs.

If the audience's reaction to a disclosure is a concern, the fallback is to generate only concept art and
turnarounds, which ship nothing and need no image disclosure. This is engineering policy, not legal advice;
see research 6.2 and 6.4 for copyright and the Korean AI Basic Act.

---

## 9. Differences from the research draft

For the integrator; each was deliberate.

- Manifests are batches in `art/requests/*.yaml` (`dot.imagegen.batch/1`) instead of one file per request under
  `tools/imagegen/requests/`; ids are unique across all manifests.
- `run` is a dry run unless `--send`; `plan` became `run --summary`. A `--max-usd` cap and manifest `budget_usd`
  were added, and `blocked_by` for requests waiting on an open decision.
- The style source is `style/style_block.txt` (the amended §6 paragraph) plus `style/blocks.yaml`, instead of one
  `style_bible.yaml`.
- The twelve templates follow this task's list (location concept, prop concept with selective colour, poster,
  document, badge, calendar, surface with variants, decal, matte, character turnaround, UI icon sketch, T-01
  sketch). The research's transfer key frame, seal/emblem, sign blank, UI illustration and edit templates
  (E01 to E03) are not included; the `emblem`, `sign_plate` and `ui_illustration` uses still exist.
- New use `badge` (1024x1632 / 1360x2160).
- Review status `pending` instead of `draft`; images wait in `art/review/`. `ai_generated` and `role` were added.
  `license.contains_generated_text` (must be false) is separate from `license.typeset_text` (allowed).
- `grade_selective` follows the contract's runtime curve `lerp(0.15, 1, level^0.6)` instead of `level^0.6`.
- Added: `compose`, `human-edit`, `disclosure`, `.import` writing, LFS-pointer hashing in the audit, master and
  orphan checks, glyph-coverage check in `compose_text`.
- Added in review: references confined to `art/` and checked again before sending; manifests confined to
  `art/requests/`; sha256 checks before approve, promote and texture; R5 and R11 enforced by `promote` and the
  audit; decals shipped baked to luminance (research 3.2 says so; the draft promoted them unchanged);
  `compose_text` measures real glyph ink against the box instead of the nominal font size; pinned
  requirements.

## 10. Known limits

- The live API call has never run. The request body follows the reference; the first paid request (section 3,
  step 3) is the test.
- Cost figures are the calculator's estimate, not billing. Batch pricing for 2.6 is contradictory in the docs
  and is not used.
- Derived normal and ORM maps are heuristics (brightness is not height): fine for walls at walking distance,
  wrong for hero surfaces.
- Cross-fade tiling ghosts on structured patterns; grids, planks and divider strips are procedural.
- Whether a connector passes an exact custom size to OpenAI is untested; `record` stores the observed size.
- The audit trusts the reviewer's checklist; it cannot see pseudo-writing by itself. It also cannot check
  pixels in CI (no LFS content there): that a shipped decal is gray rests on `promote`, not on the audit.
- Reference images are not included in the cost estimate (image input tokens; no formula was verified).
