# Rendering spike: planar mirror, chroma shader, lightmap bake, shadows/SSR (Godot 4.8, integrated Radeon)

Status: hands-on spike, completed 2026-12-21. All numbers were measured on the dev machine with the project's
own Godot binary. Nothing in the repo was changed except this file.

Legend used on every claim: **[VERIFIED-local]** = measured or observed in this spike (test named),
**[VERIFIED-doc]** = official documentation or article (URL given), **[UNVERIFIED]** = not tested, treat as a lead.

## 0. Summary and decisions

| # | Question | Answer | Evidence |
|---|---|---|---|
| A | Real planar mirror feasible? | Yes. `SubViewport` + a `Camera3D` in `PROJECTION_FRUSTUM` mode whose near plane is the mirror rectangle (`Camera3D.set_frustum(size, offset, z_near, z_far)`). Geometrically exact (reflected markers land on the predicted pixel from 3 camera positions and while strafing) and photometrically exact (max RGB error 0.000-0.008 vs. the directly seen object). | [VERIFIED-local] section 3 |
| A | Mirror cost at 1280x720 | +1.4 ms at 640x360 (50%), +4.7 ms at 1280x720 (100%) with a cheap mirror environment; +0.85 ms with on-screen-size dynamic resolution for a mid-size wall mirror; 0 ms when culled. | [VERIFIED-local] section 3.3 |
| A | First-person body only in the mirror | Works with visual layers + `Camera3D.cull_mask`, but the culled body also loses its shadow in the main view; a shadow-only proxy mesh fixes it. | [VERIFIED-local] section 3.2 |
| B | Per-instance chroma in one batch? | Yes. 500 `MeshInstance3D` sharing one `ShaderMaterial` with different `instance uniform float chroma` values render in 15 draw calls, the same as 500 instances of one `StandardMaterial3D`; 500 unique materials need 1555 draw calls. Animating all 500 values every frame costs ~0.1 ms. | [VERIFIED-local] section 4.4 |
| B | Coloured lights | Albedo-level desaturation does not neutralise light colour: a red/blue light tints the whole monochrome world. Either keep all lights neutral (recommended art rule) or use the tested shader variant that desaturates `LIGHT_COLOR` per pixel by `1 - chroma`. | [VERIFIED-local] section 4.2 |
| C | LightmapGI bake from script/CLI? | `LightmapGI.bake()` is not exposed to scripts in 4.8 and `--headless` baking fails. A windowed editor run with a small EditorPlugin that presses the editor's own "Bake Lightmaps" button works unattended from the command line. | [VERIFIED-local] section 5 |
| C | Bake time / quality on this iGPU | 6x6x3 m room: High quality at 20 texels/m bakes in 20 s (clean); Ultra at 40 texels/m in 4 min 26 s; default density (5 texels/m) is too blotchy. | [VERIFIED-local] section 5.3 |
| C | Lightmap vs SDFGI at runtime | Lightmap: -0.5 ms (fully baked lights) to +1.0 ms (indirect baked, direct real-time) vs. no GI. SDFGI: +8.2 ms (+5.0 ms at half-res GI). VoxelGI: +8.6 ms (+4.1 ms half-res). | [VERIFIED-local] section 5.4 |
| D | Soft shadows | Default "Soft Low" PCF is the sweet spot (+1.35 ms for two shadowed lights vs. no shadows). "Soft Medium" +0.4 ms. PCSS (`light_size > 0`) costs +2.4 / +3.9 / +11 ms at Low / Medium / High filter quality. | [VERIFIED-local] section 6.1 |
| D | SSR / glossy floor | SSR half-size +3.3 ms, full-size +5.1 ms; box-projected `ReflectionProbe` (update once) +0.9 ms; probe + SSR half +4.4 ms. SSR alone is faint on dielectric floors. | [VERIFIED-local] section 6.3 |
| D | Volumetric fog, extra lights | Volumetric fog 64^3 +2.2 ms, 32^3 +0.6 ms, 96^3 +6.4 ms. Two extra shadowed spotlights +0.6 ms (+0.15 ms without shadows). | [VERIFIED-local] sections 6.2, 6.4 |
| - | 60 fps budget | Combined scene (lightmap + 2 shadowed lights + mirror + probe + chroma props): "Default" preset 14.3 ms at 1280x720 (70 fps); at 1600x900 it needs the 3D buffer capped to 720p (15.2 ms) or the "Low" preset (14.5-14.7 ms). "High" preset is 21.3 ms at 720p and 30.8 ms at 900p on this GPU. | [VERIFIED-local] section 7 |

Decisions this spike supports:

1. Mirrors: use the SubViewport + off-axis frustum camera component in appendix A.1. One active mirror at a time, dynamic resolution capped at 540 px height in Default, linear-tonemap cheap `Environment`, culled when off-screen.
2. Chroma: one shared `ShaderMaterial` per texture set using appendix A.3, saturation driven only through `GeometryInstance3D.set_instance_shader_parameter("chroma", v)`.
3. Lighting art rule: every light, emissive and GI source in the world is neutral (white/grey). Colour only enters through chroma-bearing albedo/emission and through deliberate "time energy" lights.
4. Global illumination: baked `LightmapGI` (quality High, `texel_scale` 4 with the default 0.2 m primitive texel size = 20 texels/m). Key lights use bake mode Dynamic (real-time direct light and shadows, baked bounce); fill lights and emissive panels use Static. No SDFGI or VoxelGI on this GPU class.
5. Bake automation: `godot --editor --language en --path <project> -- --bake=<scene list>` with the `auto_bake` plugin (appendix A.5). Requires a real GPU and a window; a CPU-only server cannot run it.
6. Shadows: filter quality Soft Low (Default) / Soft Medium (High), positional atlas 4096, PCSS only on the single key light in High.
7. Reflections: one box-projected `ReflectionProbe` (update once) per room in every preset; SSR (half size) only in High.
8. Anti-aliasing and scaling on this GPU: FXAA + debanding in Default with the 3D buffer capped at 720p; MSAA 4x + SMAA in High; avoid TAA and FSR2 on the iGPU (both slower than what they save).

## 1. Test setup and method

- Engine: `Godot_v4.8-stable_win64_console.exe`, reports `4.8.stable.official.6b1d9928d`, Forward+ on Vulkan 1.2.133, device "AMD Radeon(TM) Graphics" (Ryzen 5 4500U). [VERIFIED-local]
- Machine state: Windows 11, on AC power, "Balanced" power plan. Other workloads (other Godot instances, Node processes) were running during the first third of the session; one run showed frame-time spikes with unchanged GPU time, so all later runs report the **median** frame time, and the key mirror numbers were re-measured on a quiet machine (they reproduced within 0.1 ms). [VERIFIED-local]
- Throwaway project: `<session scratchpad>/spike/proj` (a temporary directory outside the repo; it can disappear, so all code that matters is inlined in the appendix). Screenshots and logs: `<session scratchpad>/spike/out`; file names quoted below refer to that folder.
- Launch line used for every runtime measurement:

```
Godot_v4.8-stable_win64_console.exe --path <proj> --windowed --resolution 1280x720 --disable-vsync res://<spike>/main.tscn -- --key=value ...
```

- Timing: after 1.0-1.5 s of warm-up, 3.5-5 s of frames are sampled. Reported: median wall-clock frame time (`Time.get_ticks_usec()` between `SceneTree.process_frame` signals), and the main viewport's GPU time from `RenderingServer.viewport_get_measured_render_time_gpu()` (enabled with `viewport_set_measure_render_time`). Draw calls come from `RenderingServer.get_rendering_info(RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)`. Helper in appendix A.6.
- Screenshots: `get_viewport().get_texture().get_image().save_png()` after `await RenderingServer.frame_post_draw`. Statements about how something looks are based on captures that were opened and inspected (not every capture taken was reviewed; unreviewed ones are not used as evidence). Numeric checks are stated separately.
- The API surface (class, method, property and project-setting names) was dumped from the binary itself with `--headless --doctool <dir>`, so every identifier in this report exists in 4.8. [VERIFIED-local]
- Wall-clock frame time is 2.3-2.5 ms above the main viewport's measured GPU time in the single-viewport scenes at 720p; in the combined scene the gap is 4.0 ms at 720p and 5-6 ms at 900p, of which 1.2-1.9 ms is the mirror viewport (the rest: present/blit, shadow passes, CPU). Use the wall-clock medians for budgeting.

Synthetic-scene caveat: the test room is 6 x 6 x 3 m with about a dozen primitive props (9k-150k primitives per frame including shadow passes). Real levels with dense meshes and many materials will cost more per feature; treat the deltas as lower bounds and the ratios as the useful part.

## 2. All measured numbers

Median frame time in ms at 1280x720 unless noted. "Delta" is against the baseline of the same run.

### 2.1 Spike A - planar mirror (main view: SSAO + glow, omni + spot with shadows, one moving prop)

| Configuration | Mirror SubViewport | Frame ms | Delta | Mirror viewport GPU ms |
|---|---|---|---|---|
| Mirror off | - | 9.81 | 0 | 0 |
| Mirror "50%", cheap env (no SSAO/SSR/fog/glow, linear tonemap) | 640x360 | 11.19 | +1.38 | 1.54 |
| Mirror "100%", cheap env | 1280x720 | 14.55 | +4.74 | 4.72 |
| Mirror "50%", env keeps SSAO | 640x360 | 11.59 | +1.78 | 1.94 |
| Mirror "100%", env keeps SSAO | 1280x720 | 15.79 | +5.98 | 5.93 |
| Mirror "50%", no omni/spot shadows in the reflection (`positional_shadow_atlas_size = 0`) | 640x360 | 10.70 (mean) | +0.75 | 1.13 |
| Mirror "100%", no shadows in the reflection | 1280x720 | 13.53 (mean) | +3.58 | 3.74 |
| Dynamic resolution, mirror covers ~430x250 px of the screen | 480x270 | 10.64 (mean) | +0.85 | 1.05 |
| Dynamic resolution, oblique view | 480x270 | 11.04 (mean) | +0.95 | 1.01 |
| Mirror enabled but off-screen (auto-cull) | not rendered | baseline | 0 | 0 |

