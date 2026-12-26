# art/: generated and source art (outside the Godot project)

Godot never scans this folder, so nothing here can be exported by accident. Only reviewed, cleared
files are copied into `game/assets/generated/`, by `tools/imagegen/imagegen.py promote` or `texture`.
User guide: [docs/tech/imagegen-pipeline.md](../docs/tech/imagegen-pipeline.md).

```
art/
├─ requests/                 request manifests (dot.imagegen.batch/1), committed BEFORE generating
│  └─ vertical_slice.yaml    edu_01 and the title screen
├─ review/                   review queue (local, git-ignored except its README)
│  └─ rejected/              rejected images (local; their sidecars stay with the request's out_dir)
├─ style/anchors/vN/         approved style anchors used as reference images
├─ concept/<topic>/          approved concept frames and sketches (never ship)
├─ reference/turnaround/     modelling references (never ship)
├─ source/                   colour masters of things that may ship
│  ├─ textures/<material>/
│  ├─ decals/<name>/
│  ├─ paper/<name>/          posters, forms, calendars, badges, signs (text-free plates)
│  ├─ matte/<view>/
│  └─ ui/<name>/
├─ _inbox/                   raw downloads waiting for `imagegen.py record` (git-ignored)
└─ _sheets/                  contact sheets (git-ignored, regenerated)
```

Every image has a provenance sidecar next to it (`<asset_id>.prov.json`): prompt, model, parameters,
date, source, sha256, review status, licence notes, `ai_generated`. Asset ids look like
`<prefix>_<subject>__<request>-<nn>` (`tex_concrete-wall-a__vs030-01`); derived files add a tag
(`pst_dress-check-poster__vs050-01.ko`).

Rules that matter here:

- Generated images never contain text. Text is set in the engine (`Label3D`) or by `imagegen.py compose`
  with the project fonts.
- Provider bytes are stored unmodified (they carry C2PA metadata). Edits become derived assets.
- Commit approved images only; rejected images stay local (Git LFS quota).
- Shipping needs a logged human pass (rule R5): `imagegen.py human-edit` for plates, or the tiling, decal
  luminance bake or typesetting step that `texture`, `promote` (decals) and `compose` record themselves.
- Reference images in request manifests must be committed images under `art/` (see `style/anchors/README.md`).
- Folders under `concept/` and `reference/` are created by the tool when the first image is approved.
