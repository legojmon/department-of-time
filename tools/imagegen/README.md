# tools/imagegen

Image generation pipeline for Department of Time: request manifests, the OpenAI Images API adapter
(dry run by default), a `record` adapter for images made elsewhere, provenance sidecars, review,
promotion into the Godot project with `.import` sidecars, post-processing, and the CI audit.

- User guide (how to run a real batch, cost control, what may ship, Steam disclosure):
  [docs/tech/imagegen-pipeline.md](../../docs/tech/imagegen-pipeline.md)
- Design and verified facts: [docs/tech/research/imagegen.md](../../docs/tech/research/imagegen.md)

## Layout

```
tools/imagegen/
├─ imagegen.py           CLI entry: validate, templates, run, prompt, record, queue, review, human-edit,
│                        sheet, promote, texture, compose, audit, disclosure
├─ post.py               deterministic image operations + CLI (measure, tile, maps, texture-set, grade, compose)
├─ audit.py              CI gate for game/assets/generated and export presets (stdlib + dot_imagegen only)
├─ dot_imagegen/         library
│  ├─ paths.py           repository layout (root from --root, $DOT_REPO_ROOT or auto-detected)
│  ├─ uses.py            use types, fixed sizes per tier, API size rules, models
│  ├─ pricing.py         OpenAI calculator formula (image output tokens)
│  ├─ style.py           style block (amended style-bible §6) and named blocks
│  ├─ templates.py       template loading, lint, slot resolution, prompt assembly
│  ├─ manifest.py        batch manifests (art/requests/*.yaml), validation
│  ├─ openai_api.py      request bodies, transport, errors (no network unless --send)
│  ├─ pipeline.py        planning, sending, storing into the review queue, record adapter
│  ├─ provenance.py      sidecar creation, schema validation, ship policy, LFS-aware hashing
│  ├─ review.py          queue, approve, reject, human edits, derived assets
│  ├─ promote.py         promote, texture sets, compose (typeset plates)
│  ├─ godot_import.py    partial .import sidecars per role
│  ├─ sheet.py           contact sheets
│  ├─ disclosure.py      shipped-asset list for the Steam disclosure
│  └─ cli.py             argparse front end
├─ style/                style_block.txt, blocks.yaml, README.md
├─ templates/            T01..T12 prompt templates (YAML: slots, prompt, negative constraints)
└─ tests/                pytest suite (offline; fake transport, synthetic images)
```

## Quick start

```powershell
python -m pip install -r tools\imagegen\requirements-dev.txt
python tools\imagegen\imagegen.py validate
python tools\imagegen\imagegen.py run vertical_slice --summary      # dry run: cost table
python tools\imagegen\imagegen.py run vertical_slice --only vs030   # dry run: exact request body
python -m pytest tools\imagegen\tests -q
python tools\imagegen\audit.py
```

`requirements.txt` and `requirements-dev.txt` pin every package (CI installs the same set); `pyproject.toml`
keeps the version ranges.

Generating for real needs `OPENAI_API_KEY` in your environment and `--send`; see the user guide.

## Environment variables

| Variable | Used for |
| --- | --- |
| `OPENAI_API_KEY` | API key, read only by `run --send`; never written to a file |
| `OPENAI_PROJECT_ID`, `OPENAI_ORG_ID` | optional OpenAI headers |
| `OPENAI_BASE_URL` | optional API base (default `https://api.openai.com`); the key is sent there, and the dry run prints it |
| `DOT_REPO_ROOT` | repository root override |
| `DOT_FONT_DIRS` | extra font folders for `compose` (os.pathsep-separated); `game/ui/fonts` is always searched |
| `DOT_TEST_HANGUL_FONT` | tests: font file with Hangul (otherwise found on the system) |
| `DOT_REQUIRE_HANGUL_FONT=1` | tests: fail instead of skip when no Hangul font is found (set in CI) |

## Exit codes

`0` ok, `1` validation or policy failure, `2` refused (no key, over budget, not confirmed), `3` API error.

## Tests

`pytest tools/imagegen/tests` covers manifest and size validation, reference confinement, cost estimation
against the verified price points, sidecar schema, the OpenAI adapter through a fake transport (dry run never
calls it; no key means nothing is sent; preflight refusals happen before the first request), the record
adapter, review and promotion refusals (changed bytes, R5, R7, R8), decal luminance baking, tileability (seam
error below 1.2 after `make_tileable` on a synthetic image), PBR maps, grading, `compose_text` with a real
Hangul font (ink stays inside its box), the audit's failure cases (including R5 and the R11 disclosure list),
and `--help` for every command. Nothing calls a paid endpoint. `DOT_GODOT` enables one more test that imports
promoted files with the real Godot binary in a throwaway project.
