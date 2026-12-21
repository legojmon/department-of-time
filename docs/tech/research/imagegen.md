# Image generation pipeline (GPT image models)

Research date: 2026-12-21. Topic: how generated images are requested, reviewed, stored and used in Department of Time, with full provenance. This document is a proposal for open question O2 in [DECISIONS.md](../../DECISIONS.md).

**No image was generated and no credits were spent to write this.** All tooling in the appendices was tested offline with synthetic numpy images.

How claims are marked:

- `[V:Sn]` verified against source *n* in [section 10](#10-sources).
- `[V:Ln]` verified by a local test listed in [section 9](#9-verification-log).
- `[U]` unverified: from memory, from a search-result summary that was not opened, or not executable without spending credits.

---

## 0. Summary and decisions

1. **Provider and model.** Call the OpenAI Image API directly. Use `gpt-image-2.6-flare` to explore and `gpt-image-2.6-sunburst` for finals and edits. Do not build on `gpt-image-2`: it is deprecated and shuts down on 2027-02-10 `[V:S7]`.
2. **"Astra 6.3"** is GPT-6.3 Astra (`gpt-6.3-astra`), OpenAI's flagship text model `[V:S6][V:S17]`. It is not an image model. Images come from the GPT-Image-2.x family.
3. **Generated images never carry text.** Every poster, form, sign and badge is generated as a text-free plate. Korean and English text is set with the project fonts, in the engine (`Label3D`) or by a compositor script. Reasons are in [section 3.3](#33-b-in-world-2d-graphics-rank-3).
4. **Two prompt families.** *Look* prompts picture the game as the player sees it (monochrome, selective color) and never ship. *Asset* prompts produce flat, evenly lit, full-color sources. The game's look is then applied by the engine, or offline by a tested function that mirrors the shader (`chroma = level ^ 0.6`).
5. **Fixed sizes per use**, all inside the documented API limits ([section 4.4](#44-fixed-sizes-per-use)).
6. **Provenance is mandatory.** One YAML request manifest per batch, one JSON sidecar per image (prompt, model, parameters, date, source, hashes, review, licence status). A CI audit refuses any file under `game/assets/generated/` without an approved, hash-matching sidecar. Tested end to end `[V:L6]`.
7. **Where files live.** Everything generated lands in `art/` (outside the Godot project). Only reviewed, cleared files are copied to `game/assets/generated/`.
8. **Textures.** Use the image model only for stochastic surfaces and grime. Flatten, make tileable and derive normal and ORM maps with `tools/imagegen/post.py` (seam metric 9.60 to 1.00 in the test `[V:L5]`). Build structured patterns (tile grids, planks) procedurally.
9. **Identity assets are made by people**: logo, seal, key art, characters, UI icons. AI output is a sketch for those, never the shipped file ([section 6](#6-what-may-ship-rules-licensing-steam)).
10. **Steam.** Anything that ships is "Pre-Generated" AI content and must be described in the content survey `[V:S20]`. The game generates nothing at run time, so the "Live-Generated" rules do not apply.
11. **Connectors.** Higgsfield and ElevenLabs both expose the GPT-Image family in this session `[V:L7]`. They go through the `record` (manual) adapter and are concept-only by default, because cost, parameters and licence terms are less transparent than the direct API.
12. **Cost is not the constraint.** A full vertical-slice plan of about 580 images is roughly $35 of image output, about $100 with rerolls ([section 1.5](#15-price), OpenAI's calculator formula). Review time is the real budget. Corrected by verifier: this line said $50 and $150; those came from a heuristic that overprices non-square sizes, and remain a safe ceiling.

Things the user must decide or supply are in [section 8](#8-risks-and-open-questions).

---

## 1. OpenAI image generation API as documented today

`platform.openai.com/docs/...` now redirects (HTTP 301) to `developers.openai.com/api/docs/...` `[V:S1]`.

### 1.1 Models

| Model ID | Status on 2026-12-21 | Notes | Mark |
| --- | --- | --- | --- |
| `gpt-image-2.6-sunburst` | Current. Default model for a new edit | "Image generation and editing for detailed visual work." Supports `v1/images/generations` and `v1/images/edits`. The model page lists Responses, Chat Completions, Batch and fine-tuning as not supported | `[V:S5][V:S4]` |
| `gpt-image-2.6-flare` | Current | "Image generation and editing for fast iteration" | `[V:S6]` |
| `gpt-image-2.5-sunburst`, `-2026-09-08` | Current | Usable from the Responses `image_generation` tool and from the Batch API. Sizes above 2560x1440 are "experimental" | `[V:S1][V:S3][V:S10]` |
| `gpt-image-2.5-flare`, `-2026-09-08` | Current | Same | `[V:S3][V:S10]` |
| `gpt-image-2`, `gpt-image-2-2026-04-21` | Deprecated 2026-11-10, shutdown 2027-02-10 | Replacement: 2.6 Sunburst or Flare | `[V:S7]` |
| `gpt-image-1.5`, `gpt-image-1-mini`, `chatgpt-image-latest` | Shut down 2026-12-01 | | `[V:S7]` |
| `gpt-image-1` | Shut down 2026-10-23 | | `[V:S7]` |
| `dall-e-2`, `dall-e-3` | Shut down 2026-05-12 | `POST /images/variations` was retired the same day and returns HTTP 410 | `[V:S7][V:S4]` |

Guidance from the docs: choose Sunburst "where editing precision matters most" and Flare "for fast, high-quality everyday image generation" `[V:S1]`. Press coverage dates the 2.6 launch to 2026-11-04 `[U]` (search summary of S31).

### 1.2 What "up to Astra 6.3" refers to

- GPT-6.3 Astra is OpenAI's flagship model, API ID `gpt-6.3-astra`, described as "our new flagship model for your hardest work", priced at $8 input and $40 output per million tokens `[V:S6][V:S17]`. Press dates the release to 2026-12-11 `[U]`.
- The same family has `gpt-6.2-sol`, `gpt-6.1-terra` and `gpt-6-luna` `[V:S6]`.
- Astra is a text and multimodal-understanding model. The announcement says nothing about generating images `[V:S17]`. In the API it can *host* the Responses `image_generation` tool; the docs' own example puts `gpt-6.3-astra` at the top level and `gpt-image-2.5-sunburst` in the tool's `model` field `[V:S1]`.
- So "GPT image models up to Astra 6.3" most plausibly means: an account that reaches the current flagship (ChatGPT, Codex or API), where pictures are produced by Images 2.6 / GPT-Image-2.6. **I could not verify what the user's own plan includes** (ChatGPT subscription, Codex, or an API organisation with credits) `[U]`. The pipeline works in both cases: `run` needs an API key, `prompt` + `record` needs only a chat window.
- ElevenLabs lists `gpt-6.3-astra-llm` as an LLM node, next to separate `gpt-image-*` image nodes `[V:L7]`, which is consistent with the above.

### 1.3 Endpoints and parameters

| Endpoint | Use | Mark |
| --- | --- | --- |
| `POST /v1/images/generations` (JSON) | Text to image | `[V:S3]` |
| `POST /v1/images/edits` (JSON, or multipart with `image[]`) | Edit, or generate guided by 1 to 16 input images given as URL, base64 data URL or file ID | `[V:S4]` |
| Responses API tool `{"type": "image_generation", "model": "gpt-image-2.5-..."}` | Conversational flows. Not used here: 2.6 is not on Responses | `[V:S1][V:S5]` |
| `POST /v1/content_provenance_checks` | Checks a file for OpenAI C2PA and SynthID signals | `[V:S11]` |

Request parameters that matter to this project `[V:S3][V:S4]`:

| Parameter | Values | Project use |
| --- | --- | --- |
| `model` | the six IDs above; "Specify the model explicitly" | Always pinned in the manifest |
| `prompt` | up to 32,000 characters | Templates render to 1,168 to 3,950 characters `[V:L6]` |
| `n` | 1 to 10 | 4 when exploring, 2 for finals |
| `size` | `auto`, `1024x1024`, `1536x1024`, `1024x1536`, or custom `WIDTHxHEIGHT` | Fixed per use |
| `quality` | `low`, `medium`, `high`, `xhigh`, `max`, `auto` (default `auto`) | `medium` explore, `high` final, `xhigh` for 4K plates |
| `complexity` | `low`, `medium`, `high`; planning effort, no separate fee, default `high` | `high` for layouts, `low` for targeted edits |
| `background` | `transparent`, `opaque`, `auto`; transparent needs `png` or `webp` | `transparent` for decals, emblems, sign blanks, icons |
| `output_format` | `png` (default), `webp`, `jpeg`, `gif`, `svg` (SVG needs project access) | `png` always; SVG only if the project is enabled |
| `output_compression` | 0 to 100, JPEG and WebP only | Not used |
| `moderation` | `auto` (default), `low` | `auto` |
| `images` (edits) | 1 to 16 items | Reference chaining, at most 3 in practice |
| `mask` / `markup` (edits) | Mask with alpha, or a transparent PNG annotation layer for the first image; not both | Seam repair (E02) |
| `store`, `previous_request_id`, `encrypted_edit_state` | Multi-turn "stable edits"; stored IDs expire 30 days after the first saved edit | Edit sessions only, not an archive |
| `stream`, `partial_images` | 0 to 3 partials, each adds 100 output tokens | Not used |

Facts with consequences:

- **There is no `seed` parameter** in the API reference `[V:S3]`. A result cannot be regenerated. Provenance therefore stores the output bytes and their hash, not a recipe to rerun.
- GPT image models always return base64 (`b64_json`); `revised_prompt` is not returned `[V:S3]`. The prompt we send is the prompt of record.
- The response carries `usage` (input, output, image and text token counts) and may report a dated snapshot in `model` `[V:S3]`. The adapter writes both into the sidecar.
- "Masking with GPT Image is entirely prompt-based"; the mask may not be followed exactly `[V:S1]`. For regions that must stay pixel-identical the docs recommend compositing the approved edit back onto the original `[V:S8]`.

### 1.4 Sizes, formats, transparency, references

- Custom sizes for 2.5 and 2.6: both edges multiples of 16, no edge above 3840, aspect ratio between 1:3 and 3:1, total pixels between 655,360 and 8,294,400 `[V:S1][V:S3]`. `tools/imagegen` enforces these four rules before any request leaves the machine `[V:L6]`.
- Consequences: 4096x4096 is impossible (2880x2880 is the largest square). A 2:1 equirectangular sky tops out at 3840x1920. A 4:1 sign strip must be cropped from a 3:1 image.
- Transparent background: `background: "transparent"` with PNG or WebP `[V:S3]`. The prompting guide warns to check the decoded alpha channel: "A drawn checkerboard is not transparency" `[V:S8]`. `post.alpha_report()` automates that check `[V:L5]`.
- Reference images: up to 16 per edit request `[V:S4]`. The guide's advice is to give each input a number and a role, and to separate what changes from what is preserved `[V:S8]`. There is no fine-tuning for these models `[V:S5]`; consistency comes from references and fixed prompt blocks only.
- SVG output exists (`output_format: "svg"`, `n = 1`, project access required) `[V:S1][V:S3]`. Whether this project has access is unknown `[U]`.

### 1.5 Price

Official rates, identical for 2.6, 2.5 and 2 `[V:S2][V:S5]`:

| Per 1M tokens | Standard | Batch |
| --- | --- | --- |
| Text input | $5.00 | $2.50 |
| Image input (references) | $8.00 | $4.00 |
| Image output | $30.00 | $15.00 |
| Cached text / cached image input | $1.25 / $2.00 | $0.625 / $1.00 |

The official pages print no per-image table for 2.6; the image generation guide embeds a calculator instead `[V:S1][V:S2]`. The calculator's formula is readable in the page's own script `[V:S33]` and is given below. Third-party figures, every one of which that formula reproduces `[V:L9]`:

| Size | low | medium | high | Source |
| --- | --- | --- | --- | --- |
| 1024x1024 | $0.025 | $0.043 | $0.053 | fal.ai pricing notes `[V:S18]` (third party) |
| 1536x1536 | | | $0.075 | `[V:S18]` |
| 2048x2048 | $0.050 | $0.088 | $0.107 | `[V:S18]` |
| 2880x2880 | | | $0.178 | `[V:S18]` |
| 1024x1024 `xhigh` / `max` | $0.094 / $0.211 (3,122 / 7,024 tokens) | | | OpenAI calculator formula `[V:S33][V:L9]` |

The same page says 2.6 uses about 4.2 times the output tokens of 2.5 at `low` and 3.3 times at `medium`, and the same at `high` and above `[V:S18]`. Those two multipliers are constants in OpenAI's calculator `[V:S33]`.

Corrected by verifier: the `xhigh` and `max` row was marked `[U]`. Both token counts are what OpenAI's own calculator returns, so the row is now verified.

**OpenAI's calculator formula** for GPT-Image-2.5 and 2.6 `[V:S33]`, with `base` = 16 (`low`), 24 (`medium`), 48 (`high`), 64 (`xhigh`), 96 (`max`):

```
short  = round_half_to_even(base x short_edge / long_edge)
tokens = ceil(base x short x (2,000,000 + width x height) / 4,000,000)
GPT-Image-2.6 only:  tokens = ceil(tokens x 4.2) at low,  ceil(tokens x 3.3) at medium
cost   = tokens x $30 / 1,000,000
```

A non-square image therefore costs less than a square one with the same pixel count, because the token grid shrinks with the aspect ratio. `imagegen.py plan` uses this formula (`output_tokens` in appendix A) `[V:L9]`. It covers image output only: prompt text ($5 per 1M tokens, about half a cent for a 4,000-character prompt) and reference images ($8 per 1M) are extra. The calculator is itself an estimate; the true figure is `usage.output_tokens` in each response, which the sidecar stores.

Corrected by verifier: `plan` first estimated cost as `tokens(1024², quality) x (pixels / 1024²)^0.55 x $30/1M`. That heuristic was fitted to square sizes only. Against OpenAI's formula it overprices every non-square size used here, from 1.5 times (1440x2048) to 3.1 times (3840x1280). The table below, the sample costs in section 7, the plan total and `estimate_usd` in appendix A were recomputed.

Estimated unit cost at the project's fixed sizes with `gpt-image-2.6-*` (OpenAI's calculator formula, image output only) `[V:L9]`:

| Use | Size | Quality | Output tokens | Per image |
| --- | --- | --- | --- | --- |
| Concept, explore | 1536x864 | medium | 924 | $0.028 |
| Concept, final | 2560x1440 | high | 1,843 | $0.055 |
| Key art | 3840x2160 | xhigh | 5,930 | $0.178 (`max`: 13,342 tokens, $0.40) |
| Poster or paper plate | 1440x2048 | high | 2,020 | $0.061 |
| Texture master | 2048x2048 | high | 3,568 | $0.107 |
| Decal | 1024x1024 | high | 1,756 | $0.053 |
| Matte strip | 3840x1280 | xhigh | 2,324 | $0.070 |
| Turnaround | 3072x1536 | high | 1,935 | $0.058 |

A vertical-slice plan (6 locations, 24 plates, 30 texture sets, 40 decals, 6 matte views, 25 props, icons and illustrations; 578 images) comes to about $34 of image output, or roughly $100 with three rounds of rerolls and edits `[V:L9]`.

Corrected by verifier: this said $49 and $150, from the heuristic. The per-category counts behind the 578 were not recorded, so the verifier rebuilt a mix with that total (48 explore and 12 final concept frames, 96 explore and 48 final plates, 120 texture masters, 160 decals, 24 explore and 12 final matte strips, 50 turnarounds, 8 UI images). It costs $45 under the heuristic and $34 under OpenAI's formula. Keep $150 as the ceiling.

**Batch API discrepancy.** The Batch guide lists only the 2.5 models for image endpoints (50% off, 24-hour window) `[V:S10]`, and the 2.6 model page says Batch is not supported `[V:S5]`, yet the pricing page prints batch rates for 2.6 `[V:S2]`. Treat batch as 2.5-only until a test says otherwise. At these volumes batch is not worth the complexity.

### 1.6 Rate limits and latency

- The docs publish no images-per-minute or token-per-minute numbers for image models. Limits "vary by usage tier and account"; the place to read them is Settings > Organization > Limits, and the `x-ratelimit-*` response headers `[V:S5][V:S9]`.
- Usage tiers are Free, Build, Launch and Grow, reached at $5, $100 and $500 of cumulative credit purchases `[V:S9]`.
- "Complex prompts may take up to 2 minutes to process" `[V:S1]`. The adapter uses a 600-second timeout and sends one request per manifest.

### 1.7 Content policy, provenance signals, ownership

Policy points that touch posters, signage and badges (Usage Policies, effective 2026-12-17) `[V:S13]`:

- No "deceit, fraud, scams, spam, or impersonation". A fictional agency is fine; anything that could pass as a real authority's notice or a real identity document is not. Prompts say "fictional government agency" and "video game prop", and badges are generated blank.
- No "use of someone's likeness, including their photorealistic image or voice, without their consent". No real people; staff faces are described as generic.
- Restrictions on "political campaigning". Bureau propaganda posters are fiction, but keep real parties, flags and slogans out.
- No "attempts to infringe on intellectual property rights of others". No artist names, no real logos, no real ministry emblems in prompts or references.
- All prompts and outputs are filtered; a block returns `error.code = "moderation_blocked"` with a `moderation_stage` `[V:S1]`. The adapter prints the error and writes nothing.

Provenance signals:

- Images from the OpenAI API carry C2PA Content Credentials and an invisible SynthID watermark `[V:S12]`. The metadata records the tool and time, not the user or prompt `[V:S12]`.
- C2PA metadata is lost by "editing, converting, or sharing"; SynthID "may survive some transformations" `[V:S11]`.
- OpenAI asks users not to "intentionally remove or tamper with metadata identifying content as AI-generated", with an exemption for good-faith processing `[V:S12]`. The pipeline therefore stores the provider's bytes untouched in `art/` and derives game files from them; importing a texture into an engine is ordinary processing.

Ownership and indemnity:

- API (Services Agreement, effective 2026-01-01): the customer "owns all Output" and OpenAI "assigns to Customer all OpenAI's right, title, and interest, if any, in and to Output"; "Output may not be unique" `[V:S14]`.
- ChatGPT (Terms of Use, effective 2026-01-01): same ownership and assignment wording `[V:S16]`.
- Service Terms (updated 2026-12-14): OpenAI indemnifies claims that the customer's use of Output infringes, with exclusions that matter here: Output that "was modified, transformed, or used in combination with" other products, trademark claims, cases where the customer "knew or should have known" `[V:S15]`. Tiling, grading and compositing are modifications, so do not count on the indemnity for shipped textures.
- Owning the output is not the same as holding a copyright in it; see [section 6.2](#62-copyright-status-of-generated-images).

### 1.8 Korean text in generated images

- Evidence for: Korean press reported at the Images 2.0 launch (April 2026) that Hangul renders correctly, and one vendor review scored multilingual text 4.9 out of 5 over about 200 prompts `[U]` (search summaries of S30; no controlled benchmark found).
- Evidence against relying on it: OpenAI's own limitations list still says the model "can still struggle with precise text placement and clarity" and with layout-sensitive compositions `[V:S1]`; the connector guide advises keeping text to one to five words `[V:L7]`; the prompting guide says to "check spelling and legibility in the output" `[V:S8]`.
- Assessment: short Hangul headlines probably come out right most of the time. Body text, numbers, tables, stamps and small print will not be right every time, and one broken syllable on a wall is the most recognisable AI tell there is. The decision in section 3.3 does not depend on the hit rate.

---

## 2. What this session exposes through connectors

Only read-only tools were called: Higgsfield `models_list`, `models_get`, `models_explore`; ElevenLabs `creative_get_model_guide`, `creative_get_model_schema` `[V:L7]`. No generate, estimate or balance tool was called.

### 2.1 Higgsfield

Two connectors are present: a full one (generation tools exist, not used) and a read-only one. `models_explore` returned 64 image models. The GPT-Image family:

| `model` id | Upstream | Parameters | References | Aspect ratios |
| --- | --- | --- | --- | --- |
| `gpt_image_2_6` | GPT Image 2.6 Sunburst | `quality` auto, low, medium, high, xhigh, max (default medium); `resolution` 1k, 2k, 4k (default 1k); `background` auto, opaque, transparent; `batch_size` 1 to 4; `output_format` png, jpeg, webp, gif, svg; `size` WIDTHxHEIGHT or auto; GIF `frame_count`, `frame_duration_ms` | up to 16 (none for SVG) | auto, 1:1, 3:2, 2:3, 4:3, 3:4, 16:9, 9:16, 21:9, 27:16, 16:27, 9:8, 8:9, 4:5, 5:4 |
| `gpt_image_2_6_flare` | GPT Image 2.6 Flare | Same, default `quality` low | up to 16 | Same |
| `gpt_image_2_5` | GPT Image 2.5 | `variant` flare or sunburst (default flare); `quality` low to max (default low); `resolution` 1k, 2k, 4k; `background` | up to 16 | Same |
| `gpt_image_2` | GPT Image 2 (deprecated upstream) | `resolution` 1k, 2k, 4k; `quality` low, medium, high (default low) | yes | 1:1, 4:3, 3:4, 16:9, 21:9, 9:16, 3:2, 2:3 |

- **Cost per image is not in these responses.** The models carry a `supports_unlim` flag (true for `gpt_image_2_6`, `gpt_image_2_5`, `gpt_image_2`), and the account block returned `unlim: {available: false}` and no free generations. Credit prices come only from the estimate and balance tools, which were out of bounds.
- Other models there that fit this project: `nano_banana_3` (8K, transparent PNG, masked edit), `nano_banana_3_layer_separation` (splits an image into transparent layers; useful for matte parallax), `seedream_5_5` (transparent background, edits that preserve the rest), `flux_3_1_image` (mask plus bounding boxes), `ideogram_4_6` (typography, masked edit, transparent), `recraft_v4_1` and `ideogram_vector` (vector output with a fixed colour list), `topaz_image` and `bytedance_image_upscale` (upscalers), `image_background_remover`, `outpaint`.

### 2.2 ElevenLabs

- Image models named in the schema tool: `gpt-image-2`, `gpt-image-2.5-sunburst` (the connector's default image model), `gpt-image-2.5-flare`, `gpt-image-2.6-sunburst`, `gpt-image-2.6-flare`, and non-OpenAI models (Gemini image, Seedream 4 to 5.5, FLUX 1 Kontext / 2 Pro / 3, Krea 2 and 3, Ideogram 4.5 and 4.6, Recraft 4 and 4.1, Runway Gen-4 Image, Kling Omni Image, Topaz upscale, BiRefNet background removal).
- `gpt-image-2.6-sunburst` schema: `aspect_ratio` (auto, 1:1, 4:5, 5:4, 3:4, 4:3, 2:3, 3:2, 1:2, 2:1, 9:16, 16:9, 21:9, 1:3, 3:1; default 16:9), `resolution` 1K, 2K, 4K (default 1K), `quality` low to max (default high), `background` transparent, opaque, auto, `custom_width` and `custom_height` 64 to 3840, GIF frame settings, prompt up to 32,000 characters, inputs `prompt` and `images`. `gpt-image-2.5-sunburst` is the same without GIF. `gpt-image-2` has `quality` low, medium, high and no `background`.
- The connector's guide for the family says: up to 10 reference images (the API itself allows 16 `[V:S4]`), put exact copy in quotes, keep text to one to five words, write an explicit preserve list for edits, avoid quality buzzwords.
- **Cost per image is not shown** by the two read-only tools. The guide gives only relative multipliers for GIFs.

### 2.3 How the connectors fit

They are a way to make pictures without an API key, and the coding agent can drive them over MCP once the user approves the spend. They are weaker on provenance: the tool schemas that were read show no token `usage` and no cost per image (a generation result was not inspected `[U]`), and licence terms are the connector's, not OpenAI's:

- Higgsfield's help centre says it claims no ownership of inputs or outputs and does not tie commercial use to a plan; outputs may not be used to train models; outputs are non-exclusive `[V:S28]`.
- ElevenLabs' Image & Video terms say rights in Output follow the underlying ElevenLabs agreement and that third-party model providers' terms "apply to your use" `[V:S29]`. Search results say the free plan carries no commercial licence `[U]`.

Rule: connector output is recorded with `imagegen.py record --source higgsfield|elevenlabs`, defaults to concept-only, and may be marked `candidate` only after the terms have been read and noted in the sidecar.

Corrected by verifier: the provenance sentence above first said that connector parameters are presets (`1k`, `2k`, `4k`) rather than exact sizes. That is wrong for the 2.6 models. Higgsfield `gpt_image_2_6` takes `size` as `WIDTHxHEIGHT` and ElevenLabs `gpt-image-2.6-sunburst` takes `custom_width` and `custom_height` up to 3840, as sections 2.1 and 2.2 already list and as the verifier re-read from both connectors `[V:L11]`. Whether the requested size reaches OpenAI unchanged was not tested `[U]`. The rule above does not depend on this point.

---

## 3. Use cases, ranked by value

Ranking weighs what the game gains, how reliable the model is at the task, and what can go wrong legally or visibly.

| Rank | Use | Ships in the game? | Why this rank |
| --- | --- | --- | --- |
| 1 | (a) Concept art and style frames per location | No | Unblocks modelling and lighting for every room. No legal exposure because nothing ships. Best loop: paint over an engine gray-box screenshot |
| 2 | (c) Decals and stochastic surface textures | Yes | Largest visible gain per hour in a concrete facility whose story is leaks and wear. The model is good at organic noise. Low IP risk |
| 3 | (b) In-world 2D graphics as text-free plates | Yes (plates only) | Wall notices are "the voice of the organisation" (01-bureau). High tonal value, but only with real typesetting on top |
| 4 | (f) Reference turnarounds for 3D modelling | No | Speeds up about 25 hero props. Views are never fully consistent, so reference only |
| 5 | (d) Matte plates for the frozen surface city | Yes | Few shots, heavy narrative weight. Needs depth layers. Blocked by open decision O3 (city era) |
| 6 | (e) UI illustrations and icons | Sketch only | UI is the identity layer; it must be exact vector work in the project's type and colour system |

### 3.1 (a) Concept art and style frames (rank 1)

- Templates: T01 (location), T02 (transfer moment), E01 (paint-over).
- **Preferred loop:** block the room in Godot, capture a screenshot at the play camera, send it as reference 1 with E01 ("preserve camera, walls, openings, pipe runs; change materials and dressing"). The frame then matches real geometry, and the before/after pair is in the same composition, which is what a visual review needs.
- Explore at 1536x864 `medium` with Flare (4 per request), finalise at 2560x1440 `high` with Sunburst.
- **Lock the look deterministically.** For final frames do not trust the model's idea of "monochrome". Generate in colour, paint a mask over the registered objects, and run `post.grade_selective(image, mask, level, tone)`. It applies the game's own rule (`chroma = level ^ 0.6`, Rec. 709 luma) and the 2% warm or cool cast from the style bible. In the test, chroma outside the mask is exactly 0 and levels 0.1, 0.5, 1.0 give 25%, 66%, 100% of source chroma `[V:L5]`.
- Never ships. If a frame is used on the Steam page or in a trailer it becomes marketing material and must be disclosed ([section 6.3](#63-steam)).

### 3.2 (c) Tileable textures and decals (rank 2)

What to generate and what not to:

| Surface type | Method |
| --- | --- |
| Stochastic: cast concrete, plaster, old paint, rust, carpet, terrazzo chips, stains | T07 at 2048x2048, then `post.py` |
| Structured: tile grids, planks, brick, perforated ceiling tile, board-form lines | Build procedurally (Material Maker or Blender), use a generated texture only as a grunge overlay. Cross-fading a grid produces ghosting |
| Grime, leaks, rust runs, scuffs, mould | T08 with `background: transparent`, used as Godot `Decal` |

Texture pipeline, as implemented in `post.texture_set()` `[V:L5]`:

1. **Generate a flat colour master** (T07 with the `asset_flat_albedo` block: front-on, shadowless, no focal point). The API has no tiling option `[V:S3]`, so "seamless" in the prompt is a request, not a guarantee.
2. **Flatten lighting.** Divide by a wide Gaussian of the luminance. Test: low-frequency spread 0.578 to 0.083.
3. **Make tileable.** Two separable passes; each cross-fades both edges with the half-rolled copy, so the copy's own seam sits where its weight is zero. Low frequencies blend linearly and high frequencies with a variance-preserving weight, so the band does not go soft. Test: seam metric 9.60 to 1.00, where 1.00 means the wrap seam is as smooth as any other row. A 2x2 tiling was inspected by eye: no visible seam, no blurred band. The first version of this function (a single 2D weight) left visible square patches and was replaced; that is why the eye check is in the review list.
4. **Derive maps.** Height from band-passed luminance, normal by Sobel in wrap mode (OpenGL Y+, which Godot expects `[V:S25]`), roughness from inverted luminance, AO from height cavities, packed as ORM with occlusion in red, roughness in green, metallic in blue `[V:S25]`. Derived maps stay tileable (seam 1.02).
5. **Optionally bake to luminance** (`--mono`) for sealed surfaces that never carry colour in the game. Colour masters stay in `art/source/`, so a surface can be re-exported in colour if the story registers it later.

Limits of step 4: brightness is not height. The result is acceptable micro-relief for walls and floors seen at walking distance, and wrong for anything with real depth. Alternatives:

| Tool | What it adds | Mark |
| --- | --- | --- |
| DeepBump | ML normal, height and curvature from a single image; Blender add-on and CLI; GPL-3.0 | `[V:S27]` |
| Material Maker | Open-source node-based procedural materials, built on Godot; v1.5 (January 2026) added command-line export | `[U]` search summary |
| Materialize | Free photo-to-PBR tool; the Valve wiki advises against its diffuse-to-height step | `[U]` search summary |
| `Image.bump_map_to_normal_map()` | Godot's own height-to-normal, callable from an import script | `[V:L3]` |
| E02 masked seam repair | Roll by half, mask the cross, let the edit endpoint repaint it; better than cross-fading for semi-structured surfaces | `[U]` not run |
| Upscalers (Topaz, via connectors) | 2x for hero surfaces | `[U]` not run |

Godot import settings. A PNG dropped into the project imports as Lossless without mipmaps (`compress/mode=0`, `mipmaps/generate=false`) `[V:L2]`, and only switches when the editor detects 3D use `[V:S25]`. Write the `.import` parameters explicitly:

| File | `.import` parameters | Result for 1024x1024 `[V:L2]` |
| --- | --- | --- |
| `*_albedo.png` | `compress/mode=2`, `mipmaps/generate=true` | DXT1, 0.67 MB |
| `*_normal.png` | `compress/mode=2`, `compress/normal_map=1`, `mipmaps/generate=true` | RGTC RG, 1.33 MB |
| `*_orm.png` | `compress/mode=2`, `mipmaps/generate=true`, `roughness/mode=3`, `roughness/src_normal="res://.../*_normal.png"` | DXT1, 0.67 MB |

Enum order checked in the 4.8 binary `[V:L4]`: `compress/mode` is Lossless, Lossy, VRAM Compressed, VRAM Uncompressed, Basis Universal; `compress/normal_map` is Detect, Enable, Disabled; `roughness/mode` is Detect, Disabled, Red, Green, Blue, Alpha, Gray. "VRAM Compressed" is the documented default for 3D, and mipmaps cost about 33% more memory `[V:S25]`.

Budget on the integrated Radeon: one 1024² material set is 2.67 MB of VRAM, a 2048² set four times that. Recommendation `[U]` (judgement, not measured in a scene): 1024² for most surfaces at about 512 px per metre, 2048² for at most eight hero surfaces per level, plus one shared tiling micro-detail normal through `detail_enabled` for close range. `ORMMaterial3D` with `orm_texture`, `uv1_triplanar` and anisotropic filtering loads in 4.8 `[V:L3]`.

Decals: `Decal` has `texture_albedo`, `texture_normal`, `texture_orm`, `albedo_mix`, `normal_fade`, distance fade and `cull_mask` `[V:L1]`; it works in Forward+ and Mobile only, and decal textures go into an automatic atlas `[V:S25]`. Author decals near-neutral and ship them baked to luminance: grime is never a registered object, so it must be grey however the selective-colour effect ends up being implemented.

Where the 32-core server helps: batch `texture_set` over all masters, DeepBump or upscaler inference, Blender bakes. Generation itself is a remote call.

### 3.3 (b) In-world 2D graphics (rank 3)

**Decision: generated images carry no text. Not Korean, not English, not numerals.**

1. Reliability: see section 1.8. Headlines often work; forms, numbers and stamps do not, and they are exactly what this bureau is made of.
2. The text is still changing. Every worldbuilding line is marked "proposal"; slogans will be rewritten many times. Typeset text is a one-line edit; baked text is a regeneration.
3. Numbers are the game's subject (04-time-units). `−2년 114일` must be exact and in the instrument font.
4. Localisation: one plate serves Korean and English.
5. Sharpness: an MSDF font stays crisp at any distance; a texture does not.
6. One type system: the project already chose its fonts (20-ui-typography). Generated lettering would be a sixth, uncontrolled typeface.

How text gets onto a plate:

| Mode | When | How | Mark |
| --- | --- | --- | --- |
| A. Engine-native | Anything the player can walk up to | A prop scene: quad with the plate texture plus `Label3D` children (`font`, `font_size`, `pixel_size`, `shaded = true`, `alpha_cut`). Text comes from the localisation table | `Label3D` properties `[V:L1]`; it is "lit by light sources if the Shaded flag is enabled" and cannot cast shadows `[V:S25]` |
| B. Baked composite | Distant posters, wall decals | `post.compose_text(plate, layers, fonts_dir)` with the real font files; the layer list lives in the repo and is re-baked per language. It raises an error when a line does not fit its box | Hangul renders correctly with Pillow 13 without libraqm; overflow guard works `[V:L5]` |

Font check: Pretendard Bold loads in Godot 4.8 as a `FontFile` and has every glyph of a 24-character Korean test line `[V:L3]`. For crisp large text enable MSDF in the font import (`multichannel_signed_distance_field`, `msdf_pixel_range`, `msdf_size`) `[V:L2]`; the docs warn that MSDF text is less clear at small sizes and breaks on fonts with self-intersecting outlines `[V:S25]`, so test MaruBuri before committing to it.

What is generated per item:

| Item | Generated part | Added by people or engine |
| --- | --- | --- |
| Bureau posters | T03 illustration plate with empty text zones, two or three spot inks | Slogan and footer in MaruBuri |
| Forms, vouchers, memo sheets, calendar grids | T04 blank ruled sheet | All printed text, numbers, handwriting (Nanum Pen), stamps |
| Signage, door plates, equipment tags | T06 blank physical carrier with transparent background | Lettering, room numbers, arrows |
| ID badge | T06 blank badge with an empty photo window | Name, number, photo (a render of the character model) |
| Stamps, seals, the logo | T05 for exploration only | Final mark drawn by hand as vector |
| Wall notices | T04 paper plus tape and pins | Text |

### 3.4 (f) Reference turnarounds (rank 4)

- T12 asks for four orthographic views on mid-grey with a common ground line, in natural colour (the modeller needs the material read).
- Expect mismatches between views (screw counts, part positions). The template has an `invariants` slot to reduce that; the modeller resolves the rest. Never ships, never used as a texture.
- 3072x1536 `high`, two per prop.

### 3.5 (d) Matte plates for the surface city (rank 5)

- The lore says the surface is seen only through windows, fully black-and-white, raindrops hanging in the air, people stopped on a crossing, clocks at 16:47 (00-world, style-bible). T09 encodes that; the clock tower is described by hand position, not numerals.
- **Use cards, not an equirectangular sky.** The largest 2:1 image is 3840x1920, about 10.7 px per degree. A 90 degree view at 1920 px needs about 21. A 3840x1280 strip covering roughly 120 degrees gives 32 px per degree. Models also do not produce correct equirectangular projection on request `[U]`. `PanoramaSkyMaterial.panorama` exists `[V:L1]` if a full dome is ever needed; build it in Blender from the cards.
- Depth: split the plate into two or three layers (manual masks, or a layer-separation model via a connector `[U]`) and place them on curved cards with an unshaded material. Frozen rain belongs in the engine as geometry or stopped particles, so it has parallax against the glass.
- Blocked by O3 (city era). The era is a slot in T09.

### 3.6 (e) UI illustrations and icons (rank 6)

- Icons: T10 produces a 3x3 concept sheet in one stroke weight. Approved shapes are redrawn as SVG on the 24-unit grid. Godot rasterises SVG at import (`svg/scale`) `[V:L1][V:S25]`. If the OpenAI project has SVG output enabled, or via a vector model on a connector, the first vector draft can be generated, but the shipped file is still the hand-cleaned one.
- Spot illustrations for the document screens (training-manual drawings, memory fragments): T11, one ink on paper colour. These may ship after a human pass; they are the one UI-adjacent use where a generated raster is acceptable.
- The past and future markers, the port and tag icons, the logo and the seal are identity. People draw them.

---

## 4. Style consistency method

### 4.1 One style bible, two forms

- [`docs/art/style-bible.md`](../../art/style-bible.md) is the source of truth for people.
- `tools/imagegen/style/style_bible.yaml` ([appendix C](#appendix-c-style_bibleyaml)) is the same content cut into named blocks that prompts are assembled from. It has a `version`; every sidecar records the version used.

Proposed amendments to section 6 of the Markdown style bible ("attach this paragraph to every request"):

1. Attach it to *look* prompts only. Attached to a texture or decal request it would force a perspective scene and a monochrome result.
2. Replace "numbered brass tags" with "blank brass tags". Numbers are text.
3. Replace "No text unless specified" with "no text". There is no case where generated text is wanted.
4. Add "no real people, no real logos or emblems".
5. Do not ask the model for the 2% warm or cool cast. Apply it in `grade_selective`.

### 4.2 Two prompt families

| | Look family | Asset family |
| --- | --- | --- |
| Purpose | Show the game as the player sees it | Be a source file for the engine |
| Blocks | `look_core`, `look_light`, `set_bureau`, `set_time_hardware`, `set_people` | `asset_flat_albedo`, `asset_transparent` |
| Colour | Black-and-white photograph; named objects in their own natural colours, under 5% of the frame | Natural, restrained material colour everywhere; no baked look |
| Camera and light | Eye height, 35 mm, one key light, reflections | Parallel projection, front-on, shadowless |
| Templates | T01, T02, T09, E01 | T03 to T08, T10 to T12, E02, E03 |
| Ships | Never | After review |

Why assets are generated in colour: the engine drives saturation per object from 0 to 1 and beyond. A registered object needs its full-colour albedo for that. A sealed surface can be baked to grey at export (`texture --mono`), and the colour master remains.

### 4.3 Prompt assembly

`imagegen.py` builds every prompt the same way `[V:L6]`:

```
<template body with slots filled>

<style blocks named by the template, then by the request, in order>

Reference images: Image 1 is the <role>. Image 2 is the <role>.

Constraints: <template constraints> <style_bible.always>
```

- Slots are the only free text. A slot without a default is required; the tool refuses to run when one is missing.
- The order follows OpenAI's guide: define the result and its use, describe subject, composition, materials and light, then state exclusions `[V:S8]`.
- Descriptions are concrete (materials, fixtures, lens, light source). No quality buzzwords.

### 4.4 Fixed sizes per use

All values pass the API size rules `[V:L6]`. Ship sizes have edges divisible by 4 for block compression.

| Use | Explore | Final | Background | Size in game |
| --- | --- | --- | --- | --- |
| `concept` | 1536x864 | 2560x1440 (`key`: 3840x2160) | opaque | never ships |
| `poster_plate`, `paper` | 1024x1456 | 1440x2048 | opaque | 1024x1456 |
| `emblem` | 1024x1024 | 1024x1024 | transparent | redrawn as SVG |
| `sign_plate` | 1536x512 | 2304x768 | transparent | 1152x384 |
| `texture` | 1024x1024 | 2048x2048 | opaque | 1024² (hero 2048²) |
| `decal` | 1024x1024 | 1024x1024 (`tall`: 1024x2048) | transparent | 512² or 512x1024 |
| `matte` | 1536x512 | 3840x1280 (`equirect`: 3840x1920) | opaque | 3840x1280 per layer |
| `ui_icon` | 1024x1024 | 1024x1024 | transparent | redrawn as SVG |
| `ui_illustration` | 1536x1024 | 1536x1024 | opaque | 768x512 |
| `turnaround` | 1536x768 | 3072x1536 | opaque | never ships |

Defaults: explore is `medium`, `n = 4`; final is `high`, `n = 2`. A request selects a tier with `params: {tier: final}` and may override any value.

### 4.5 Negative constraints

Appended to every prompt from `style_bible.always`:

- All signs, labels, papers, screens, dials, door plates and tags are blank; no letters, numerals, Hangul, Chinese characters, kana or pseudo-writing.
- No logos, flags, national emblems or insignia of real organisations; no branded products.
- No real or recognisable people.
- No watermark, signature or caption.
- No cartoon outlines, flat matte plastic, neon, holograms, floating screens or lens-flare streaks.

OpenAI's guide endorses stating exclusions such as text, logos and watermarks `[V:S8]`. Each template adds its own (for example, "the beam is not a laser" in T02).

### 4.6 Reference-image chaining

- **Anchor set.** After the first approved frames, promote three to six images to `art/style/anchors/` as set v1: a monochrome corridor (tone, grain, light), a frame with one coloured object, a material board (concrete, terrazzo, brass, painted steel), a close-up of the port and tag (a render of the real 3D model once it exists), a print board (poster and paper style), an icon grid.
- **Use.** A request lists references with a role each; the tool sends them to `/v1/images/edits` and writes "Image 1 is the ..." into the prompt, as the guide advises `[V:S8]`. Reference hashes go into the sidecar.
- **Rules.**
  1. References are anchors or engine screenshots. Chain depth is 1: an output generated from anchors is not itself used as a style reference unless it is promoted into a new anchor-set version. This stops generational drift.
  2. At most three references per request. Each one costs image-input tokens and dilutes the others.
  3. Prefer an engine screenshot over a paragraph of text for layout (E01).
  4. Only our own renders and photographs, CC0 material with its source recorded, or approved outputs. Never a third party's artwork, never "in the style of" a named artist.
  5. Anchors are replaced only by a deliberate, reviewed change of set version, never automatically by a newer output.
- **Edit sessions.** For iterative fixes, `store: true` and `previous_request_id` keep the original and previous turn in context `[V:S1]`. The stored state expires after 30 days, so the result is saved like any other output.

### 4.7 Review checklist

`imagegen.py review` records eight items; `promote` and `texture` refuse to ship unless all eight are true `[V:L6]`.

| Key | The reviewer checks | Tool support |
| --- | --- | --- |
| `matches_style_bible` | Era, materials, fixtures; nothing modern (LED strips, flat screens); composition and key light as briefed | contact sheet |
| `no_baked_text` | At 100% zoom: no glyphs or pseudo-writing anywhere, including dials and tags | |
| `no_real_person_logo_or_ip` | No recognisable face, logo, flag, real emblem, branded object | |
| `no_ai_artifacts_at_100pct` | Pipes that go nowhere, melted joints, impossible reflections, repeated blobs, extra fingers | |
| `luminance_reads_in_grayscale` | Converted to Rec. 709 luma, the image still reads at 25% size; look frames: chroma outside the mask is near zero | `post.chroma_outside`, `post.grade_selective` |
| `correct_size_and_alpha` | Size as requested; alpha is real (transparent corners, soft edge pixels, does not touch the frame) | `post.alpha_report` |
| `tileable_or_na` | Seam metric at most 1.2 **and** a 2x2 tiling looks clean by eye; no lighting gradient (at most 0.10) | `post.seam_error`, `post.lighting_gradient` |
| `human_pass_done_or_na` | For anything that ships: a person has edited or composed it, and `human_edits` says what was done | sidecar |

For shippable assets the review continues in the game: capture the same camera before and after, at the closest distance the player can reach and at normal play distance; fix and capture again if anything looks wrong. Tool metrics and the reviewer's visual judgement are reported separately in the sidecar notes; a passing metric is not a pass.

---

## 5. Repository structure and tooling

### 5.1 Layout

```
department-of-time/
├─ art/                               # generated and source art; outside the Godot project, never exported
│  ├─ style/anchors/                  # approved style anchors (reference roots), versioned by folder v1, v2
│  ├─ concept/<location-or-topic>/    # style frames, key frames, sketches
│  ├─ reference/turnaround/<prop>/    # modelling references
│  ├─ source/                         # colour masters of things that may ship
│  │  ├─ textures/<material>/
│  │  ├─ decals/<name>/
│  │  ├─ paper/<name>/                # poster, form and sign plates
│  │  └─ matte/<view>/
│  ├─ _inbox/                         # raw downloads waiting for `record` (git-ignored)
│  └─ _sheets/                        # contact sheets (git-ignored, regenerated)
├─ game/                              # Godot project (res://)
│  └─ assets/generated/               # ONLY cleared files, each with <file>.prov.json
│     ├─ textures/<material>/<material>_albedo.png | _normal.png | _orm.png
│     ├─ decals/  paper/  matte/  ui/
├─ tools/imagegen/
│  ├─ imagegen.py                     # CLI (appendix A)
│  ├─ post.py                         # deterministic image operations (appendix B)
│  ├─ style/style_bible.yaml          # prompt blocks (appendix C)
│  ├─ templates/T01..T12, E01..E03    # prompt templates (section 7)
│  └─ requests/rNNNN_<slug>.yaml      # one manifest per batch, committed
└─ docs/legal/ai-disclosure.md        # list of shipped generated assets, source for the Steam survey
```

`art/` sits outside `game/` on purpose: Godot never scans it, so nothing there can be exported by accident.

### 5.2 Request manifest

```yaml
# tools/imagegen/requests/r0007_concrete-boardform.yaml
schema: dot.imagegen.request/1
id: r0007                      # unique, monotonically increasing
use: texture                   # concept | poster_plate | paper | emblem | sign_plate | texture | decal | matte | ui_icon | ui_illustration | turnaround
subject: concrete-wall-a       # becomes part of the file name
template: T07_tileable_surface
provider: openai               # openai | manual
model: gpt-image-2.6-sunburst
params: {tier: final, n: 4}    # tier picks size and quality; any API parameter may be overridden
style: []                      # extra style blocks on top of the template's own
slots:
  material: "fifty-year-old cast-in-place concrete wall, sealed and dusty"
  patch_size: "2 metres"
  character: "fine sand texture with scattered pinholes up to 3 mm, faint cement laitance blooms"
references: []                 # [{path: art/style/anchors/v1/material_board.png, role: "material palette to match"}]
out_dir: art/source/textures/concrete-wall-a
ship_intent: candidate         # concept-only | candidate
owner: art
```

The manifest is the request of record. It is committed before generation, so the Git history shows what was asked, by whom, and when.

### 5.3 Provenance sidecar

One `<asset_id>.prov.json` next to every image. Shape (real output of the tool, shortened) `[V:L6]`:

```json
{
  "schema": "dot.imagegen.provenance/1",
  "asset_id": "tex_concrete-wall-a__r0007-01",
  "file": "tex_concrete-wall-a__r0007-01.png",
  "sha256": "9e7bc422…", "bytes": 1366159, "width": 1024, "height": 1024, "has_alpha": false,
  "created_utc": "2026-12-20T16:11:54Z",
  "request":   {"id": "r0007", "manifest": "tools/imagegen/requests/r0007_concrete-boardform.yaml",
                "manifest_sha256": "9a262a34…", "use": "texture", "owner": "art"},
  "generator": {"provider": "openai", "endpoint": "/v1/images/generations",
                "model_requested": "gpt-image-2.6-sunburst", "model_returned": "<from response>",
                "params": {"n": 4, "size": "2048x2048", "quality": "high", "output_format": "png"},
                "params_verified": true, "request_id": "<x-request-id>", "usage": {"…": "…"}, "cost_usd_est": 0.107},
  "source":    {"kind": "api", "tool": "tools/imagegen/imagegen.py", "terms": "OpenAI Services Agreement (customer owns Output)"},
  "prompt":    {"template": "T07_tileable_surface", "template_sha256": "57801f8b…", "style_blocks": ["asset_flat_albedo"],
                "style_bible_version": 1, "slots": {"…": "…"}, "final_text": "Seamless tileable texture source: …"},
  "references": [{"path": "…", "sha256": "…", "role": "…"}],
  "derived_from": [],
  "post":        [{"step": "texture_set", "tool": "tools/imagegen/post.py", "params": {"size": 1024, "mono": true}, "date": "…", "outputs": ["game/assets/generated/…_albedo.png", "…"]}],
  "human_edits": [{"who": "…", "what": "repainted lower-left stain, removed pseudo-text on tag", "tool": "Krita", "date": "…"}],
  "review":   {"status": "approved", "by": "art", "date": "…", "checklist": {"matches_style_bible": true, "…": true}, "notes": ""},
  "license":  {"status": "ai-generated", "terms": "…", "contains_text": false, "contains_real_person": false, "contains_third_party_ip": false},
  "ship":     {"intent": "candidate", "clearance": "cleared", "steam_disclosure": "pre-generated",
               "shipped_as": [{"path": "game/assets/generated/textures/concrete-wall-a/concrete-wall-a_albedo.png", "sha256": "9cd36bec…", "date": "…"}]}
}
```

- For files made outside the script (`record`), `source.kind` is `chatgpt`, `codex`, `connector` or `human`, `generator.params_verified` is `false` (the manifest says what was asked for; the tool cannot know what was typed into another product), and `source.job_id` / `source.url` hold whatever the product gives.
- `license.status` values: `ai-generated`, `ai-generated+human-edited`, `human-made`, `third-party` (with licence named). `human_edits` is filled by hand for now.
- Each shipped file gets its own copy of the sidecar (`<file>.png.prov.json`) with `derived_from` set to the master's id.

### 5.4 Naming

```
<prefix>_<subject>__<request-id>-<nn>.<ext>          con_b2-pipe-room-3__r0001-02.png
<prefix>_<subject>__<request-id>-<nn>.prov.json
```

Prefixes: `con` concept, `pst` poster plate, `ppr` paper, `emb` emblem, `sgn` sign plate, `tex` texture, `dcl` decal, `mat` matte, `ico` icon, `uil` UI illustration, `ref` turnaround. Shipped files drop the request id and use engine names: `<material>_albedo.png`, `<material>_normal.png`, `<material>_orm.png`.

### 5.5 Workflow

```
write request YAML ──► imagegen.py plan rNNNN            validate, show size, count and estimated cost (offline)
                       imagegen.py run rNNNN             OpenAI API; asks before spending unless --yes
                   or  imagegen.py prompt rNNNN          copy the prompt into ChatGPT / Codex / a connector,
                       imagegen.py record rNNNN --source chatgpt FILES…
                  ──►  draft in art/…  (+ sidecar)
imagegen.py sheet rNNNN ──► art/_sheets/rNNNN.jpg         one picture to review the batch
imagegen.py review ASSET --by NAME --approve --check …   or --reject --note "…"
        rejected: delete the image, keep the sidecar (the record of what was tried costs a few kB)
        approved + ship_intent candidate + all eight checks:
imagegen.py promote ASSET --to game/assets/generated/…   plates, decals, matte strips (copied unchanged)
imagegen.py texture ASSET --to game/assets/generated/textures/<m>/<m> [--mono]   albedo + normal + ORM
imagegen.py audit                                         CI gate
```

What was tested offline `[V:L6]`: `plan` for twelve requests (one per template); `prompt`; `record` from two sources; `sheet`; `review`; `promote` refused for a concept-only request; `texture` refused before approval, with an incomplete checklist, and for a destination outside `game/assets/generated/` (nothing written in any refused case); `texture` shipping three files with sidecars; `audit` clean; `audit` failing on a file without a sidecar and on a file changed after clearance; `plan` refusing 4096x4096; `run` refusing without `OPENAI_API_KEY`. The request body for both endpoints was built and inspected. **The HTTP call itself was not executed** `[U]`.

Not built yet: JSON Schema files for the two formats, a `human-edit` command, a `compose` command around `post.compose_text`, a C2PA check command, a generator for `docs/legal/ai-disclosure.md`, and writing Godot `.import` presets next to shipped textures.

The API key is read from the `OPENAI_API_KEY` environment variable only. It is never written to a file in the repository, and the user sets it themselves.

### 5.6 Git and LFS

- The repository already tracks `*.png`, `*.jpg`, `*.jpeg`, `*.webp`, `*.exr` and similar with LFS and keeps `*.json` and `*.yaml` as LF text (`.gitattributes` at commit f62e672). Sidecars and manifests therefore diff as text and images go to LFS with no further rule. Path-scoped LFS patterns were also confirmed to behave as expected with `git check-attr` in a scratch repository `[V:L8]`.
- Add to `.gitattributes`: `*.kra`, `*.psd` (LFS). Add to `.gitignore`: `art/_inbox/`, `art/_sheets/`, `.env`.
- Store the provider's bytes as received. Do not re-encode masters to save space; that drops the C2PA metadata.
- GitHub includes 10 GiB of LFS storage and 10 GiB of bandwidth per month on Free and Pro; every download of an LFS file, including by forks and Actions, counts against the repository owner `[V:S26]`. A 2560x1440 PNG is several megabytes. Commit approved images only, and keep rejected ones out (sidecar only). If the repository is public, clones by strangers consume the same bandwidth `[U]` (whether it is public was not checked); a separate private art repository is the fallback.

### 5.7 Godot integration

- Godot recognises a `*.prov.json` inside the project as a resource `[V:L3]`. Keep sidecars next to the shipped files, and set `exclude_filter="*.prov.json"` in every export preset (the key exists in 4.8 `[V:L4]`). The docs describe this filter as the way to "exclude every file of a certain type" `[V:S25]`.
- Verified by verifier on 4.8 `[V:L10]`: with `export_filter="all_resources"` and an empty exclude filter, `--export-pack` wrote both test sidecars (`x.png.prov.json` and `y.prov.json`) into the PCK. With `exclude_filter="*.prov.json"` neither was in the PCK, and an ordinary `data.json` still was. The glob behaviour was `[U]` before this test.
- Posters and signs are prop scenes (plate quad plus `Label3D`), not single textures, unless baked by mode B.
- SVG icons import through the SVG importer `[V:L1]`.

### 5.8 CI

`python tools/imagegen/imagegen.py audit` exits non-zero when any image under `game/assets/generated/` lacks a sidecar, is not approved and cleared, has a hash that is not recorded (edited after clearance), has baked text not ruled out, or has an IP flag set `[V:L6]`. Run it in the same job as the Godot import check.

---

## 6. What may ship: rules, licensing, Steam

This section is engineering policy informed by public sources. It is not legal advice.

### 6.1 Rules

| # | Rule |
| --- | --- |
| R1 | Nothing reaches `game/assets/generated/` except through `promote` or `texture`. `audit` enforces it |
| R2 | Generated images contain no text of any kind |
| R3 | No real people, real logos, flags, real agencies' emblems, branded products, or named artists' styles, in prompts, references or outputs |
| R4 | References are our own renders and photographs, recorded CC0 material, or approved outputs |
| R5 | Every shipped generated asset has had a human pass (edit, tiling, grading, composition) logged in its sidecar |
| R6 | Identity assets are human-made: logo, seal, key art, characters and faces, UI icons, the T-01 design. Generated sketches may inform them |
| R7 | Concept-only requests can never be promoted. To ship something from a concept request, write a new `candidate` request |
| R8 | Direct OpenAI API output is the default source for candidates. Connector or chat output becomes a candidate only after its terms are read and noted |
| R9 | Provider bytes are kept unmodified in `art/`. Provenance metadata is not stripped on purpose |
| R10 | The game makes no generative-AI calls at run time |
| R11 | `docs/legal/ai-disclosure.md` lists every shipped generated asset and is updated in the same change that ships one |
| R12 | When a prompt is blocked by moderation, change the request. Do not reword it to get around the filter |

### 6.2 Copyright status of generated images

- United States: the Copyright Office's Part 2 report (2025-01-29) says generated output "can be protected by copyright only where a human author has determined sufficient expressive elements" `[V:S22]`. Summaries of the report add that prompts alone are not enough, and that human selection, arrangement and modification can be protected, as can a larger human-authored work that includes generated material `[U]` (law-firm summaries, not the report text).
- Korea: the Ministry of Culture and the Korea Copyright Commission published a registration guide for works made with generative AI in June 2025 `[U]` (existence from search results; the text was not read). The Korean-language summaries point the same way: registration needs a human creative contribution.
- Practical reading: a raw generated texture in the game may have no copyright protection, so anyone could reuse it. That is acceptable for concrete and rust. It is not acceptable for the things that identify the game, which is the reason for R6. The game as a whole (code, design, models, writing, and the selection and arrangement of assets) remains a human-authored work.
- Infringement risk runs the other way too: an output can resemble an existing work. R3, R4 and the review item `no_real_person_logo_or_ip` are the controls; the OpenAI indemnity has exclusions (section 1.7).

### 6.3 Steam

Valve's content survey has an AI section `[V:S20]`:

- It is about "the use of AI in creating content that ships with your game, and is consumed by players", including "artwork, sound, narrative, localization"; "efficiency gains through the use of these tools is not the focus" (wording reported in January 2026) `[V:S21]`.
- **Pre-Generated** content (made during development, shipped with the game): describe how AI was used; promise that the game "will not include illegal or infringing content" and "will be consistent with your marketing materials"; Valve reviews it like any other content `[V:S20]`.
- **Live-Generated** content (made while the game runs): additionally describe guardrails `[V:S20]`. Not applicable under R10.
- Press reports say the description is shown to customers on the store page and that marketing material counts `[U]`.

Draft answer for the Pre-Generated field, to adjust to what actually ships:

> Some background surface textures, grime decals, blank poster and form illustrations and distant background plates were generated with OpenAI GPT Image models during development, then edited, tiled and graded by the developers. All text and typography, UI, logos, characters, 3D models, level design and writing are made by people. The game does not generate any content with AI while it runs.

The disclosure is game-wide. If AI voices or music are used later (open question O4), they belong in the same statement.

### 6.4 Korean AI Basic Act

In force since 2026-01-22. Press reports of the ministry's explanation say the transparency duties fall on AI business operators (those who develop AI or provide services built on it), and that people and companies who use AI tools to make content, with film producers given as an example, are outside the Act and covered by other laws `[V:S24]` (one news article). A game that ships pre-generated images and calls no AI at run time looks like the second group, but no source addressed games directly `[U]`. If the game ever generated content live for players, this would need a proper legal check.

---

## 7. Prompt templates

Twelve templates, one or more per use case, plus three edit templates. They are the files in `tools/imagegen/templates/`, exactly as tested: each was rendered through `imagegen.py plan` with a sample request `[V:L6]`. None has been sent to a model, so picture quality is `[U]`.

- `{slot}` marks a slot. A slot with a `default` may be omitted in the request; one with only `desc` is required.
- `style` names the style-bible blocks appended after the body. `style_bible.always` is appended to every prompt.
- Write slot values in English and describe things physically. Keep Korean words out of prompts: a name the model can read is a name it may try to draw.
- Size, quality, background and count are request parameters, not prompt text.

| Template | Use case | Family | Sample request: size, quality, estimated cost |
| --- | --- | --- | --- |
| `T01_location_styleframe` | (a) concept | look | 4 x 1536x864, medium, $0.11 |
| `T02_transfer_keyframe` | (a) concept | look | 2 x 2560x1440, high, $0.11 |
| `T03_poster_plate` | (b) in-world 2D | asset | 2 x 1440x2048, high, $0.12 |
| `T04_paper_form_plate` | (b) in-world 2D | asset | 2 x 1440x2048, high, $0.12 |
| `T05_seal_emblem` | (b) in-world 2D | asset | 4 x 1024x1024, medium, $0.17 |
| `T06_sign_badge_blank` | (b) in-world 2D | asset | 2 x 2304x768, high, $0.04 |
| `T07_tileable_surface` | (c) textures | asset | 4 x 2048x2048, high, $0.43 |
| `T08_decal` | (c) decals | asset | 4 x 1024x2048, high, $0.14 |
| `T09_matte_surface_city` | (d) matte | look | 2 x 3840x1280, xhigh, $0.14 |
| `T10_ui_icon_sheet` | (e) UI | asset | 4 x 1024x1024, medium, $0.17 |
| `T11_ui_illustration` | (e) UI | asset | 2 x 1536x1024, high, $0.08 |
| `T12_prop_turnaround` | (f) reference | reference | 2 x 3072x1536, high, $0.12 |

Corrected by verifier: the costs in this table were recomputed with OpenAI's calculator formula (section 1.5) by running the patched `plan` over the same twelve requests `[V:L9]`. T05 and T10 are square and did not change. The twelve requests total $1.76, not $2.84.

### 7.1 T01 · Location style frame

```yaml
id: T01_location_styleframe
use: concept
summary: Style frame of one location in the final screen look (monochrome, optional colored objects).
style: [look_core, look_light, set_bureau]
slots:
  location:      {desc: "Which room, which level, which division."}
  contents:      {desc: "What the room is for and the five to eight things that must be in it."}
  viewpoint:     {default: "standing eye height (1.6 m), 35 mm-equivalent lens, level horizon, straight verticals"}
  composition:   {default: "one-point perspective down the long axis of the room, the far wall readable, a wide strip of floor in the foreground"}
  zone_state:    {default: "a dead zone where time has stopped: the room is untidy as if people left a moment ago, dust motes hang motionless in a shaft of light, coffee is fixed in mid-spill above a cup, the pipes are dark and cold, and nothing is blurred by motion"}
  # other canonical states: "a live office zone: every fluorescent row is on, the ventilation runs, calm and dull"
  #                         "a paid-out room: the same room with every object brand new and no color at all, like a show home nobody has lived in"
  lighting:      {default: "the ceiling fixtures are off; the key light is a single shaft from the open corridor door that catches the hanging dust and throws long shadows"}
  color_subjects: {default: "none; the whole frame is monochrome"}
  mood:          {default: "quiet and bureaucratic, faintly absurd before it is ominous"}
prompt: |
  Photographic style frame for a first-person video game, showing {location}.
  What the room is for and what is in it: {contents}.
  Viewpoint: {viewpoint}. Composition: {composition}.
  State of the room: {zone_state}.
  Light: {lighting}.
  Selective color: {color_subjects}. Colored things keep their own natural material colors and together cover less than five percent of the frame. Every other surface, lamp, reflection and shadow is strictly neutral gray with no hue at all.
  Mood: {mood}.
constraints:
  - "Keep the architecture plausible: every pipe starts and ends somewhere, every door has a frame and a handle."
```

### 7.2 T02 · Time-transfer key frame

```yaml
id: T02_transfer_keyframe
use: concept
summary: Key frame of a time transfer; color leaves one registered object and enters another.
style: [look_core, look_light, set_bureau, set_time_hardware]
slots:
  location:      {desc: "Room."}
  source_object: {desc: "Object losing time (reverts)."}
  source_change: {desc: "How the reverting looks on that object."}
  source_hues:   {desc: "The object's own colors, in words or hex."}
  target_object: {desc: "Object gaining time (advances)."}
  target_change: {desc: "How the advancing looks on that object."}
  viewpoint:     {default: "standing eye height, 35 mm-equivalent lens, both objects in frame about three metres apart"}
  lighting:      {default: "one fluorescent fixture overhead as the key light, neutral white; the lamps create no color"}
prompt: |
  Photographic key frame for a first-person video game: the instant time is transferred between two objects in {location}.
  Left third of the frame: {source_object}. It is losing time and visibly reverting: {source_change}.
  Right third of the frame: {target_object}. It is gaining the same amount of time and visibly advancing: {target_change}.
  The color behaves like a liquid. It is being swept across the surface of the first object toward its brass port, leaves the port as a thin straight beam of fine colored grains at chest height, and soaks into the second object outward from its own brass port like ink into paper. The grains carry the first object's own colors ({source_hues}). The first object is already pale and clean where the color has left it; the second is turning murky and loud where the color arrives.
  Only these two objects and the beam between them have color. The room, the lamps, the floor reflections and everything else are strictly neutral gray.
  Viewpoint: {viewpoint}. Light: {lighting}.
constraints:
  - "The beam is made of fine drifting grains of pigment; it is not a laser, lightning, flame or smoke, and it does not light the room."
  - "Do not tint the beam blue or orange unless those are the first object's own colors."
```

### 7.3 T03 · Poster illustration plate, no lettering

```yaml
id: T03_poster_plate
use: poster_plate
summary: Text-free institutional poster illustration; slogans are typeset later with real fonts.
style: []
slots:
  subject:     {desc: "What the picture shows."}
  message:     {desc: "What the picture must say without words."}
  print_era:   {default: "the late 1970s"}
  print_style: {default: "two-color offset lithography with a coarse halftone screen and slight misregistration; bold simplified shapes in the tradition of public savings-campaign and workplace-safety posters"}
  inks:        {default: "deep teal (#286064) and stamp red (#B23A2E) with black"}
  paper_hex:   {default: "#F5F4E9"}
  art_zone:    {default: "the middle 55 percent of the sheet"}
  text_zones:  {default: "The top 22 percent and the bottom 18 percent"}
  wear:        {default: "light foxing, softened corners, four pin holes, one ghost of old adhesive tape; no tear crosses the illustration"}
prompt: |
  Flat scan of a printed institutional poster illustration with no lettering, made as an in-world prop for a video game. The poster belongs to a fictional government agency and was printed in {print_era}.
  Subject of the illustration: {subject}.
  What the picture must say without words: {message}.
  Printing: {print_style}.
  Ink colors: {inks} on off-white uncoated paper ({paper_hex}); no other hues.
  Layout: the illustration occupies {art_zone}. {text_zones} are flat empty paper, reserved for typesetting later. A single ruled line runs around the sheet, four percent in from the edge.
  Paper condition: {wear}.
  The sheet fills the frame exactly, seen front-on, evenly lit like a flatbed scan, with the paper edges parallel to the frame.
constraints:
  - "The reserved zones contain nothing: no placeholder bars, no dummy lines, no symbols."
```

### 7.4 T04 · Blank form, voucher, memo sheet or calendar grid

```yaml
id: T04_paper_form_plate
use: paper
summary: Blank form, ledger page, voucher, calendar grid or memo sheet; all text is added in engine.
style: []
slots:
  document_type: {desc: "work order form | transfer voucher | handover memo sheet | wall calendar month grid | receipt strip | ledger page"}
  structure:     {desc: "Boxes, columns, rows, perforations, punch holes, tear-off stubs."}
  era:           {default: "printed in the 1980s and photocopied many times since"}
  paper:         {default: "thin off-white bond paper (#F5F4E9) with visible fibres"}
  ink:           {default: "deep teal (#286064)"}
  wear:          {default: "one horizontal fold, a rust mark from a paper clip at the top left, slightly yellowed edges"}
prompt: |
  Flat scan of a blank {document_type} from a fictional government office, made as an in-world prop for a video game. Era: {era}.
  Structure: {structure}.
  Every cell, line and box is empty. The form has rules, boxes, perforations and punch holes, but no printed words, no numbers, no handwriting and no stamp impressions.
  Paper: {paper}. Printing: {ink} line work, slightly uneven like letterpress or mimeograph.
  Condition: {wear}.
  The sheet fills the frame exactly, seen front-on, evenly lit like a flatbed scan, with the paper edges parallel to the frame.
constraints:
  - "Line work is straight and evenly spaced; column widths are consistent from top to bottom."
```

### 7.5 T05 · Seal, stamp and emblem (exploration for the hand-drawn mark)

```yaml
id: T05_seal_emblem
use: emblem
summary: Seal impression, stamp, crest or approval mark without lettering (exploration for the hand-drawn final).
style: [asset_transparent]
slots:
  emblem_type:  {default: "round rubber-stamp seal impression"}
  motif:        {default: "a valve handwheel seen front-on whose spokes are clock hands, enclosed by a ring of pipe"}
  construction: {default: "strict geometric construction on a circular grid, one stroke weight, readable at 32 pixels"}
  rendering:    {default: "an inked rubber-stamp impression: uneven ink coverage, small voids, a slightly heavier lower-left edge"}
  color:        {default: "stamp red (#B23A2E)"}
  inscription_substitute: {default: "a ring of evenly spaced short tick marks like the scale of a pressure gauge"}
prompt: |
  A single {emblem_type} for a fictional government agency that meters and collects time, designed as a flat graphic mark for a video game prop.
  Motif: {motif}.
  Construction: {construction}.
  Rendering: {rendering}.
  Color: {color} only.
  The mark is centered and fills 80 percent of the frame. It has no letters or numerals: where a real seal would carry an inscription, use {inscription_substitute}.
constraints:
  - "One mark only; no variations, no mock-ups, no paper behind it."
```

### 7.6 T06 · Blank sign plate, door plate, ID badge or equipment tag

```yaml
id: T06_sign_badge_blank
use: sign_plate
summary: Blank physical carrier for text - sign plate, door plate, ID badge, equipment tag, notice board.
style: [asset_transparent]
slots:
  object:      {desc: "enamelled steel corridor sign | engraved brass door plate | laminated employee badge | stamped aluminium equipment tag | cork notice board"}
  description: {desc: "Proportions, corner radius, thickness, windows or cut-outs."}
  material:    {desc: "Material and finish."}
  fixings:     {default: "four slotted brass screws, one at each corner"}
  wear:        {default: "fine scratches, slightly chipped enamel at one corner, dust in the recesses"}
prompt: |
  Catalogue photograph of a blank {object}, made as a video game prop and shot perfectly front-on in parallel projection.
  Object: {description}.
  Material and finish: {material}.
  Fixings: {fixings}.
  The face of the object is completely blank: an empty field where lettering will be added later, with no characters, numerals, arrows or pictograms.
  Condition: {wear}.
  Lighting: one large soft overhead source; no hard reflections and no cast shadow.
constraints:
  - "The object is centered, level, and fills 90 percent of the frame width."
```

### 7.7 T07 · Tileable surface albedo

```yaml
id: T07_tileable_surface
use: texture
summary: Stochastic surface albedo source (concrete, plaster, paint, rust, carpet, terrazzo chips).
style: [asset_flat_albedo]
slots:
  material:   {desc: "The material, its age and its finish."}
  patch_size: {desc: "Real-world size of the patch, e.g. 2 metres."}
  character:  {desc: "Grain, pores, aggregate, brush marks, form-board lines."}
  variation:  {default: "subtle tonal mottling and a few faint water marks"}
  color:      {default: "natural, slightly warm gray"}
prompt: |
  Seamless tileable texture source: {material}.
  Scale: the frame shows a patch {patch_size} across, and every feature is sized accordingly.
  Surface character: {character}.
  Variation: {variation}. Features are evenly distributed, with nothing unique and no focal point, so that no single mark would be noticed when the image repeats.
  Color: {color}.
  The pattern continues past every edge, and opposite edges match.
constraints:
  - "No objects, fixtures, cracks wider than a hairline, or edges of the material in view."
```

### 7.8 T08 · Grime, leak and stain decal

```yaml
id: T08_decal
use: decal
summary: Grime, leak, rust run, water stain, scuff or mould patch with real alpha.
style: [asset_transparent]
slots:
  decal_type: {desc: "rust run below a pipe bracket | mineral water stain | floor scuff band | mould bloom | oil drip trail | soot halo"}
  shape:      {desc: "Overall shape and proportions inside the frame."}
  story:      {desc: "What caused it and how it built up over years."}
  color:      {default: "near-neutral dark gray-brown with low saturation"}
prompt: |
  A single {decal_type} for a video game, to be projected onto walls or floors as a decal.
  Shape and extent: {shape}.
  Material story: {story}.
  Edges: the mark fades to nothing through soft, irregular, feathered edges and thin semi-transparent areas, and it never touches the frame.
  Color: {color}.
  Seen perfectly front-on in flat shadowless light.
constraints:
  - "Only the stain itself is visible: no wall, no pipe, no bracket, no floor."
```

### 7.9 T09 · Frozen surface city, matte plate

```yaml
id: T09_matte_surface_city
use: matte
summary: Panoramic backdrop plate of the frozen surface city at 16:47.
style: []
slots:
  view:           {desc: "What is seen and from where."}
  frozen_details: {default: "Pedestrians stand in mid-stride on a zebra crossing under open umbrellas, a bus is stopped with its doors half open, a pigeon is fixed in mid-air, puddle splashes are frozen as crowns, and the hands of a clock tower stand at thirteen minutes to five"}
  city:           {default: "a dense East Asian metropolis of mid-rise concrete office blocks with tiled facades, rooftop water tanks, overhead utility lines and a few glass towers; the era is deliberately ambiguous between the 1980s and the present"}
  atmosphere:     {default: "flat overcast light, low cloud hiding the tops of the towers, wet asphalt, and haze separating near, middle and far distance into three clear layers"}
  camera:         {default: "28 mm-equivalent lens, level camera"}
  horizon:        {default: "40 percent"}
prompt: |
  Panoramic matte painting plate for a video game backdrop, photographic and black-and-white: {view}.
  The moment: a rainy afternoon that has stopped. Raindrops hang motionless in the air as sharp beads, not streaks. {frozen_details}.
  City: {city}.
  Atmosphere: {atmosphere}.
  Camera: {camera}. The horizon sits at {horizon} of the frame height. The left and right ends of the image are calm enough to be cropped or extended.
  Neutral gray throughout with no color cast.
  Shop signs, billboards, road signs, licence plates and clock dials are blank shapes.
constraints:
  - "Figures are small and anonymous, with no recognisable faces."
  - "Nothing is motion-blurred; everything is sharp and still."
```

### 7.10 T10 · UI icon concept sheet

```yaml
id: T10_ui_icon_sheet
use: ui_icon
summary: Icon concept sheet; approved icons are redrawn as SVG by hand.
style: [asset_transparent]
slots:
  icon_list: {desc: "Icons in reading order, each described as a physical object."}
  count:     {default: "nine"}
  grid:      {default: "3 by 3"}
  style:     {default: "single-weight line pictograms like the engraved markings on instrument panels and valve tags: strokes two units wide on a 24-unit grid, round caps, 45- and 90-degree angles, small solid accents"}
  color:     {default: "off-white (#F5F4E9)"}
prompt: |
  Icon design sheet for a video game interface: {count} icons in a {grid} grid with generous, even spacing, each icon centered in its cell.
  Icons in reading order: {icon_list}.
  Style: {style}.
  Every icon uses the same stroke weight, the same corner radius and the same optical size, and stays legible at 24 pixels.
  Color: {color} only.
constraints:
  - "No labels, captions, numbers or cell borders."
```

### 7.11 T11 · UI spot illustration

```yaml
id: T11_ui_illustration
use: ui_illustration
summary: Spot illustration for document screens, memory fragments and training-manual pages.
style: []
slots:
  subject:     {desc: "What is drawn."}
  medium:      {default: "an illustration from a 1970s government training manual: fine pen line with mechanical dot-screen shading, printed in one ink"}
  composition: {default: "a single centered subject in three-quarter view with generous margins"}
  tone:        {default: "matter-of-fact and instructional, quietly unsettling"}
  color:       {default: "black ink only on off-white paper (#F5F4E9)"}
prompt: |
  Spot illustration for a document screen in a video game interface: {subject}.
  It should look like {medium}.
  Composition: {composition}. The subject sits on bare paper with a soft irregular edge and no frame, so it can be placed on a page.
  Tone: {tone}.
  Color: {color}.
constraints:
  - "Callout lines may end in empty circles, but carry no letters or numbers."
```

### 7.12 T12 · Prop turnaround for 3D modelling

```yaml
id: T12_prop_turnaround
use: turnaround
summary: Orthographic four-view reference sheet for 3D modelling (never shipped).
style: []
slots:
  prop:       {desc: "The prop."}
  design:     {desc: "Form, parts, how it opens or is held."}
  materials:  {desc: "Material per part."}
  size:       {desc: "Overall dimensions."}
  invariants: {desc: "Details that must match in every view."}
  period:     {default: "industrial design of the 1970s and 1980s: pressed steel, cast aluminium, Bakelite, brass fittings, slotted screws"}
prompt: |
  Orthographic reference sheet for 3D modelling of a single prop: {prop}.
  Four views of the same object in one row, at exactly the same scale and standing on a common ground line: front, right side, back, top. Parallel projection in every view, with no perspective.
  Design: {design}.
  Materials: {materials}.
  Size: {size}. Include a plain scale bar without numerals.
  Period: {period}.
  Details that must be identical in every view: {invariants}.
  Neutral studio light, seamless mid-gray background (#808080), no cast shadows, natural material colors.
constraints:
  - "The four views do not overlap and are separated by equal gaps."
```

### 7.13 Edit templates

**E01 · Paint over an engine gray-box screenshot (reference 1 is the screenshot)**

```yaml
id: E01_graybox_paintover
use: concept
summary: Edit - turn an engine gray-box screenshot (reference 1) into a style frame without moving geometry.
style: [look_core, look_light, set_bureau]
slots:
  materials:      {desc: "Material per surface."}
  dressing:       {desc: "Set dressing to add."}
  lighting:       {default: "keep the light positions of the first image; make them fluorescent tubes and wall lamps"}
  color_subjects: {default: "none; the whole frame is monochrome"}
prompt: |
  Turn the first image into a finished photographic style frame.
  Change: replace the untextured gray-box surfaces with the real materials listed below, and add the set dressing described.
  Preserve: the camera position, lens and horizon, and every wall, opening, pipe run and object position exactly as in the first image. Do not add, remove or move architecture.
  Materials: {materials}.
  Set dressing: {dressing}.
  Light: {lighting}.
  Selective color: {color_subjects}. Everything else is strictly neutral gray.
constraints: []
```

**E02 · Repaint the seam of a half-offset texture (send with a cross-shaped mask)**

```yaml
id: E02_seam_repair
use: texture
summary: Masked edit - repaint the cross-shaped seam band of a half-offset texture.
style: [asset_flat_albedo]
slots:
  material: {desc: "The material, same words as the original request."}
prompt: |
  The first image is a texture of {material} that has been shifted by half its width and height, so its old borders now form a cross through the centre.
  Change: repaint only the masked cross-shaped band so that the material continues naturally across it, matching the grain, scale, color and sharpness on both sides.
  Preserve: everything outside the mask, pixel for pixel.
constraints:
  - "No new stains, cracks or focal points inside the band."
```

**E03 · Remove characters a plate came back with**

```yaml
id: E03_clean_plate
use: poster_plate
summary: Edit - remove any characters or pseudo-writing a plate came back with.
style: []
slots:
  surface: {default: "blank paper"}
prompt: |
  Change: remove every character, numeral and pseudo-writing mark in the first image and fill those areas with {surface} that matches the surroundings.
  Preserve: the layout, the illustration, the paper texture, the wear, the ink colors and the framing.
constraints: []
```

### 7.14 One assembled prompt, as sent

`imagegen.py prompt r0007` (template T07, block `asset_flat_albedo`, the shared constraints):

```text
Seamless tileable texture source: fifty-year-old cast-in-place concrete wall, sealed and dusty.
Scale: the frame shows a patch 2 metres across, and every feature is sized accordingly.
Surface character: fine sand texture with scattered pinholes up to 3 mm, faint cement laitance blooms.
Variation: subtle tonal mottling and a few faint water marks. Features are evenly distributed, with nothing unique and no focal point, so that no single mark would be noticed when the image repeats.
Color: natural, slightly warm gray.
The pattern continues past every edge, and opposite edges match.

This image is a texture source for a game engine, not a picture of a scene. The surface is seen perfectly front-on in parallel projection and fills the whole frame edge to edge. Light is flat and shadowless like a flatbed scanner: no cast shadows, no highlights, no gradient from one side to the other, no vignette, no depth of field. Colors are the natural, restrained colors of the real material, with a mid-gray average brightness and no pure black or pure white.

Constraints: No objects, fixtures, cracks wider than a hairline, or edges of the material in view. All signs, labels, papers, screens, dials, door plates and tags are blank: no letters, numerals, Hangul, Chinese characters, kana or pseudo-writing anywhere in the image. No logos, flags, national emblems or insignia of real organisations, and no branded products. No real or recognisable people. No watermark, signature or caption. No cartoon outlines, no flat matte plastic, no neon, no holograms, no floating screens, no lens-flare streaks.
```

---

## 8. Risks and open questions

### 8.1 Risks

1. **The live API call has not been exercised.** `run` was written against the API reference and its request body was inspected, but no request was sent. The first paid test should be one explore-tier request (four images, about $0.11) to confirm the adapter and to read real `usage` numbers.
2. **Model churn.** `gpt-image-2` was deprecated less than seven months after its April 2026 snapshot `[V:S7]`. Expect 2.6 to be replaced during development, and expect the look to shift when it is. Mitigations: model pinned per manifest, anchors, the deterministic grade, and re-validating the anchor set on every model change.
3. **The model's monochrome is not exact.** "Strictly neutral gray" is a request. Final look frames go through `grade_selective`; shipped assets never depend on the model for the look.
4. **Text.** If someone relaxes R2 for a "quick poster", broken Hangul will ship. The audit only knows what the reviewer ticked.
5. **Derived PBR maps are heuristic.** Fine for walls at walking distance, wrong for hero surfaces. Budget hand or DeepBump work for those.
6. **Cross-fade tiling ghosts on structured patterns.** Those must be procedural.
7. **Disclosure and reception.** Shipping generated textures means an AI statement on the store page. How this game's audience reacts is unknown `[U]`. The fallback is to keep generation to uses 1 and 4 (concept and turnarounds), which removes image disclosure entirely.
8. **Copyright.** Raw outputs may be unprotectable; outputs can resemble existing works; the provider indemnity excludes modified output and trademark claims `[V:S15]`.
9. **Selective colour in the engine.** Whether colour is removed per material or in screen space changes how decals and world textures must be authored. Shipping sealed surfaces and decals as luminance is safe in both cases, which is why `--mono` exists.
10. **Connector terms and cost are opaque** from the read-only tools. Treat connector output as concept-only until terms are read.
11. **Sidecars in the export.** Godot sees `*.prov.json` as resources `[V:L3]` and exports them under "all resources" unless `exclude_filter="*.prov.json"` is set `[V:L10]`. The filter is per export preset, so a new preset without it ships the sidecars; add a CI check that greps the PCK.
12. **LFS quota** (10 GiB storage and bandwidth on Free `[V:S26]`) if every draft is committed.
13. **Cost figures are estimates.** They come from OpenAI's calculator formula, not from billing, and real `usage` may differ. Batch support for 2.6 is contradictory in the docs. Corrected by verifier: this said the `xhigh` and `max` token counts are unverified; they match the calculator (section 1.5).
14. **Legal notes are not legal advice.** The Korean AI Basic Act reading rests on one news article.

### 8.2 Questions for the user

| # | Question | Why it matters |
| --- | --- | --- |
| Q1 | Is there an OpenAI API organisation with credits, or only a ChatGPT / Codex plan? | `run` versus `prompt` + `record`; exact sizes, `usage` and clean terms need the API |
| Q2 | Accept "generated images never contain text" (R2) and "identity assets are human-made" (R6)? | Both shape the whole 2D workflow |
| Q3 | Is a Steam AI disclosure for textures, decals and plates acceptable? | If not, generation is limited to concept art and turnarounds |
| Q4 | City era (O3)? | Blocks the matte plates |
| Q5 | Is the GitHub repository public? | If so, consider a private art repository for LFS bandwidth |
| Q6 | Amend section 6 of `docs/art/style-bible.md` as proposed in 4.1? | One paragraph cannot serve both prompt families |
| Q7 | Is SVG output enabled for the OpenAI project? | Decides whether icon drafts can be generated as vectors |

### 8.3 Suggested first steps

1. Answer Q1 to Q3.
2. Copy appendices A to C and the templates into `tools/imagegen/`; dependencies are PyYAML, Pillow, numpy, scipy and requests, all already installed on the dev machine `[V:L8]`.
3. Run one explore request for a real location, review it on a contact sheet, and promote two or three frames to anchor set v1.
4. Add `imagegen.py audit` to CI before the first generated file enters `game/`.

---

## 9. Verification log

| ID | What was run | Result |
| --- | --- | --- |
| L1 | `Godot_v4.8-stable_win64_console.exe --headless --doctool <scratch>` (version string `4.8.stable.official.6b1d9928d`) | 833 class XML files. Present: `Image.bump_map_to_normal_map`, `Image.fix_alpha_edges`, `Image.generate_mipmaps`; `Decal` (`texture_albedo`, `texture_normal`, `texture_orm`, `texture_emission`, `albedo_mix`, `normal_fade`, `upper_fade`, `lower_fade`, `distance_fade_*`, `cull_mask`, `modulate`); `Label3D` (`font`, `font_size`, `pixel_size`, `shaded`, `alpha_cut`, `texture_filter`, `billboard`, `outline_size`, ...); `BaseMaterial3D` (`orm_texture`, `normal_texture`, `heightmap_texture`, `detail_*`, `uv1_triplanar`, `albedo_texture_msdf`, ...); `ORMMaterial3D`; `PanoramaSkyMaterial.panorama`; `ResourceImporterTexture` options with defaults; `ResourceImporterSVG`; `ResourceImporterDynamicFont.multichannel_signed_distance_field`; `EditorExportPreset.get_exclude_filter`. The official binary's dump has names and defaults but no descriptions |
| L2 | Scratch Godot project with the three PNGs from L5, `--headless --import` | Default `.import`: `compress/mode=0`, `mipmaps/generate=false`, `compress/normal_map=0`, `detect_3d/compress_to=1`, `process/fix_alpha_border=true`. With explicit parameters: albedo `FORMAT_DXT1` with mipmaps, 699,064 bytes; normal `FORMAT_RGTC_RG`, 1,398,128 bytes; ORM `FORMAT_DXT1`, 699,064 bytes; metadata `imported_formats ["s3tc_bptc"]`. Font `.import` defaults: `multichannel_signed_distance_field=false`, `msdf_pixel_range=8`, `msdf_size=48`, `generate_mipmaps=false`, `allow_system_fallback=true` |
| L3 | GDScript run with `--headless -s` in that project | `CompressedTexture2D` loads; `ORMMaterial3D` accepts albedo, normal, ORM, triplanar, anisotropic filter; `Decal` accepts the three textures; `Image.bump_map_to_normal_map(4.0)` runs; `Pretendard-Bold.ttf` loads as `FontFile` with 0 of 24 test characters missing ("주머니는 횡령의 시작입니다. 반납 17:52"); `Label3D` properties set; `ResourceLoader.exists()` is true for a `.prov.json` |
| L4 | String search in `Godot_v4.8-stable_win64.exe` | Property hint strings `Lossless,Lossy,VRAM Compressed,VRAM Uncompressed,Basis Universal`; `Detect,Enable,Disabled`; `Detect,Disabled,Red,Green,Blue,Alpha,Gray`; `Disabled,VRAM Compressed,Basis Universal`; `sRGB Friendly,Optimized`; keys `exclude_filter`, `include_filter` |
| L5 | `post.py` on synthetic numpy images (band-limited noise with a lighting gradient; a colour test frame; a synthetic decal) | Raw seam 9.60, gradient 0.578. After `texture_set`: albedo seam 1.00, gradient 0.083; normal seam 1.02, mean RGB (127.5, 127.5, 253.5); ORM seam 1.02. `--mono` albedo chroma 0. `grade_selective`: chroma outside mask 0; levels 0, 0.1, 0.5, 1.0 give 0%, 25%, 66%, 100% of source chroma; warm tone turns grey (148,148,148) into (151,148,144). `alpha_report` separates a real cut-out from an opaque fake. `compose_text` renders two Hangul lines and a tracked Latin line with Pretendard and raises on overflow. 2x2 tiling, composite and grade outputs were looked at |
| L6 | `imagegen.py` end to end in a scratch tree, no network | Listed in section 5.5. Prompt lengths 1,168 to 3,950 characters over twelve requests. Cost heuristic within -8% to +9% of eight third-party price points (all square sizes; the heuristic was replaced, see L9) |
| L7 | Connector reads: Higgsfield `models_list` (image), `models_explore` list and get, `models_get`; ElevenLabs `creative_get_model_guide` and `creative_get_model_schema` | Model lists and parameters in section 2. No generate, estimate or balance call |
| L8 | Local environment and Git | Python 3.12.10, Pillow 13.0.0 (no libraqm), PyYAML 6.0.3, numpy 2.5.3, scipy 1.18.1, requests 2.34.2; git-lfs 3.7.1; ImageMagick, exiftool, c2patool not installed. `git check-attr filter` in a scratch repository: path-scoped `**/*.png` patterns resolve to `lfs`, `*.prov.json` does not |
| L9 | Verifier: Python port of OpenAI's `GptImageTokenCalculator` script (S33), compared with the ten third-party price points in section 1.5, then with the patched `output_tokens` in appendix A over every valid size (145,730 size and quality pairs, both model families) | All ten points reproduced to the rounding shown (824, 1,449, 1,756, 3,122, 7,024 tokens at 1024x1024; 2,511 at 1536x1536; 1,668, 2,944, 3,568 at 2048x2048; 5,930 at 2880x2880). Zero mismatches between the port and appendix A. `plan` over the twelve sample requests gives the costs now in section 7. The old heuristic overpriced non-square sizes by 1.5 to 3.1 times |
| L10 | Verifier: scratch Godot 4.8 project with `x.png.prov.json`, `y.prov.json` and `data.json`; `--headless --export-pack` with a Windows Desktop preset, `export_filter="all_resources"`, run once with `exclude_filter=""` and once with `exclude_filter="*.prov.json"`; PCK searched for path strings and file contents | Empty filter: all three JSON files in the PCK. With the filter: only `data.json`. `ResourceLoader.exists()` is true for both sidecar names and they load as `JSON`. With `export_filter="scenes"` (selected scenes and dependencies) no sidecar is exported even without the filter, and files under a folder that holds `.gdignore` are never exported. No export templates were installed; `--export-pack` does not need them |
| L11 | Verifier: read-only connector calls, Higgsfield `models_get` (`gpt_image_2_6`) and ElevenLabs `creative_get_model_schema` (`gpt-image-2.6-sunburst`) | Higgsfield: `size` "WIDTHxHEIGHT or auto", `resolution` 1k/2k/4k, `quality` auto to max, up to 16 references. ElevenLabs: `custom_width` and `custom_height` 64 to 3840, `resolution` 1K/2K/4K, `quality` low to max. No generate or estimate call |

Not verified, stated as such in the text: any live image generation or edit; per-image cost against real billing; batch support for 2.6; SVG output access; Hangul rendering quality; equirectangular output quality; Material Maker, Materialize, Krita and upscaler specifics; the content of the Korean registration guide; the applicability of the AI Basic Act to games; store-page display of the Steam disclosure; what the user's own OpenAI plan includes; whether a connector passes an exact custom size through to OpenAI.

Corrected by verifier: two items were taken off this list because they are now verified: the `xhigh` and `max` token counts (L9) and the export `exclude_filter` glob behaviour (L10). One was added: whether a connector passes an exact custom size through to OpenAI.

---

## 10. Sources

Fetched on 2026-12-21 unless noted.

| ID | Source |
| --- | --- |
| S1 | OpenAI, Image generation guide. <https://developers.openai.com/api/docs/guides/image-generation> (redirect target of `platform.openai.com/docs/guides/image-generation`) |
| S2 | OpenAI, API pricing. <https://developers.openai.com/api/docs/pricing> |
| S3 | OpenAI, API reference: create image. <https://developers.openai.com/api/docs/api-reference/images/create> |
| S4 | OpenAI, API reference: create image edit. <https://developers.openai.com/api/docs/api-reference/images/createEdit> |
| S5 | OpenAI, model page GPT-Image-2.6 Sunburst. <https://developers.openai.com/api/docs/models/gpt-image-2.6-sunburst> |
| S6 | OpenAI, models overview. <https://developers.openai.com/api/docs/models> |
| S7 | OpenAI, deprecations. <https://developers.openai.com/api/docs/deprecations> |
| S8 | OpenAI, image prompting guide. <https://developers.openai.com/api/docs/guides/image-prompting> |
| S9 | OpenAI, rate limits guide. <https://developers.openai.com/api/docs/guides/rate-limits> |
| S10 | OpenAI, Batch API guide. <https://developers.openai.com/api/docs/guides/batch> |
| S11 | OpenAI, content provenance guide. <https://developers.openai.com/api/docs/guides/content-provenance> |
| S12 | OpenAI Help Center, provenance signals (C2PA, SynthID). <https://help.openai.com/en/articles/8912793> |
| S13 | OpenAI, Usage Policies (effective 2026-12-17). <https://openai.com/policies/usage-policies/> |
| S14 | OpenAI, Services Agreement (effective 2026-01-01). <https://openai.com/policies/services-agreement/> |
| S15 | OpenAI, Service Terms (updated 2026-12-14). <https://openai.com/policies/service-terms/> |
| S16 | OpenAI, Terms of Use (effective 2026-01-01). <https://openai.com/policies/terms-of-use/> |
| S17 | OpenAI, Introducing GPT-6.3 Astra. <https://openai.com/index/introducing-gpt-6-3-astra/> |
| S18 | fal.ai, GPT Image 2.6 Sunburst pricing notes (third party). <https://fal.ai/models/openai/gpt-image-2.6/sunburst/edit> |
| S20 | Valve, Steamworks documentation: Content Survey. <https://partner.steamgames.com/doc/gettingstarted/contentsurvey> |
| S21 | GamingOnLinux, 2026-01-17, on the reworded Steam AI disclosure form. <https://www.gamingonlinux.com/2026/01/valve-tweak-steam-ai-disclosure-form-for-developers-to-clarify-its-for-content-consumed-by-players/> |
| S22 | U.S. Copyright Office, NewsNet 1060 (2025-01-29), Part 2: Copyrightability. <https://www.copyright.gov/newsnet/2025/1060.html>; report at <https://www.copyright.gov/ai/> |
| S24 | Etoday, on the transparency duties of the AI Basic Act. <https://www.etoday.co.kr/news/view/2547948> |
| S25 | Godot 4.8 documentation (the `stable` branch identifies itself as 4.8): [Importing images](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html), [Decal](https://docs.godotengine.org/en/stable/classes/class_decal.html), [BaseMaterial3D](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html), [Standard Material 3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html), [3D text](https://docs.godotengine.org/en/stable/tutorials/3d/3d_text.html), [Using fonts](https://docs.godotengine.org/en/stable/tutorials/ui/gui_using_fonts.html), [ResourceImporterTexture](https://docs.godotengine.org/en/stable/classes/class_resourceimportertexture.html), [Exporting projects](https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html) |
| S26 | GitHub Docs, Git LFS billing. <https://docs.github.com/en/billing/concepts/product-billing/git-lfs> |
| S27 | DeepBump repository. <https://github.com/HugoTini/DeepBump> |
| S28 | Higgsfield Help Center, ownership and commercial use. <https://higgsfield.ai/creator-hub/help-center/account/who-owns-my-generations-and-can-i-use-them-commercially> |
| S29 | ElevenLabs, Image & Video Terms (last updated 2026-12-18). <https://elevenlabs.io/image-and-video-terms> |
| S33 | OpenAI, script of the cost calculator embedded in S1 under "Calculating costs" (added by verifier). <https://developers.openai.com/_astro/GptImageTokenCalculator.react.sz69t_5N.js> (the hashed file name changes with each docs deployment; find it in the page source of S1) |
| S34 | OpenAI, API credits for ChatGPT subscribers (added by verifier). <https://developers.openai.com/api/docs/guides/chatgpt-api-credits> |

Search results that were read only as summaries, and are therefore cited as `[U]`:

| ID | Source |
| --- | --- |
| S19 | Third-party pricing write-ups for GPT Image 2.6. <https://kie.ai/blog/gpt-image-2-6-pricing>, <https://leanopstech.com/blog/gpt-image-pricing-per-image/> |
| S23 | Korea Copyright Commission, registration guide for works made with generative AI (June 2025). <https://www.copyright.or.kr/information-materials/publication/research-report/view.do?brdctsno=54253> |
| S30 | Asia Economy on Hangul in ChatGPT Images 2.0. <https://www.asiae.co.kr/en/article/2026042214453554657>; Kittl review. <https://www.kittl.com/blogs/kittl-review-gpt-image-2-0/> |
| S31 | TestingCatalog on the Images 2.6 launch. <https://testingcatalog.com/openai-launches-images-2-6-with-gifs-and-image-reference> |
| S32 | Material Maker. <https://store.steampowered.com/app/4110830/Material_Maker/>; Materialize on the Valve wiki. <https://developer.valvesoftware.com/wiki/Materialize> |

---

## Appendix A: imagegen.py

Tested offline as described in section 5.5. The `run` path builds its request against sources S3 and S4 but has not been executed against the live API.

Corrected by verifier: the cost estimator in this listing was replaced. `TOKENS_1K` and the `^0.55` heuristic are gone; `TOKEN_BASE`, `TOKEN_MULT_26`, `output_tokens` and the new `estimate_usd` implement OpenAI's calculator formula (section 1.5), `math` was added to the imports, the two call sites pass the request's model, and the `plan` line now says "official formula, output only". The patched file was run over the twelve sample requests and compared with a separate port of the calculator `[V:L9]`. Nothing else in the listing changed.

```python
#!/usr/bin/env python3
"""Department of Time - image generation pipeline CLI.

    python tools/imagegen/imagegen.py prompt  r0001          # print the final prompt
    python tools/imagegen/imagegen.py plan    r0001          # validate + cost estimate, no network
    python tools/imagegen/imagegen.py run     r0001 [--yes]  # OpenAI Image API (needs OPENAI_API_KEY)
    python tools/imagegen/imagegen.py record  r0001 --source chatgpt FILE...   # externally generated files
    python tools/imagegen/imagegen.py sheet   r0001          # contact sheet for review
    python tools/imagegen/imagegen.py review  ASSET_ID --by NAME --approve --check KEY... | --reject --note TEXT
    python tools/imagegen/imagegen.py promote ASSET_ID --to game/assets/generated/.../file.png
    python tools/imagegen/imagegen.py texture ASSET_ID --to game/assets/generated/textures/<name>/<name> [--mono]
    python tools/imagegen/imagegen.py audit                  # CI gate for game/assets/generated

Dependencies: PyYAML, Pillow; requests only for `run`; numpy + scipy only for `texture`.
"""
from __future__ import annotations

import argparse, base64, datetime as dt, hashlib, io, json, math, mimetypes, os, re, shutil, sys
from pathlib import Path

import yaml
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
REQ_DIR, TPL_DIR, STYLE_FILE = HERE / "requests", HERE / "templates", HERE / "style" / "style_bible.yaml"
SHIP_ROOT = ROOT / "game" / "assets" / "generated"
SIDECAR = ".prov.json"

# Fixed size per use. Every entry obeys the documented GPT-Image-2.5/2.6 rules:
# edges multiple of 16 and <= 3840, ratio 1:3..3:1, 655,360 <= pixels <= 8,294,400.
USES = {
    "concept":         {"prefix": "con", "sizes": {"explore": "1536x864",  "final": "2560x1440", "key": "3840x2160"}},
    "poster_plate":    {"prefix": "pst", "sizes": {"explore": "1024x1456", "final": "1440x2048"}},
    "paper":           {"prefix": "ppr", "sizes": {"explore": "1024x1456", "final": "1440x2048"}},
    "emblem":          {"prefix": "emb", "sizes": {"explore": "1024x1024", "final": "1024x1024"}},
    "sign_plate":      {"prefix": "sgn", "sizes": {"explore": "1536x512",  "final": "2304x768"}},
    "texture":         {"prefix": "tex", "sizes": {"explore": "1024x1024", "final": "2048x2048"}},
    "decal":           {"prefix": "dcl", "sizes": {"explore": "1024x1024", "final": "1024x1024", "tall": "1024x2048"}},
    "matte":           {"prefix": "mat", "sizes": {"explore": "1536x512",  "final": "3840x1280", "equirect": "3840x1920"}},
    "ui_icon":         {"prefix": "ico", "sizes": {"explore": "1024x1024", "final": "1024x1024"}},
    "ui_illustration": {"prefix": "uil", "sizes": {"explore": "1536x1024", "final": "1536x1024"}},
    "turnaround":      {"prefix": "ref", "sizes": {"explore": "1536x768",  "final": "3072x1536"}},
}
MODELS = {"gpt-image-2.6-sunburst", "gpt-image-2.6-flare", "gpt-image-2.5-sunburst", "gpt-image-2.5-flare"}
QUALITIES = {"auto", "low", "medium", "high", "xhigh", "max"}
# Constants of OpenAI's own cost calculator (image generation guide, "Calculating costs"; see report section 1.5).
# GPT-Image-2.5 and 2.6 share TOKEN_BASE; 2.6 multiplies the result at low and medium. "auto" is estimated as high.
TOKEN_BASE = {"low": 16, "medium": 24, "high": 48, "auto": 48, "xhigh": 64, "max": 96}
TOKEN_MULT_26 = {"low": 4.2, "medium": 3.3}
USD_PER_MTOK_IMAGE_OUT = 30.0


# ---------------------------------------------------------------- helpers
def now() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()

def rel(p: Path) -> str:
    return p.resolve().relative_to(ROOT).as_posix()

def die(msg: str) -> None:
    sys.exit(f"imagegen: {msg}")

def check_size(size: str) -> tuple[int, int]:
    m = re.fullmatch(r"(\d+)x(\d+)", size)
    if not m:
        die(f"size must be WIDTHxHEIGHT, got {size!r}")
    w, h = int(m[1]), int(m[2])
    if w % 16 or h % 16:               die(f"{size}: both edges must be multiples of 16")
    if max(w, h) > 3840:               die(f"{size}: no edge may exceed 3840 px")
    if not 655_360 <= w * h <= 8_294_400: die(f"{size}: pixel count must be 655,360..8,294,400")
    if max(w, h) / min(w, h) > 3:      die(f"{size}: aspect ratio must be within 1:3..3:1")
    return w, h

def output_tokens(size: str, quality: str, model: str = "gpt-image-2.6-sunburst") -> int:
    """Image output tokens for one image; a port of the calculator in OpenAI's image generation guide."""
    w, h = check_size(size)
    base = TOKEN_BASE[quality]
    s = base / (max(w, h) / min(w, h))                 # token-grid length of the short edge
    c = math.floor(s)
    short = c + c % 2 if s - c == 0.5 else math.floor(s + 0.5)
    tokens = math.ceil(base * short * (2_000_000 + w * h) / 4_000_000)
    return math.ceil(tokens * TOKEN_MULT_26.get(quality, 1)) if "2.6" in model else tokens

def estimate_usd(size: str, quality: str, n: int, model: str = "gpt-image-2.6-sunburst") -> float:
    return round(output_tokens(size, quality, model) * n * USD_PER_MTOK_IMAGE_OUT / 1e6, 3)


# ---------------------------------------------------------------- manifest -> prompt
def load_request(req_id: str) -> tuple[dict, Path]:
    hits = sorted(REQ_DIR.glob(f"{req_id}_*.yaml")) + sorted(REQ_DIR.glob(f"{req_id}.yaml"))
    if len(hits) != 1:
        die(f"expected exactly one manifest for {req_id}, found {len(hits)}")
    req = yaml.safe_load(hits[0].read_text(encoding="utf-8"))
    for key in ("id", "use", "template", "provider", "slots", "out_dir", "ship_intent"):
        if key not in req:
            die(f"{hits[0].name}: missing required key {key!r}")
    if req["id"] != req_id:                    die("manifest id does not match file name")
    if req["use"] not in USES:                 die(f"unknown use {req['use']!r}")
    if req["ship_intent"] not in ("concept-only", "candidate"): die("ship_intent must be concept-only|candidate")
    p = req.setdefault("params", {})
    tier = p.pop("tier", "explore")
    p.setdefault("size", USES[req["use"]]["sizes"][tier])
    p.setdefault("quality", "medium" if tier == "explore" else "high")
    p.setdefault("n", 4 if tier == "explore" else 2)
    p.setdefault("output_format", "png")
    check_size(p["size"])
    if not 1 <= p["n"] <= 10:                  die("n must be 1..10")
    if p["quality"] not in QUALITIES:          die(f"unknown quality {p['quality']!r}")
    if req["provider"] == "openai" and req.get("model") not in MODELS:
        die(f"model must be one of {sorted(MODELS)}")
    if p.get("background") == "transparent" and p["output_format"] not in ("png", "webp"):
        die("transparent background needs png or webp")
    for r in req.get("references", []):
        if not (ROOT / r["path"]).is_file():   die(f"reference not found: {r['path']}")
        if "role" not in r:                    die(f"reference {r['path']} needs a role")
    if len(req.get("references", [])) > 16:    die("at most 16 reference images")
    return req, hits[0]

def build_prompt(req: dict) -> dict:
    tpl_path = TPL_DIR / f"{req['template']}.yaml"
    tpl = yaml.safe_load(tpl_path.read_text(encoding="utf-8"))
    bible = yaml.safe_load(STYLE_FILE.read_text(encoding="utf-8"))
    missing = [s for s in tpl["slots"] if s not in req["slots"] and "default" not in tpl["slots"][s]]
    if missing:
        die(f"{req['id']}: missing slots {missing} for template {req['template']}")
    slots = {k: req["slots"].get(k, v.get("default")) for k, v in tpl["slots"].items()}
    blocks = list(dict.fromkeys(tpl.get("style", []) + req.get("style", [])))
    for b in blocks:
        if b not in bible["blocks"]:
            die(f"unknown style block {b!r}")
    parts = [tpl["prompt"].format(**slots).strip()]
    parts += [bible["blocks"][b].strip() for b in blocks]
    refs = req.get("references", [])
    if refs:
        parts.append("Reference images: " + " ".join(
            f"Image {i} is the {r['role']}." for i, r in enumerate(refs, 1)))
    parts.append("Constraints: " + " ".join(tpl.get("constraints", []) + bible["always"]))
    text = "\n\n".join(parts)
    if len(text) > 32000:
        die("prompt exceeds the 32,000 character API limit")
    return {"template": req["template"], "template_sha256": sha256(tpl_path), "style_blocks": blocks,
            "style_bible_version": bible["version"], "slots": slots, "final_text": text}


# ---------------------------------------------------------------- provenance
def asset_id(req: dict, index: int) -> str:
    subject = re.sub(r"[^a-z0-9]+", "-", req.get("subject", Path(req["out_dir"]).name).lower()).strip("-")
    return f"{USES[req['use']]['prefix']}_{subject}__{req['id']}-{index:02d}"

def next_index(out_dir: Path, req_id: str) -> int:
    used = [int(m[1]) for f in out_dir.glob(f"*__{req_id}-*{SIDECAR}") if (m := re.search(r"-(\d+)\.prov\.json$", f.name))]
    return max(used, default=0) + 1

def write_asset(req: dict, manifest: Path, prompt: dict, data: bytes, ext: str, generator: dict, source: dict) -> Path:
    out_dir = ROOT / req["out_dir"]
    out_dir.mkdir(parents=True, exist_ok=True)
    aid = asset_id(req, next_index(out_dir, req["id"]))
    img_path = out_dir / f"{aid}.{ext}"
    img_path.write_bytes(data)                       # original bytes, untouched (keeps C2PA metadata)
    with Image.open(io.BytesIO(data)) as im:
        w, h, alpha = im.width, im.height, im.mode in ("RGBA", "LA") or "transparency" in im.info
    side = {
        "schema": "dot.imagegen.provenance/1",
        "asset_id": aid, "file": img_path.name, "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data),
        "width": w, "height": h, "has_alpha": alpha, "created_utc": now(),
        "request": {"id": req["id"], "manifest": rel(manifest), "manifest_sha256": sha256(manifest),
                    "use": req["use"], "owner": req.get("owner")},
        "generator": generator, "source": source, "prompt": prompt,
        "references": [{"path": r["path"], "sha256": sha256(ROOT / r["path"]), "role": r["role"]}
                       for r in req.get("references", [])],
        "derived_from": [], "post": [], "human_edits": [],
        "review": {"status": "draft", "by": None, "date": None, "checklist": {}, "notes": ""},
        "license": {"status": "human-made" if source["kind"] == "human" else "ai-generated",
                    "terms": source.get("terms"), "contains_text": None,
                    "contains_real_person": False, "contains_third_party_ip": False},
        "ship": {"intent": req["ship_intent"], "clearance": "concept-only", "shipped_as": [],
                 "steam_disclosure": "pre-generated"},
    }
    (out_dir / f"{aid}{SIDECAR}").write_text(json.dumps(side, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return img_path

def find_sidecar(aid: str) -> Path:
    hits = [p for base in (ROOT / "art", SHIP_ROOT) if base.exists() for p in base.rglob(f"{aid}{SIDECAR}")]
    if len(hits) != 1:
        die(f"expected one sidecar for {aid}, found {len(hits)}")
    return hits[0]


# ---------------------------------------------------------------- providers
def openai_request(req: dict, prompt: dict) -> tuple[str, dict]:
    """Build the endpoint and JSON body. Text-only -> generations; with references -> edits."""
    p = req["params"]
    body = {"model": req["model"], "prompt": prompt["final_text"], "n": p["n"], "size": p["size"],
            "quality": p["quality"], "output_format": p["output_format"], "moderation": "auto"}
    for opt in ("background", "complexity", "output_compression"):
        if opt in p:
            body[opt] = p[opt]
    refs = req.get("references", [])
    if not refs:
        return "/v1/images/generations", body
    body["images"] = []                                    # up to 16 images as base64 data URLs
    for r in refs:
        path = ROOT / r["path"]
        mime = mimetypes.guess_type(path.name)[0] or "image/png"
        url = f"data:{mime};base64," + base64.b64encode(path.read_bytes()).decode()
        if len(url) > 20_971_520:
            die(f"{r['path']}: reference is too large for the API (data URL limit 20,971,520 characters)")
        body["images"].append({"image_url": url})
    return "/v1/images/edits", body

def run_openai(req: dict, manifest: Path, prompt: dict) -> list[Path]:
    import requests                                        # imported here so every other command works offline
    key = os.environ.get("OPENAI_API_KEY") or die("OPENAI_API_KEY is not set")
    endpoint, body = openai_request(req, prompt)
    r = requests.post("https://api.openai.com" + endpoint, json=body, timeout=600,
                      headers={"Authorization": f"Bearer {key}"})
    if r.status_code != 200:
        die(f"OpenAI {r.status_code}: {r.text[:600]}")      # includes error.code == moderation_blocked
    js = r.json()
    p = req["params"]
    generator = {"provider": "openai", "endpoint": endpoint, "model_requested": req["model"],
                 "model_returned": js.get("model"), "params": {k: v for k, v in body.items() if k not in ("prompt", "images")},
                 "params_verified": True, "request_id": r.headers.get("x-request-id"), "usage": js.get("usage"),
                 "cost_usd_est": estimate_usd(p["size"], p["quality"], 1, req["model"])}
    source = {"kind": "api", "tool": "tools/imagegen/imagegen.py", "account": "project OpenAI org",
              "terms": "OpenAI Services Agreement (customer owns Output)"}
    return [write_asset(req, manifest, prompt, base64.b64decode(d["b64_json"]), p["output_format"], generator, source)
            for d in js["data"]]

SOURCES = {  # the manual / connector adapter: files made outside this script
    "chatgpt":    {"tool": "ChatGPT Images", "terms": "OpenAI Terms of Use"},
    "codex":      {"tool": "Codex image tool", "terms": "OpenAI Terms of Use"},
    "higgsfield": {"tool": "Higgsfield MCP connector", "terms": "Higgsfield Terms of Use"},
    "elevenlabs": {"tool": "ElevenLabs Creative MCP connector", "terms": "ElevenLabs Image & Video Terms (paid plan)"},
    "human":      {"tool": "hand-made", "terms": "project-owned"},
}

def record_manual(req, manifest, prompt, files, source_key, model, job_id, url) -> list[Path]:
    out = []
    for f in files:
        f = Path(f)
        generator = {"provider": source_key, "endpoint": None, "model_requested": model or req.get("model"),
                     "model_returned": None, "params": req["params"], "params_verified": False,
                     "request_id": job_id, "usage": None, "cost_usd_est": None}
        source = {"kind": "connector" if source_key in ("higgsfield", "elevenlabs") else source_key,
                  "original_name": f.name, "job_id": job_id, "url": url, **SOURCES[source_key]}
        out.append(write_asset(req, manifest, prompt, f.read_bytes(), f.suffix.lstrip(".").lower(), generator, source))
    return out


# ---------------------------------------------------------------- contact sheet
def contact_sheet(req_id: str, cols: int = 4, cell: int = 480) -> Path:
    sides = sorted(p for p in (ROOT / "art").rglob(f"*__{req_id}-*{SIDECAR}"))
    if not sides:
        die(f"no assets recorded for {req_id}")
    font = ImageFont.load_default(size=16)
    pad, label = 12, 62
    rows = -(-len(sides) // cols)
    sheet = Image.new("RGB", (cols * (cell + pad) + pad, rows * (cell + label + pad) + pad), (24, 26, 28))
    draw = ImageDraw.Draw(sheet)
    for i, sp in enumerate(sides):
        s = json.loads(sp.read_text(encoding="utf-8"))
        x, y = pad + (i % cols) * (cell + pad), pad + (i // cols) * (cell + label + pad)
        with Image.open(sp.with_name(s["file"])) as im:
            im = im.convert("RGBA")
            im.thumbnail((cell, cell), Image.LANCZOS)
            tile = Image.new("RGBA", (cell, cell), (60, 60, 60, 255))        # mid grey shows alpha edges
            tile.alpha_composite(im, ((cell - im.width) // 2, (cell - im.height) // 2))
        sheet.paste(tile.convert("RGB"), (x, y))
        g = s["generator"]
        colour = {"approved": (82, 242, 220), "rejected": (178, 58, 46)}.get(s["review"]["status"], (200, 200, 200))
        draw.text((x, y + cell + 4), s["asset_id"], font=font, fill=colour)
        draw.text((x, y + cell + 23), f"{g['model_requested']} {g['params'].get('quality', '')} {s['width']}x{s['height']}", font=font, fill=(162, 179, 185))
        draw.text((x, y + cell + 42), f"{s['review']['status']} | {s['ship']['clearance']} | {s['source']['kind']}", font=font, fill=(162, 179, 185))
    out = ROOT / "art" / "_sheets" / f"{req_id}.jpg"
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, quality=88)
    return out


# ---------------------------------------------------------------- review / promote / audit
CHECKLIST = ["matches_style_bible", "no_baked_text", "no_real_person_logo_or_ip", "no_ai_artifacts_at_100pct",
             "luminance_reads_in_grayscale", "correct_size_and_alpha", "tileable_or_na", "human_pass_done_or_na"]

def review(aid: str, approve: bool, by: str, note: str, checks: list[str]) -> None:
    sp = find_sidecar(aid)
    s = json.loads(sp.read_text(encoding="utf-8"))
    unknown = set(checks) - set(CHECKLIST)
    if unknown:
        die(f"unknown checklist items {sorted(unknown)}")
    s["review"] = {"status": "approved" if approve else "rejected", "by": by, "date": now(),
                   "checklist": {c: c in checks for c in CHECKLIST}, "notes": note}
    s["license"]["contains_text"] = "no_baked_text" not in checks
    sp.write_text(json.dumps(s, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

def _cleared_sidecar(aid: str) -> tuple[Path, dict]:
    sp = find_sidecar(aid)
    s = json.loads(sp.read_text(encoding="utf-8"))
    if s["review"]["status"] != "approved":             die("only approved assets can ship")
    if s["ship"]["intent"] != "candidate":              die("request was concept-only; it may not ship")
    if not all(s["review"]["checklist"].get(c) for c in CHECKLIST): die("review checklist is incomplete")
    return sp, s

def _ship_path(dest: str) -> Path:
    target = (ROOT / dest).resolve()
    if SHIP_ROOT.resolve() not in target.parents:       die(f"destination must be under {rel(SHIP_ROOT)}")
    return target

def _ship(sp: Path, s: dict, targets: list[Path], step: dict | None = None) -> None:
    """Record shipped files in the master sidecar and write one sidecar next to each shipped file."""
    s["ship"]["clearance"] = "cleared"
    if step:
        s["post"].append(dict(step, date=now(), outputs=[rel(t) for t in targets]))
    for t in targets:
        s["ship"]["shipped_as"].append({"path": rel(t), "sha256": sha256(t), "date": now()})
    sp.write_text(json.dumps(s, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for t in targets:
        Path(str(t) + SIDECAR).write_text(
            json.dumps(dict(s, derived_from=[s["asset_id"]]), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

def promote(aid: str, dest: str) -> list[Path]:
    """Ship the approved file unchanged (plates, decals, matte strips)."""
    sp, s = _cleared_sidecar(aid)
    target = _ship_path(dest)
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(sp.with_name(s["file"]), target)
    _ship(sp, s, [target])
    return [target]

def texture(aid: str, dest_stem: str, size: int, mono: bool) -> list[Path]:
    """Ship a tileable albedo + normal + ORM set derived from the approved color master."""
    sp, s = _cleared_sidecar(aid)
    sys.path.insert(0, str(HERE))
    import post
    outs = list(post.texture_set(sp.with_name(s["file"]), _ship_path(dest_stem), size, mono=mono).values())
    _ship(sp, s, outs, {"step": "texture_set", "tool": "tools/imagegen/post.py", "params": {"size": size, "mono": mono}})
    return outs

def audit() -> int:
    """CI gate: every image under game/assets/generated has a cleared, approved, hash-matching sidecar."""
    bad = 0
    for f in sorted(SHIP_ROOT.rglob("*")) if SHIP_ROOT.exists() else []:
        if f.suffix.lower() not in (".png", ".webp", ".jpg", ".jpeg", ".svg", ".exr"):
            continue
        sp = Path(str(f) + SIDECAR)
        if not sp.exists():
            print(f"FAIL {rel(f)}: no provenance sidecar"); bad += 1; continue
        s = json.loads(sp.read_text(encoding="utf-8"))
        problems = [m for ok, m in [
            (s["review"]["status"] == "approved", "not approved"),
            (s["ship"]["clearance"] == "cleared", "not cleared"),
            (sha256(f) in {x["sha256"] for x in s["ship"]["shipped_as"]}, "file changed after it was cleared"),
            (s["license"]["contains_text"] is False, "baked text not ruled out"),
            (not s["license"]["contains_real_person"] and not s["license"]["contains_third_party_ip"], "IP flag set"),
        ] if not ok]
        if problems:
            print(f"FAIL {rel(f)}: {', '.join(problems)}"); bad += 1
    print("audit:", "clean" if not bad else f"{bad} problem(s)")
    return 1 if bad else 0


# ---------------------------------------------------------------- CLI
def main() -> int:
    ap = argparse.ArgumentParser(prog="imagegen")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("prompt", "plan", "run", "sheet"):
        sp = sub.add_parser(name); sp.add_argument("request")
        if name == "run":
            sp.add_argument("--yes", action="store_true", help="spend credits without asking")
    rc = sub.add_parser("record"); rc.add_argument("request"); rc.add_argument("files", nargs="+")
    rc.add_argument("--source", required=True, choices=sorted(SOURCES)); rc.add_argument("--model")
    rc.add_argument("--job-id"); rc.add_argument("--url")
    rv = sub.add_parser("review"); rv.add_argument("asset"); rv.add_argument("--by", required=True)
    g = rv.add_mutually_exclusive_group(required=True)
    g.add_argument("--approve", action="store_true"); g.add_argument("--reject", action="store_true")
    rv.add_argument("--note", default=""); rv.add_argument("--check", nargs="*", default=[])
    pm = sub.add_parser("promote"); pm.add_argument("asset"); pm.add_argument("--to", required=True)
    tx = sub.add_parser("texture"); tx.add_argument("asset"); tx.add_argument("--to", required=True)
    tx.add_argument("--size", type=int, default=2048)
    tx.add_argument("--mono", action="store_true", help="luminance-only albedo for sealed (never colored) surfaces")
    sub.add_parser("audit")
    a = ap.parse_args()

    if a.cmd == "audit":
        return audit()
    if a.cmd == "review":
        review(a.asset, a.approve, a.by, a.note, a.check); return 0
    if a.cmd in ("promote", "texture"):
        for f in (promote(a.asset, a.to) if a.cmd == "promote" else texture(a.asset, a.to, a.size, a.mono)):
            print("shipped", rel(f))
        return 0
    if a.cmd == "sheet":
        print(rel(contact_sheet(a.request))); return 0

    req, manifest = load_request(a.request)
    prompt = build_prompt(req)
    p = req["params"]
    if a.cmd == "prompt":
        print(prompt["final_text"]); return 0
    cost = estimate_usd(p["size"], p["quality"], p["n"], req.get("model") or "gpt-image-2.6-sunburst")
    print(f"{req['id']}: {req['use']} via {req['provider']}/{req.get('model')} | {p['n']} x {p['size']} "
          f"q={p['quality']} | refs={len(req.get('references', []))} | est. ${cost:.2f} (official formula, output only) "
          f"| prompt {len(prompt['final_text'])} chars -> {req['out_dir']}")
    if a.cmd == "plan":
        return 0
    if a.cmd == "record":
        for f in record_manual(req, manifest, prompt, a.files, a.source, a.model, a.job_id, a.url):
            print("recorded", rel(f))
        return 0
    if req["provider"] != "openai":
        die("`run` only drives the OpenAI adapter; use `prompt` + `record` for other sources")
    if not a.yes and input("Spend credits? type 'yes': ").strip() != "yes":
        die("aborted")
    for f in run_openai(req, manifest, prompt):
        print("wrote", rel(f))
    return 0

if __name__ == "__main__":
    sys.exit(main())
```

## Appendix B: post.py

Tested on synthetic images (L5).

```python
"""Deterministic post-processing for generated images. numpy + scipy + Pillow.

Every filter that touches a tileable texture uses wrap mode, so derived maps stay tileable.
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

REC709 = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)   # same weights as the in-game chroma shader


# ------------------------------------------------------------ measurements (used by review)
def seam_error(img: np.ndarray) -> float:
    """Wrap-seam difference divided by the ordinary neighbour difference. ~1.0 = seamless."""
    f = img.astype(np.float32)
    wrap = np.abs(f[0] - f[-1]).mean() / max(float(np.abs(np.diff(f, axis=0)).mean()), 1e-6)
    wrap += np.abs(f[:, 0] - f[:, -1]).mean() / max(float(np.abs(np.diff(f, axis=1)).mean()), 1e-6)
    return float(wrap / 2)

def lighting_gradient(img: np.ndarray) -> float:
    """Low-frequency luminance spread as a fraction of the mean. Flat albedo should be < 0.10."""
    lum = img[..., :3].astype(np.float32) @ REC709
    low = ndi.gaussian_filter(lum, 0.25 * min(lum.shape), mode="nearest")
    return float((low.max() - low.min()) / max(float(low.mean()), 1e-6))

def chroma(img: np.ndarray) -> np.ndarray:
    f = img[..., :3].astype(np.float32) / 255.0
    return f.max(axis=2) - f.min(axis=2)

def chroma_outside(img: np.ndarray, mask: np.ndarray | None = None) -> float:
    """99th percentile of chroma where mask == 0. A monochrome frame should be < 0.02."""
    c = chroma(img)
    return float(np.percentile(c if mask is None else c[mask < 0.5], 99))

def alpha_report(img: np.ndarray) -> dict:
    """A real cut-out has transparent corners and partially transparent edge pixels."""
    if img.shape[2] < 4:
        return {"has_alpha": False}
    a = img[..., 3].astype(np.float32) / 255.0
    corners = [a[0, 0], a[0, -1], a[-1, 0], a[-1, -1]]
    return {"has_alpha": True, "coverage": round(float((a > 0.02).mean()), 3),
            "soft_pixels": round(float(((a > 0.02) & (a < 0.98)).mean()), 3),
            "corners_transparent": bool(max(corners) < 0.02),
            "touches_frame": bool(max(a[0].max(), a[-1].max(), a[:, 0].max(), a[:, -1].max()) > 0.02)}


# ------------------------------------------------------------ tileable albedo
def flatten_lighting(img: np.ndarray, sigma_frac: float = 0.25) -> np.ndarray:
    """Divide out the low-frequency luminance gradient a generator bakes in."""
    f = img.astype(np.float32)
    lum = f[..., :3] @ REC709
    low = ndi.gaussian_filter(lum, sigma_frac * min(lum.shape), mode="nearest")
    return np.clip(f * (low.mean() / np.maximum(low, 1.0))[..., None], 0, 255).astype(np.uint8)

def _blend_axis(f: np.ndarray, axis: int, band: float, detail_sigma: float) -> np.ndarray:
    """Cross-fade both edges along one axis with the half-rolled copy. The rolled copy's own seam
    sits at the centre, where its weight is zero. Low frequencies blend linearly; high frequencies
    blend with a variance-preserving weight so the band does not turn soft."""
    n = f.shape[axis]
    g = np.roll(f, n // 2, axis=axis)
    a = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / (n * band), 0.0, 1.0)
    a = a * a * (3 - 2 * a)
    shape = [1, 1, 1]
    shape[axis] = n
    a = a.reshape(shape)
    b = 1.0 - a
    sig = (detail_sigma, detail_sigma, 0)
    f_lo, g_lo = ndi.gaussian_filter(f, sig, mode="wrap"), ndi.gaussian_filter(g, sig, mode="wrap")
    return a * f_lo + b * g_lo + (a * (f - f_lo) + b * (g - g_lo)) / np.sqrt(a * a + b * b)

def make_tileable(img: np.ndarray, band: float = 0.2, detail_sigma: float = 6.0) -> np.ndarray:
    """Two separable passes, x then y. The centre 60 percent of the image is untouched.
    Good for stochastic surfaces. Structured patterns (tiles, planks, bricks) ghost: build those
    procedurally or repair the seam with the E02 masked edit instead."""
    f = img[..., :3].astype(np.float32)
    f = _blend_axis(f, 1, band, detail_sigma)
    f = _blend_axis(f, 0, band, detail_sigma)
    return np.clip(f, 0, 255).astype(np.uint8)


# ------------------------------------------------------------ PBR maps from albedo (heuristic)
def height_from_albedo(albedo: np.ndarray, fine: float = 1.5, coarse: float = 24.0) -> np.ndarray:
    lum = (albedo[..., :3].astype(np.float32) / 255.0) @ REC709
    mid = ndi.gaussian_filter(lum, fine, mode="wrap")
    h = 0.35 * (lum - mid) + 0.65 * (mid - ndi.gaussian_filter(lum, coarse, mode="wrap"))
    return ((h - h.min()) / max(float(h.max() - h.min()), 1e-6)).astype(np.float32)

def normal_from_height(height: np.ndarray, strength: float = 4.0) -> np.ndarray:
    """OpenGL-style (Y+) tangent-space normal map, the convention Godot expects."""
    dx = ndi.sobel(height, axis=1, mode="wrap") / 8.0
    dy = ndi.sobel(height, axis=0, mode="wrap") / 8.0
    n = np.dstack([-dx * strength, dy * strength, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255.0 + 0.5).astype(np.uint8)

def roughness_from_albedo(albedo: np.ndarray, lo: float = 0.55, hi: float = 0.95, dark_is_rough: bool = True) -> np.ndarray:
    v = ndi.gaussian_filter((albedo[..., :3].astype(np.float32) / 255.0) @ REC709, 1.0, mode="wrap")
    v = (v - v.min()) / max(float(v.max() - v.min()), 1e-6)
    return (lo + (hi - lo) * (1.0 - v if dark_is_rough else v)).astype(np.float32)

def ao_from_height(height: np.ndarray, radius: float = 12.0, floor: float = 0.6) -> np.ndarray:
    cavity = np.clip(ndi.gaussian_filter(height, radius, mode="wrap") - height, 0, None)
    cavity /= max(float(np.percentile(cavity, 99.5)), 1e-6)
    return (1.0 - (1.0 - floor) * np.clip(cavity, 0, 1)).astype(np.float32)

def pack_orm(ao: np.ndarray, rough: np.ndarray, metallic: float = 0.0) -> np.ndarray:
    """Godot ORM layout: R = ambient occlusion, G = roughness, B = metallic."""
    return (np.dstack([ao, rough, np.full_like(ao, metallic)]) * 255.0 + 0.5).astype(np.uint8)

def texture_set(src: Path, dest_stem: Path, size: int = 2048, metallic: float = 0.0, mono: bool = False) -> dict[str, Path]:
    """color master -> <stem>_albedo.png, <stem>_normal.png, <stem>_orm.png (all tileable).
    mono=True bakes a luminance-only albedo for sealed surfaces that never carry color in the game."""
    img = np.asarray(Image.open(src).convert("RGB").resize((size, size), Image.LANCZOS))
    albedo = make_tileable(flatten_lighting(img))
    if mono:
        albedo = grade_selective(albedo, None, grain=0.0)
    height = height_from_albedo(albedo)
    maps = {"albedo": albedo, "normal": normal_from_height(height),
            "orm": pack_orm(ao_from_height(height), roughness_from_albedo(albedo), metallic)}
    out = {}
    dest_stem.parent.mkdir(parents=True, exist_ok=True)
    for name, arr in maps.items():
        out[name] = dest_stem.with_name(f"{dest_stem.name}_{name}.png")
        Image.fromarray(arr).save(out[name], optimize=True)
    return out


# ------------------------------------------------------------ the game's look, applied offline
TONES = {"neutral": (1.0, 1.0, 1.0), "warm": (1.02, 1.0, 0.975), "cool": (0.975, 1.0, 1.025)}   # live room / dead zone

def grade_selective(img: np.ndarray, mask: np.ndarray | None = None, level: float = 1.0,
                    tone: str = "neutral", grain: float = 0.012, seed: int = 0) -> np.ndarray:
    """Monochrome everywhere, color only where mask > 0, like the runtime shader:
    chroma = level ** 0.6 (docs/story/04-time-units.md section 5); out = mix(luma, color, chroma * mask).
    `tone` adds the two-percent warm or cool cast of docs/art/style-bible.md to the gray part only.
    Use this to lock the look of final style frames instead of trusting the generator's grayscale."""
    f = img[..., :3].astype(np.float32) / 255.0
    luma = (f @ REC709)[..., None]
    k = np.zeros_like(luma) if mask is None else (level ** 0.6 * mask.astype(np.float32))[..., None]
    out = luma * np.array(TONES[tone], np.float32) * (1 - k) + (luma + (f - luma)) * k
    if grain:
        out = out + np.random.default_rng(seed).normal(0.0, grain, luma.shape).astype(np.float32)
    return (np.clip(out, 0, 1) * 255.0 + 0.5).astype(np.uint8)


# ------------------------------------------------------------ real type on text-free plates
def compose_text(plate: Image.Image, layers: list[dict], fonts_dir: Path) -> Image.Image:
    """layers: [{text, font, size, color, box:[x0,y0,x1,y1], align, tracking, line_gap}], pixels of the plate.
    Hangul syllables are precomposed, so Pillow's basic layout engine is enough (no libraqm needed)."""
    out = plate.convert("RGBA")
    draw = ImageDraw.Draw(out)
    for layer in layers:
        font = ImageFont.truetype(str(fonts_dir / layer["font"]), layer["size"])
        x0, y0, x1, y1 = layer["box"]
        y = y0
        for line in layer["text"].split("\n"):
            track = layer.get("tracking", 0)
            width = sum(draw.textlength(ch, font=font) + track for ch in line) - track
            if width > x1 - x0:
                raise ValueError(f"line does not fit its box ({width:.0f} > {x1 - x0}): {line!r}")
            x = {"left": x0, "center": x0 + (x1 - x0 - width) / 2, "right": x1 - width}[layer.get("align", "left")]
            for ch in line:
                draw.text((x, y), ch, font=font, fill=layer["color"])
                x += draw.textlength(ch, font=font) + track
            y += int(layer["size"] * layer.get("line_gap", 1.3))
        if y - int(layer["size"] * (layer.get("line_gap", 1.3) - 1.0)) > y1:
            raise ValueError(f"text block is taller than its box: {layer['text']!r}")
    return out
```

## Appendix C: style_bible.yaml

```yaml
# Machine-readable projection of docs/art/style-bible.md for generated images.
# The Markdown file is the source of truth for people; this file is what prompts are built from.
# Blocks are appended verbatim to prompts. Edit a block -> bump `version`; every provenance
# sidecar records the version it was generated with.
version: 1

palette:                       # docs/design/20-ui-typography.md section 2
  ink: "#08171D"
  paper: "#F5F4E9"
  ash: "#A2B3B9"
  bureau_teal: "#286064"
  brass: "#C79755"
  stamp_red: "#B23A2E"
  payment_mint: "#52F2DC"
  past_blue: "#67BAFF"         # UI only: the side that goes back. Never painted onto objects.
  future_orange: "#FFA659"     # UI only: the side that goes forward. Never painted onto objects.

blocks:
  # LOOK family: pictures of the game as the player sees it (concept art, key frames, matte plates).
  look_core: >
    Look: a high-fidelity black-and-white photograph with a silver-gelatin tonal range and fine film
    grain. Pure black and pure white are used sparingly, the middle grays are wide, and shapes stay
    readable in the darkest corners. Deep focus, natural perspective, straight verticals. This is
    real life with the color removed, not a world painted gray: roughness, reflections and relief
    do the work that color would do.

  look_light: >
    Light: one key source per room and everything else is fill. Shadows are soft, contact shadows
    are crisp. All lamps give neutral white light with no tint. Waxed terrazzo floors carry long
    mirror reflections of the fluorescent fixtures; mirrors and glass reflect the room accurately.

  set_bureau: >
    Setting: the underground headquarters of a fictional Korean government agency, a public office
    and industrial facility of the 1970s to 1990s. Exposed board-formed concrete, terrazzo floors
    with brass divider strips, a waist-high band of gloss paint along corridor walls, steel-framed
    wired-glass partitions, wood-veneer doors with brass kick plates and blank door plates, exposed
    conduit and painted pipe runs with brass valves and pressure gauges, surface-mounted fluorescent
    fixtures, ceiling loudspeakers, steel cabinets and document shelves, steel desks, push-button
    telephones, wall clocks, potted plants on desks. Everything is excessively tidy and maintained
    but old: worn paint on edges, brass polished by hands, mineral stains under pipe joints.
    No people unless the prompt asks for them.

  set_time_hardware: >
    Registered objects: every object that holds time carries, always in the same place, a small
    knurled brass port about three centimetres across, like a gas fitting, and beside it a stamped
    brass tag on a short ball chain. The tag is blank.

  set_people: >
    People: staff are identical-looking adults in plain gray work uniforms that have no pockets.
    Their skin, hair and clothes are black-and-white like the building. Faces are generic and not
    based on any real person.

  # ASSET family: sources for files that ship in the game (textures, decals, plates).
  asset_flat_albedo: >
    This image is a texture source for a game engine, not a picture of a scene. The surface is seen
    perfectly front-on in parallel projection and fills the whole frame edge to edge. Light is flat
    and shadowless like a flatbed scanner: no cast shadows, no highlights, no gradient from one side
    to the other, no vignette, no depth of field. Colors are the natural, restrained colors of the
    real material, with a mid-gray average brightness and no pure black or pure white.

  asset_transparent: >
    The subject is isolated on a fully transparent background with clean anti-aliased edges: no
    backdrop, no ground shadow, no checkerboard pattern, no frame.

always:
  - "All signs, labels, papers, screens, dials, door plates and tags are blank: no letters, numerals, Hangul, Chinese characters, kana or pseudo-writing anywhere in the image."
  - "No logos, flags, national emblems or insignia of real organisations, and no branded products."
  - "No real or recognisable people."
  - "No watermark, signature or caption."
  - "No cartoon outlines, no flat matte plastic, no neon, no holograms, no floating screens, no lens-flare streaks."
```

## Appendix D: sample requests

Three of the twelve sample manifests used in the tests: a look request with a reference image, a key frame, and a transparent decal.

`tools/imagegen/requests/r0001_b2-pipe-room-3_styleframes.yaml`

```yaml
schema: dot.imagegen.request/1
id: r0001
title: B2 Facilities - pipe room 3, style frames
use: concept
subject: b2-pipe-room-3
template: T01_location_styleframe
provider: openai
model: gpt-image-2.6-flare
params: {tier: explore, n: 4, complexity: high}
slots:
  location: "pipe room 3 on level B2 of the Facilities Division, a long concrete service room"
  contents: "a main valve with a large brass handwheel on the far wall, six parallel painted pipe runs along the left wall with gauge clusters, a steel inspection desk with a lamp and a potted plant, a pneumatic tube station, a wall clock, a floor drain with a wet patch around it"
  color_subjects: "exactly one object is in full natural color, the potted plant on the desk (green leaves, terracotta pot)"
references:
  - {path: art/style/anchors/anchor_look_v1.png, role: "tonal range, grain and lighting style to match"}
out_dir: art/concept/b2-pipe-room-3
ship_intent: concept-only
owner: art
```

`tools/imagegen/requests/r0002_training-room_transfer.yaml`

```yaml
schema: dot.imagegen.request/1
id: r0002
use: concept
subject: b1-training-room-transfer
template: T02_transfer_keyframe
provider: openai
model: gpt-image-2.6-sunburst
params: {tier: final, n: 2}
slots:
  location: "the first training room on level B1, a small tiled classroom with a steel door"
  source_object: "a steel door whose hinges and lower panel are seized with thirty years of orange-brown rust"
  source_change: "the rust is receding from the hinge outward, leaving clean painted steel"
  source_hues: "rust orange and dull red-brown"
  target_object: "a birthday cake with white icing and lit candles on a steel trolley"
  target_change: "the icing is yellowing and cracking, the candles have burned down, and grey-green mould is spreading from one side"
out_dir: art/concept/b1-training-room
ship_intent: concept-only
```

`tools/imagegen/requests/r0008_rust-run.yaml`

```yaml
schema: dot.imagegen.request/1
id: r0008
use: decal
subject: rust-run-a
template: T08_decal
provider: openai
model: gpt-image-2.6-sunburst
params: {tier: tall, quality: high, n: 4, background: transparent}
slots:
  decal_type: "rust run below a pipe bracket"
  shape: "a vertical streak that starts 6 cm wide at the top and trails down to a few thin drip lines, taking up the middle third of the frame width"
  story: "decades of condensation dripping from a steel bracket, leaving layered tide lines and a darker core"
out_dir: art/source/decals/rust-run-a
ship_intent: candidate
```

---

## Verification

Verifier pass on 2026-12-21. Eight claims that the architecture depends on were re-checked against the primary source or re-run with the 4.8 binary in a separate scratch project. No image was generated and no credits were spent. In the body, lines that start "Corrected by verifier" or "Verified by verifier" mark what this pass changed.

| # | Claim | Verdict | Evidence |
| --- | --- | --- | --- |
| 1 | `gpt-image-2.6-sunburst` and `gpt-image-2.6-flare` are the current models and are reachable only through `v1/images/generations` and `v1/images/edits`. `gpt-image-2` shuts down on 2027-02-10 | Confirmed | Deprecations page (S7): `gpt-image-2`, `gpt-image-2-2026-04-21`, notice Nov 10, 2026, shutdown Feb 10, 2027, replacement 2.6 Sunburst or Flare. Model pages for both 2.6 models (S5 and its Flare sibling): marked "Latest"; Responses, Chat Completions, Batch and Fine-tuning "Not supported"; Image generation and Image edit "Supported"; one snapshot each. The `model` enum of the create endpoint (S3) holds the two 2.6 IDs and the four 2.5 IDs, and no `gpt-image-2` |
| 2 | Custom sizes: both edges multiples of 16, no edge above 3840, ratio 1:3 to 3:1, 655,360 to 8,294,400 pixels. Every fixed size in section 4.4 is legal | Confirmed | Wording of the `size` parameter in S3. The same five constants sit in OpenAI's calculator script (S33). All fifteen sizes in section 4.4 pass the calculator's validator; 4096x4096 fails; 2880x2880 is the largest square (exactly 8,294,400 pixels) |
| 3 | Request contract: `quality` low, medium, high, xhigh, max, auto; transparent background needs PNG or WebP; `n` 1 to 10; prompt up to 32,000 characters; no `seed`; base64 only and no `revised_prompt`; edits take up to 16 input images as JSON `images` items (`image_url` or `file_id`); `complexity` defaults to high; `/images/variations` returns HTTP 410 | Confirmed | Markdown source of the generate and edit reference pages (S3, S4) and of the guide (S1). The word "seed" occurs zero times in all three. `images` has `maxItems: 16`; `image_url` has `maxLength: 20971520`, which is the limit appendix A enforces. Two details the report did not mention, neither of which changes the design: the `quality` enum still lists the legacy values `standard` and `hd`, and the reference page says an omitted `complexity` uses "the image model's configured default" (the guide says that default is `high` for both 2.6 models) |
| 4 | Price: $30 per 1M image-output tokens, $8 image input, $5 text input, same for Sunburst and Flare. No official per-image price; third-party figures and a fitted heuristic give $0.05 to $0.29 per image and $50 to $150 for a vertical slice | Token rates confirmed. Per-image estimates **refuted in part and corrected** | Rates: pricing page (S2) and both model pages. Per-image: the guide's calculator is an official source of token counts, and its formula is in the page script (S33). A port of it reproduces all ten third-party points in section 1.5, including the `xhigh` and `max` counts that were marked `[U]`. The report's heuristic matched because those points are all square; for the non-square sizes this project uses it was 1.5 to 3.1 times too high (matte strip 3840x1280 `xhigh`: $0.070, not $0.22; concept final 2560x1440 `high`: $0.055, not $0.11). Sections 0, 1.5, 5.3, 7, 8.1, 9 and appendix A were corrected; the plan is about $34, or $100 with three rounds, and $150 stays as a ceiling (L9) |
| 5 | Godot 4.8 texture import: a PNG imports as Lossless without mipmaps by default; `compress/mode=2` with `mipmaps/generate=true` gives DXT1 at 699,064 bytes for 1024x1024, and adding `compress/normal_map=1` gives RGTC RG at 1,398,128 bytes | Confirmed | Independent re-run: new scratch project, new PNGs, `--headless --import`. Default `.import`: `compress/mode=0`, `mipmaps/generate=false`, `compress/normal_map=0`, `detect_3d/compress_to=1`, `process/fix_alpha_border=true`. After editing the `.import` files and re-importing: albedo `FORMAT_DXT1` 699,064 bytes with mipmaps, normal `FORMAT_RGTC_RG` 1,398,128 bytes, ORM (`roughness/mode=3`, `roughness/src_normal` set) `FORMAT_DXT1` 699,064 bytes, metadata `imported_formats ["s3tc_bptc"]`. The four enum hint strings quoted in L4 each occur once in the 4.8 binary |
| 6 | Godot 4.8 treats `*.prov.json` inside the project as a resource, so sidecars must be kept out of exports with `exclude_filter="*.prov.json"` (glob behaviour was `[U]`) | Confirmed, and the open part is now verified | L10. `ResourceLoader.exists()` is true and the files load as `JSON`. `--export-pack` with `export_filter="all_resources"`: both sidecars are in the PCK without the filter and absent with it, while `data.json` stays. Extra findings: the "selected scenes" export mode leaves sidecars out by itself; a folder with `.gdignore` is never exported; `--export-pack` ran with no export templates installed |
| 7 | Steam: generated images that ship are "Pre-Generated" AI content and must be described in the content survey; "Live-Generated" adds a guardrail description and does not apply to this game | Confirmed | Steamworks content survey page (S20): both category definitions, the promise that the game "will not include illegal or infringing content" and will be "consistent with your marketing materials", and the sentence that efficiency gains are "not the focus of this section". The page does not say whether the disclosure is shown on the store page, so that part stays `[U]` as the report has it |
| 8 | Higgsfield and ElevenLabs both expose GPT Image 2, 2.5 and 2.6, but only with preset sizes, without usage data and without a visible per-image cost | Model availability confirmed. "Preset sizes" **refuted and corrected** | L11. Higgsfield `gpt_image_2_6` has `size` ("WIDTHxHEIGHT or auto") next to `resolution` 1k, 2k, 4k. ElevenLabs `gpt-image-2.6-sunburst` has `custom_width` and `custom_height` (64 to 3840) next to `resolution`. Neither schema response shows a price. Whether a generation result carries token usage cannot be checked without generating, so that part is `[U]`. Section 2.3 was corrected. The rule that connector output is concept-only until its terms are read does not depend on the size point and stands |

Additional spot checks, all confirmed and not counted among the eight:

- **Godot 4.8 API names** (ClassDB probe with the 4.8 binary): `Label3D` (`font`, `font_size`, `pixel_size`, `shaded`, `alpha_cut`, `texture_filter`, `billboard`, `outline_size` and ten more), `Decal` (`texture_albedo`, `texture_normal`, `texture_orm`, `texture_emission`, `albedo_mix`, `normal_fade`, `upper_fade`, `lower_fade`, `distance_fade_*`, `cull_mask`, `modulate`), `BaseMaterial3D` (`orm_texture`, `normal_texture`, `heightmap_texture`, `detail_enabled`, `uv1_triplanar`, `albedo_texture_msdf`), `ORMMaterial3D`, `PanoramaSkyMaterial.panorama`, `Image.bump_map_to_normal_map`, `Image.fix_alpha_edges`, `Image.generate_mipmaps`. Nothing missing.
- **Fonts**: `Pretendard-Bold.ttf` imports as `FontFile` with `multichannel_signed_distance_field=false`, `msdf_pixel_range=8`, `msdf_size=48`, and has every glyph of a 40-character Korean test line that includes the minus sign U+2212.
- **Godot docs** (the `stable` branch identifies itself as 4.8): `Label3D` is lit only with the Shaded flag and does not cast shadows; `Decal` works in Forward+ and Mobile only and its textures go into an automatic atlas; normal maps must be OpenGL style (Y+); mipmaps cost roughly 33% more memory; Lossless without mipmaps is the default until 3D use is detected.
- **OpenAI terms**: Services Agreement (effective 2026-01-01) section 4.1, the customer "owns all Output" and OpenAI assigns its interest; section 4.4, "Output may not be unique". Service Terms (updated 2026-12-14) section 1(a), the Output indemnity does not apply to Output that "was modified, transformed, or used in combination with" other products, to trademark claims, or where the customer "knew or should have known".
- **GitHub LFS**: 10 GiB of storage and 10 GiB of bandwidth on Free and Pro; downloads, forks and Actions count against the repository owner (S26).
- **GPT-6.3 Astra**: API ID `gpt-6.3-astra`, $8 input and $40 output per 1M tokens, described as "our new flagship model for your hardest work"; the announcement (S17) says nothing about image output.

One new fact that bears on question Q1: the pricing page states that image generation through the API is billed separately from a ChatGPT subscription (S2), and ChatGPT Pro and Business subscribers can claim monthly API credits, $100 to $500 for Pro depending on the tier, by linking the subscription to an API organisation they own (S34). If the user has a Pro plan, the base plan in section 1.5 (about $34) fits inside one month of even the smallest grant.

Limits of this pass:

- The calculator formula was read from a minified script and is OpenAI's own estimate, not a billing record. The ten published price points it reproduces are all square, so the non-square figures rest on the formula alone until a real `usage.output_tokens` is read from the first paid request.
- Whether a connector sends an exact custom size to OpenAI unchanged was not tested.
- Not re-checked: the `post.py` tests (L5); the end-to-end guard tests in L6 other than `plan` over the twelve requests and `run` refusing without a key; the Usage Policies, Copyright Office and Korean AI Basic Act citations; the Higgsfield and ElevenLabs terms pages; rate-limit tiers.
- Still not done by anyone: a live generation or edit request.
