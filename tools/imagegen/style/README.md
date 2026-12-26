# Style blocks

## style_block.txt

The paragraph of [docs/art/style-bible.md](../../../docs/art/style-bible.md) section 6 ("생성 이미지에 주는 문장"),
with three amendments proposed in [research/imagegen.md](../../../docs/tech/research/imagegen.md) section 4.1.
`dot_imagegen.style.AMENDMENTS` holds them, and `tests/test_style_and_templates.py` re-derives this file from
the Markdown, so an edit to either side without the other fails the tests.

| Style bible says | Block says | Why |
| --- | --- | --- |
| `numbered brass tags on every object` | `blank brass tags on every object` | R2: numbers are text; tags are lettered in the engine |
| `No text unless specified.` | `No text: no letters, numerals, Hangul or pseudo-writing anywhere.` | R2: generated images never carry text |
| `No people unless specified.` | `No people unless specified, and never real or recognisable people, real logos or emblems.` | R3 |

Two further research proposals are implemented elsewhere instead of in the text: the block is attached to
**look** templates only (T01, T02), because asset prompts need flat, shadowless, full-colour sources; and the
2% warm or cool cast is applied by `post.py grade --tone`, not requested from the model.

If the style bible's section 6 changes, update the bible first, then regenerate this file (apply the
amendments) and bump `version` in `blocks.yaml`.

## blocks.yaml

Named blocks appended after the template body, in the order the template and then the request name them;
`always` is appended to every prompt as negative constraints; `palette` mirrors
[20-ui-typography](../../../docs/design/20-ui-typography.md) section 2. Bump `version` on any change: every
provenance sidecar records the version and the sha256 of `style_block.txt`.
