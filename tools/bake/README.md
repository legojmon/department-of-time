# Lightmap baking

`LightmapGI.bake()` is not exposed to scripts in Godot 4.8 and `--headless` bakes fail
(docs/tech/research/spike.md section 5). `bake.ps1` bakes from the command line by running a
windowed editor with the `dot_bake` plugin (`game/addons/dot_bake/`), which presses the
editor's own **Bake Lightmaps** button for every scene, saves the scene and quits.

```powershell
# one or more scenes, each with one LightmapGI node
pwsh tools/bake/bake.ps1 -Scenes res://tests/visual/scenes/lookdev_room.tscn
# through the dev driver
pwsh tools/dev.ps1 bake -BakeArgs @('-Scenes', 'res://stages/edu_01/edu_01.tscn')
```

Needs a real GPU (Vulkan) and a desktop session: the editor window opens on a hidden desktop of
its own (`tools/hidden.ps1`), so it neither covers the screen nor takes the focus. A CPU-only
server cannot bake.

| Option | Default | Meaning |
| --- | --- | --- |
| `-TimeoutSeconds` | 1800 | The editor is killed after this long (exit code 124). |
| `-WindowPosition` | `-20000,200` | Where the editor window opens on the hidden desktop. |
| `-Attempts` | 3 | Bake and verify again, only when the log says the Vulkan device was lost. |
| `-RaysPerPass` | 0 | `max_rays_per_pass` for this run; 0 keeps project.godot's value (1). |

## Bake time and the GPU driver (integrated Radeon, measured)

project.godot keeps the lightmapper's work per GPU call small (`max_rays_per_pass=1`,
`region_size=128`, `max_rays_per_probe_pass=16`), because one long call makes Windows reset the
driver ("Vulkan device was lost") and the editor dies. The price is time: roughly
(atlas texels / 128^2) x (rays of the quality / rays per pass) GPU calls.

| Scene | Atlas | Rays per pass | Result |
| --- | --- | --- | --- |
| first lookdev room, 8 x 6 x 3.2 m | 1024 | 1 | 215 s |
| lookdev chamber, 12 x 8 x 6.4 m | 2048 | 1 | not finished after 1500 s (killed) |
| lookdev chamber, 12 x 8 x 6.4 m | 2048 | 8 (`-RaysPerPass 8`) | 371 s, verified |

The committed chamber (four lit ceiling panels, wall battens, conduit) last baked in 999 s
(`Done baking lightmaps in 00:16:38`, 2026-12-22, other GPU jobs may have been running at
the time).

So bake tall rooms with `-RaysPerPass 8`. Two things lost the device on this machine:

- **Static lights with a size.** With `light_size = 1.0` on the four baked fill lights of the
  chamber the device was lost in 7 bakes of 7 (after 47 to 113 s), with and without the
  denoiser; with `light_size = 0` it never was. A sized light is sampled with the whole ray
  count of the quality for its penumbra, per texel, and that pass is not split up by
  `max_rays_per_pass`. Keep baked lights point-sized (soft shadows come from the key lights,
  which are real-time).
- **The default `bake_performance` values** (docs/tech/research/rendering.md section 2.4).

## What the driver does

1. **project.godot for the run.** The editor ignores `game/override.cfg`, so the driver appends
   `override.cfg` (when present: shader globals that are not in project.godot yet) and, if
   needed, an `[editor_plugins]` entry for `res://addons/dot_bake/plugin.cfg` to the working
   copy of `game/project.godot`. The editor may also rewrite project.godot while it saves. In
   every case the file is restored byte for byte at the end, so nothing of this survives.
2. **import** (`--headless --import`).
3. **prepare**: `addons/dot_bake/bake_cli.gd --prepare` snapshots the expected outputs (path,
   time, MD5) into `build/bake/state-<time>.json`.
4. **bake**: `--editor --language en --rendering-driver vulkan --windowed --position <x,y>
   -- --bake=<scenes>`. English UI is required because the plugin finds the button by its
   text. Log: `build/logs/bake-<time>-<attempt>.log`.
5. **verify**: `bake_cli.gd --verify` checks the log and the files. The editor's exit code is not
   trusted (Godot exits 0 after script errors and failed bakes). When verification fails and
   the log says the Vulkan device was lost, steps 4 and 5 run again, up to `-Attempts` times.

Exit code 0 only when every scene printed `DOT_BAKE OK`, the plugin printed
`DOT_BAKE finished failed=0`, the log has no `BAKE_ERROR`, `SCRIPT ERROR:` or shader
compilation errors, and every output file was written. Problems are printed as
`DOT_BAKE PROBLEM ...`. 124 means the editor timed out and was killed.

## Outputs (commit them, they are LFS files)

| File | Content |
| --- | --- |
| `<scene>.lmbake` | `LightmapGIData`: probe data, user list, texture reference |
| `<scene>.exr` | Lightmap atlas layers (directional: 4 per slice), imported as a texture array |

The plugin creates an empty `<scene>.lmbake` and assigns it before baking when the LightmapGI
has none: without a save path the editor opens a file dialog, which blocks automation.

## Scene requirements (docs/tech/research/rendering.md section 2.4)

- One `LightmapGI` per scene, `environment_mode = Disabled` (the plugin refuses others),
  `quality = High`, `bounces = 3`, `directional = true`, `texel_scale = 4` (20 texels/m with the
  default 0.2 m primitive texel size), `max_texture_size = 2048` (the smallest Godot accepts;
  a larger room gets more atlas slices), `generate_probes_subdiv = 8`.
- Static geometry: `gi_mode = Static` and UV2 (`PrimitiveMesh.add_uv2`, or the import option
  Meshes > Light Baking = Static Lightmaps).
- Key lights `light_bake_mode = Dynamic` (real-time direct light and shadows, baked bounce);
  fills and emissive panels `Static`, fills with `light_size = 0` (see above).
- Registered objects are dynamic (`gi_mode = Dynamic`): instance uniforms do not reach the
  lightmapper, so baking them would freeze their colour.

## When the button trick breaks

Open the scene in the editor, select the `LightmapGI` node, press **Bake Lightmaps** in the 3D
toolbar, pick the `.lmbake` path if asked, save the scene. Then run only the verifier:

```powershell
.tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path game -s res://addons/dot_bake/bake_cli.gd -- --verify --scenes=<res paths> --state=<json from prepare> --log=<editor log>
```