"100%" means the mirror texture has as many pixels as the main view (the mirror quad is 16:9, 3.2 x 1.8 m), which is the worst case of a mirror filling the screen.

### 2.2 Spike B - chroma shader (500 low-poly spheres, `SphereMesh` 16 x 8 segments, one directional light with 4 shadow cascades)

| Variant | Draw calls | Frame ms | Viewport CPU ms |
|---|---|---|---|
| 500 x shared `StandardMaterial3D` (reference) | 15 | 8.86 - 8.96 | 0.60 |
| 500 x shared chroma `ShaderMaterial`, per-instance `chroma` all different | 15 | 9.39 - 9.42 | 0.60 |
| Same, plus 500 `set_instance_shader_parameter()` calls every frame | 15 | 9.48 - 9.53 | 0.60 |
| 500 x duplicated `ShaderMaterial` (one material per object) | 1555 | 9.40 - 9.44 | 1.35 - 1.59 |
| Shared chroma material, neutral-light variant (custom `light()`) | 15 | 9.72 | 0.60 |

### 2.3 Spike C - lightmap bake on the integrated GPU (6 x 6 x 3 m room, 13 meshes, 2 lights + emissive panel, 3 bounces, JNLM denoiser)

| Quality | `texel_scale` | Texels/m | Lightmap | Bake time | `.exr` | Imported `.ctexarray` (BC6H) | `.lmbake` |
|---|---|---|---|---|---|---|---|
| Low (32 rays) | 1 | 5 | 128x128 x 2 layers | 1.8 s | 56 KB | 33 KB | 154 KB |
| Medium (128 rays) | 1 | 5 | 128x128 x 2 | 2.8 s | 54 KB | 33 KB | 154 KB |
| High (512 rays) | 1 | 5 | 128x128 x 2 | 4.4 s | 54 KB | 33 KB | 154 KB |
| High | 4 | 20 | 512x512 x 2 | 20.3 s | 367 KB | 524 KB | 154 KB |
| High, `directional = true` | 4 | 20 | 512x512 x 8 | 24.7 s | 1.24 MB | 2.10 MB | 154 KB |
| High, lights in Dynamic bake mode (indirect only) | 4 | 20 | 512x512 x 2 | 22.1 s | 336 KB | 524 KB | 154 KB |
| Ultra (2048 rays) | 8 | 40 | 1024x1024 x 2 | 265.6 s | 1.04 MB | 2.10 MB | 154 KB |

Process wall time including editor start and quit: 25 s for one Low scene (first import), 1 min 50 s for six scenes in one session, 4 min 32 s for the Ultra scene.

Runtime in the same room (SSAO + glow on, two shadowed lights, median of two runs where two values are given):

| GI method | Frame ms | Delta vs. no GI |
|---|---|---|
| No GI, real-time lights only | 9.11 / 9.36 | 0 |
| LightmapGI, lights Dynamic (bounce baked, direct real-time), bicubic filter on | 10.09 / 10.30 | +1.0 |
| Same, `RenderingServer.lightmaps_set_bicubic_filter(false)` | 9.60 | +0.3 |
| LightmapGI, lights Static (everything baked) | 8.57 / 8.73 | -0.5 |
| LightmapGI Static, directional (SH) | 9.06 | -0.2 |
| LightmapGI Static, Ultra 40 texels/m | 8.68 | -0.6 |
| SDFGI (4 cascades, min cell 0.1 m, occlusion on) | 17.31 / 17.69 | +8.2 |
| SDFGI with `RenderingServer.gi_set_use_half_resolution(true)` | 14.37 | +5.0 |
| VoxelGI (subdiv 128, baked in 0.8-0.9 s by `VoxelGI.bake()`) | 17.74 | +8.6 |
| VoxelGI, half-resolution GI | 13.50 | +4.1 |

### 2.4 Spike D - shadows, reflections, fog, lights, post, AA (no post effects in the baseline, omni + spot with shadows, one moving prop so shadow maps update every frame)

Shadows (baseline 7.39 ms, GPU 5.10 ms):

| Setting | Frame ms | Delta |
|---|---|---|
| Soft Low (engine default, quality 2), `light_size = 0`, atlas 4096 | 7.39 | 0 |
| Shadows disabled on both lights | 6.04 | -1.35 |
| Hard (0) | 7.09 | -0.30 |
| Soft Very Low (1) | 7.09 | -0.30 |
| Soft Medium (3) | 7.76 | +0.37 |
| Soft High (4) | 8.41 | +1.02 |
| Soft Ultra (5) | 11.71 | +4.32 |
| PCSS: `light_size = 0.15`, Soft Low | 9.78 | +2.39 |
| PCSS: `light_size = 0.15`, Soft Medium | 11.28 | +3.89 |
| PCSS: `light_size = 0.15`, Soft High | 18.44 | +11.05 |
| Soft Low, `shadow_blur = 2.0` | 7.39 | 0 |
| Soft Medium, `shadow_blur = 2.0` | 7.77 | +0.38 |
| Atlas 2048 | 6.79 | -0.60 |
| Atlas 8192 | 9.47 | +2.08 |

Extra lights (baseline 7.75 ms):

| Setting | Frame ms | Delta |
|---|---|---|
| + 2 spotlights with shadows | 8.31 | +0.56 |
| + 2 spotlights without shadows | 7.90 | +0.15 |
| + 2 shadowed spotlights, all four lights PCSS Medium | 12.65 | +4.90 |

Reflections on the glossy floor (baseline 7.45 ms):

| Setting | Frame ms | Delta |
|---|---|---|
| SSR, half size (default project setting), 64 steps | 10.78 | +3.33 |
| SSR, half size, 32 steps | 10.66 | +3.21 |
| SSR, half size, 128 steps | 10.86 | +3.41 |
| SSR, full size, 64 steps | 12.50 | +5.05 |
| SSR, full size, 128 steps | 12.90 | +5.45 |
| `ReflectionProbe`, box projection, `UPDATE_ONCE` | 8.32 | +0.87 |
| Probe + SSR half size 64 steps | 11.83 | +4.38 |

Volumetric fog (baseline 7.39 ms):

| Setting | Frame ms | Delta |
|---|---|---|
| Volumetric fog, volume 64x64x64 (default), temporal reprojection on | 9.55 | +2.16 |
| Same, temporal reprojection off | 9.27 | +1.88 |
| Volume size 96 | 13.79 | +6.40 |
| Volume size 32 | 7.95 | +0.56 |
| Volume 64 plus the 2 extra shadowed spotlights | 11.36 | +3.97 |

Post effects (baseline 7.43 ms):

| Setting | Frame ms | Delta |
|---|---|---|
| SSAO (default: half size, quality Medium) | 8.72 | +1.29 |
| SSIL (default: half size) | 12.20 | +4.77 |
| Glow | 8.68 | +1.25 |
| SSAO + glow | 10.01 | +2.58 |
| SSAO + SSIL + SSR + glow | 16.69 | +9.26 |
| SDFGI | 14.25 | +6.82 |

Anti-aliasing and 3D scaling (baseline 7.5-7.7 ms):

| Setting | Frame ms | Delta |
|---|---|---|
| FXAA | 8.34 | +0.7 |
| SMAA | 8.80 | +1.2 |
| TAA | 11.65 | +4.0 |
| MSAA 2x | 7.72 | +0.1 |
| MSAA 4x | 7.88 | +0.3 |
| `scaling_3d_scale = 0.75`, bilinear | 5.63 | -2.0 |
| `scaling_3d_scale = 0.75`, FSR 1.0 | 6.87 | -0.8 |
| `scaling_3d_scale = 0.75`, FSR 2.2 | 11.61 | +4.0 |

MSAA was much more expensive in the combined scene at 900p (4x: +2.4 ms, 2x: +1.9 ms, see 2.5), so the +0.1/+0.3 ms above is specific to this very simple scene.

### 2.5 Combined scene (baked lightmap room with Dynamic key lights + mirror with dynamic resolution + reflection probe + 6 animated chroma props + glossy floor)

| Preset / variant | 1280x720 | 1600x900 |
|---|---|---|
| Low | 9.76 ms (102 fps) | 14.48 / 14.73 ms (68 fps) |
| Default as first drafted (MSAA 4x, SSAO, glow, bicubic lightmap, Soft Low, mirror cap 540) | 14.33 ms (70 fps) | 21.11 ms (47 fps) |
| Default, MSAA 2x | - | 20.63 |
| Default, FXAA instead of MSAA | - | 19.20 |
| Default, no AA | - | 18.71 |
| Default, FXAA, SSAO off | - | 17.27 |
| Default, FXAA, SSAO off, bicubic off, mirror cap 360 | - | 16.23 |
| Default, no AA, 3D scale 0.8 FSR 1.0 (3D buffer 1280x720) | - | 16.25 |
| Default, FXAA, 3D scale 0.8 FSR 1.0 | - | 16.68 |
| **Default, FXAA, 3D scale 0.8 bilinear** | - | **15.17** (66 fps) |
| Default, FXAA, SSAO off, 3D scale 0.8 FSR 1.0 | - | 15.32 |
| Default, no AA, 3D scale 0.75 FSR 1.0 | - | 15.47 |
| Default, MSAA 2x, 3D scale 0.8 FSR 1.0 | - | 17.43 |
| High | 21.33 ms (47 fps) | 30.83 ms (32 fps) |

Going from 720p to 900p (1.56x the pixels) multiplied frame time by 1.47-1.48x in both Low and Default: this GPU is fill-rate/bandwidth bound.

## 3. Spike A - planar mirror

### 3.1 Technique

Godot 4.8 has no built-in planar reflection node and `Camera3D` has no custom-projection or oblique-clip property (members dumped from the binary: `projection`, `fov`, `size`, `frustum_offset`, `near`, `far`, `keep_aspect`, `h_offset`, `v_offset`, `cull_mask`, `environment`, `attributes`, `compositor`). [VERIFIED-local, `--doctool` dump] The frustum mode is documented as "This mode allows adjusting frustum_offset to create 'tilted frustum' effects" and `set_frustum()` as taking "the size of the near plane, either its width or height depending on the value of keep_aspect". [VERIFIED-doc] https://docs.godotengine.org/en/4.8/classes/class_camera3d.html

