# ADR 0002: Baked LightmapGI is the only global illumination

Status: Accepted, 2026-12-21

## Context

The rooms are static interiors lit by neutral light. On the integrated GPU SDFGI costs about
+8 ms per frame and VoxelGI about +8.6 ms, VoxelGI renders static meshes that use a custom
`ShaderMaterial` as black, and HDDAGI is not in 4.8. A lightmap costs between -0.5 ms and
+1.0 ms. `LightmapGI.bake()` is not exposed to scripts and cannot run headless, but a small
editor plugin bakes unattended from the command line in a windowed editor.

## Decision

- Static geometry is lit by `LightmapGI` with `directional = true`, light probes, and
  `environment_mode = ENVIRONMENT_MODE_DISABLED` so the bake stays neutral; texel scale 4 at
  quality High.
- Fill lights use `BAKE_STATIC` without real-time shadows; one or two key lights per room use
  `BAKE_DYNAMIC` with shadows. All lights are neutral white or grey.
- One box-projected `ReflectionProbe` (`UPDATE_ONCE`, interior) per room.
- No SDFGI, VoxelGI or other real-time GI in any quality tier.
- Static world geometry must have UV2. Bakes are produced by `tools/bake/` (rendering module)
  on a machine with a GPU, and the driver checks that the output files changed and scans the
  log, because the exit code is not reliable.
- Bake stability settings for weak GPUs are in `project.godot`
  (`lightmapping/bake_performance/*`).

## Consequences

- Lighting is cheap at run time and identical on every machine.
- Any change to static geometry or lights needs a re-bake; bakes are committed through Git LFS,
  so re-bake deliberately to save LFS quota.
- Moving objects get light from probes, not from the lightmap; registered objects bounce
  neutral grey light because the baker ignores instance uniforms, which suits the art direction.
- A CPU-only server cannot bake.

## Alternatives considered

SDFGI, VoxelGI, real-time GI per tier: too expensive or incompatible with the custom shader.

Sources: `docs/tech/research/rendering.md` sections 0, 2 and 11; `spike.md` section 5.
