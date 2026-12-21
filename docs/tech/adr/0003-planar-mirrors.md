# ADR 0003: Planar mirrors with a reflected camera in a SubViewport

Status: Accepted, 2026-12-21

## Context

The first stage relies on a real mirror: the player sees their monochrome body and the T-01
in it. Godot 4.8 has no planar reflection node. Screen-space reflections cannot show what is
off screen or behind the player, and reflection probes are not exact. Two techniques were
built and measured on the development GPU, both with about 0.7 px marker error and no leak
of geometry behind the mirror:

- A. A `Camera3D` in `PROJECTION_FRUSTUM` mode at the reflected eye position whose near plane
  is the mirror rectangle (`set_frustum()`); stable API.
- B. The main camera reflected across the mirror plane with an oblique near plane through
  `RenderingServer.camera_set_xr_projections()`; cheaper and resolution-matched, but the API
  is new in 4.8 and labelled experimental.

## Decision

- `rendering/mirrors/planar_mirror.tscn` and `planar_mirror.gd`
  (`class_name PlanarMirror extends MeshInstance3D`, group `mirrors`) render the reflection
  into a `SubViewport` that shares the main `World3D`. The component starts with technique A
  (`spike.md` appendix A.1); technique B may replace it later behind the same node interface
  once its marker test passes on the engine version in use.
- One recursion level. Mirror cameras do not render render layer 6 `mirror_surface`; level
  design never places two mirrors facing each other.
- The player body is on render layer 4 `body` (mirror cameras only) with a shadow proxy on
  layer 5; the first-person view model is on layer 3 and is never seen by mirror cameras.
- Mirror viewports use `use_hdr_2d = true`, an own `Environment` with linear tonemapping and
  no SSAO, SSIL, SSR, glow or volumetric fog, the same MSAA as the main viewport, occlusion
  culling, and `UPDATE_DISABLED` when the mirror is off screen, facing away or too far.
- Budget: one active mirror on the Low tier, two on High; resolution capped per tier.

## Consequences

- Mirrors are geometrically and photometrically exact, at the cost of re-rendering the scene
  once per visible mirror.
- Every engine upgrade reruns the mirror marker test.

## Alternatives considered

SSR and reflection probes (inexact, miss off-screen content); a second recursion level
(doubles the cost).

Sources: `docs/tech/research/rendering.md` sections 3.3 and 3.4; `spike.md` section 3 and
appendix A.1; `docs/tech/CONTRACTS.md` sections 2 and 7.
