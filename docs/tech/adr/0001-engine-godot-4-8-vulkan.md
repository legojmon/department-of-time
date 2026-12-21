# ADR 0001: Godot 4.8-stable, Forward+, Vulkan pinned on Windows

Status: Accepted, 2026-12-21

## Context

The game is a first-person 3D puzzle game with baked lighting, mirrors and a per-object
colour effect, developed on a laptop with an integrated AMD Radeon GPU (Vulkan 1.2.133).
On that GPU the Direct3D 12 driver loses its device within three frames
(`DXGI_ERROR_DEVICE_REMOVED`, first seen as failed viewport readback), while Vulkan renders,
captures and records movies correctly. Projects created by the 4.6+ Project Manager default to
`d3d12` on Windows; the engine's own default is `vulkan`.

## Decision

- Engine: Godot **4.8-stable** standard build (`4.8.stable.official.6b1d9928d`), GDScript only,
  renderer Forward+.
- `rendering/rendering_device/driver.windows="vulkan"` in `project.godot`;
  `rendering_device/fallback_to_d3d12` stays `true` so machines without Vulkan still start.
- Every command that renders passes `--rendering-driver vulkan` as well.
- When the editor saves `project.godot` it drops every key equal to the engine default,
  including `driver.windows="vulkan"` and `physics_ticks_per_second=60`. The effective
  value is the same, and the smoke test checks the effective values at run time; when
  editing the file by hand, keep these lines explicit.
- The exact binary is pinned by SHA-256 in `tools/setup.ps1`
  (`a7e86c1d...e38001` for `Godot_v4.8-stable_win64.exe.zip`) and lives in `.tools/godot/`,
  outside the repository's tracked files.
- Statically typed GDScript with 44 warnings raised to errors (architecture.md section 5).

## Consequences

- Rendering, captures and visual baselines are reproducible on the development machine.
- Players whose GPU has poor Vulkan support fall back to D3D12 automatically; a driver choice
  in the settings can be added later (architecture.md section 19, risk 5).
- Moving to any 4.8.x or later release is a deliberate change: rerun the compile check, the
  smoke test, the tests and the captures first.

## Alternatives considered

- D3D12 (Project Manager default): unusable on the development GPU.
- Compatibility renderer: lacks the lighting and post-processing features the look needs.

Sources: `docs/tech/research/architecture.md` sections 0, 2 and 15; `rendering.md` section 0.
