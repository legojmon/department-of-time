# ADR 0008: Generated images: provenance sidecars and what may ship

Status: Accepted, 2026-12-21

## Context

Image models are useful for concept art, stochastic textures and text-free plates, but their
output has unclear copyright status, Steam requires AI content to be disclosed, and generated
files are hard to trace once they are copied around.

## Decision

- Images are requested through `tools/imagegen/` from YAML request manifests. Every image gets
  a JSON provenance sidecar `<file>.prov.json` (prompt, model, parameters, date, source,
  hashes, review, licence status).
- Everything generated lands in `art/`, outside the Godot project. Only reviewed and cleared
  files are copied to `game/assets/generated/`, each with its sidecar. The audit that comes
  with `tools/imagegen/` runs in CI from then on and refuses any file there without an
  approved sidecar whose hash matches.
- Generated images never contain text; lettering is set with the project fonts in the engine
  or by a compositor script.
- Identity assets (logo, seal, key art, characters, interface icons) are made by people; a
  generated image may only be a sketch for them.
- Every export preset excludes `*.prov.json`.
- Shipped generated content is declared as pre-generated AI content on Steam; the game
  generates nothing at run time.

## Consequences

- Every generated pixel in the build can be traced to a request and a review.
- Review time, not image cost, limits how much generated art is used.

Sources: `docs/tech/research/imagegen.md` sections 0, 5 and 6.
