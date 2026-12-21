# ADR 0004: Per-instance chroma in one master shader, not a full-screen mask

Status: Accepted, 2026-12-21

## Context

The world is monochrome; an object's colour shows how much time it holds (chroma rises with
its age on its lifeline, `docs/story/04-time-units.md`). Colour must change continuously per
object and flow between two coupled objects during a transfer. A full-screen desaturation pass
with a per-pixel mask is not viable in 4.8: Forward+ has no user G-buffer channel, compositor
effects cannot read the stencil buffer, and materials that write stencil are forced into the
transparent pass. Per-object material swaps lose continuity and batching.

## Decision

- Every surface uses one of two variants of a shared master spatial shader:
  `world_mono.gdshader` for static world geometry (no instance uniforms) and
  `chroma_object.gdshader` for registered objects, with instance uniforms `chroma`,
  `chroma_next`, `flow_plane`, `flow_color` and `flow_amount`. Shared code lives in
  `rendering/shaders/chroma.gdshaderinc`.
- The shader desaturates `ALBEDO` and `EMISSION` by `chroma`; lighting stays neutral.
- Values are set with `GeometryInstance3D.set_instance_shader_parameter()` by
  `ChromaDriver`; a global uniform `world_chroma` gives a world-wide floor for cutscenes.
- `rendering/limits/global_shader_variables/buffer_size=262144` (16,383 instances with
  instance uniforms once the global uniforms take their block).
- Materials are assigned on mesh surfaces, not through `material_override`, so pipelines can
  be precompiled.

## Consequences

- 20,000 instances with individual values render in one batch with no measurable cost, and
  the full PBR and lightmap path is kept.
- Imported assets must be moved onto the master shader (tools under `tools/assets/`).
- The lightmap baker ignores instance uniforms, so registered objects bounce neutral light.

## Alternatives considered

Full-screen mask pass, per-object material swaps, `Environment.adjustment_saturation`
(whole screen only; kept for global moments).

Sources: `docs/tech/research/rendering.md` sections 0, 4, 5 and 9; `spike.md` section 4.