That is exactly what a mirror needs:

1. Mirror = `MeshInstance3D` with a `QuadMesh` (faces local +Z). `n` = its world +Z, `c` = its centre.
2. Reflected eye: `eye_ref = eye - 2 * dot(eye - c, n) * n` (behind the mirror).
3. Mirror camera sits at `eye_ref` and looks straight out of the mirror: basis Z = `-n`, Y = mirror up, X = `up x Z` (which is the mirror's -X).
4. Projection: `PROJECTION_FRUSTUM`, `keep_aspect = KEEP_HEIGHT`, `size` = mirror height in metres, `near` = `dot(eye - c, n)` (the distance from the reflected eye to the mirror plane), `frustum_offset` = mirror centre expressed in mirror-camera space (x, y). The near plane is then exactly the mirror rectangle, so everything behind the mirror (the wall it hangs on) is clipped for free and every SubViewport pixel lands on the mirror.
5. The SubViewport has the mirror's aspect ratio; the quad samples it with U flipped (`vec2(1.0 - UV.x, UV.y)`), because the mirror camera's +X is the quad's -X. That flip is the mirror reversal.

The SubViewport is a child of the mirror node, shares the main `World3D` (default `own_world_3d = false`) and uses `render_target_update_mode = UPDATE_ALWAYS` while the mirror is visible. Full component: appendix A.1 and A.2.

### 3.2 Correctness checks

All [VERIFIED-local], scene `a_mirror/main.tscn`, `--mode=verify`:

- **Geometric**: four unshaded marker spheres at known world positions. For each camera position the script reflects the marker position across the mirror plane, projects it with the main camera (`Camera3D.unproject_position`) and reads that pixel from the screenshot. In all views the pixel had the marker's colour. Views: front (eye 3.5 m from the mirror), oblique (eye at (-2.2, 1.6, 1.8) looking across the mirror), close (1.1 m from the mirror, markers behind the viewer and visible only in the mirror).
- **Photometric**: the same pixels were compared with the directly visible marker. With the recommended setup the maximum RGB difference was 0.000-0.008 (8-bit quantisation), including a 3.0-intensity HDR marker.
- **Text and handedness**: a `Label3D` "TIME 12:34" on the opposite wall appears mirror-reversed; a red box on the left stays on the left.
- **Moving object**: an orbiting sphere appears at consistent positions in the main view and the reflection at two different times.
- **While moving**: the camera strafes 0.25 m per frame and the frame is captured mid-motion; reflected markers are still on the predicted pixels (see pitfall 1 below for the version that failed).
- **First-person body**: a capsule + head on visual layer 2 placed at the camera position. Main camera `cull_mask` excludes layer 2: zero body-coloured pixels in the main view, and the body is visible in the mirror from the front and close views.
- **Auto-cull**: looking away from the mirror sets `render_target_update_mode = UPDATE_DISABLED` (reported `rendering=false`, frame cost back to baseline); looking back re-enables it.
- **Lightmaps**: the mirror also works in the baked-lightmap room (combined scene, section 7).

### 3.3 Cost

See table 2.1. Reading it:

- The mirror costs one extra scene render at the SubViewport resolution plus its own omni/spot shadow atlas. The mirror viewport's measured GPU time matches the frame-time delta (1.54 ms at 640x360, 4.72 ms at 1280x720).
- Dropping SSAO from the mirror's Environment saves 0.4 ms (50%) to 1.2 ms (100%). Glow must be off in the mirror Environment (it would be applied twice); SSR, SSIL and volumetric fog were always off in the mirror Environment in these tests.
- The reflection re-renders positional shadows into its own atlas (each `Viewport` owns one; default 2048 for a new Viewport). Disabling them (`positional_shadow_atlas_size = 0`) saves another 0.6-1.1 ms but the reflected room then has no omni/spot shadows; only acceptable in a Low preset.
- Dynamic resolution (texture height = the quad's on-screen height, quantised to 90 px steps, capped) makes a typical wall mirror cost under 1 ms. The worst case stays "mirror fills the screen" = +4.7 ms at 720p.

### 3.4 Pitfalls hit

1. **One-frame lag when updating in `frame_pre_draw`.** Setting `cam.global_transform` inside a `RenderingServer.frame_pre_draw` callback only queues the transform notification (the SceneTree has already flushed transforms), while `set_frustum()` reaches the RenderingServer immediately. The reflection then uses the new projection with last frame's position and visibly swims while the player moves (test: markers missed at 0.25 m/frame). Fixes that passed the test: call `cam.force_update_transform()` right after setting the transform (used in the component), or call `RenderingServer.camera_set_transform(cam.get_camera_rid(), xform)`, or update in `_process` with a late `process_priority`. [VERIFIED-local]
2. **Double tonemapping.** If the mirror camera uses the world's Environment (filmic/ACES/AgX) the reflection is tonemapped in the SubViewport and again in the main view: a 3.0 white marker read 0.847 instead of 0.984 and saturated colours shifted (magenta 0.788 vs 0.851). Fix: `SubViewport.use_hdr_2d = true` plus a dedicated Environment for the mirror camera with `tonemap_mode = TONE_MAPPER_LINEAR`, exposure 1, white 1, glow off. Then the error is 0.000-0.008. [VERIFIED-local] (`use_hdr_2d`: "2D rendering will use a high dynamic range (HDR) RGBA16 format framebuffer" [VERIFIED-doc] https://docs.godotengine.org/en/4.8/classes/class_viewport.html)
3. **`Camera3D.cull_mask` also removes the culled object's shadow from that camera's view.** With the body only on layer 2 and the main camera excluding layer 2, hiding/showing the body changed zero pixels in the main view (no shadow). Adding shadow-only copies (`cast_shadow = SHADOW_CASTING_SETTING_SHADOWS_ONLY`) on a layer the main camera renders (and mirror cameras skip) restored the body shadow: 13,822 of 230,400 sampled pixels changed, still zero body pixels. [VERIFIED-local]
4. **A SubViewport does not inherit the project's viewport settings.** A new `Viewport` has `msaa_3d = 0`, `screen_space_aa = 0`, `positional_shadow_atlas_size = 2048`, `use_debanding = false`, `scaling_3d_scale = 1.0` (defaults dumped from the binary) regardless of the project settings that configure the root viewport. Set them explicitly on the mirror viewport per quality preset. [VERIFIED-local for the defaults]
5. **No recursion.** Mirror surfaces live on their own visual layer which every mirror camera excludes; a mirror seen in another mirror is simply absent. If two mirrors can face each other in a level, give the surface a fallback material for that case. [UNVERIFIED design note]
6. **Resizing a SubViewport reallocates its buffers.** The dynamic-resolution path quantises the height (90 px steps) so the size changes rarely. Hitch size was not measured. [UNVERIFIED]
7. Near plane: `near` is the eye-to-plane distance and is clamped at 0.01 m; behind the plane the pass is skipped.

Not tested: `RenderingServer.camera_set_xr_projections(camera, projections, offsets)` exists in 4.8 and might allow arbitrary (oblique) projection matrices for non-rectangular portals. The frustum method makes it unnecessary for flat rectangular mirrors. [UNVERIFIED]

## 4. Spike B - chroma shader

### 4.1 Design

- A `shader_type spatial` shader that writes the normal PBR outputs (`ALBEDO`, `NORMAL_MAP`, `ROUGHNESS`, `METALLIC`, `AO`, `EMISSION`) and leaves lighting, shadows, GI and reflections to the engine. Only albedo and emission are desaturated: `ALBEDO = mix(vec3(luma), albedo, chroma)` with Rec.709 luma in linear space, so `chroma = 0` is exact greyscale, 1 is the authored colour, up to 1.5 extrapolates to over-saturation (clamped at 0).
- `chroma` is a per-instance uniform: `instance uniform float chroma : hint_range(0.0, 1.5) = 0.0;` set with `GeometryInstance3D.set_instance_shader_parameter("chroma", value)`. Docs: per-instance uniforms work in `spatial` shaders, "There is a practical maximum limit of 16 instance uniforms per shader", and they "do not support textures or arrays, only regular scalar and vector types". [VERIFIED-doc] https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html
- Five instance uniforms are used: `chroma`, `chroma_next`, `flow_plane`, `flow_color`, `flow_amount`.
- The whole world goes through this shader (walls and floor are authored in colour and simply stay at chroma 0), so "registered" is purely a runtime value, not a material swap.

Full shader: appendix A.3.

### 4.2 Look

[VERIFIED-local], scene `b_chroma/main.tscn --mode=look`, screenshots `b_look_*.png`, `b_flow_*.png`:

- Ramp 0 / 0.25 / 0.5 / 0.75 / 1.0 / 1.5 on textured spheres and boxes (albedo + normal + ORM with metallic patches): 0 is neutral grey with full normal-map detail, specular highlights and shadows; saturation rises smoothly; 1.5 is clearly over-saturated without hue breakage. Beige walls and a green floor authored in colour render grey at chroma 0.
- **Coloured lights (red-orange spot + blue omni): the monochrome world is tinted purple/red/blue.** Desaturating albedo cannot stop that, because the tint comes from the light. So the answer to "should the lighting stay neutral?" is yes: in a world whose rule is "only time-bearing objects have colour", every ordinary light must be white/grey (express mood through intensity and contrast), and a coloured light is itself a statement that colour is present.
- Tested alternative for cases where a coloured lamp must not tint grey surfaces: a variant with a custom `light()` function that replaces `LIGHT_COLOR` by `mix(vec3(luma(LIGHT_COLOR)), LIGHT_COLOR, chroma)` per pixel. Under the same coloured lights the chroma-0 world stays neutral grey and objects pick up the light colour in proportion to their chroma. Cost +0.3 ms in the 500-object test. Trade-offs: `light()` replaces the engine BRDF (the variant implements Lambert + GGX; under white light the result is very close to the built-in Burley/GGX but not identical), and it only affects real-time lights - baked lightmaps, reflection probes, ambient light and volumetric fog keep the light's colour. Code: appendix A.4.
- Things that still carry colour by design with the plain shader: SSR/probe/mirror reflections of chroma objects on grey surfaces (colour "leaks" into reflections, which fits the fiction) and SSIL bounce if enabled.

### 4.3 Colour flow

The transfer effect is done entirely with instance uniforms on the two coupled objects, no material duplication:

- `flow_plane` (xyz = world-space travel direction, w = plane offset) defines a wipe front; pixels the front has passed use `chroma_next`, the rest use `chroma`, blended over `flow_width` metres. Draining the source and filling the destination along the source-to-destination direction reads as colour pouring from one object into the other.
- An emissive band rides on the front and a Fresnel rim with stripes moving along the flow direction is scaled by `flow_amount` (envelope `sin(PI * progress)`), tinted by `flow_color`. It feeds the glow pass.
- At the end the gameplay code commits `chroma = chroma_next` and parks the plane far away.

Captures at progress 0.3, 0.6 and 1.0 were reviewed: they show the front crossing both objects and the final committed state (source grey, destination saturated). The band energy (2.5) is too hot at mid-transfer on the small sphere and needs art tuning. [VERIFIED-local]

### 4.4 Batching and cost

See table 2.2. [VERIFIED-local], `--mode=perf`:

- Forward+ merges instances that share mesh and material into instanced draws even when their per-instance uniform values differ: 15 draw calls for 500 objects (depth pre-pass, shadow cascades, colour pass), identical to the `StandardMaterial3D` reference.
- Duplicating the material per object (the naive way to give each object its own saturation) produces 1555 draw calls and 2.3-2.6x the viewport CPU time (0.60 to 1.35-1.59 ms). The frame time was GPU-bound in this test so it did not move, but CPU cost scales with object count and this laptop has little CPU headroom.
- The chroma shader costs ~0.5 ms more than `StandardMaterial3D` over 500 objects covering a third of the screen (three texture fetches, world-position varying, flow maths).
- 500 `set_instance_shader_parameter()` calls per frame: +0.1 ms. Level-wide colour waves are affordable.

Notes: the default value of an instance uniform (0 here) is what every object gets until gameplay sets it, which is the desired "world is grey" default. Whether the lightmapper uses the instance value or the default for bounce colour was not tested; with chroma 0 defaults the bounce is neutral either way. [UNVERIFIED]

## 5. Spike C - LightmapGI baking

### 5.1 What is and is not possible in 4.8

- `LightmapGI` exposes no `bake()` method to scripts: `LightmapGI.new().has_method("bake")` is `false`, `ClassDB.class_get_method_list("LightmapGI", true)` contains only property accessors, `Lightmapper`/`LightmapperRD` expose no methods, `EditorInterface` has no bake entry. [VERIFIED-local, `c_lightmap/probe_api.gd`] The class reference lists no methods either. [VERIFIED-doc] https://docs.godotengine.org/en/stable/classes/class_lightmapgi.html A forum thread reaches the same conclusion for 4.5. [VERIFIED-doc] https://forum.godotengine.org/t/is-it-possible-to-bake-lightmapgi-node-using-headless-godot-editor/129607
- `--headless --editor` cannot bake: the editor's Bake button is disabled with the tooltip "Lightmap baking is not supported on this GPU ()", and forcing the bake fails in "Preparing geometry" with `ERROR: Condition "images.is_empty()" is true. Returning: BAKE_ERROR_CANT_CREATE_IMAGE (scene/3d/lightmap_gi.cpp:1131)` because the headless display driver uses the dummy renderer. [VERIFIED-local]
- A normal windowed editor on this integrated GPU bakes fine, and the bake can be driven without a human by an EditorPlugin that emits `pressed` on the editor's "Bake Lightmaps" toolbar button (the internal bake call is synchronous). [VERIFIED-local]
- Baking is GPU-only: "Lightmaps are baked on the GPU"; baking in the web editor is unsupported. [VERIFIED-doc] https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_lightmap_gi.html Consequence: the 32-core CPU server cannot bake Godot lightmaps unless it has a Vulkan GPU and a desktop session (software Vulkan such as lavapipe is suggested in the forum thread but was not tried). [UNVERIFIED]

### 5.2 Exact working invocation

One-time project setup:

1. Copy `addons/auto_bake/plugin.cfg` and `plugin.gd` (appendix A.5) into the project.
2. Enable it in `project.godot`:

```
[editor_plugins]

enabled=PackedStringArray("res://addons/auto_bake/plugin.cfg")
```

3. Every scene to bake contains a `LightmapGI` node whose `light_data` already points at a saved `LightmapGIData` file (for example an empty one created by `ResourceSaver.save(LightmapGIData.new(), "res://levels/room.lmbake")`). Without it the editor answers `BAKE_ERROR_NO_SAVE_PATH` by opening a file dialog, which blocks automation. (The dialog behaviour is from reading the editor's behaviour description, the spike always pre-created the file. [UNVERIFIED for the dialog itself])
4. Static meshes need UV2: primitive meshes via `PrimitiveMesh.add_uv2 = true` (+ `uv2_padding`), imported meshes via the import option Meshes > Light Baking = Static Lightmaps (the import path was not exercised in this spike [UNVERIFIED]). `GeometryInstance3D.gi_mode` must be Static.

Bake command (the plugin does nothing unless `--bake=` is present, so it is safe to leave enabled):

```
Godot_v4.8-stable_win64_console.exe --editor --language en --path C:/path/to/project -- --bake=res://levels/room_a.tscn,res://levels/room_b.tscn
```

- `--language en` is required on this Korean Windows install: the plugin finds the button by its English text "Bake Lightmaps", and the editor UI is otherwise localised (the import log printed Korean progress strings).
- Do not pass `--headless`. An editor window opens, bakes each scene, saves it and quits. Exit code 0 on success, 1 if any scene failed. Use a shell timeout.
- Log lines to grep: `AUTOBAKE OK scene=... seconds=...`, `Done baking lightmaps in 00:00:20.31.`, `AUTOBAKE finished failed=0`.
- On a fresh checkout run `--headless --import` once first (that part works headless) so the import cache exists.

Manual equivalent (if the button hack ever breaks): open the scene in the editor, select the `LightmapGI` node, press "Bake Lightmaps" in the 3D viewport toolbar, choose the `.lmbake` path if asked, save the scene.

### 5.3 Bake quality, time and file sizes

See table 2.3. [VERIFIED-local] Observations from the screenshots (`c_room_*_lightmap.png`):

- Default texel density (project setting `rendering/lightmapping/primitive_meshes/texel_size = 0.2` and `texel_scale = 1`, i.e. 5 texels/m) is not usable at Low quality: blotchy noise in the indirect-only alcove, the box shadow smeared away. At High quality with the same density (`c_room_static_high_x1_lightmap.png`) the noise is gone but the box and sphere shadows are still smeared away, so density is the limiting factor.
- `texel_scale = 4` (20 texels/m) with quality High (512 rays, `rendering/lightmapping/bake_quality/high_quality_ray_count`) is clean in this room: smooth bounce in the alcove lit only by the emissive panel and by bounce, soft baked shadows, no seams. 20 s.
- Ultra (2048 rays) at 40 texels/m is slightly crisper in baked shadows and 13x slower (4 min 26 s for one small room). Reserve for final bakes of hero rooms.
- Output per scene: `<scene>.exr` (source lightmap layers), its import as `CompressedTexture2DArray` with BPTC/BC6H VRAM compression (`.godot/imported/*.bptc.ctexarray`, not committed), and `<scene>.lmbake` (154 KB here, the same for every density, so dominated by per-scene probe/user data: `generate_probes_subdiv = 8`). Directional lightmaps quadruple the layer count (8 layers instead of 2) for +22% bake time and ~+0.3-0.5 ms at runtime.
- Settings used: `bounces = 3`, `interior = true`, `environment_mode = ENVIRONMENT_MODE_DISABLED`, `use_denoiser = true` (built-in JNLM, `denoiser_strength = 0.1` default), `bias = 0.0005` default. OIDN was not tested; the docs say it preserves more shadow detail but is a separate download configured in Editor Settings. [VERIFIED-doc for the description, UNVERIFIED for results]

### 5.4 Runtime cost vs SDFGI and VoxelGI

See table 2.3. [VERIFIED-local], scene `c_lightmap/bench.tscn`:

- Visual: without GI the alcove behind the partition and all shadows are black and the emissive ceiling panel lights nothing. SDFGI brightens the alcove somewhat. The lightmap gives full multi-bounce light and a true area light from the emissive panel.
- Cost: lightmaps are essentially free (+1.0 ms with the default bicubic filter and Dynamic lights; cheaper than no GI when lights are Static because lightmapped surfaces skip those lights). SDFGI and VoxelGI each cost 8+ ms at full resolution, i.e. half of a 60 fps frame.
- Bake modes ([VERIFIED-doc] for the definitions, [VERIFIED-local] for the look): Dynamic = "Only indirect lighting will be baked" - real-time direct light, shadows and specular highlights stay, dynamic objects cast shadows on static geometry. Static = "Both indirect and direct lighting will be baked" - softest shadows and cheapest, but in the test the dynamic prop cast no shadow on the lightmapped floor and lightmapped surfaces showed no specular highlight from those lights.
- Dynamic objects are lit by the automatically generated probes (the test prop picked up plausible indirect light).

Recommended split (Portal-style): the 1-3 key lights per room that must shadow the player and moving props = Dynamic; everything else (fill lights, emissive panels, practical lamps far from gameplay) = Static.

### 5.5 Pitfalls hit

1. `LightmapGI.bake()` missing from the script API and headless failure, as above.
2. Baking immediately after the editor starts logged `ERROR: Attempted to call reimport_files() recursively, this is not allowed.` because `process_frame` also fires from inside the editor's import progress loop. The plugin now waits until `EditorFileSystem.is_scanning()` and `is_importing()` have both been false for 30 consecutive frames before each step; seven bakes then ran clean.
3. Editor UI language (button text) on a localised Windows: use `--language en`.
4. Pre-create the `.lmbake` so no save dialog is needed.
5. Default texel density is far too low for interiors; set `texel_scale` on the `LightmapGI` node (or lower the texel size per mesh at import).
6. Static bake mode silently removes dynamic-object shadows and specular from those lights.

## 6. Spike D - soft shadows, reflections, fog, extra lights

Scene `d_shadows/main.tscn`: the same room with a dark glossy floor (roughness 0.12), emissive strips on a wall, omni + spot with shadows, one moving prop inside both lights' range so the shadow maps are re-rendered every frame (the realistic gameplay case: the player's body always moves).

### 6.1 Soft shadows

Table in 2.4; contact sheets `d_shadowlook_sheet.png` and `d_shadowlook_sheet_crop.png` (native-resolution crops). [VERIFIED-local]

- Hard: stair-stepped edges. Soft Very Low: dithered edges, same cost as hard. **Soft Low (default): clean narrow penumbra for 0.3 ms more than hard.** Medium and High mostly smooth residual grain and widen the penumbra a little (+0.4 / +1.0 ms); Ultra is not worth +4.3 ms.
- PCSS (`Light3D.light_size > 0` on omni/spot) gives real contact hardening - sharp where a desk leg meets the floor, wide far away - and it is the most photographic look, but it costs +2.4 ms at Low and +3.9 ms at Medium for two lights, and +11 ms at High.
- `shadow_blur = 2.0` did not change the cost; its visual effect was not compared in the crops. [UNVERIFIED look]
- Shadow atlas: 2048 saves 0.6 ms; 8192 costs +2.1 ms. Keep 4096 (project default `rendering/lights_and_shadows/positional_shadow/atlas_size`).
- All captures show a small gap between an object and the start of its shadow (default `shadow_bias = 0.1`, `shadow_normal_bias = 2.0`); bias tuning per light is needed. 4.8's new screen-space contact shadows are described as directional-light only [VERIFIED-doc] https://godotengine.org/article/dev-snapshot-godot-4-8-dev-6/ and were not tested here (the facility has no sun). [UNVERIFIED for omni/spot]

Runtime switches: `RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)`, `Viewport.positional_shadow_atlas_size`, `Light3D.light_size`, `Light3D.shadow_blur`.

### 6.2 Extra shadowed spotlights

Two more shadowed spots (30 degree cones, both covering the moving prop): +0.56 ms; without shadows +0.15 ms. With PCSS Medium on all four lights the frame goes from 7.75 to 12.65 ms. Light count is cheap in Forward+ clustered shading; filter quality and PCSS are what cost.

### 6.3 SSR and glossy floors

Table in 2.4; screenshots `d_ssrlook_*.png`. [VERIFIED-local]

- Settings present in 4.8 (dumped from the binary): project setting `rendering/environment/screen_space_reflection/half_size` (default true), runtime `RenderingServer.environment_set_ssr_half_size()`, `Environment.ssr_max_steps`, `ssr_fade_in`, `ssr_fade_out`, `ssr_depth_tolerance`. SSR was rewritten in 4.6 according to secondary coverage: https://digitalproduction.com/2026/01/28/godot-4-6-arrives-with-major-cg-friendly-updates/ [VERIFIED-doc, secondary source]
- Cost is dominated by the resolution mode, not by step count: half +3.3 ms (32 to 128 steps within 0.2 ms), full +5.1-5.5 ms.
- Look: on a dielectric floor (default specular, roughness 0.08-0.12) at eye height the reflections are physically faint; SSR adds soft, roughness-blurred streaks under bright objects and nothing for off-screen content. Even with the floor pushed to metallic 0.7 the SSR reflections stay soft and partial. A convincing wet floor needs art-side help (very low roughness and raised metallic/specular inside puddle masks) and a fallback.
- **A box-projected `ReflectionProbe` (`update_mode = UPDATE_ONCE`, `box_projection = true`, `interior = true`, probe size = room size) costs +0.9 ms**, gives metals and the floor a stable, correctly aligned room reflection, and has no screen-edge artefacts. It does not contain dynamic objects.
- Probe + SSR (half) = +4.4 ms: SSR overlays moving props and bright strips on top of the probe. This is the High option.
- For a hero puddle or polished floor that must be mirror-sharp, the planar mirror component from section 3 pointed upwards is the exact solution at mirror cost (not tested as a floor). [UNVERIFIED]

### 6.4 Volumetric fog

Table in 2.4. [VERIFIED-local for cost] 64^3 froxels (defaults `rendering/environment/volumetric_fog/volume_size = 64`, `volume_depth = 64`) +2.2 ms; 32 +0.6 ms; 96 +6.4 ms; two more shadowed spots inside the fog raise the fog's share by about 1.2 ms. Disabling temporal reprojection saves only 0.3 ms. Runtime switch: `RenderingServer.environment_set_volumetric_fog_volume_size(size, depth)`. Look (`d_fog_*.png`): at density 0.04 both 32 and 64 give an even haze that lifts the blacks and desaturates distant props; no distinct light shafts appear in this setup, so shaft quality at 32 vs 64 was not evaluated. [VERIFIED-local for the haze, UNVERIFIED for shafts]

### 6.5 Post effects, AA, scaling

Tables in 2.4. [VERIFIED-local]

- SSAO +1.3 ms and glow +1.25 ms are affordable; SSIL (+4.8 ms) is not on this GPU. The context measurement "SSAO+SSIL+SSR+glow ~19 ms" reproduces here as 16.7 ms on a slightly lighter baseline.
- FXAA +0.7 ms, SMAA +1.2 ms, TAA +4.0 ms. MSAA was nearly free in the simple scene but +1.9 ms (2x) / +2.4 ms (4x) in the combined scene at 900p. Zoomed edge crops (`d_aalook_sheet.png`) confirm every mode smooths the edge; MSAA 2x still shows steps on the very bright emissive strip.
- 3D scaling: bilinear 0.75 saves 2.0 ms of a 7.6 ms frame; FSR 1.0 gives back 1.2 ms of that for its upscale pass; **FSR 2.2 at 0.75 is 4 ms slower than native rendering** on this GPU.
- The wall gradients band visibly in 8-bit output (seen in the AA crops); `Viewport.use_debanding = true` is enabled in all presets (cost not isolated, included in the preset numbers).

## 7. Recommended configurations for this GPU

Measured as complete presets in the combined scene (`e_combined/main.tscn`): the baked lightmap room (High, 20 texels/m, key lights Dynamic), glossy floor, one mirror with dynamic resolution, one reflection probe, six chroma props animated every frame (so shadow maps and instance uniforms update every frame). Table 2.5.

### 7.1 Default (holds 60 fps at 720p-900p on the Ryzen 4500U iGPU)

| Area | Setting |
|---|---|
| GI | `LightmapGI` baked High / `texel_scale` 4; key lights `light_bake_mode = BAKE_DYNAMIC`, others `BAKE_STATIC`; bicubic filter on (`rendering/lightmapping/lightmap_gi/use_bicubic_filter = true`) |
| Dynamic lights | at most 2-3 shadowed omni/spot lights per room, `light_size = 0` |
| Shadows | `rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality = 2` (Soft Low), `rendering/lights_and_shadows/positional_shadow/atlas_size = 4096` |
| Environment | `ssao_enabled = true`, `glow_enabled = true`, `ssr_enabled = false`, `ssil_enabled = false`, `sdfgi_enabled = false`, `volumetric_fog_enabled = false` (rooms that need haze: volume size 32, +0.6 ms) |
| Reflections | one `ReflectionProbe` per room: `update_mode = UPDATE_ONCE`, `box_projection = true`, `interior = true` |
| AA | `screen_space_aa = SCREEN_SPACE_AA_FXAA`, `msaa_3d = MSAA_DISABLED`, `use_taa = false`, `use_debanding = true` |
| Resolution | 3D buffer capped at 720 lines: `scaling_3d_scale = min(1.0, 720.0 / window_height)`, `scaling_3d_mode = SCALING_3D_MODE_BILINEAR` (FSR 1.0 costs +1.5 ms at 900p); UI stays native |
| Mirror | dynamic resolution capped at 540 px height, `positional_shadow_atlas_size = 2048`, linear-tonemap Environment without SSAO/SSR/fog/glow, auto-cull, one active mirror |
| Chroma | shared chroma material, instance uniforms |

Measured: **14.3 ms at 1280x720** (70 fps; that run used MSAA 4x instead of FXAA) and **15.2 ms at 1600x900 with the 720p cap and FXAA** (66 fps). Native 900p with the same features is 19.2 ms (52 fps), so the 720p cap is what makes 900p hold 60. Headroom is only 1.5-2.3 ms: a mirror filling the screen costs about 3-4 ms more than the mid-size mirror measured here and would drop below 60, so close-up mirrors need the Low mirror settings or budget from elsewhere (SSAO off gives back 1.9 ms at 900p).

### 7.2 Low (fallback, and the only preset that holds 60 fps at native 900p here)

Soft Very Low shadows, atlas 2048, SSAO off, glow on, FXAA, lightmap bicubic off, mirror capped at 360 px with no shadow atlas, probe kept. Measured 9.8 ms at 720p (102 fps), 14.5-14.7 ms at native 900p (68 fps).

### 7.3 High (for discrete GPUs; reference numbers on this iGPU)

| Area | Setting |
|---|---|
| Shadows | Soft Medium (3); key light `light_size = 0.12` (PCSS); atlas 4096 |
| Environment | Default + `ssr_enabled = true` (half size, 64 steps) + volumetric fog 64^3 (density 0.02) |
| AA | `msaa_3d = MSAA_4X` + `screen_space_aa = SCREEN_SPACE_AA_SMAA`, debanding |
| Resolution | native |
| Mirror | cap 900-1080 px, `msaa_3d = MSAA_2X` on the mirror viewport, mirror Environment keeps SSAO |

Measured here: 21.3 ms at 720p (47 fps), 30.8 ms at 900p (32 fps). Candidates to add on stronger hardware, with their measured iGPU cost at 720p: Soft High (+1.0 ms), PCSS Medium on two lights (+3.9 ms), SSR full size (+5.1 ms), SSIL (+4.8 ms), fog 96^3 (+6.4 ms), directional lightmaps (+0.3-0.5 ms, requires a re-bake).

### 7.4 Budget rules of thumb from this spike (720p, this iGPU)

- Base (two shadowed lights, tonemap, present, no post) ~7.5 ms in the simple room.
- SSAO 1.3, glow 1.25, FXAA 0.7, lightmap 0 to 1.0, probe 0.9, mirror 0.9 to 4.7, fog-32 0.6, fog-64 2.2, SSR-half 3.3, each extra shadowed spot 0.3.
- Multiply the total by ~1.47 for native 900p.

## 8. Pitfalls checklist (all hit during the spike)

1. GDScript in 4.8 treats "variable type is being inferred from a Variant value" as an error by default: `var x := some_dictionary.get("k", "")` fails to compile; write `var x: String = ...`. A script that fails to compile does not stop a windowed run - the window stays open printing errors every frame, so always wrap CLI runs in a timeout.
2. Mirror camera updated in `frame_pre_draw` lags one frame unless `force_update_transform()` is called (3.4).
3. Mirror double tonemap unless the mirror camera has its own linear Environment and the SubViewport uses `use_hdr_2d` (3.4).
4. `Camera3D.cull_mask` removes shadows of culled objects in that view; use shadow-only proxies (3.4).
5. SubViewports ignore project-level AA / shadow-atlas settings (3.4).
6. `LightmapGI.bake()` is not scriptable; headless baking fails; windowed editor + plugin + `--language en` works (5).
7. Bake only after `EditorFileSystem.is_importing()` has settled, otherwise "reimport_files() recursively" (5.5).
8. Default lightmap texel density (5 texels/m) is too low indoors; 20 texels/m needed (5.3).
9. Static-baked lights: no dynamic-object shadows and no specular on lightmapped surfaces (5.4).
10. Coloured lights tint the monochrome world (4.2).
11. One material per object destroys instancing: 15 to 1555 draw calls (4.4).
12. FSR 2.2 and TAA cost more than they save on this GPU; PCSS at High quality costs 11 ms; an 8192 shadow atlas costs 2 ms (6).
13. SSR alone is faint on dielectric floors and has no off-screen data; pair it with a box-projected probe (6.3).
14. MSAA cost measured in a trivial scene (+0.3 ms) does not transfer to a real one (+2.4 ms at 900p) (6.5).
15. Benchmarks on a shared machine: use medians and check GPU time; in one disturbed run the wall-clock mean was 2-3x the true value while GPU time was unchanged.

## 9. Not verified / follow-ups

- `RenderingServer.camera_set_xr_projections` as a route to oblique-clipped portal cameras. [UNVERIFIED]
- Two or more mirrors visible at once (expected additive), mirror facing mirror, mirror as a floor/puddle. [UNVERIFIED]
- SubViewport resize hitch with dynamic mirror resolution. [UNVERIFIED]
- `VisibleOnScreenNotifier3D` instead of the manual frustum test for mirror culling. [UNVERIFIED]
- Lightmap baking of imported glTF/Blender meshes (UV2 unwrap on import, texel size per mesh), OIDN denoiser, shadowmask modes, bake time for a full-size level. [UNVERIFIED]
- Whether the lightmapper reads per-instance uniform values of the chroma shader for bounce colour. [UNVERIFIED]
- Software Vulkan (lavapipe) or any other way to bake on the CPU-only 32-core server. [UNVERIFIED]
- 4.8 screen-space contact shadows with omni/spot lights (the article describes directional lights only). [UNVERIFIED]
- Volumetric light shafts at 32 vs 64 froxels, and the visual effect of `shadow_blur`. [UNVERIFIED]
- Occlusion culling, mesh LOD, and real asset density: none were part of this spike.

## 10. Sources

- Local: Godot `4.8.stable.official.6b1d9928d` class reference dumped with `--doctool`; all tests in `scratchpad/spike/proj`.
- Camera3D class reference (4.8): https://docs.godotengine.org/en/4.8/classes/class_camera3d.html
- Viewport class reference (4.8): https://docs.godotengine.org/en/4.8/classes/class_viewport.html
- Shading language, per-instance uniforms (4.8): https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html
- LightmapGI class reference: https://docs.godotengine.org/en/stable/classes/class_lightmapgi.html
- Using Lightmap global illumination (4.8): https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_lightmap_gi.html
- RenderingServer class reference (method list): https://docs.godotengine.org/en/stable/classes/class_renderingserver.html
- Forum, headless lightmap baking: https://forum.godotengine.org/t/is-it-possible-to-bake-lightmapgi-node-using-headless-godot-editor/129607
- Godot 4.8 dev 6 snapshot (screen-space contact shadows): https://godotengine.org/article/dev-snapshot-godot-4-8-dev-6/
- Godot 4.6 SSR rewrite, secondary coverage: https://digitalproduction.com/2026/01/28/godot-4-6-arrives-with-major-cg-friendly-updates/

## Appendix A - code that worked

All files below ran in the spike with Godot 4.8-stable exactly as printed (they are inlined from the scratch project).

### A.1 `planar_mirror.gd` (attach to a MeshInstance3D with a QuadMesh)

```gdscript
extends MeshInstance3D
## Real planar mirror. Attach to a MeshInstance3D whose mesh is a QuadMesh (faces +Z).
## Renders the world from the reflected eye position through an off-axis (frustum) projection
## whose near plane is exactly the mirror rectangle, into a SubViewport shown on the quad.

const MIRROR_SHADER := preload("res://a_mirror/mirror.gdshader")

## Visual layer bit used by mirror surfaces; mirror cameras never render it (no recursion).
const LAYER_MIRROR_SURFACE := 1 << 2   # layer 3
## Visual layer bit of the first-person body: hidden from the main camera, visible in mirrors.
const LAYER_PLAYER_BODY := 1 << 1      # layer 2
## Shadow-only copy of the body for the main view (mirror cameras skip it: they see the real body).
const LAYER_BODY_SHADOW_PROXY := 1 << 3   # layer 4

@export var pixels_height := 720            ## Max SubViewport height in pixels (width follows the quad aspect).
@export var far := 60.0
@export var mirror_environment: Environment  ## Linear-tonemap (and usually cheaper) Environment for the reflection.
@export var tint := Color(0.92, 0.92, 0.92)
@export var auto_cull := true                ## Stop rendering when the quad is off-screen or seen from behind.
@export var auto_resolution := false         ## Size the SubViewport to the quad's on-screen height.
@export var resolution_step := 90            ## Quantisation of the dynamic height (avoids per-frame reallocations).
@export var shadow_atlas_size := 2048        ## 0 = no omni/spot shadows inside the reflection.

var viewport: SubViewport
var cam: Camera3D
var enabled := true
var rendering := false                       ## True when the SubViewport was updated this frame.
var _mat: ShaderMaterial

func _ready() -> void:
	layers = LAYER_MIRROR_SURFACE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport = SubViewport.new()
	viewport.name = "MirrorViewport"
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.use_hdr_2d = true            # keep the reflection linear/HDR; the main view tonemaps once
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	viewport.positional_shadow_atlas_size = shadow_atlas_size
	add_child(viewport)
	cam = Camera3D.new()
	cam.name = "MirrorCamera"
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.cull_mask = 0xFFFFF & ~LAYER_MIRROR_SURFACE & ~LAYER_BODY_SHADOW_PROXY
	cam.environment = mirror_environment
	viewport.add_child(cam)
	cam.make_current()
	_mat = ShaderMaterial.new()
	_mat.shader = MIRROR_SHADER
	_mat.set_shader_parameter("mirror_tex", viewport.get_texture())
	_mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	material_override = _mat
	_apply_height(pixels_height)
	# Update right before rendering so the reflection never lags the main camera by a frame.
	RenderingServer.frame_pre_draw.connect(_update_mirror)

func quad_size() -> Vector2:
	var q := mesh as QuadMesh
	var s := global_transform.basis.get_scale()
	return Vector2(q.size.x * s.x, q.size.y * s.y)

func _apply_height(h: int) -> void:
	var qs := quad_size()
	var sz := Vector2i(maxi(2, int(round(h * qs.x / qs.y))), maxi(2, h))
	if viewport.size != sz:
		viewport.size = sz

func set_pixels_height(h: int) -> void:
	pixels_height = h
	_apply_height(h)

func set_enabled(on: bool) -> void:
	enabled = on
	visible = on
	_set_rendering(on)

func _set_rendering(on: bool) -> void:
	rendering = on
	var m := SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if viewport.render_target_update_mode != m:
		viewport.render_target_update_mode = m

func _corners() -> Array[Vector3]:
	var h := (mesh as QuadMesh).size * 0.5
	var xf := global_transform
	return [xf * Vector3(-h.x, -h.y, 0), xf * Vector3(h.x, -h.y, 0), xf * Vector3(h.x, h.y, 0), xf * Vector3(-h.x, h.y, 0)]

## Conservative frustum test: culled only if all four corners are outside one frustum plane.
func _on_screen(main: Camera3D, corners: Array[Vector3]) -> bool:
	for pl: Plane in main.get_frustum():
		var outside := 0
		for c in corners:
			if pl.is_point_over(c):       # Godot frustum planes point outwards
				outside += 1
		if outside == 4:
			return false
	return true

func _screen_height(main: Camera3D, corners: Array[Vector3]) -> int:
	var rect := Rect2()
	var first := true
	for c in corners:
		if main.is_position_behind(c):
			return pixels_height          # partially behind the eye: be conservative
		var s := main.unproject_position(c)
		if first:
			rect = Rect2(s, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(s)
	var qs := quad_size()
	var h := maxf(rect.size.y, rect.size.x * qs.y / qs.x)
	return clampi(int(ceil(h / resolution_step)) * resolution_step, resolution_step, pixels_height)

func _update_mirror() -> void:
	if not enabled or not is_visible_in_tree():
		return
	var main := get_viewport().get_camera_3d()
	if main == null:
		return
	var xf := global_transform
	var n := xf.basis.z.normalized()          # mirror normal (front side)
	var up := xf.basis.y.normalized()
	var c := xf.origin                         # mirror centre
	var eye := main.global_position
	var d := (eye - c).dot(n)                  # eye distance in front of the mirror plane
	var corners := _corners()
	if auto_cull and (d < 0.01 or not _on_screen(main, corners)):
		_set_rendering(false)                  # behind the plane or off-screen: skip the whole pass
		return
	if d < 0.01:
		return
	_set_rendering(true)
	if auto_resolution:
		_apply_height(_screen_height(main, corners))
	var eye_ref := eye - 2.0 * d * n           # reflected eye position (behind the mirror)
	# Camera looks along +n (out of the mirror): -Z = n  =>  basis.z = -n.
	var bz := -n
	var bx := up.cross(bz).normalized()        # equals -mirror X
	cam.global_transform = Transform3D(Basis(bx, up, bz), eye_ref)
	# frame_pre_draw runs after the SceneTree flushed transform notifications, so without this the
	# RenderingServer camera would keep last frame's transform (visible swimming while moving).
	cam.force_update_transform()
	# Mirror centre expressed in mirror-camera space gives the off-axis offset; z == -d.
	var local := cam.global_transform.affine_inverse() * c
	cam.set_frustum(quad_size().y, Vector2(local.x, local.y), d, far)
```

Usage from the spike (main camera, first-person body, mirror):

```gdscript
const PlanarMirror := preload("res://a_mirror/planar_mirror.gd")

# main camera: never draws the first-person body
cam.cull_mask = 0xFFFFF & ~PlanarMirror.LAYER_PLAYER_BODY

# body meshes: visible to mirror cameras only
torso.layers = PlanarMirror.LAYER_PLAYER_BODY
# shadow-only proxy so the main view still gets the body's shadow
var proxy := MeshInstance3D.new()
proxy.mesh = torso.mesh
proxy.position = torso.position
proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
proxy.layers = PlanarMirror.LAYER_BODY_SHADOW_PROXY
body.add_child(proxy)

# mirror
var mirror := MeshInstance3D.new()
var q := QuadMesh.new()
q.size = Vector2(3.2, 1.8)
mirror.mesh = q
mirror.position = Vector3(0, 1.5, -2.985)      # 1.5 cm in front of the wall, facing +Z
mirror.set_script(PlanarMirror)
var menv: Environment = world_environment.environment.duplicate()
menv.tonemap_mode = Environment.TONE_MAPPER_LINEAR
menv.tonemap_exposure = 1.0
menv.tonemap_white = 1.0
menv.glow_enabled = false
menv.ssao_enabled = false
menv.ssil_enabled = false
menv.ssr_enabled = false
menv.volumetric_fog_enabled = false
menv.sdfgi_enabled = false
mirror.mirror_environment = menv
mirror.auto_resolution = true
mirror.pixels_height = 540
add_child(mirror)
```

### A.2 `mirror.gdshader`

```glsl
shader_type spatial;
// Planar mirror surface: shows the SubViewport rendered by planar_mirror.gd.
// The mirror camera looks out of the mirror from behind, so its +X is the quad's -X: flip U.
render_mode unshaded, cull_back, shadows_disabled;

uniform sampler2D mirror_tex : repeat_disable, filter_linear;
uniform vec3 tint : source_color = vec3(0.92, 0.92, 0.92);
uniform float exposure = 1.0;

void fragment() {
	vec2 uv = vec2(1.0 - UV.x, UV.y);
	ALBEDO = texture(mirror_tex, uv).rgb * tint * exposure;
}
```

### A.3 `chroma_pbr.gdshader`

```glsl
shader_type spatial;
// Department of Time - "chroma" PBR surface.
// Full PBR (albedo / normal / ORM, engine lighting + shadows + GI), but albedo and emission are
// desaturated unless the per-instance "chroma" level is raised: 0 = monochrome, 1 = authored colour,
// up to 1.5 = over-saturated. One material can be shared by any number of MeshInstance3D nodes;
// chroma is a per-instance uniform, so instances still merge into instanced draw calls.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

group_uniforms surface;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(-8.0, 8.0) = 1.0;
// ORM packing (glTF / ORMMaterial3D convention): R = ambient occlusion, G = roughness, B = metallic.
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness_mul : hint_range(0.0, 2.0) = 1.0;
uniform float metallic_mul : hint_range(0.0, 1.0) = 1.0;
uniform float ao_light_affect : hint_range(0.0, 1.0) = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D emission_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float emission_energy = 1.0;
uniform vec2 uv_scale = vec2(1.0);

group_uniforms chroma_flow;
uniform float flow_width = 0.18;          // metres: softness of the colour wipe front
uniform float flow_band_energy = 2.5;     // emissive band riding on the wipe front
uniform float flow_rim_energy = 1.8;      // fresnel rim while a transfer is active
uniform float flow_rim_power = 3.0;
uniform float flow_stripe_freq = 28.0;    // stripes travelling along the flow direction (1/m)
uniform float flow_stripe_speed = 9.0;

// ---- per-instance (GeometryInstance3D.set_instance_shader_parameter) ----
instance uniform float chroma : hint_range(0.0, 1.5) = 0.0;        // current saturation level
instance uniform float chroma_next : hint_range(0.0, 1.5) = 0.0;   // level behind the wipe front
// xyz = world-space travel direction of the wipe (normalised), w = plane offset of the front.
// The default keeps the front far away, so only "chroma" matters.
instance uniform vec4 flow_plane = vec4(0.0, 1.0, 0.0, -100000.0);
instance uniform vec4 flow_color : source_color = vec4(1.0, 0.6, 0.15, 1.0);
instance uniform float flow_amount : hint_range(0.0, 1.0) = 0.0;   // envelope of the emissive rim/band

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);   // Rec.709, applied in linear space

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 a = texture(albedo_tex, uv) * albedo_color;
	vec3 orm = texture(orm_tex, uv).rgb;

	// Signed distance to the wipe front; the side the front has passed uses chroma_next.
	float s = dot(world_pos, flow_plane.xyz) - flow_plane.w;
	float w = max(flow_width, 0.0001);
	float passed = 1.0 - smoothstep(-w, w, s);
	float c = mix(chroma, chroma_next, passed);

	float luma = dot(a.rgb, LUMA);
	ALBEDO = max(mix(vec3(luma), a.rgb, c), vec3(0.0));

	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	AO = orm.r;
	AO_LIGHT_AFFECT = ao_light_affect;
	ROUGHNESS = clamp(orm.g * roughness_mul, 0.0, 1.0);
	METALLIC = clamp(orm.b * metallic_mul, 0.0, 1.0);

	vec3 e = texture(emission_tex, uv).rgb * emission_color.rgb * emission_energy;
	e = max(mix(vec3(dot(e, LUMA)), e, c), vec3(0.0));

	// "Colour flow": emissive band on the front + fresnel rim with stripes moving along the flow.
	float band = exp(-(s * s) / (w * w));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), flow_rim_power);
	float stripes = 0.5 + 0.5 * sin(s * flow_stripe_freq - TIME * flow_stripe_speed);
	EMISSION = e + flow_color.rgb * flow_amount * (band * flow_band_energy + fres * flow_rim_energy * mix(0.35, 1.0, stripes));
}
```

Driving a transfer from GDScript (as used for the `b_flow_*.png` captures):

```gdscript
## p in [0,1]: sweeps the wipe front through the object's bounds along dir (world space, normalised).
func apply_flow(obj: MeshInstance3D, dir: Vector3, p: float, from: float, to: float, radius: float) -> void:
	var centre := obj.global_position.dot(dir)
	var front := lerpf(centre - radius - 0.2, centre + radius + 0.2, p)
	obj.set_instance_shader_parameter("chroma", from)
	obj.set_instance_shader_parameter("chroma_next", to)
	obj.set_instance_shader_parameter("flow_plane", Vector4(dir.x, dir.y, dir.z, front))
	obj.set_instance_shader_parameter("flow_color", Color(1.0, 0.62, 0.15))
	obj.set_instance_shader_parameter("flow_amount", sin(PI * p))
	if p >= 1.0:   # commit
		obj.set_instance_shader_parameter("chroma", to)
		obj.set_instance_shader_parameter("flow_plane", Vector4(0, 1, 0, -100000.0))
```

### A.4 Neutral-light variant (additions to A.3)

Declare the varying next to `world_pos`, write it in `fragment()` (`chroma_px = c;` right after `c` is computed) and append the functions below.

```glsl
varying float chroma_px;   // fragment() -> light()

// Real-time light colour is desaturated for monochrome pixels, so a coloured lamp only tints
// surfaces that carry chroma. Replaces the engine BRDF with Lambert + GGX (close, not identical).
float d_ggx(float ndh, float a) {
	float a2 = a * a;
	float d = ndh * ndh * (a2 - 1.0) + 1.0;
	return a2 / (PI * d * d);
}
float v_smith(float ndv, float ndl, float a) {
	float k = a * 0.5;
	return 0.25 / ((ndv * (1.0 - k) + k) * (ndl * (1.0 - k) + k));
}
void light() {
	vec3 lc = mix(vec3(dot(LIGHT_COLOR, LUMA)), LIGHT_COLOR, clamp(chroma_px, 0.0, 1.0));
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float ndv = max(dot(NORMAL, VIEW), 0.0001);
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, h), 0.0);
	float vdh = max(dot(VIEW, h), 0.0);
	float alpha = max(ROUGHNESS * ROUGHNESS, 0.002);
	vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
	vec3 f = f0 + (1.0 - f0) * pow(1.0 - vdh, 5.0);
	vec3 radiance = lc * ATTENUATION * ndl;        // LIGHT_COLOR already includes energy * PI
	DIFFUSE_LIGHT += radiance / PI;                 // engine multiplies by diffuse albedo * (1 - metallic)
	SPECULAR_LIGHT += radiance / PI * f * d_ggx(ndh, alpha) * v_smith(ndv, ndl, alpha) * SPECULAR_AMOUNT;
}
```

### A.5 `addons/auto_bake/plugin.cfg` and `plugin.gd`

```
[plugin]

name="AutoBake"
description="Bakes LightmapGI from the command line by pressing the editor's own Bake Lightmaps button."
author="spike"
version="0.1"
script="plugin.gd"
```

```gdscript
@tool
extends EditorPlugin
## CLI lightmap baking for Godot 4.8, where LightmapGI.bake() is not exposed to scripts.
## Usage (editor must run with English UI so the button text matches):
##   godot --editor --language en --path <project> -- --bake=res://a.tscn,res://b.tscn
## For every scene: open it, select its LightmapGI node, emit "pressed" on the editor's
## "Bake Lightmaps" toolbar button (the bake runs synchronously), save, then quit.

const BUTTON_TEXT := "Bake Lightmaps"

func _enter_tree() -> void:
	var scenes := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bake="):
			scenes = a.trim_prefix("--bake=").split(",", false)
	if scenes.is_empty():
		return
	_run.call_deferred(scenes)

func _find_button(n: Node) -> Button:
	if n is Button and (n as Button).text == BUTTON_TEXT:
		return n
	for c in n.get_children():
		var r := _find_button(c)
		if r != null:
			return r
	return null

func _visible_dialog_texts(n: Node, out: Array) -> void:
	if n is AcceptDialog and (n as AcceptDialog).visible:
		out.append((n as AcceptDialog).dialog_text)
	for c in n.get_children():
		_visible_dialog_texts(c, out)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

## Waits until the editor file system has been idle (no scan, no import) for 30 consecutive frames.
## process_frame also fires from inside the editor's import progress loop; baking from there makes the
## lightmapper's own reimport fail with "Attempted to call reimport_files() recursively".
func _idle(fs: EditorFileSystem) -> void:
	var calm := 0
	while calm < 30:
		await get_tree().process_frame
		calm = 0 if (fs.is_scanning() or fs.is_importing()) else calm + 1

func _run(scenes: PackedStringArray) -> void:
	var fs := EditorInterface.get_resource_filesystem()
	await _idle(fs)
	var failed := 0
	for path in scenes:
		EditorInterface.open_scene_from_path(path)
		await _frames(15)
		var root := EditorInterface.get_edited_scene_root()
		if root == null:
			printerr("AUTOBAKE cannot open ", path)
			failed += 1
			continue
		var found := root.find_children("*", "LightmapGI", true, false)
		if root is LightmapGI:
			found.push_front(root)
		if found.is_empty():
			printerr("AUTOBAKE no LightmapGI in ", path)
			failed += 1
			continue
		var lm: LightmapGI = found[0]
		var data_path := lm.light_data.resource_path if lm.light_data != null else ""
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(lm)
		EditorInterface.edit_node(lm)
		await _idle(fs)
		var btn := _find_button(EditorInterface.get_base_control())
		if btn == null:
			printerr("AUTOBAKE button '%s' not found (run the editor with --language en)" % BUTTON_TEXT)
			failed += 1
			continue
		print("AUTOBAKE start scene=%s data=%s button_disabled=%s tooltip=%s" % [path, data_path, btn.disabled, btn.tooltip_text])
		var before := FileAccess.get_modified_time(data_path) if data_path != "" else 0
		var t0 := Time.get_ticks_msec()
		btn.pressed.emit()                      # LightmapGIEditorPlugin::_bake() - blocks until finished
		var ms := Time.get_ticks_msec() - t0
		await _frames(5)
		var dialogs: Array = []
		_visible_dialog_texts(EditorInterface.get_base_control(), dialogs)
		var after := FileAccess.get_modified_time(data_path) if data_path != "" else 0
		var ok := dialogs.is_empty() and after > before
		print("AUTOBAKE %s scene=%s seconds=%.1f dialogs=%s" % ["OK" if ok else "FAILED", path, ms / 1000.0, dialogs])
		if not ok:
			failed += 1
		EditorInterface.save_scene()
		await _idle(fs)
	print("AUTOBAKE finished failed=", failed)
	get_tree().quit(1 if failed > 0 else 0)
```

Scene preparation used by the spike (excerpt of `c_lightmap/build_scene.gd`, run with `--headless --script`):

```gdscript
# primitive meshes: generate UV2 for the lightmap
mesh.add_uv2 = true
mesh.uv2_padding = 2.0
mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_STATIC

# lights
omni.light_bake_mode = Light3D.BAKE_DYNAMIC      # key light: real-time direct + baked bounce
# fill.light_bake_mode = Light3D.BAKE_STATIC     # fill light: fully baked

# LightmapGI is a sibling of the geometry (it bakes the children of its parent)
var lm := LightmapGI.new()
lm.quality = LightmapGI.BAKE_QUALITY_HIGH
lm.bounces = 3
lm.texel_scale = 4.0                 # x default 0.2 m texel size = 20 texels per metre
lm.directional = false
lm.interior = true
lm.use_denoiser = true
lm.environment_mode = LightmapGI.ENVIRONMENT_MODE_DISABLED
lm.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_SUBDIV_8
var data_path := scene_path.get_basename() + ".lmbake"
if not FileAccess.file_exists(data_path):
	ResourceSaver.save(LightmapGIData.new(), data_path)   # the bake then never needs a save dialog
lm.light_data = ResourceLoader.load(data_path)
root.add_child(lm)
lm.owner = root
```

### A.6 Measurement helper (`common/bench.gd`)

```gdscript
extends RefCounted
## Shared helpers for the spike: CLI args, timing, screenshots.

static func args() -> Dictionary:
	var d := {}
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var i := s.find("=")
		if i == -1:
			d[s] = "1"
		else:
			d[s.substr(0, i)] = s.substr(i + 1)
	return d

static func out_dir() -> String:
	var d: String = args().get("out", "")
	if d == "":
		d = ProjectSettings.globalize_path("res://").path_join("../out")
	DirAccess.make_dir_recursive_absolute(d)
	return d

## Measures wall-clock frame time plus the viewport's measured GPU/CPU render time.
static func measure(node: Node, seconds := 4.0, warmup := 1.5, extra_viewports: Array = []) -> Dictionary:
	var tree := node.get_tree()
	var vp := node.get_viewport()
	var rid := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for e in extra_viewports:
		RenderingServer.viewport_set_measure_render_time(e.get_viewport_rid(), true)
	var tw := Time.get_ticks_usec()
	while Time.get_ticks_usec() - tw < int(warmup * 1e6):
		await tree.process_frame
	var t0 := Time.get_ticks_usec()
	var frames := 0
	var gpu := 0.0
	var cpu := 0.0
	var egpu := 0.0
	var worst := 0.0
	var last := t0
	var draws := 0
	var prims := 0
	var deltas := PackedFloat32Array()
	while Time.get_ticks_usec() - t0 < int(seconds * 1e6):
		await tree.process_frame
		var now := Time.get_ticks_usec()
		worst = max(worst, (now - last) / 1000.0)
		deltas.append((now - last) / 1000.0)
		last = now
		frames += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		for e in extra_viewports:
			egpu += RenderingServer.viewport_get_measured_render_time_gpu(e.get_viewport_rid())
		draws = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var t1 := Time.get_ticks_usec()
	deltas.sort()
	var r := {
		"median_ms": snappedf(deltas[deltas.size() / 2], 0.01),
		"p95_ms": snappedf(deltas[int(deltas.size() * 0.95)], 0.01),
		"frame_ms": snappedf((t1 - t0) / 1000.0 / frames, 0.01),
		"fps": snappedf(frames * 1e6 / (t1 - t0), 0.1),
		"gpu_ms": snappedf(gpu / frames, 0.01),
		"cpu_ms": snappedf(cpu / frames, 0.01),
		"worst_ms": snappedf(worst, 0.1),
		"draws": draws,
		"prims": prims,
		"frames": frames,
	}
	if extra_viewports.size() > 0:
		r["extra_gpu_ms"] = snappedf(egpu / frames, 0.01)
	return r

static func shot(node: Node, name: String) -> String:
	await RenderingServer.frame_post_draw
	var img := node.get_viewport().get_texture().get_image()
	var p := out_dir().path_join(name + ".png")
	img.save_png(p)
	return p

static func report(tag: String, d: Dictionary) -> void:
	print("RESULT ", tag, " ", JSON.stringify(d))

static func wait_frames(node: Node, n: int) -> void:
	for i in n:
		await node.get_tree().process_frame
```

### A.7 Commands to reproduce

```
G=C:/Users/<user>/Desktop/department-of-time/.tools/godot/Godot_v4.8-stable_win64_console.exe
P=<scratch>/spike/proj

# A: mirror correctness, then cost
$G --path $P --windowed --resolution 1280x720 --disable-vsync res://a_mirror/main.tscn -- --mode=verify --menv=linear_cheap
$G --path $P --windowed --resolution 1280x720 --disable-vsync res://a_mirror/main.tscn -- --mode=bench --menv=linear_cheap [--matlas=0] [--autores=1] [--view=oblique|away]
# B: look, then batching
$G --path $P --windowed --resolution 1280x720 --disable-vsync res://b_chroma/main.tscn -- --mode=look
$G --path $P --windowed --resolution 1280x720 --disable-vsync res://b_chroma/main.tscn -- --mode=perf --variant=standard|shared_instance|unique_materials|shared_instance_neutral
# C: build scenes, bake, run
$G --headless --path $P --script res://c_lightmap/build_scene.gd
$G --headless --path $P --import
$G --editor --language en --path $P -- --bake=res://c_lightmap/room_static_high_x4.tscn,res://c_lightmap/room_dynamic_high_x4.tscn
$G --path $P --windowed --resolution 1280x720 --disable-vsync res://c_lightmap/bench.tscn -- --scene=room_dynamic_high_x4 --gi=lightmap|none|sdfgi|voxelgi [--halfgi=1] [--bicubic=0]
# D: feature groups
$G --path $P --windowed --resolution 1280x720 --disable-vsync res://d_shadows/main.tscn -- --group=shadow|lights|ssr|fog|post|aa|shadowlook|ssrlook|aalook
# E: presets
$G --path $P --windowed --resolution 1600x900 --disable-vsync res://e_combined/main.tscn -- --cfg=low|default|high [--msaa=0 --ssaa=1 --scale=0.8 --scale_mode=0]
```
