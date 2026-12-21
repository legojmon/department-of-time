# Rendering research: Godot 4.8 stack for Department of Time

Research date: 2026-12-21. Engine under test: `Godot v4.8.stable.official.6b1d9928d` (standard build, GDScript, Forward+).
Scope: research and throwaway experiments only. Nothing in `game/` was created; all test projects live in the scratch directory
`C:/Users/최재원/AppData/Local/Temp/claude/s/380161780023/scratchpad/rendering/` (project in `proj/`, logs next to it, screenshots in `out/`).

## How to read this report

Every claim carries one of three labels.

| Label | Meaning |
| --- | --- |
| **[V-local]** | Verified by running the 4.8 binary on the dev machine. The test script name is given. |
| **[V-doc]** | Verified in the official 4.8 documentation, class reference, or an official Godot page. A link is given. |
| **[UNVERIFIED]** | Not verified. Engineering judgment or recollection. Treat as a hypothesis. |

Test machine: Windows 11, AMD Ryzen 5 4500U, integrated AMD Radeon Graphics, Vulkan driver 1.2.133, 1920x1080 panel at 125 % scaling.
No discrete GPU was available, so every High-tier performance statement is **[UNVERIFIED]**; only its API names and semantics are verified.

The class reference used for API checks was dumped from the binary itself (`--doctool`, `--dump-extension-api-with-docs`), so API names below are the 4.8 names, not remembered ones.

---

## 0. Executive summary

1. **Global illumination: bake it.** Use `LightmapGI` (directional, with light probes) for all static geometry. SDFGI is unchanged legacy tech in 4.8, HDDAGI is still an open pull request, and VoxelGI treats static meshes that use a custom `ShaderMaterial` as pure black. SDFGI alone costs +7.4 ms per frame at 720p on the dev iGPU.
2. **Lightmaps can be baked from the command line, but not headless.** `LightmapGI.bake()` is not exposed to scripts. A 60-line editor plugin that calls the editor's internal `LightmapGIEditorPlugin._bake` works from the CLI with a windowed editor (tested). `--headless` fails with `BAKE_ERROR_CANT_CREATE_IMAGE`. The 32-core CPU server therefore cannot bake lightmaps unless it gets a GPU or a software Vulkan driver.
3. **Planar mirrors: no built-in node, but 4.8 finally has a custom-projection hook.** `RenderingServer.camera_set_xr_projections()` accepts an arbitrary `Projection` on an ordinary `SubViewport` camera. An oblique near-plane mirror built on it was measured correct to 0.7 px and clipped geometry behind the mirror. The classic `Camera3D.set_frustum()` method also works (0.7 px) and needs no experimental API.
4. **Monochrome plus selective color: one master spatial shader with a per-instance `chroma` uniform.** 20,000 instances with individual values rendered in a single draw call with no measurable overhead. A full-screen mask pass is not viable in 4.8: stencil cannot be read by compositor effects, and materials that write stencil are forced into the transparent pass.
5. **Two hard limits to design around.** (a) Only about 4,095 instances may use a shader that declares instance uniforms unless `rendering/limits/global_shader_variables/buffer_size` is raised (the exact rule is in 5.1). (b) The lightmap baker ignores per-instance uniform values, so bounce light from registered objects is always baked neutral gray. For this art direction (b) is a feature. The bake as a whole is neutral only if environment lighting is also switched off with `LightmapGI.environment_mode = ENVIRONMENT_MODE_DISABLED`; `interior = true` does not do that (section 2.2).
   Corrected by verifier: the instance limit is 4,096 minus the blocks taken by global uniforms, and "always neutral gray" held only because the test scene had a gray environment.
6. **Direct3D 12 crashes on the dev iGPU.** New 4.6+ projects default to `d3d12` on Windows. The project must pin `rendering/rendering_device/driver.windows="vulkan"`.
7. **Temporal anti-aliasing is expensive on the iGPU.** TAA costs +2.9 ms, FSR 2.2 at native costs +7.5 ms, and FSR 2.2 at 0.67 scale is slower than native rendering without it. Low tier uses FSR 1.0 plus FXAA or SMAA. There is no DLSS, XeSS or FSR 3 in 4.8.
8. **Area lights and PCSS are High-tier only when real-time.** One `AreaLight3D` costs +7.1 ms unshadowed on the iGPU. Bake them instead: a light with `BAKE_STATIC` and `shadow_enabled = false` still produces baked shadows with penumbra from `light_size`.
9. **Low-tier budget is reachable.** A Low candidate (FSR 1.0 at 0.5 scale, FXAA, SSAO, glow, one half-resolution mirror) ran at 15.1 ms at 1080p in a 300-object untextured test room. Real content will be heavier; treat this as a best case, not a forecast.

---

## 1. Measurements

All numbers come from `proj/t7_bench.gd`, `t8_lightmap_runtime.gd`, `t5_post.gd`, `t2_instance_uniforms.gd`. V-Sync off, each configuration measured after frame time stabilised (two consecutive 40-frame windows within 4 %). Repeat runs of the same configuration agreed within about 2 %.

Load sensitivity: the tables come from runs on an otherwise idle machine. In two later runs made while other processes were busy, total frame time rose by about 5 ms across the board while the measured GPU time of the main viewport stayed the same (6.1 ms at baseline). Compare deltas, not absolute values.

Test room: 12 x 4 x 16 m box, 6 pillars, 14 ceiling pipes, 240 props (boxes, spheres, cylinders), 4 shadowed `SpotLight3D`, 2 shadowed `OmniLight3D`, 6 unshadowed `OmniLight3D`, untextured PBR materials using the chroma shader. This is far lighter than a shipped level: no albedo, normal or ORM textures, few draw calls.

### 1.1 Feature cost at 1280x720, Vulkan, dev iGPU **[V-local]**

Baseline (no AA, no post effects, six shadowed lights, static scene): **8.62 ms**.

| Change from baseline | Frame time (ms) | Delta (ms) |
| --- | ---: | ---: |
| MSAA 2x | 9.44 | +0.8 |
| MSAA 4x | 10.07 | +1.5 |
| FXAA | 9.13 | +0.5 |
| SMAA | 9.65 | +1.0 |
| TAA | 11.52 | +2.9 |
| FSR 2.2, scale 1.0 (native AA) | 16.16 | +7.5 |
| FSR 2.2, scale 0.67 | 11.08 | +2.5 |
| FSR 1.0, scale 0.67 | 6.79 | -1.8 |
| Bilinear, scale 0.67 | 5.60 | -3.0 |
| Bilinear, scale 0.5 | 4.54 | -4.1 |
| SSAO (Medium, half size) | 10.19 | +1.6 |
| SSIL (Medium, half size) | 13.51 | +4.9 |
| SSR, half size | 12.47 | +3.9 |
| SSR, full size | 14.96 | +6.3 |
| Glow | 9.97 | +1.4 |
| Volumetric fog (64x64x64 froxels) | 10.73 | +2.1 |
| SDFGI | 15.98 | +7.4 |
| Debanding | 8.61 | 0.0 |
| PCSS on 6 lights (`light_size` 0.15), filter Soft Low | 12.51 | +3.9 |
| PCSS on 6 lights, filter Soft High | 25.67 | +17.1 |
| Shadow filter Hard | 7.95 | -0.7 |
| No shadows at all | 7.40 | -1.2 |
| One `AreaLight3D`, shadowed | 18.03 | +9.4 |
| One `AreaLight3D`, unshadowed | 15.69 | +7.1 |
| One `ReflectionProbe`, update Once, box projection | n/a | +1.3 |
| One `ReflectionProbe`, update Always | n/a | +5.8 |
| Mirror, frustum method, 1200x720 target | 14.91 | +6.3 |
| Mirror, frustum method, 600x360 target | 10.70 | +2.1 |
| Mirror, oblique method, 1280x720 target | 12.05 | +3.4 |
| Mirror, oblique method, 640x360 target | 9.92 | +1.3 |
| All 240 props moving (shadow maps redrawn every frame, 669 draw calls) | 10.61 | +2.0 |
| SSAO + SSIL + SSR + glow | 19.22 | +10.6 |
| `CompositorEffect` compute pass (grain and vignette) | n/a | +0.65 |
| Canvas `blend_mul` grain overlay (no screen read) | n/a | +0.3 |
| Canvas overlay that reads the screen texture | n/a | +0.65 |
| `Environment` adjustments (brightness, contrast, saturation) | n/a | +0.1 |

Rows marked n/a were measured in a second scene variant (`t5_post.gd`, baseline 9.12 ms); only the delta is comparable.

### 1.2 Candidate stacks on the dev iGPU **[V-local]**

| Stack | 1280x720 | 1920x1080 |
| --- | ---: | ---: |
| Native, nothing enabled | 8.62 ms | 17.47 ms |
| FSR 1.0 at 0.67 + SSAO + glow + oblique mirror at half size | 9.39 ms | 18.44 ms |
| Same, with all 240 props moving (1,821 draw calls) | 12.52 ms | 21.64 ms |
| Bilinear 0.67 + SMAA + SSAO + glow + mirror at half size | 9.06 ms | 17.64 ms |
| FSR 1.0 at 0.5 + FXAA + SSAO + glow + mirror at half size | 7.87 ms | **15.13 ms** |
| FSR 1.0 at 0.77 + SMAA + SSAO + glow | 10.02 ms | 20.30 ms |
| SSAO + SSIL + SSR + glow, native | 19.22 ms | 41.34 ms |
| "High" stack: TAA + SSAO + SSIL + SSR full + glow + volumetric fog + PCSS + mirror at full size | 35.21 ms | not run |

The coordinator's earlier figure of about 19 ms for SSAO + SSIL + SSR + glow at 720p reproduces here (19.22 ms).

### 1.3 Baked versus real-time lighting at 720p **[V-local]**

Scene `bake_test.tscn`: the same room, six lights, 60 dynamic props, one directional lightmap of 1024x1024 with two atlas slices (20 texels per metre).

| Configuration | Frame time |
| --- | ---: |
| A. Baked. Six lights in `BAKE_STATIC`, their real-time PCSS shadows still on for dynamic props | 9.18 ms |
| A2. Same, bicubic lightmap filter off | 8.72 ms |
| A3. Same as A, real-time shadows of the static lights off | 8.13 ms |
| A4. Same as A, static lights hidden (props lit by probes only) | 6.43 ms |
| B. A with 60 props moving | 11.11 ms |
| C. No lightmap, six real-time lights with PCSS | 12.90 ms |
| C2. No lightmap, six real-time lights, no PCSS | 8.52 ms |
| D. C2 with 60 props moving | 10.44 ms |

Reading: baking is not mainly a frame-rate win over plain hard-edged real-time lights. It buys multi-bounce GI and area-light-quality penumbrae for free (compare A with C), and it scales with light count (A4).

### 1.4 Other measured facts **[V-local]**

| Fact | Result | Test |
| --- | --- | --- |
| Draw calls for 240 props with different per-instance `chroma` | 21 for the whole frame; automatic instancing is not broken by instance uniforms | `t7_bench.gd` |
| 20,000 instances, each with its own `chroma` | 1 draw call, 5.81 ms versus 5.75 ms without instance values | `t2_instance_uniforms.gd` |
| Updating 1,000 instance uniforms per frame from GDScript | 0.9 ms of script time | `t2_instance_uniforms.gd` |
| Instances allowed with default settings | 4,095 in the test project, which declares one global uniform (4,096 with none; corrected by verifier, see 5.1), then `Too many instances using shader instance variables` | `t2_instance_uniforms.gd` |
| Mirror SubViewport and shadows | Each viewport has its own positional shadow atlas. With moving casters, one mirror raised draw calls from 669 to 1,821 | `t7_bench.gd` |
| First run of a new scene | About 17.5 ms for the first 3 to 4 seconds, then 8.5 ms, with no visible hitch. Gone on later runs. Consistent with ubershader fallback while specialised pipelines compile in the background | `t8b.gd` |
| Direct3D 12 on the dev iGPU | `Create(Graphics)PipelineState failed with error 0x887a0005`, nothing rendered, process died | `t7_bench.gd --rendering-driver d3d12` |
| Lightmap bake, Medium, 256x256 x 2 slices, directional | 6.6 s and 13.7 s (two runs) | `addons/dot_bake` |
| Lightmap bake, High, 1024x1024 x 2 slices, directional | 66.8 s with default `bake_performance` settings. A second attempt with identical settings died with Vulkan device lost | `addons/dot_bake` |
| Same bake with `max_rays_per_pass=1`, `region_size=128`, `max_rays_per_probe_pass=16` | 93.1 s, completed | `addons/dot_bake` |
| Size of that bake | 5.2 MB EXR source, imported as `BPTC_RGBFU` (BC6H), 1024x1024 x 8 layers, about 8 MB of VRAM before mipmaps | plugin log |

---

## 2. Global illumination

### 2.1 What exists in 4.8

| Technique | Status in 4.8 | Verdict for this project |
| --- | --- | --- |
| `LightmapGI` | GPU path tracer (`LightmapperRD`), JNLM or OIDN denoiser, directional (SH) lightmaps, light probes for dynamic objects, bicubic sampling, supersampling, shadowmask for directional lights. 4.8 adds approximate specular from directional lightmaps (`LightmapGI.specular_intensity`). **[V-doc]** [tutorial](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_lightmap_gi.html), [4.8 release page](https://godotengine.org/releases/4.8/) | **Use for all static geometry.** |
| SDFGI | Present and unchanged: `Environment.sdfgi_*`. Forward+ only. Dynamic meshes do not contribute. **[V-local]** class dump, **[V-doc]** [SDFGI](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_sdfgi.html) | Do not use. +7.4 ms on the iGPU, designed for large open worlds, noisier and leakier than a bake. |
| HDDAGI (SDFGI successor) | **Not in 4.8.** `Environment` has no `hddagi_*` members **[V-local]**. The work is pull request [#119869 "Upgrade SDFGI to HDDAGI"](https://github.com/godotengine/godot/pull/119869), open, milestone 4.x, last activity 2026-12-17, with unresolved Intel device-lost and DX12 issues **[V-doc]**. | Ignore until it ships. |
| `VoxelGI` | Present. Forward+ only. **Static meshes with a `ShaderMaterial` are treated as pure black light blockers** by the VoxelGI baker **[V-doc]** [VoxelGI](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_voxel_gi.html). | Incompatible with the master-shader approach in section 9. Do not use. |
| SSIL | Screen-space indirect light, Forward+ only. +4.9 ms on the iGPU. | High tier only. It is the one cheap way to make a colored registered object tint nearby gray surfaces in real time. |
| `ReflectionProbe` | Octahedral maps since 4.6. Supplies specular reflections and optionally ambient light. **[V-doc]** [reflection probes](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/reflection_probes.html), [4.6 release page](https://godotengine.org/releases/4.6/) | One per room, required (see 2.6). |

The official comparison ranks run-time cost, fastest first: ReflectionProbe, LightmapGI, VoxelGI, SSIL, SDFGI, and calls LightmapGI "suited for integrated graphics" **[V-doc]** [GI introduction](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/introduction_to_global_illumination.html).

### 2.2 LightmapGI properties that matter

Exact property names from the 4.8 class dump **[V-local]**, descriptions from the class reference **[V-doc]** [LightmapGI](https://docs.godotengine.org/en/4.8/classes/class_lightmapgi.html).

| Property | Default | Recommended | Note |
| --- | --- | --- | --- |
| `quality` | `BAKE_QUALITY_MEDIUM` (1) | Medium while iterating, High (2) or Ultra (3) for release | Ray counts per preset are project settings: 32 / 128 / 512 / 2048 (`rendering/lightmapping/bake_quality/*_quality_ray_count`). |
| `bounces` | 3 | 3 to 4 | |
| `directional` | `false` | **`true`** | Stores spherical harmonics, so normal maps react to baked light. Four texture layers per atlas slice instead of one. |
| `specular_intensity` | 0.0 | 0.5 to 1.0 | New in 4.8. Approximate specular lobe from the lightmap; one direction per texel, so highlights can warp. Only with `directional`. |
| `interior` | `false` | `true` | Documented as "ignore environment lighting when baking". In 4.8.0 it had no effect on the baked textures (see the correction below the table). Harmless, but do not rely on it. |
| `environment_mode` | `ENVIRONMENT_MODE_SCENE` (1) | **`ENVIRONMENT_MODE_DISABLED` (0)** | The setting that actually keeps sky and environment light out of the bake. Required on every `LightmapGI` node in this project. |
| `texel_scale` | 1.0 | 1.0, set density at import | Multiplies all texel densities. 2.0 quadruples texel count. |
| `supersampling`, `supersampling_factor` | `false`, 2.0 | `true`, 2.0 for release bakes on a real GPU | Bakes at higher resolution and downsamples. More memory and time. |
| `use_denoiser`, `denoiser_strength`, `denoiser_range` | `true`, 0.1, 10 | Defaults | Strength and range apply to JNLM only. |
| `max_texture_size` | 16384 | 4096 | Smaller atlas slices are safer on weak bake GPUs. The engine splits into more slices. |
| `generate_probes_subdiv` | `GENERATE_PROBES_SUBDIV_8` (2) | 8, plus manual `LightmapProbe` nodes where registered objects live | |
| `use_texture_for_bounces` | `true` | `true` | |
| `shadowmask_mode` | `SHADOWMASK_MODE_NONE` | None | Only affects the first `DirectionalLight3D`. No sun underground. |
| `camera_attributes` | none | set only if physical light units are used | |

Corrected by verifier: the original row said `interior = true` makes the bake ignore sky lighting. That is what the class reference and the tutorial say, but the 4.8.0 binary did not behave that way **[V-local]** (`rendering-verify/proj/gen_env.gd`, `env_stats.log`). Six bakes of a closed gray room lit by one white emissive panel:

| `interior` | `environment_mode` | `WorldEnvironment` in the scene | Lightmap mean RGB | Result |
| --- | --- | --- | --- | --- |
| `true` | Scene (default) | none | 0.107, 0.117, 0.136 | Blue-tinted environment light on 61.8 % of lit texels, apparently the editor's preview sky |
| `false` | Scene (default) | none | 0.107, 0.117, 0.136 | Byte-identical to the row above |
| `true` | Scene (default) | red background, ambient from background | 0.604, 0.042, 0.042 | Red-dominant on 65.4 % of lit texels |
| `false` | Scene (default) | same red environment | 0.604, 0.042, 0.042 | Byte-identical to the row above |
| `true` | Disabled | none | 0.109, 0.109, 0.109 | Neutral; only the room interior is lit |
| `true` | Scene (default) | black background, ambient disabled | 0.109, 0.109, 0.109 | Byte-identical to the Disabled row |

So `interior` changed nothing, and a scene without a `WorldEnvironment` did not "act like Disabled" as the class reference states. The bakes went through the CLI plugin of section 2.4; the editor's Bake button was not tried. Whether this is an engine bug or a documentation error is **[UNVERIFIED]**. Set `environment_mode = LightmapGI.ENVIRONMENT_MODE_DISABLED` on every `LightmapGI` node.

Global switches: `rendering/lightmapping/lightmap_gi/use_bicubic_filter` (default `true`, runtime `RenderingServer.lightmaps_set_bicubic_filter(bool)`), `rendering/lightmapping/probe_capture/update_speed` (default 15), `rendering/lightmapping/denoising/denoiser` (0 = JNLM, 1 = OIDN). Bicubic sampling cost 0.46 ms at 720p on the iGPU **[V-local]**.

A maximum of 8 `LightmapGI` nodes are rendered at once; more causes flicker **[V-doc]** (tutorial, "Reducing LightmapGI artifacts"). Plan one `LightmapGI` per room or per level chunk.

### 2.3 Lightmap UV2

- **Imported scenes (glTF, .blend):** set the import option `meshes/light_baking` to Static Lightmaps and choose `meshes/lightmap_texel_size` (default 0.2 m per texel). UV2 is unwrapped at import. Commit the generated `*.unwrap_cache` files **[V-doc]** [tutorial](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_lightmap_gi.html), [ResourceImporterScene](https://docs.godotengine.org/en/4.8/classes/class_resourceimporterscene.html).
- **Primitive meshes:** `PrimitiveMesh.add_uv2 = true`; density from `rendering/lightmapping/primitive_meshes/texel_size`. The bake test used this path and it works **[V-local]** (`gen_bake_scene.gd`).
- **Per-instance density:** `GeometryInstance3D.gi_lightmap_texel_scale` (float, default 1.0) **[V-local]** class dump.
- **Suggested densities [UNVERIFIED as a quality judgment]:** 0.05 m per texel (20 texels per metre) in rooms the player inspects closely, 0.1 in corridors, 0.2 for ceilings above pipe runs. The 20 texels per metre test room produced crisp pillar shadows with visible penumbra (`out/lm_0.png`).

### 2.4 Bake workflow, and what "bake from CLI" really means

Facts:

- `LightmapGI.bake()` is **not exposed to scripts**, not even in editor builds. The class dump shows only property accessors **[V-local]**. Proposal [godot-proposals #8656](https://github.com/godotengine/godot-proposals/issues/8656) is still open **[V-doc]**.
- Baking needs a `RenderingDevice` (Vulkan, D3D12 or Metal) **[V-doc]** (class description, GI introduction).
- **A windowed editor can be driven from the command line.** The editor plugin below opens a scene, selects each `LightmapGI`, calls the editor's own bake command, saves, and quits. Run on the dev machine it produced `bake_test.lmbake` and `bake_test.exr` and exited with code 0 **[V-local]**.
- **`--headless` does not work.** The same plugin under `--headless -e` fails at "preparing geometry" with `Condition "images.is_empty()" is true. Returning: BAKE_ERROR_CANT_CREATE_IMAGE` (`scene/3d/lightmap_gi.cpp:1131`) **[V-local]** (`bake_headless.log`). The likely cause is that the dummy renderer cannot rasterise the albedo and emission maps the lightmapper needs **[UNVERIFIED]**.
- The bake pumps the editor main loop while it runs. A plugin that calls `_bake` from `_process` is re-entered every frame; without a busy flag it starts hundreds of nested bakes and crashes. `EditorInterface.save_scene()` re-enters the same way **[V-local]**.
- The `LightmapGI` node needs a `light_data` resource that already has a file path, otherwise the editor opens a save dialog. Creating an empty `LightmapGIData`, saving it as `.lmbake`, calling `take_over_path()` and assigning it avoids the dialog **[V-local]** (`gen_bake_scene.gd`).
- Relying on `LightmapGIEditorPlugin._bake` is relying on an editor internal. It can break in any minor version **[V-doc]** (the same hack is described in proposal #8656).

Command:

```text
Godot_v4.8-stable_win64_console.exe -e --path <project> -- --bake-scene=res://levels/room_01.tscn
```

Plugin (`addons/dot_bake/plugin.gd`, verified as written):

```gdscript
@tool
extends EditorPlugin
## godot -e --path <project> -- --bake-scene=res://scene.tscn
var target := ""
var state := 0
var frames := 0
var lms: Array[LightmapGI] = []
var cur := 0

func _enter_tree() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bake-scene="):
			target = a.trim_prefix("--bake-scene=")
	set_process(target != "")

func _collect(n: Node) -> void:
	if n is LightmapGI:
		lms.append(n)
	for c in n.get_children():
		_collect(c)

func _process(_dt: float) -> void:
	frames += 1
	match state:
		0:
			if frames > 30 and not EditorInterface.get_resource_filesystem().is_scanning():
				EditorInterface.open_scene_from_path(target)
				state = 1; frames = 0
		1:
			if frames > 20:
				_collect(EditorInterface.get_edited_scene_root())
				state = 2; frames = 0
		2:
			if cur >= lms.size():
				state = 4; frames = 0
				return
			EditorInterface.edit_node(lms[cur])   # the bake plugin acts on the selected node
			state = 3; frames = 0
		3:
			if frames > 5:
				var found := EditorInterface.get_base_control().get_parent().find_children(
						"", "LightmapGIEditorPlugin", true, false)
				state = 99                          # busy: the bake re-enters _process
				found[0].call("_bake")
				cur += 1
				state = 2; frames = 0
		4:
			if frames > 5:
				state = 99                          # save_scene() re-enters too
				EditorInterface.save_scene()
				state = 5; frames = 0
		5:
			if frames > 20:
				get_tree().quit(0)
```

Bake stability on a weak GPU. The first High-quality 1024x1024 bake attempt ended with Vulkan device lost; an identical second attempt completed in 66.8 s **[V-local]**. The class reference warns that too-high values of the settings below "can cause crashes due to the GPU being unresponsive for long periods of time, and the graphics driver being reset by the OS" **[V-doc]** [ProjectSettings](https://docs.godotengine.org/en/4.8/classes/class_projectsettings.html). With reduced values the bake completed in 93.1 s **[V-local]**; one success does not prove the crash is gone **[UNVERIFIED]**.

```ini
[rendering]
; defaults: 4, 512, 64
lightmapping/bake_performance/max_rays_per_pass=1
lightmapping/bake_performance/region_size=128
lightmapping/bake_performance/max_rays_per_probe_pass=16
```

Note that the editor rewrites `project.godot` when it saves and drops keys equal to their defaults, including a section that holds nothing else. During this research it removed a `[rendering]` section that contained only `renderer/rendering_method="forward_plus"`, and two later scripted edits that expected that section silently did nothing **[V-local]**. Verify settings at run time with `ProjectSettings.get_setting()`.

Denoiser. JNLM is built in and runs as a compute shader. OIDN is an external executable: download it, set the editor setting `filesystem/tools/oidn/oidn_denoise_path`, and set `rendering/lightmapping/denoising/denoiser` to OIDN. OIDN uses HIP, CUDA or SYCL when available and falls back to multithreaded CPU **[V-doc]** (tutorial, "Denoising"). OIDN was not tested here **[UNVERIFIED]** for quality on this content.

Where the 32-core server fits. It cannot bake lightmaps without a Vulkan device **[V-local]**. A software Vulkan driver (Mesa lavapipe) under a virtual display might work and would be slow; a Godot maintainer estimated "10+ minutes to bake a small lightmap" for that route **[V-doc]** [forum thread](https://forum.godotengine.org/t/is-it-possible-to-bake-lightmapgi-node-using-headless-godot-editor/129607), untested here **[UNVERIFIED]**. Use the server for `--headless --import` (texture compression, LOD generation, UV2 unwrap), Blender work, and OIDN on CPU. Bake lightmaps on a machine with a GPU; the dev iGPU managed a 200 square metre room at 20 texels per metre in 67 to 93 s at High quality.

### 2.5 Light bake modes: the hybrid this game needs

Rules from the documentation **[V-doc]** [tutorial, "Setting up lights"](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_lightmap_gi.html):

- `Light3D.BAKE_DYNAMIC` (default): only indirect light is baked. Direct light and shadows stay real-time for everything.
- `Light3D.BAKE_STATIC`: direct and indirect are baked. The light no longer affects baked surfaces, still lights dynamic objects in real time, and **dynamic objects cast no real-time shadow onto baked surfaces**.
- `Light3D.BAKE_DISABLED`: ignored by the baker.
- Hiding a light does not remove it from the bake; only `BAKE_DISABLED` does.
- Light probes store indirect light only, even for static lights.

Confirmed locally:

- With the static lights hidden, dynamic props went almost black: probes carry indirect light only **[V-local]** (`out/lm_3.png`, probe L0 mean 0.013).
- Dynamic props cast no shadows on baked surfaces under `BAKE_STATIC` lights **[V-local]** (`out/lm_0.png`).
- **A `BAKE_STATIC` light with `shadow_enabled = false` still bakes shadows.** Under a hidden blocker the baked floor read 0.0 against 0.50 beside it **[V-local]** (`gen_shadow_test.gd`, `check_shadow_test.gd`).
- `light_size` on a static light gives baked penumbra at no run-time cost **[V-doc]** and visibly did **[V-local]**.

Resulting light classes for level design:

| Class | Settings | Run-time cost | Use |
| --- | --- | --- | --- |
| Fill light | `light_bake_mode = BAKE_STATIC`, `shadow_enabled = false`, `light_size` 0.1 to 0.5 | Unshadowed clustered light on dynamic objects only | Most fixtures: fluorescent tubes, wall washers, corridor lights. |
| Key light | `light_bake_mode = BAKE_DYNAMIC`, `shadow_enabled = true`, `light_size` 0 (Low) or 0.05 to 0.15 (High) | Full real-time light plus a shadow map | One or two per room, placed where registered objects sit, so props cast real shadows and the puzzle state reads clearly. |
| Effect light | `light_bake_mode = BAKE_DISABLED` | Full real-time | T-01 beam glow, alarms, flicker. |
| Emissive panel | Emissive material on a static mesh | None | Baked as an area source. The baker reads emission from the shader. |

Budget rule: at most 2 shadow-casting real-time lights visible at once on Low, 4 on High. Each extra viewport (mirror) redraws their shadow maps into its own atlas.

### 2.6 Things a bake does not give you

- **Metals and wet floors go dead without reflections.** In the first bake the metal pipes rendered nearly black, because baked surfaces lose direct specular from static lights (`out/lightmap_stage0.png`) **[V-local]**. `specular_intensity` helps a little. Every room needs a `ReflectionProbe`.
- **Colored bounce from registered objects is never baked.** Dynamic objects do not contribute to lightmaps, and the baker evaluates the master shader with instance uniforms at their defaults: a red wall with per-instance `chroma = 1.0` produced a lightmap whose mean was exactly (0.03037, 0.03037, 0.03037) with zero red-dominant texels **[V-local]** (`exr_stats.gd`). Bounce light from registered objects is therefore always neutral, which is what the art direction wants. If a static colored object must bleed color, give it a material-level (non-instance) `chroma` uniform: a wall with material-level `chroma = 1.0` baked byte-identically to the same wall with a red `StandardMaterial3D`, and a wall with per-instance `chroma = 1.0` baked byte-identically to `chroma = 0` **[V-local]** (`rendering-verify/vb_stats.log`).
  Corrected by verifier: "Baked light is therefore guaranteed neutral" was too strong. Environment light can still tint a bake unless `environment_mode` is Disabled (section 2.2).

---

## 3. Reflections

### 3.1 ReflectionProbe

Properties in 4.8 **[V-local]** class dump: `size`, `origin_offset`, `box_projection`, `interior`, `enable_shadows`, `update_mode` (`UPDATE_ONCE` = 0, `UPDATE_ALWAYS` = 1), `intensity`, `blend_distance`, `max_distance`, `cull_mask`, `reflection_mask`, `mesh_lod_threshold`, `ambient_mode` (`AMBIENT_DISABLED`, `AMBIENT_ENVIRONMENT`, `AMBIENT_COLOR`).

- Box projection is parallax correction and suits box-shaped rooms; up to 4 probes blend; default atlas holds 64 probes of 256 px (`rendering/reflections/reflection_atlas/reflection_count`, `reflection_size`) **[V-doc]** [reflection probes](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/reflection_probes.html).
- Baked lightmaps appear inside probe captures; fully baked light shadows are captured regardless of `enable_shadows` **[V-doc]** (same page).
- Cost: +1.3 ms with `UPDATE_ONCE`, +5.8 ms with `UPDATE_ALWAYS` **[V-local]**.

Recommendation: one probe per room, `update_mode = UPDATE_ONCE`, `box_projection = true`, `interior = true`, `ambient_mode = AMBIENT_DISABLED` (lightmap and probes already supply ambient), `enable_shadows = true`. Put registered objects on their own render layer and clear that bit in `ReflectionProbe.cull_mask`; otherwise the probe freezes whatever color they had when it was captured **[UNVERIFIED]** (standard behaviour, not tested here). Never use `UPDATE_ALWAYS`.

### 3.2 Screen-space reflections

- Forward+ only. Reflects opaque on-screen geometry only; transparent materials and anything using `hint_screen_texture` are not reflected **[V-doc]** [environment](https://docs.godotengine.org/en/4.8/tutorials/3d/environment_and_post_processing.html).
- Overhauled in 4.6 with better roughness handling and a half-resolution mode **[V-doc]** [4.6 release page](https://godotengine.org/releases/4.6/).
- 4.8 controls: `Environment.ssr_enabled`, `ssr_max_steps` (64), `ssr_fade_in` (0.15), `ssr_fade_out` (2.0), `ssr_depth_tolerance` (0.5); project setting `rendering/environment/screen_space_reflection/half_size` (default `true`); runtime `RenderingServer.environment_set_ssr_half_size(bool)` and `environment_set_ssr_roughness_quality(ENV_SSR_ROUGHNESS_QUALITY_*)` **[V-local]** class dump.
- Cost on the iGPU: +3.9 ms half size, +6.3 ms full size **[V-local]**.
- SSR blends with reflection probes, which serve as the off-screen fallback **[V-doc]**. Colored props do show up, in color, in the wet-floor SSR (`out/post_7.png`) **[V-local]**. That is the look we want: color leaks into the gray world through reflection.

### 3.3 Planar mirrors

**There is no built-in planar reflection node or material feature in 4.8.** The class list contains nothing of the kind **[V-local]**. Real mirrors must be rendered to a texture.

What 4.8 offers for the camera **[V-local]** class dump:

- `Camera3D.projection` has only `PROJECTION_PERSPECTIVE`, `PROJECTION_ORTHOGONAL`, `PROJECTION_FRUSTUM`. `Camera3D.set_frustum(size, offset, z_near, z_far)` and `frustum_offset` give an off-axis frustum. There is still no custom-matrix property on `Camera3D`.
- **New in 4.8:** `RenderingServer.camera_set_xr_projections(camera: RID, projections: Array[Projection], offsets: Array[Transform3D] = [])`. Documented as "Sets camera to use any set of projections. You can specify one projection for each view set on the viewport." It belongs to the experimental "multi-layer projection camera" feature, which the release page says can enable portals and mirrors and notes that "not all effects are supported yet" **[V-doc]** [4.8 release page](https://godotengine.org/releases/4.8/).
- `Compositor` and `CompositorEffect` do not change the projection; they are post-pass hooks only.

Two working implementations were built and checked with a marker test: a green sphere's mirror image must land where the main camera sees the reflected point, and a magenta box placed behind the mirror plane must not appear (`t3b_mirror_verify.gd`).

| Method | Marker error | Leak of behind-mirror geometry | Cost at 720p |
| --- | ---: | ---: | ---: |
| A. Frustum camera, near plane on the mirror | 0.71 px | 0 px | +6.3 ms (1200x720), +2.1 ms (600x360) |
| B. Reflected main camera + oblique near plane via `camera_set_xr_projections` | 0.68 px | 0 px | +3.4 ms (1280x720), +1.3 ms (640x360) |
| B without the oblique matrix | reflection hidden by the leak | 5,075 px | not measured |

All **[V-local]**. The two methods differ in 449 of 921,600 pixels by more than 24/255.

**Method A, frustum.** Place the virtual camera at the reflected eye position, facing the mirror head-on, and use `set_frustum()` so the near plane is exactly the mirror rectangle. The texture maps one-to-one onto the mirror quad (flip U). Stable API only. Weaknesses: texture density is tied to the mirror, not the screen, so it shimmers when the mirror is small on screen and blurs when the player is close; the frustum becomes extremely wide at grazing angles.

**Method B, oblique screen-space.** Reflect the main camera across the mirror plane, keep the main projection, replace its near plane with the mirror plane (Lengyel's oblique clipping), render at screen resolution, and sample with `SCREEN_UV`. Pixel density matches the screen, any mirror shape works because the mirror mesh itself limits the pixels, and it measured cheaper. Weakness: depends on an API introduced for XR in 4.8 and labelled experimental; screen-space effects were not tested inside the mirror view **[UNVERIFIED]**.

Recommendation: ship B, keep A behind the same node interface as the fallback, and re-run the marker test on every engine upgrade.

Method B, verified code:

```gdscript
extends MeshInstance3D
## Planar mirror: reflected camera + oblique near plane (Godot 4.8).
const MIRROR_LAYER := 1 << 9          # render layer 10: mirror surfaces
@export var size := Vector2(3.0, 2.0)
@export var res_scale := 1.0          # 1.0 High, 0.5 Low
var vp: SubViewport
var cam: Camera3D
var main_cam: Camera3D
var mirror_env: Environment           # main Environment minus SSAO/SSIL/SSR/glow/fog, tonemap LINEAR

func _ready() -> void:
	var q := QuadMesh.new()
	q.size = size
	mesh = q                           # the quad faces +Z
	layers = MIRROR_LAYER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp = SubViewport.new()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.use_hdr_2d = true               # keep linear HDR, see 3.4
	add_child(vp)
	cam = Camera3D.new()
	cam.cull_mask = 0xFFFFF & ~MIRROR_LAYER
	cam.environment = mirror_env
	vp.add_child(cam)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/mirror_screen.gdshader")
	sm.set_shader_parameter("mirror_tex", vp.get_texture())
	material_override = sm

static func sgn(v: float) -> float:
	return 1.0 if v > 0.0 else (-1.0 if v < 0.0 else 0.0)

func _process(_dt: float) -> void:
	if main_cam == null:
		main_cam = get_viewport().get_camera_3d()
		if main_cam == null:
			return
	var want := Vector2i((Vector2(get_viewport().get_visible_rect().size) * res_scale).round())
	if vp.size != want:
		vp.size = want
	var n := global_transform.basis.z.normalized()
	var p0 := global_transform.origin
	var mt := main_cam.global_transform
	var d := (mt.origin - p0).dot(n)
	if d <= 0.001:
		return                          # viewer is behind the mirror
	var bx := mt.basis.x - 2.0 * mt.basis.x.dot(n) * n
	var by := mt.basis.y - 2.0 * mt.basis.y.dot(n) * n
	var bz := mt.basis.z - 2.0 * mt.basis.z.dot(n) * n
	# Negating X turns the reflection into a proper rotation; the image is flipped in X instead.
	var ct := Transform3D(Basis(-bx, by, bz), mt.origin - 2.0 * d * n)
	cam.global_transform = ct
	cam.fov = main_cam.fov
	cam.near = main_cam.near
	cam.far = main_cam.far
	# Mirror plane in view space, camera on the negative side.
	var nv := ct.basis.inverse() * n
	var c := Vector4(nv.x, nv.y, nv.z, n.dot(ct.origin) - n.dot(p0))
	var m := main_cam.get_camera_projection()
	var q := m.inverse() * Vector4(sgn(c.x), sgn(c.y), 1.0, 1.0)
	var s := c * (2.0 / c.dot(q))
	m.x.z = s.x - m.x.w                 # third row = scaled plane - fourth row
	m.y.z = s.y - m.y.w
	m.z.z = s.z - m.z.w
	m.w.z = s.w - m.w.w
	var arr: Array[Projection] = [m]
	RenderingServer.camera_set_xr_projections(cam.get_camera_rid(), arr)
```

```glsl
// res://shaders/mirror_screen.gdshader
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D mirror_tex : filter_linear, repeat_disable;   // no source_color: data is linear HDR
uniform vec3 tint : source_color = vec3(0.92);
void fragment() {
	ALBEDO = texture(mirror_tex, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y)).rgb * tint;
}
```

Method A differs only in the camera set-up:

```gdscript
	var x_m := global_transform.basis.x.normalized()
	var y_m := global_transform.basis.y.normalized()
	var eye_r := eye - 2.0 * d * n
	cam.global_transform = Transform3D(Basis(-x_m, y_m, -n), eye_r)
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	var to_center := p0 - eye_r
	cam.set_frustum(size.y, Vector2(to_center.dot(-x_m), to_center.dot(y_m)), maxf(d, 0.01), 200.0)
	# SubViewport aspect must equal size.x / size.y; the mirror shader samples vec2(1.0 - UV.x, UV.y).
```

### 3.4 Mirror rules learned from the tests

- **Color pipeline.** Only `SubViewport.use_hdr_2d = true` together with a mirror `Environment` whose `tonemap_mode` is `TONE_MAPPER_LINEAR` reproduces scene color exactly. An HDR test marker read (0.753, 0.922, 0.624) both directly and in the mirror with that combination, and three different wrong values with the other three combinations **[V-local]** (`t3c_mirror_hdr.gd`).
- **Environment.** Give mirror cameras their own `Environment` (`Camera3D.environment`): same ambient and fog as the main one, no SSAO, SSIL, SSR, glow or volumetric fog.
- **Shadows.** Every viewport owns a positional shadow atlas, so shadowed lights are redrawn for each mirror **[V-local]**. On Low set `SubViewport.positional_shadow_atlas_size = 0` in mirror viewports; that disables positional shadows there **[V-doc]** [Viewport](https://docs.godotengine.org/en/4.8/classes/class_viewport.html).
- **MSAA.** Keep `msaa_3d` identical on every viewport. Mixed MSAA levels cause pipeline stutter because precompilation tracks one level only **[V-doc]** [pipeline compilations](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html).
- **Update gating.** Set `render_target_update_mode = SubViewport.UPDATE_DISABLED` when the mirror is outside the main frustum, faces away, or is beyond a distance budget. A hidden mirror then costs nothing.
- **Resolution.** `res_scale` 0.5 on Low cut the cost from +3.4 to +1.3 ms. Change it rarely; resizing reallocates buffers.
- **Recursion.** One level. Mirror cameras cull the mirror layer, so a second mirror seen in a mirror shows its backing surface. Give each mirror a dull metal backing mesh on a normal layer. True two-level recursion needs a second viewport chain per mirror and doubles the cost. Level design rule: no two mirrors may face each other.
- **Player body.** First-person arms on a layer only the main camera sees; full body on a layer only mirror cameras see.
- **Occlusion culling.** `Viewport.use_occlusion_culling` is per viewport; enable it on mirror viewports too **[V-doc]** (Viewport class reference).
- **Cost model.** A mirror re-renders the scene. Budget one active mirror on Low, two on High.

---

## 4. Stencil buffer

Available since 4.5 and still marked experimental in 4.8 **[V-doc]** [spatial shader reference](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html), [StandardMaterial3D](https://docs.godotengine.org/en/4.8/tutorials/3d/standard_material_3d.html).

Material API **[V-local]** class dump: `BaseMaterial3D.stencil_mode` (`STENCIL_MODE_DISABLED`, `STENCIL_MODE_OUTLINE`, `STENCIL_MODE_XRAY`, `STENCIL_MODE_CUSTOM`), `stencil_flags` (`STENCIL_FLAG_READ` = 1, `STENCIL_FLAG_WRITE` = 2, `STENCIL_FLAG_WRITE_DEPTH_FAIL` = 4), `stencil_compare` (`STENCIL_COMPARE_ALWAYS` ... `STENCIL_COMPARE_GREATER_OR_EQUAL`), `stencil_reference` (0 to 255), `stencil_color`, `stencil_outline_thickness`. Related: `depth_test` with `DEPTH_TEST_INVERTED`.

Shader syntax, confirmed by compiling on the real renderer **[V-local]** (`t1_stencil.gd`):

```glsl
shader_type spatial;
stencil_mode write, compare_always, 1;              // writer
// stencil_mode read, compare_equal, 1;             // reader
// stencil_mode write_if_depth_fail, 2;
// stencil_mode read, write, compare_not_equal, 255;
render_mode depth_test_inverted;                     // useful for x-ray passes
```

An unknown keyword fails with `Invalid stencil mode: 'bogus'`.

Limits **[V-doc]**:

- Reading the stencil buffer works only in the transparent pass.
- Materials that write stencil are always drawn in the transparent pass, with the usual sorting limits.
- The main renderer's stencil buffer cannot be copied to a texture for compositor effects.

What this means here:

- **Not usable as the chroma mask.** Making every registered object write stencil would move it to the transparent pass and out of the depth prepass, SSAO and SSR. A compositor pass could not read the mask anyway. Stencil is also binary per reference value; chroma is continuous.
- **Not needed for mirrors.** With method B the mirror mesh, whatever its shape, already limits the pixels.
- **Good uses:** the T-01 targeting highlight (`STENCIL_MODE_OUTLINE` in the object's hue), seeing a coupled object through walls (`STENCIL_MODE_XRAY`), and a lens effect: a quad on the T-01 gauge writes a reference value, and a second pass of registered objects reads it to reveal extra information only inside the lens **[UNVERIFIED]** (design idea, not built).
- **Portals** work in principle (the docs list them), but every material seen through the portal would need a stencil-reading transparent variant. Render-to-texture is simpler **[UNVERIFIED]**.

---

## 5. Per-instance and global shader uniforms

### 5.1 Per-instance uniforms

- Declared with `instance uniform`, set with `GeometryInstance3D.set_instance_shader_parameter(name, value)` or `RenderingServer.instance_geometry_set_shader_parameter(instance, parameter, value)`. Scalars and vectors only, no textures or arrays. "Practical maximum" of 16 per shader. `instance_index(n)` pins a slot when several materials on one mesh disagree **[V-doc]** [shading language](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html).
- They do not break automatic instancing in Forward+: 20,000 boxes with individual values, one draw call, no measurable cost **[V-local]**.
- **Limit: instances, not uniforms.** Each instance whose shader declares any instance uniform takes 16 slots of the global shader buffer, whether or not a value was ever set. With the default `rendering/limits/global_shader_variables/buffer_size = 65536` the 4,096th instance fails with `Too many instances using shader instance variables. Increase buffer size in Project Settings.` With `524288` both 5,000 and 20,000 instances worked **[V-local]** (`t2_instance_uniforms.gd`). The setting is read at start-up.
- Corrected by verifier: the buffer holds `buffer_size / 16` blocks, and global uniforms are stored in the same buffer. With no global uniforms declared, 4,096 instances fit and the 4,097th fails. One to 16 global floats take one block (limit 4,095, the case measured above); 17 take two (limit 4,094). With `262144` the limit was 16,384 with no globals and 16,383 with four global floats **[V-local]** (`rendering-verify/inst_results.txt`).
- The lightmap baker uses default values, not per-instance values **[V-local]** (section 2.6).
- Update cost: 1,000 `set_instance_shader_parameter` calls per frame took 0.9 ms of GDScript time **[V-local]**. A transfer touches two objects, so this is irrelevant.

Consequence: do not put the instance uniform into the shader used by all world geometry. Use two variants of one shader (section 9): static geometry without instance uniforms, registered objects with them. Then the limit applies to registered objects only, and the default buffer would even suffice. Set `buffer_size=262144` (16,384 blocks; 16,383 instances once this project's global uniforms take one block) anyway for headroom.

### 5.2 Global uniforms

- Declared in Project Settings, Shader Globals; used as `global uniform float name;` in any shader type. The uniform must exist in Project Settings when the shader is saved **[V-doc]** (shading language page).
- `RenderingServer.global_shader_parameter_set(name, value)` is cheap and can be called every frame **[V-doc]**; it ran without error **[V-local]** (`t9_include.gd`).
- `RenderingServer.global_shader_parameter_get()` prints `This function should never be used outside the editor, it can severely damage performance` and returned null in a running project **[V-local]**. Keep the authoritative values in an autoload.
- A global value is the same in every viewport. A shader can tell cameras apart with `CAMERA_VISIBLE_LAYERS` if per-view behaviour is ever needed **[V-doc]** (built-in listed in the spatial shader reference) **[UNVERIFIED]** in use.

Planned globals: `world_chroma` (float floor for the whole world: cutscenes, endings, debug), `time_flow` (float phase for animated effects), `transfer_a`, `transfer_b` (vec4 world positions and radii of the two coupled objects, so nearby gray surfaces can respond).

### 5.3 Driving "color flows between objects"

Per registered object, three instance uniforms are enough and were compiled and set successfully **[V-local]** (`t9_include.gd`): `chroma` (current level), `chroma_incoming` (level behind the front), `flow_front` (vec4: world-space origin and current radius of the color front). The fragment shader blends the two levels across a soft spherical front, so color visibly sweeps across the object from the point the T-01 beam touches. The beam itself is a `Trail3D` (new built-in node in 4.8 **[V-doc]** release page) or `GPUParticles3D` ribbon with emission in the object's hue, picked up by glow.

---

## 6. Post-processing

### 6.1 Built-in chain

| Stage | 4.8 API | Notes |
| --- | --- | --- |
| Tonemapper | `Environment.tonemap_mode`: `TONE_MAPPER_LINEAR` (0), `TONE_MAPPER_REINHARDT` (1), `TONE_MAPPER_FILMIC` (2), `TONE_MAPPER_ACES` (3), `TONE_MAPPER_AGX` (4). `tonemap_exposure`, `tonemap_white`, and for AgX `tonemap_agx_white` (default 16.29) and `tonemap_agx_contrast` (default 1.25) **[V-local]** | AgX keeps hue as colors brighten and is the slowest option **[V-doc]** [environment](https://docs.godotengine.org/en/4.8/tutorials/3d/environment_and_post_processing.html). The two AgX parameters arrived in 4.6 **[V-doc]** [4.6](https://godotengine.org/releases/4.6/). `tonemap_agx_contrast` is better and cheaper than `adjustment_contrast` **[V-doc]**. |
| Glow | `glow_enabled`, `glow_levels/1..7`, `glow_intensity`, `glow_strength`, `glow_bloom`, `glow_blend_mode` (default Screen), `glow_hdr_threshold`, `glow_hdr_scale`, `glow_hdr_luminance_cap`, `glow_map`; `rendering/environment/glow/upscale_mode` (1 = bicubic) **[V-local]** | Blended before tonemapping since 4.6 **[V-doc]**. +1.4 ms on the iGPU **[V-local]**. |
| SSAO | `ssao_enabled`, `ssao_radius`, `ssao_intensity`, `ssao_power`, `ssao_detail`, `ssao_horizon`, `ssao_sharpness`, `ssao_light_affect`; `rendering/environment/ssao/quality` (0 Very Low to 4 Ultra), `half_size`, `blur_passes`; runtime `RenderingServer.environment_set_ssao_quality(quality, half_size, adaptive_target, blur_passes, fadeout_from, fadeout_to)` **[V-local]** | +1.6 ms **[V-local]**. Forward+ and Compatibility **[V-doc]**. |
| Multi-bounce occlusion | `rendering/lights_and_shadows/multi_bounce_occlusion/enabled` | New in 4.8, Forward+ only, on by default in new projects **[V-doc]** [4.8](https://godotengine.org/releases/4.8/). No measurable cost on the iGPU: baseline 8.65 ms, SSAO 10.14 ms with it on, against 8.62 and 10.19 with it off **[V-local]**. |
| SSIL | `ssil_enabled`, `ssil_radius`, `ssil_intensity`, `ssil_sharpness`, `ssil_normal_rejection`; `rendering/environment/ssil/*`; `RenderingServer.environment_set_ssil_quality(...)` | +4.9 ms **[V-local]**. |
| Volumetric fog | `volumetric_fog_enabled`, `volumetric_fog_density`, `volumetric_fog_albedo`, `volumetric_fog_emission`, `volumetric_fog_anisotropy`, `volumetric_fog_length`, `volumetric_fog_gi_inject`, `volumetric_fog_temporal_reprojection_enabled`; `rendering/environment/volumetric_fog/volume_size` and `volume_depth` (64, 64); `FogVolume` nodes with a `FogMaterial`; per-light `light_volumetric_fog_energy` **[V-local]** | +2.1 ms at default froxel size **[V-local]**. |
| Depth fog | `fog_enabled`, `fog_mode` (`FOG_MODE_EXPONENTIAL`, `FOG_MODE_DEPTH`), `fog_density`, `fog_depth_begin`, `fog_depth_end`, `fog_light_color` | Nearly free. Low-tier substitute for volumetric fog. |
| Depth of field | `CameraAttributesPractical.dof_blur_far_enabled`, `dof_blur_far_distance`, `dof_blur_far_transition`, `dof_blur_near_enabled`, `dof_blur_near_distance`, `dof_blur_near_transition`, `dof_blur_amount`; `rendering/camera/depth_of_field/depth_of_field_bokeh_quality`, `depth_of_field_bokeh_shape`, `depth_of_field_use_jitter` **[V-local]** | Use for inspection close-ups and menus only. Not measured **[UNVERIFIED]**. |
| Adjustments | `adjustment_enabled`, `adjustment_brightness`, `adjustment_contrast`, `adjustment_saturation`, `adjustment_color_correction` (a `GradientTexture1D` or a `Texture3D` LUT) **[V-local]** | Applied after tonemapping. A 3D LUT must be imported as Texture3D with the slice count set; typical sizes 17, 33, 65 per side **[V-doc]**. +0.1 ms **[V-local]**. |
| Debanding | `rendering/anti_aliasing/quality/use_debanding`, `Viewport.use_debanding`, `RenderingServer.material_set_use_debanding(bool)` | Free on the iGPU **[V-local]**. Material debanding for 3D since 4.6 **[V-doc]**. **Turn it on**: smooth gray gradients band badly. |

`adjustment_saturation` desaturates the whole image and cannot be selective, so it is not the mechanism for the monochrome world. It is still useful for whole-screen moments (an ending that drains or restores all color).

### 6.2 CompositorEffect

- Set a `Compositor` resource on `WorldEnvironment.compositor` (all viewports) or `Camera3D.compositor` (one camera). Forward+ and Mobile only. The callback runs on the render thread **[V-doc]** [compositor tutorial](https://docs.godotengine.org/en/4.8/tutorials/rendering/compositor.html).
- `CompositorEffect.effect_callback_type`: `EFFECT_CALLBACK_TYPE_PRE_OPAQUE`, `POST_OPAQUE`, `POST_SKY`, `PRE_TRANSPARENT`, `POST_TRANSPARENT`. The last runs "after our transparent rendering pass, but before any built-in post-processing effects" **[V-doc]** [CompositorEffect](https://docs.godotengine.org/en/4.8/classes/class_compositoreffect.html).
- Buffer access through `RenderSceneBuffersRD`: `get_color_layer(view)`, `get_depth_layer(view)`, `get_velocity_layer(view)`, `get_texture("forward_clustered", "normal_roughness")`, `get_internal_size()`. Request extra data with `needs_motion_vectors`, `needs_normal_roughness`, `needs_separate_specular`; with MSAA use `access_resolved_color` and `access_resolved_depth` **[V-local]** class dump.
- Effects run at the internal resolution, before upscaling, and before tonemapping, on linear HDR color **[V-doc]**.
- There is no hook after tonemapping and no access to stencil **[V-doc]**.
- A GDScript compute-shader effect (grain plus vignette) written against this API worked first time in 4.8 and cost +0.65 ms at 720p **[V-local]** (`post_grade.gd`, `out/post_1.png`). `UniformSetCacheRD.get_cache()`, `RenderingServer.call_on_render_thread()`, `rd.compute_list_*` behave as documented.

### 6.3 Where each look effect should live

| Effect | Mechanism | Why |
| --- | --- | --- |
| Monochrome with selective color | Material shader (section 9) | Needs a per-object continuous value before lighting. |
| Film tone (cool shadows, warm highlights, paper white) | `adjustment_color_correction` 3D LUT | After tonemap, +0.1 ms, authored in any image editor. |
| Film grain, vignette, gate weave | Full-rect `ColorRect` in a `CanvasLayer` with a `canvas_item` shader using `render_mode blend_mul` | Runs after tonemapping and after upscaling at native resolution, +0.3 ms, no screen copy **[V-local]** (`grain_overlay.gdshader`). Grain applied in a compositor pass would be smeared by FSR. |
| Effects that need scene depth, normals or HDR color (transfer shockwave, color bleeding around a coupled pair, time-distortion ripple) | `CompositorEffect` at `POST_TRANSPARENT` | Only place with depth and HDR access, +0.65 ms per simple pass. |
| Effects that need the final image (chromatic split, scanlines on the T-01 gauge view) | `canvas_item` shader with `hint_screen_texture` | +0.65 ms, includes a back-buffer copy **[V-local]** (`screen_read_overlay.gdshader`). |

---

## 7. Shadows

Controls in 4.8 **[V-local]** class dump, semantics **[V-doc]** [lights and shadows](https://docs.godotengine.org/en/4.8/tutorials/3d/lights_and_shadows.html), [Light3D](https://docs.godotengine.org/en/4.8/classes/class_light3d.html).

| Topic | API | Facts |
| --- | --- | --- |
| Soft shadows (PCSS) | `Light3D.light_size` for omni, spot and area lights; `light_angular_distance` for directional | Any value above 0 enables PCSS and "has a noticeable performance cost". Measured +3.9 ms for six lights at filter Soft Low, +17.1 ms at Soft High **[V-local]**. |
| Filter quality | `rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality` and `directional_shadow/...` (0 Hard, 1 Soft Very Low, 2 Soft Low, 3 Soft Medium, 4 Soft High, 5 Soft Ultra); runtime `RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_*)`, `directional_soft_shadow_filter_set_quality()` | High and Ultra widen the constant blur by 1.5x and 2x. |
| Constant blur | `Light3D.shadow_blur` (1.0) | Keep near default. |
| Bias | `shadow_bias`, `shadow_normal_bias`, `shadow_transmittance_bias`, `shadow_opacity`, `shadow_reverse_cull_face` | |
| Atlas | `rendering/lights_and_shadows/positional_shadow/atlas_size` (4096), `atlas_quadrant_0..3_subdiv` (2, 2, 3, 4 meaning 4, 4, 16, 64 slots), `atlas_16_bits` (`true`); per viewport `Viewport.positional_shadow_atlas_size`, `positional_shadow_atlas_quad_0..3`, `positional_shadow_atlas_16_bits` | Slot size follows the light's screen coverage. A light is redrawn only when it changes slot or something in it moved. Up to 88 shadowed lights with defaults. |
| Omni mode | `OmniLight3D.omni_shadow_mode`: `SHADOW_CUBE` (default) or `SHADOW_DUAL_PARABOLOID` | Cube is six faces per update. Dual paraboloid is cheaper and distorts on low-poly meshes. |
| Caster selection | `Light3D.shadow_caster_mask`, `GeometryInstance3D.cast_shadow`, `rendering/lights_and_shadows/tighter_shadow_caster_culling` | Use the mask so key lights redraw only props, not the whole room, where the room's shadow is already baked **[UNVERIFIED]** as an optimisation here. |
| Distance fade | `distance_fade_enabled`, `distance_fade_begin`, `distance_fade_shadow`, `distance_fade_length` | Omni and spot only. |
| Directional cascades | `DirectionalLight3D.directional_shadow_mode` (`SHADOW_ORTHOGONAL`, `SHADOW_PARALLEL_2_SPLITS`, `SHADOW_PARALLEL_4_SPLITS`), `directional_shadow_split_1..3`, `directional_shadow_max_distance`, `directional_shadow_blend_splits`, `directional_shadow_fade_start`, `directional_shadow_pancake_size`; `rendering/lights_and_shadows/directional_shadow/size` (4096) | Only relevant if a surface level is ever shown. |
| Screen-space contact shadows | `rendering/lights_and_shadows/contact_shadow/enabled`, `shadow_length`, `surface_thickness`; per light `shadow_contact_shadows_allow`, `shadow_contact_shadows_blur` | New in 4.8, Forward+ only, **`DirectionalLight3D` only** **[V-doc]** [ProjectSettings](https://docs.godotengine.org/en/4.8/classes/class_projectsettings.html). No effect on our omni, spot and area lights. |
| Area lights | `AreaLight3D`: `area_size`, `area_range`, `area_attenuation`, `area_normalize_energy`, `area_texture`; `light_size` controls its shadow penumbra | New in 4.7 **[V-doc]** [4.7](https://godotengine.org/releases/4.7/). "The most expensive to render in real-time"; in Forward+ one visible area light adds cost to all rendered objects **[V-doc]**. Measured +7.1 ms unshadowed, +9.4 ms shadowed **[V-local]**. |

Measured shadow costs on the iGPU **[V-local]**: six static shadowed lights sampled cost 1.2 ms in total; redrawing them for 240 moving props added 2.0 ms and 648 draw calls; the same with one mirror reached 1,821 draw calls.

Guidance: a fluorescent tube is the natural light of this facility and maps to `AreaLight3D`. Bake those (fill-light class, section 2.5) and reserve real-time area lights for at most one hero light on High. On Low, replace a real-time area key light with a `SpotLight3D` of matching cone. Whether the lightmapper bakes `AreaLight3D` correctly was not tested **[UNVERIFIED]**; the SDFGI page lists it among bakeable light types.

---

## 8. Anti-aliasing and upscaling

Available in 4.8 **[V-local]** enums, **[V-doc]** [3D antialiasing](https://docs.godotengine.org/en/4.8/tutorials/3d/3d_antialiasing.html), [resolution scaling](https://docs.godotengine.org/en/4.8/tutorials/3d/resolution_scaling.html):

| Method | API | Notes |
| --- | --- | --- |
| MSAA 2x, 4x, 8x | `Viewport.msaa_3d` (`MSAA_DISABLED`, `MSAA_2X`, `MSAA_4X`, `MSAA_8X`), `rendering/anti_aliasing/quality/msaa_3d` | Edges only, no help for specular aliasing. +0.8 ms (2x), +1.5 ms (4x) on the iGPU. |
| FXAA | `Viewport.screen_space_aa = SCREEN_SPACE_AA_FXAA` | +0.5 ms. Blurry. Adds a -0.25 mip bias automatically. |
| SMAA 1x | `Viewport.screen_space_aa = SCREEN_SPACE_AA_SMAA`; `rendering/anti_aliasing/quality/smaa_edge_detection_threshold` (0.05, start-up only) | +1.0 ms. Sharper than FXAA. |
| TAA | `Viewport.use_taa` | Forward+ only. +2.9 ms. "The implementation is not complete yet"; particles and skinned meshes may ghost. |
| FSR 1.0 | `Viewport.scaling_3d_mode = SCALING_3D_MODE_FSR`, `scaling_3d_scale`, `fsr_sharpness` (0.2; lower is sharper) | Spatial upscaler. Forward+ only. Wants another AA method. |
| FSR 2.2 | `SCALING_3D_MODE_FSR2` | Temporal upscaler and AA; `use_taa` is ignored while active. At scale 1.0 it is native-resolution AA, better than TAA, more expensive. +7.5 ms at native on the iGPU; at 0.67 scale still 2.5 ms slower than plain native. |
| MetalFX spatial and temporal | `SCALING_3D_MODE_METALFX_SPATIAL`, `SCALING_3D_MODE_METALFX_TEMPORAL` | Apple platforms only. |
| Nearest | `SCALING_3D_MODE_NEAREST` | Added in 4.7. Not for this look. |
| Supersampling | `scaling_3d_scale` above 1.0 with bilinear mode | Screenshots and trailers. |
| Screen-space roughness limiter | `rendering/anti_aliasing/screen_space_roughness_limiter/enabled` (on by default) | Reduces specular aliasing. |

**No DLSS, XeSS, or FSR 3 exists in 4.8.** `Viewport.Scaling3DMode` ends at the six values above **[V-local]**, and the 4.6, 4.7 and 4.8 release pages mention none **[V-doc]**.

Per tier:

- **Low:** `SCALING_3D_MODE_FSR` at 0.5 (1080p output) or 0.67 (720p output), `fsr_sharpness` 0.2, plus FXAA. SMAA instead of FXAA if 0.5 ms can be spared. No TAA, no FSR 2.2, no MSAA.
- **High:** `SCALING_3D_MODE_FSR2` at scale 1.0 for native temporal AA, or at 0.77 for 4K output. Offer "TAA + SMAA" as the lighter option. Wet floors, metal pipes and normal-mapped concrete produce specular aliasing that only a temporal method removes. **[UNVERIFIED]** for cost on a discrete GPU.
- Expose resolution scale and AA mode in the settings menu; the docs recommend it and the iGPU numbers show why.

Changing MSAA, or enabling TAA or FSR 2.2 (motion vectors), changes the pipeline feature set and triggers pipeline compilation **[V-doc]** [pipeline compilations](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html). Apply such settings behind a loading screen.

---

## 9. Material system for monochrome plus selective color

### 9.1 Options compared

| Option | Works in 4.8? | Verdict |
| --- | --- | --- |
| A. One master spatial shader used by every material; desaturate `ALBEDO` and `EMISSION` in `fragment()` by a `chroma` value | Yes **[V-local]** | **Chosen.** Continuous per-object control, keeps the full PBR and lightmap path, no extra pass. |
| B. Render normally, then desaturate in a full-screen pass using a per-pixel mask | No clean way | Forward+ has no user G-buffer channel. Stencil cannot be read by compositor effects and forces writers into the transparent pass (section 4). A second mask viewport would re-render registered objects and need the main depth buffer. |
| C. `StandardMaterial3D` everywhere plus per-object material swaps | Yes | Loses continuous chroma, breaks instancing with one material per object, no flow effect. |
| D. `Environment.adjustment_saturation` | Yes | Whole screen only. Keep for global moments. |

Why A is physically coherent: lighting stays neutral (white lights, neutral baked bounce), surfaces are gray because their albedo is gray, and a registered object's color then propagates only through real-time paths that we control: its own shading, SSR, mirrors, SSIL. That matches the fiction (color is time, and it leaks).

### 9.2 Keeping PBR features intact

- **Lightmaps work with `ShaderMaterial`.** The baked test scene used the custom shader on every surface; UV2, directional lightmaps and probe lighting all worked with no shader code for them **[V-local]** (`bake_test.tscn`). The baker rasterises `ALBEDO` and `EMISSION` from the real shader.
- **Normal map, ORM, emission, AO** are plain outputs (`NORMAL_MAP`, `NORMAL_MAP_DEPTH`, `ROUGHNESS`, `METALLIC`, `AO`, `EMISSION`) **[V-doc]** [spatial shader reference](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html). Use the sampler hints `source_color`, `hint_normal` or `hint_roughness_normal`, `hint_roughness_g`, and `filter_linear_mipmap_anisotropic` so import-time roughness limiting and filtering match `StandardMaterial3D`.
- **There is no final-color hook.** Spatial shaders have `vertex()`, `fragment()` and `light()` only **[V-doc]**. Desaturating albedo is therefore the right place; a custom `light()` would only see direct light, not lightmaps or reflections.
- **VoxelGI would see these materials as black** (section 2.1). Irrelevant because we bake lightmaps.
- **The baker ignores instance uniforms** (section 2.6). Static geometry therefore uses a material-level `chroma`.
- **Prefer surface materials over `material_override`.** Pipelines for override materials cannot be precompiled when the mesh loads **[V-doc]** [pipeline compilations](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html).

### 9.3 Shader layout (compiled and run in 4.8)

One include file, two thin variants. `#include` and `#define` both work; the static variant exposes `chroma` as a material uniform, the registered variant as instance uniforms **[V-local]** (`t9_include.gd`).

```glsl
// res://shaders/dot_surface.gdshaderinc
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texture_orm : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float normal_scale : hint_range(-4.0, 4.0) = 1.0;
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 1.0;
global uniform float world_chroma;                  // declared in Project Settings > Shader Globals

#ifdef DOT_REGISTERED
instance uniform float chroma : hint_range(0.0, 2.0) = 0.0;
instance uniform vec4 flow_front = vec4(0.0, 0.0, 0.0, -1.0);   // xyz origin, w radius; w <= 0 off
instance uniform float chroma_incoming : hint_range(0.0, 2.0) = 0.0;
#else
uniform float chroma : hint_range(0.0, 2.0) = 0.0;
#endif

varying vec3 world_pos;

vec3 apply_chroma(vec3 c, float k) {
	float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
	return max(mix(vec3(luma), c, k), vec3(0.0));     // k > 1 oversaturates
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float k = chroma;
#ifdef DOT_REGISTERED
	if (flow_front.w > 0.0) {
		float d = distance(world_pos, flow_front.xyz);
		k = mix(chroma_incoming, chroma, smoothstep(flow_front.w - 0.08, flow_front.w, d));
	}
#endif
	k = max(k, world_chroma);
	vec4 a = texture(texture_albedo, UV) * albedo;
	ALBEDO = apply_chroma(a.rgb, k);
	vec3 orm = texture(texture_orm, UV).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g * roughness;
	METALLIC = orm.b * metallic;
	NORMAL_MAP = texture(texture_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	EMISSION = apply_chroma(emission, k) * emission_energy * max(k, 1.0);
}
```

```glsl
// res://shaders/dot_static.gdshader      (walls, floors, pipes, furniture)
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/dot_surface.gdshaderinc"
```

```glsl
// res://shaders/dot_registered.gdshader  (objects the T-01 can target)
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#define DOT_REGISTERED
#include "res://shaders/dot_surface.gdshaderinc"
```

Further variants follow the same pattern: `dot_glass.gdshader` (blend, refraction), `dot_decal`, `dot_emissive_panel`. Keep the number of distinct shaders small; each shader multiplies pipelines.

### 9.4 Getting assets onto the master shader

Imported glTF and .blend scenes arrive with `StandardMaterial3D`. Convert in an import script: set the scene's `import_script/path` option to an `EditorScenePostImport` whose `_post_import(scene)` walks the meshes and replaces each `BaseMaterial3D` with a `ShaderMaterial` on `dot_static.gdshader` or `dot_registered.gdshader`, copying `albedo_color`, `albedo_texture`, `orm_texture` (or roughness, metallic and AO textures), `normal_texture`, `emission` and UV scale. The option and the class exist in 4.8 **[V-local]** class dump, **[V-doc]** [ResourceImporterScene](https://docs.godotengine.org/en/4.8/classes/class_resourceimporterscene.html). The converter itself was not written **[UNVERIFIED]**. Pack AO, roughness and metallic into one ORM texture in the asset pipeline so the shader samples three textures, not five.

### 9.5 Art-direction notes that affect rendering

- Lights should be neutral white. A colored light would tint the gray world and break the rule that only registered objects carry color. If a colored light is ever wanted, it is itself a registered object and its color should follow a `chroma` value in script.
- Exclude registered objects from `ReflectionProbe.cull_mask` (section 3.1).
- `chroma` above 1.0 oversaturates and boosts emission, for the "charged" state. With AgX the hue holds as it brightens **[V-doc]**.
- Monochrome content exposes banding and noise. Debanding on, lightmap denoiser on, grain overlay as dither.

---

## 10. Performance tools

| Tool | 4.8 facts | Recommendation |
| --- | --- | --- |
| Occlusion culling | Off by default: `rendering/occlusion_culling/use_occlusion_culling`. CPU software rasteriser; `occlusion_rays_per_thread` (512), `bvh_build_quality` (2), `jitter_projection` (`true`). `OccluderInstance3D` holds an `Occluder3D`: baked `ArrayOccluder3D`, or `BoxOccluder3D`, `QuadOccluder3D`, `SphereOccluder3D`, `PolygonOccluder3D`. Baking uses the editor's "Bake Occluders" button, considers `MeshInstance3D` only, filtered by `bake_mask`, simplified by `bake_simplification_distance`. No script-exposed bake method **[V-local]** class dump, **[V-doc]** [occlusion culling](https://docs.godotengine.org/en/4.8/tutorials/3d/occlusion_culling.html). | Enable. Rooms and corridors are the ideal case. For box-shaped brutalist rooms hand-place `BoxOccluder3D` and `QuadOccluder3D` in walls and slabs, which needs no bake step **[UNVERIFIED]** as a workflow choice. Keep dynamic and small objects off the bake mask. Enable per mirror viewport too. |
| Automatic mesh LOD | Generated at import for glTF, .blend, FBX, Collada with meshoptimizer (`meshes/generate_lods`, default `true`); not for OBJ imported as a mesh. Selection by `rendering/mesh_lod/lod_change/threshold_pixels` (1.0), `Viewport.mesh_lod_threshold`, `GeometryInstance3D.lod_bias`, `ReflectionProbe.mesh_lod_threshold`. Shadow meshes via `meshes/create_shadow_meshes` **[V-doc]** [mesh LOD](https://docs.godotengine.org/en/4.8/tutorials/3d/mesh_lod.html). | Leave on. Low tier: threshold 2.0 on the root viewport, 4.0 in mirror viewports. |
| Visibility ranges (HLOD) | `GeometryInstance3D.visibility_range_begin`, `visibility_range_end`, `visibility_range_begin_margin`, `visibility_range_end_margin`, `visibility_range_fade_mode` (`VISIBILITY_RANGE_FADE_DISABLED`, `_SELF`, `_DEPENDENCIES`), `Node3D.visibility_parent` **[V-local]**, [visibility ranges](https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html). | Use for clutter in long shafts and the vertical reactor core: hide small props beyond 25 to 40 m. |
| Pipeline precompilation | Ubershaders since 4.4. Pipelines are precompiled when meshes load and when nodes enter the tree; optimised variants compile in the background ("Specialization", cannot hitch, can lower frame rate). Debugger monitors show Canvas, Mesh, Surface, Draw, Specialization counts. Rendering features (MSAA level, reflection probes, motion vectors, normal-roughness, lightmaps, omni shadow mode) are only precompiled after the engine has seen them once **[V-doc]** [pipeline compilations](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html). The measured 17.5 ms to 8.5 ms transient fits this **[V-local]**. | Boot scene behind the logo that contains: a lightmapped mesh, a `ReflectionProbe`, a mirror `SubViewport`, one mesh of each shader variant, one shadowed omni and spot, and the tier's AA mode. Instance every effect scene once, hidden. Load levels on a thread behind a loading screen. |
| Shader baker | Export option "Shader Baker > Enabled" since 4.5. Ships compiled SPIR-V or DXIL in the PCK, shortening first start. Does not remove pipeline compilation. Not supported when exporting with `--headless` **[V-doc]** (same page). 4.8 makes float formatting deterministic so baked caches match across platforms **[V-doc]** [4.8](https://godotengine.org/releases/4.8/). | Enable in the Windows export preset. Export on a machine with a GPU, not headless on the CPU server. |
| Caches | `rendering/shader_compiler/shader_cache/enabled` (`true`), `rendering/rendering_device/pipeline_cache/enable` (`true`); CLI `--clear-shader-cache` **[V-local]** `--help`. | Leave on. QA must test first-run behaviour with caches cleared. |
| Resolution scale | `Viewport.scaling_3d_scale`, runtime-settable. | The main Low-tier lever (section 1.2). Consider a simple dynamic-resolution controller that steps between 0.5, 0.59, 0.67, 0.77 on measured frame time **[UNVERIFIED]**. |
| Texture streaming | New in 4.8, Forward+ and Mobile: `rendering/textures/streaming/enabled`, `memory_budget_enabled`, `memory_budget_mb` (512), `min_lod`, `max_lod`; classes `TextureStreaming`, `StreamedTexture2D`, `ResourceImporterStreamedTexture` **[V-local]**, **[V-doc]** [4.8](https://godotengine.org/releases/4.8/). | Promising for the iGPU, which shares 20 GB of system RAM. Not tested **[UNVERIFIED]**; evaluate once real textures exist. |
| Automatic instancing | Identical mesh and material pairs merge into one draw call, including different instance-uniform values **[V-local]**. | Build levels from modular kit pieces that share meshes and materials. |
| Depth prepass | `rendering/driver/depth_prepass/enable` (`true`). | Leave on; interiors have high overdraw. |
| Clustered limits | `rendering/limits/cluster_builder/max_clustered_elements` (512 lights, decals and probes in view). | Fine. |
| Profiling | `RenderingServer.viewport_set_measure_render_time()`, `viewport_get_measured_render_time_gpu()` and `_cpu()`, `RenderingServer.get_rendering_info()`, CLI `--gpu-profile`, `--print-fps` **[V-local]**. | Put a frame-time and draw-call overlay in debug builds from day one. |

---

## 11. Recommended rendering stack

### 11.1 Fixed for all tiers (project settings)

```ini
[rendering]

renderer/rendering_method="forward_plus"
; d3d12 crashed on the dev iGPU; projects created in the 4.6+ editor default to d3d12
rendering_device/driver.windows="vulkan"
; 262144 / 16 = 16,384 blocks; global uniforms take one, leaving 16,383 instances with instance uniforms
limits/global_shader_variables/buffer_size=262144
anti_aliasing/quality/use_debanding=true
occlusion_culling/use_occlusion_culling=true
lights_and_shadows/multi_bounce_occlusion/enabled=true
; bake stability on weak GPUs; restore the defaults (4, 512, 64) on a real bake GPU
lightmapping/bake_performance/max_rays_per_pass=1
lightmapping/bake_performance/region_size=128
lightmapping/bake_performance/max_rays_per_probe_pass=16
environment/defaults/default_clear_color=Color(0, 0, 0, 1)

[shader_globals]

world_chroma={
"type": "float",
"value": 0.0
}
```

`rendering/lightmapping/lightmap_gi/use_bicubic_filter` is already `true` by default and needs no entry.

`rendering_device/fallback_to_d3d12` stays at its default `true`, so machines without usable Vulkan still start.

Fixed scene rules:

| Area | Decision |
| --- | --- |
| GI | `LightmapGI`, `directional = true`, `environment_mode = ENVIRONMENT_MODE_DISABLED` (added by verifier: `interior` alone does not keep environment light out of the bake, section 2.2), `interior = true`, `bounces = 3`, `specular_intensity = 0.5`, `generate_probes_subdiv = GENERATE_PROBES_SUBDIV_8`, `max_texture_size = 4096`, external `.lmbake`. One node per room or chunk, never more than 8 visible. |
| Lights | Fill lights `BAKE_STATIC` with `shadow_enabled = false` and `light_size` for baked penumbra. One or two key lights per room `BAKE_DYNAMIC` with shadows. All lights neutral white. |
| Reflections | One `ReflectionProbe` per room: `UPDATE_ONCE`, `box_projection = true`, `interior = true`, `enable_shadows = true`, registered layer removed from `cull_mask`. |
| Environment | `background_mode = BG_COLOR` black, `ambient_light_source = AMBIENT_SOURCE_COLOR` with a low energy (it reaches only objects outside lightmap and probe coverage; probe-lit props did not visibly receive it in the test **[V-local]**), `reflected_light_source` left at its default, `tonemap_mode = TONE_MAPPER_AGX`, `tonemap_agx_white = 16.29`, `tonemap_agx_contrast = 1.25` as starting values, `adjustment_enabled = true` with a 33-per-side 3D LUT in `adjustment_color_correction`. |
| Materials | `dot_static.gdshader` and `dot_registered.gdshader` only (plus glass and decal variants). Materials on mesh surfaces, not `material_override`. |
| Mirrors | Method B node, one recursion level, own linear-tonemap `Environment`, `use_hdr_2d = true`, same MSAA as the main viewport, disabled when not visible. |
| Grain and vignette | `CanvasLayer` + `ColorRect` + `canvas_item` shader with `blend_mul`. |
| Render layers | 1 static world, 2 registered objects, 3 other dynamic props, 9 first-person arms (main camera only), 10 mirror surfaces, 11 player body (mirror cameras only). |

### 11.2 Per-tier values

Low targets the dev machine class (Ryzen 5 4500U integrated graphics) at 1080p output. High targets a mid or high desktop GPU at 1440p. Every High-tier performance expectation is **[UNVERIFIED]**; the Low column was measured in the test room (section 1.2) and real levels will cost more.

| Setting (exact API) | Low | High |
| --- | --- | --- |
| `Viewport.scaling_3d_mode` | `SCALING_3D_MODE_FSR` (1) | `SCALING_3D_MODE_FSR2` (2) |
| `Viewport.scaling_3d_scale` | 0.5 at 1080p, 0.67 at 720p | 1.0 at 1440p, 0.77 at 4K |
| `Viewport.fsr_sharpness` | 0.2 | 0.2 |
| `Viewport.screen_space_aa` | `SCREEN_SPACE_AA_FXAA` (1) | `SCREEN_SPACE_AA_SMAA` (2) |
| `Viewport.use_taa` | `false` | ignored under FSR 2.2; `true` if the player picks bilinear scaling |
| `Viewport.msaa_3d` | `MSAA_DISABLED` | `MSAA_DISABLED` (2x optional) |
| `Viewport.use_debanding` | `true` | `true` |
| `Viewport.mesh_lod_threshold` | 2.0 | 1.0 |
| `Viewport.anisotropic_filtering_level` | `ANISOTROPY_4X` | `ANISOTROPY_16X` |
| `Environment.ssao_enabled` | `true` | `true` |
| `RenderingServer.environment_set_ssao_quality(q, half, 0.5, blur, 50, 300)` | `ENV_SSAO_QUALITY_LOW`, half `true`, blur 2 | `ENV_SSAO_QUALITY_HIGH`, half `false`, blur 2 |
| `Environment.ssil_enabled` | `false` | `true` (`ENV_SSIL_QUALITY_MEDIUM`, half `true`) |
| `Environment.ssr_enabled` | `false` | `true`, `ssr_max_steps = 64` |
| `RenderingServer.environment_set_ssr_half_size()` | n/a | `false` (full size) |
| `Environment.glow_enabled` | `true` | `true` |
| `RenderingServer.environment_glow_set_use_bicubic_upscale()` | `false` | `true` |
| `Environment.volumetric_fog_enabled` | `false`; use `fog_enabled` with `FOG_MODE_DEPTH` | `true` |
| `RenderingServer.environment_set_volumetric_fog_volume_size(size, depth)` | n/a | 64, 64 (96, 96 on strong GPUs) |
| `RenderingServer.positional_soft_shadow_filter_set_quality()` | `SHADOW_QUALITY_SOFT_LOW` | `SHADOW_QUALITY_SOFT_MEDIUM` |
| `Viewport.positional_shadow_atlas_size` (root) | 2048 | 4096 |
| Key light `light_size` (PCSS) | 0.0 | 0.05 to 0.15 |
| Shadowed real-time lights in view | at most 2 | at most 4 |
| Real-time `AreaLight3D` | none (baked only) | at most 1 hero light |
| `RenderingServer.lightmaps_set_bicubic_filter()` | `true` (0.46 ms; first thing to drop) | `true` |
| Mirror `res_scale` | 0.5 | 1.0 |
| Mirror `SubViewport.positional_shadow_atlas_size` | 0 (no real-time shadows in reflections) | 2048 |
| Active mirrors | 1 | 2 |
| `ReflectionProbe` | Once, 256 px atlas | Once, `reflection_atlas/reflection_size = 512` |
| Compositor effects | none | transfer effects (depth-aware) |
| Frame target | 60 fps in simple rooms, 30 fps floor | 60 fps or better |
| Measured on the dev iGPU, test room | 15.1 ms at 1080p (FSR 1.0 at 0.5, FXAA, SSAO, glow, mirror 0.5) | 35.2 ms at 720p for a comparable stack with TAA, which is why it is not the Low tier |

A Medium tier falls out naturally: Low plus SMAA, SSR at half size, PCSS off, mirror `res_scale` 0.75.

Tier application sketch. Every call below exists in 4.8 with this signature **[V-local]** class dump; the function as a whole was not run **[UNVERIFIED]**.

```gdscript
func apply_tier(high: bool, root_vp: Viewport, env: Environment) -> void:
	root_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if high else Viewport.SCALING_3D_MODE_FSR
	root_vp.scaling_3d_scale = 1.0 if high else 0.5
	root_vp.fsr_sharpness = 0.2
	root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if high else Viewport.SCREEN_SPACE_AA_FXAA
	root_vp.use_taa = false
	root_vp.msaa_3d = Viewport.MSAA_DISABLED
	root_vp.use_debanding = true
	root_vp.mesh_lod_threshold = 1.0 if high else 2.0
	root_vp.positional_shadow_atlas_size = 4096 if high else 2048
	env.ssao_enabled = true
	RenderingServer.environment_set_ssao_quality(
			RenderingServer.ENV_SSAO_QUALITY_HIGH if high else RenderingServer.ENV_SSAO_QUALITY_LOW,
			not high, 0.5, 2, 50.0, 300.0)
	env.ssil_enabled = high
	env.ssr_enabled = high
	RenderingServer.environment_set_ssr_half_size(not high)
	env.glow_enabled = true
	RenderingServer.environment_glow_set_use_bicubic_upscale(high)
	env.volumetric_fog_enabled = high
	env.fog_enabled = not high
	RenderingServer.positional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if high else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.lightmaps_set_bicubic_filter(true)
```

Apply tiers behind a loading screen: switching FSR 2.2, TAA or MSAA changes pipeline features (section 8).

---

## 12. What must be produced offline

| # | Artifact | Tool and where it can run | Output | Notes |
| --- | --- | --- | --- | --- |
| 1 | Lightmap UV2 | Godot import (`meshes/light_baking` = Static Lightmaps, `meshes/lightmap_texel_size`). CPU work; should run under `--headless --import` on the 32-core server (`--import` exists **[V-local]** `--help`; a full headless import of this project's assets was not tried **[UNVERIFIED]**) | UV2 in imported meshes, `*.unwrap_cache` | Commit the unwrap caches. |
| 2 | Lightmaps and light probes | Godot editor with a GPU: the Bake Lightmaps button, or the CLI plugin in 2.4. **Not headless.** | `<level>.lmbake`, `<level>.exr` (+ `.import`) per `LightmapGI` | About 8 MB of VRAM per 1024x1024 directional slice pair. Rebake after any static geometry, static light or static material change. Store with Git LFS. |
| 3 | Reflection probes | Not offline. Captured at level load (`UPDATE_ONCE`). | none | Budget a few frames after load; hide behind the loading screen. |
| 4 | Occluders | Editor "Bake Occluders" (CPU), or hand-placed primitive occluders | `Occluder3D` resources in the level scene | No scripted bake entry point in 4.8. |
| 5 | Mesh LODs and shadow meshes | Godot import, automatic. CPU; server-friendly | Inside imported mesh resources | |
| 6 | Texture compression and mipmaps | Godot import (`--headless --import`). CPU; server-friendly | `.ctex` in `.godot/imported` | Set the roughness limiter source normal map at import for ORM textures. |
| 7 | Material conversion to the master shader | `EditorScenePostImport` script at import | `ShaderMaterial` resources | Section 9.4. |
| 8 | Compiled shaders | Export with "Shader Baker > Enabled". Needs a GPU session, not `--headless` | Inside the PCK | Pipelines still compile on the player's machine; keep the boot warm-up scene. |
| 9 | Color grading LUT | Any image editor, starting from the neutral 33-per-side template in the docs | Texture3D import | |
| 10 | Grain and noise textures (optional) | Offline generator | Texture2D | A hash in the shader also works and needs no asset. |
| 11 | Light cookies (optional) | Image editor | `Light3D.light_projector` textures | Omni and spot only. |

Suggested split of machines: asset import, texture compression, LOD and UV2 on the 32-core server; lightmap bakes and the final export on a machine with a GPU. On the dev laptop a 200 square metre room at 20 texels per metre takes 1 to 1.5 minutes at High quality.

---

## 13. Risks and open questions

1. **Driver on the dev machine.** The AMD Vulkan driver reports 1.2.133, which is old. D3D12 does not work at all and one lightmap bake lost the device. Updating the driver may change both. Until then: Vulkan only, reduced `bake_performance` values.
2. **`camera_set_xr_projections` is an XR feature labelled experimental.** It worked for an oblique mirror on an ordinary SubViewport in 4.8.0, but it is not documented for that use. Culling with an oblique matrix was correct in the test scenes; screen-space effects inside the mirror view were not tested. Mitigation: frustum method kept as a switchable fallback, marker test in CI.
3. **CLI lightmap baking depends on an editor internal** (`LightmapGIEditorPlugin._bake`). It can change in any release. Mitigation: pin the editor version for bakes; keep manual baking documented.
4. **No headless bake.** If lightmaps should be built by CI, the CI runner needs a GPU or an untested software Vulkan driver.
5. **High tier is unmeasured.** All iGPU numbers are solid; nothing was run on a discrete GPU.
6. **The test room is not a level.** No textures, few draw calls. Texture sampling, normal mapping and real geometry counts will raise every number. Re-run `t7_bench.gd`-style measurements on the first real room before locking tier values.
7. **Dynamic objects cast no shadow on surfaces lit only by `BAKE_STATIC` lights.** Rooms need at least one real-time shadowed key light near interactive objects, or props will look pasted on. This constrains lighting design.
8. **Stencil is experimental** and may change in a minor version. Use it only for optional highlights.
9. **Instance-uniform limit** is silent until about the 4,096th instance (exact count in 5.1); then objects render with wrong values and the log fills with errors. The raised buffer size and the static/registered shader split both guard against it.
10. **First-run frame rate.** New pipelines run through slower ubershaders for several seconds (17.5 ms versus 8.5 ms measured). Without the boot warm-up scene the first room of a fresh install will feel slow.
11. **Mirrors multiply shadow cost.** Each mirror viewport redraws shadow maps (669 to 1,821 draw calls in the test). Low tier turns reflected shadows off.
12. **Not tested:** OIDN denoiser, `AreaLight3D` in the lightmapper, texture streaming, DOF cost, FSR 2.2 ghosting on the chroma flow effect, volumetric fog with lightmaps, two-level mirror recursion, the import-time material converter.
13. **Added by verifier: `LightmapGI.interior` does not keep environment light out of bakes in 4.8.0.** A sky or colored background, or the editor's preview sky in a scene without a `WorldEnvironment`, is baked into the lightmap and tints it. In a monochrome world that is a visible error. Every `LightmapGI` node must set `environment_mode = ENVIRONMENT_MODE_DISABLED`; add a check for it to the bake plugin.
14. **Added by verifier: the CLI bake gives no failure signal.** The plugin in 2.4 always quits with code 0, and the failed `--headless` run also exited 0. A build script must check that the `.exr` and `.lmbake` were rewritten, or search the log for `BAKE_ERROR` and `ERROR:`.

---

## 14. Sources

Official documentation, 4.8 branch:

- Lightmap GI: https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_lightmap_gi.html
- GI overview and comparison: https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/introduction_to_global_illumination.html
- SDFGI: https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_sdfgi.html
- VoxelGI: https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_voxel_gi.html
- Reflection probes: https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/reflection_probes.html
- Environment and post-processing: https://docs.godotengine.org/en/4.8/tutorials/3d/environment_and_post_processing.html
- Lights and shadows: https://docs.godotengine.org/en/4.8/tutorials/3d/lights_and_shadows.html
- 3D antialiasing: https://docs.godotengine.org/en/4.8/tutorials/3d/3d_antialiasing.html
- Resolution scaling: https://docs.godotengine.org/en/4.8/tutorials/3d/resolution_scaling.html
- Occlusion culling: https://docs.godotengine.org/en/4.8/tutorials/3d/occlusion_culling.html
- Mesh LOD: https://docs.godotengine.org/en/4.8/tutorials/3d/mesh_lod.html
- Visibility ranges: https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html
- StandardMaterial3D (stencil section): https://docs.godotengine.org/en/4.8/tutorials/3d/standard_material_3d.html
- Pipeline compilations and shader baker: https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html
- Compositor: https://docs.godotengine.org/en/4.8/tutorials/rendering/compositor.html
- Spatial shader reference: https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html
- Shading language (global and per-instance uniforms): https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html
- Class reference: [LightmapGI](https://docs.godotengine.org/en/4.8/classes/class_lightmapgi.html), [Environment](https://docs.godotengine.org/en/4.8/classes/class_environment.html), [Viewport](https://docs.godotengine.org/en/4.8/classes/class_viewport.html), [Camera3D](https://docs.godotengine.org/en/4.8/classes/class_camera3d.html), [RenderingServer](https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html), [ProjectSettings](https://docs.godotengine.org/en/4.8/classes/class_projectsettings.html), [Light3D](https://docs.godotengine.org/en/4.8/classes/class_light3d.html), [AreaLight3D](https://docs.godotengine.org/en/4.8/classes/class_arealight3d.html), [ReflectionProbe](https://docs.godotengine.org/en/4.8/classes/class_reflectionprobe.html), [GeometryInstance3D](https://docs.godotengine.org/en/4.8/classes/class_geometryinstance3d.html), [CompositorEffect](https://docs.godotengine.org/en/4.8/classes/class_compositoreffect.html), [ResourceImporterScene](https://docs.godotengine.org/en/4.8/classes/class_resourceimporterscene.html), [OccluderInstance3D](https://docs.godotengine.org/en/4.8/classes/class_occluderinstance3d.html)

Release pages and upstream tracking:

- Godot 4.8: https://godotengine.org/releases/4.8/
- Godot 4.7: https://godotengine.org/releases/4.7/
- Godot 4.6: https://godotengine.org/releases/4.6/
- HDDAGI pull request (open): https://github.com/godotengine/godot/pull/119869
- Proposal to expose `LightmapGI.bake()` (open): https://github.com/godotengine/godot-proposals/issues/8656
- Forum, headless lightmap baking: https://forum.godotengine.org/t/is-it-possible-to-bake-lightmapgi-node-using-headless-godot-editor/129607

Local evidence (scratch directory `C:/Users/최재원/AppData/Local/Temp/claude/s/380161780023/scratchpad/rendering/`):

| File | What it shows |
| --- | --- |
| `extension_api.json`, `doctool/` | 4.8 API dumped from the binary |
| `docs_raw/` | Raw 4.8 documentation pages used for quotes |
| `proj/t1_stencil.gd`, `t1.log` | Stencil shader syntax |
| `proj/t2_instance_uniforms.gd`, `out/inst_20000.png` | Instance uniform scale test and limit |
| `proj/planar_mirror.gd`, `planar_mirror_oblique.gd`, `t3b_mirror_verify.gd`, `t3c_mirror_hdr.gd`, `out/verify_*.png` | Mirror correctness and color pipeline |
| `proj/t5_post.gd`, `post_grade.gd`, `grain_overlay.gdshader`, `out/post_*.png` | Compositor effect, overlays, reflection probe cost |
| `proj/t7_bench.gd`, `out/bench_720p_stable.txt`, `out/bench_1080p_stable.txt`, `t7_d3d12.log` | Feature cost matrix, 1080p run, D3D12 failure |
| `proj/addons/dot_bake/`, `gen_bake_scene.gd`, `bake_windowed.log`, `bake_headless.log`, `bake_high.log`, `bake_high2.log` | CLI bake, headless failure, bake timings (66.8 s and 93.1 s). The log of the device-lost attempt was overwritten by the next run and survives only in the session transcript |
| `proj/t8_lightmap_runtime.gd`, `t8b.gd`, `exr_stats.gd`, `probe_stats.gd`, `out/lm_*.png` | Baked versus real-time cost, neutral bake, probe contents, first-run transient |
| `proj/gen_shadow_test.gd`, `check_shadow_test.gd` | Shadowless static light still bakes shadows |
| `proj/shaders/`, `t9_include.gd` | Master shader variants compile; global uniform set |

---

## Verification

Verifier pass, 2026-12-21, same machine and binary (`4.8.stable.official.6b1d9928d`). The aim was to refute the eight claims the architecture leans on most.

Method:

- Independent test scenes in `C:/Users/최재원/AppData/Local/Temp/claude/s/380161780023/scratchpad/rendering-verify/` (`proj/` holds the project, logs sit next to it).
- The code blocks of this report were cut out of this file and run unmodified: the Method B mirror node and shader (3.3), the bake plugin (2.4), the master shader include with both variants (9.3), and `apply_tier` (11.2).
- API facts were read from the binary with `ClassDB` (`api_check.log`), not from the earlier dump.
- Documentation claims were re-fetched from the live 4.8 documentation, the release pages and GitHub.

### Verdicts

| # | Claim | Verdict | Evidence |
| --- | --- | --- | --- |
| 1 | A planar mirror built on `RenderingServer.camera_set_xr_projections()` with an oblique near plane works on an ordinary `SubViewport`. The method is new in 4.8 and experimental. (0, 3.3) | **Confirmed** | `v_mirror.gd`: the oblique view was compared with a plain-projection view from the same reflected camera in a room with nothing behind the mirror plane, lit by 3 shadowed spots, 2 shadowed omnis and 32 clustered omnis. From four camera positions (frontal, grazing, 0.4 m from the glass, far) at most 0.032 % of 921,600 pixels differed by more than 8/255. Marker error was 0.03 to 0.81 px on a flat mirror and 0.08 to 0.84 px on a mirror tilted about three axes. A box 1.2 m behind the mirror added 0 pixels to the oblique view and 1,448 to 116,472 pixels to the unclipped one (`v_mirror_flat.log`, `v_mirror_tilt.log`). The method is in the 4.8 binary with the stated signature and is absent from the [4.7 class reference](https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html). The [4.8 release page](https://godotengine.org/releases/4.8/) marks "multi-layer projection camera" as experimental with "Not all effects are supported yet". It does not name the method, and says the feature "paves the way for supporting custom camera projections", so the link between the release note and this API is an inference. |
| 2 | `LightmapGI.bake()` is not script-exposed. The plugin in 2.4 bakes from a windowed editor started on the command line. `--headless` fails. (0, 2.4) | **Confirmed** | `ClassDB.class_has_method("LightmapGI", "bake")` is `false`. Twelve windowed bakes with the plugin exactly as printed in 2.4 wrote `.exr` and `.lmbake` files and exited 0; the six that were timed took 9 to 38 s each including editor start (`bake_*.log`). The headless run failed with `BAKE_ERROR_CANT_CREATE_IMAGE` at `scene/3d/lightmap_gi.cpp:1131` and wrote no `.exr` (`bake_headless.log`). [Proposal #8656](https://github.com/godotengine/godot-proposals/issues/8656) is open; its latest comment (2026-05-27) describes the same `_bake` hack. New caveat: the failed headless run also exited 0 (risk 14). |
| 3 | At the default buffer size only 4,095 instances may use a shader with instance uniforms, and `buffer_size=262144` allows 16,384. (0, 5.1, 11.1) | **Confirmed, numbers corrected** | The limit, the error text, the fact that it applies when no value was set, and the fact that shaders without instance uniforms are exempt all reproduced. The exact counts were off by one because global uniforms share the buffer: 4,096 with no global uniforms, 4,095 with 1 to 16 global floats, 4,094 with 17; at `262144`, 16,384 with none and 16,383 with four (`inst_results.txt`). |
| 4 | The lightmap baker evaluates the custom master shader (`ALBEDO`, `EMISSION`) and ignores per-instance uniform values. (0, 2.6, 9.2) | **Confirmed** | Red wall, same room, four bakes. Per-instance `chroma = 1.0` gave an `.exr` byte-identical to `chroma = 0`. Material-level `chroma = 1.0` gave an `.exr` byte-identical to a red `StandardMaterial3D` (37.6 % of lit texels red-dominant). A panel whose only light is `EMISSION` from the master shader lit the room with no `Light3D` present (`vb_stats.log`). |
| 5 | `LightmapGI.interior = true` makes the bake ignore sky and environment lighting. (2.2, 11.1) | **Refuted** | The documentation says so; the 4.8.0 binary did not do it. Bakes with `interior` on and off were byte-identical in two set-ups. A red `WorldEnvironment` background produced a red-dominant lightmap, and a scene with no `WorldEnvironment` received blue environment light on 61.8 % of lit texels. Only `environment_mode = ENVIRONMENT_MODE_DISABLED`, or a black environment with ambient light disabled, gave a neutral bake (`env_stats.log`, table in 2.2). |
| 6 | A `BAKE_STATIC` light with `shadow_enabled = false` still bakes shadows. Dynamic objects cast no real-time shadow on baked surfaces under static lights. Probes hold indirect light only. (0, 2.5) | **Confirmed** | An omni light baked with `shadow_enabled` off and on gave byte-identical `.exr` files. The floor under a blocker read 0.298 against 0.659 beside it with three bounces (`vb_shadow_check.log`). The other two statements are quoted in the live [lightmap tutorial](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_lightmap_gi.html). |
| 7 | Projects created in the 4.6+ editor default to `d3d12` on Windows. Direct3D 12 fails on the dev iGPU. Pin `vulkan`; `fallback_to_d3d12` defaults to `true`. (0, 1.4, 11.1) | **Confirmed, with a nuance** | The engine default of `rendering/rendering_device/driver.windows` is `"vulkan"` and `fallback_to_d3d12` is `true` (`api_check.log`). The [4.6-dev5 article](https://godotengine.org/article/dev-snapshot-godot-4-6-dev-5/) says the Direct3D 12 default "will only impact new projects created in 4.6-dev5 or later". Locally, the mirror test scene under `--rendering-driver d3d12` died in 4 s with exit code 139 and 13 `0x887a0005` errors (`d3d12_mirror.log`). A 100-box scene with no shadows rendered without errors (`d3d12_simple.log`), so "nothing rendered" is not true of every scene. Still one machine and one driver version. |
| 8 | No full-screen chroma mask pass is possible: stencil is readable only in the transparent pass, stencil writers are always drawn in the transparent pass, compositor effects cannot get the main stencil buffer, and they run before built-in post-processing and before upscaling. (0, 4, 6.2, 9.1) | **Confirmed** | Live [spatial shader reference](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html): "You can only read from the stencil buffer in the transparent pass" and "the main renderer's stencil buffer can't be copied to a custom texture". Live [StandardMaterial3D page](https://docs.godotengine.org/en/4.8/tutorials/3d/standard_material_3d.html): "Materials that write to the stencil buffer are always drawn in the transparent pass". Class reference in the binary for `EFFECT_CALLBACK_TYPE_POST_TRANSPARENT`: "before any built-in post-processing effects". Live [compositor tutorial](https://docs.godotengine.org/en/4.8/tutorials/rendering/compositor.html): "upscaling happens after our post processes have run". |

### Corrections made in this file

Each is marked "Corrected by verifier" or "Added by verifier" where it occurs.

- Sections 0, 2.2, 2.6, 11.1 and 13: `interior = true` does not keep environment light out of a bake. `environment_mode = ENVIRONMENT_MODE_DISABLED` is now a required `LightmapGI` setting. "Baked light is guaranteed neutral" was narrowed to bounce light from registered objects.
- Sections 0, 1.4, 5.1, 11.1 and 13: instance limit counts (4,096 blocks at the default size, minus the blocks used by global uniforms; 16,383 instances at `262144` in this project).
- Section 13: two risks added (13 and 14).

### Further spot checks, all confirmed

- HDDAGI is not in 4.8: `Environment` has no `hddagi` property, and [pull request #119869](https://github.com/godotengine/godot/pull/119869) "Upgrade SDFGI to HDDAGI" is open with milestone 4.x and activity on 2026-12-17.
- VoxelGI: the live page says static meshes with custom shaders "will be considered to be pure black, only acting as light blockers". It adds that the Dynamic bake mode makes VoxelGI take custom shaders into account, at a performance cost.
- Upscalers: `Viewport.Scaling3DMode` holds exactly `BILINEAR`, `FSR`, `FSR2`, `METALFX_SPATIAL`, `METALFX_TEMPORAL` and `NEAREST`. The resolution scaling page says the Use TAA setting "is ignored when FSR2 is used".
- Shader Baker: available "since Godot 4.5", "not supported when exporting a project using the `--headless`" argument, and "not a replacement for pipeline precompilation" ([pipeline compilations](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html)).
- "Godot is limited to rendering 8 LightmapGI nodes at once" (live lightmap tutorial).
- `apply_tier` (11.2) ran for both tiers with no errors (`v_tier.log`). Its **[UNVERIFIED]** label in 11.2 can be dropped for "does it run"; its performance on a discrete GPU remains unmeasured.
- The master shader include and both variants (9.3) compiled and were used in every `vb_*` bake.
- `rendering/lights_and_shadows/multi_bounce_occlusion/enabled` is `false` as an engine default and is written as `true` only into new projects, so the explicit entry in 11.1 is needed.

### Not re-verified

- No frame time in section 1 was measured again. The 15.13 ms Low figure matches `rendering/t7_1080.log`, which is a Vulkan run.
- `rendering/out/bench_720p_d3d12.txt` is byte-identical to `bench_1080p_stable.txt`. It is a stale Vulkan result, not Direct3D 12 data. No number in this report comes from it.
- Mirror Method A (frustum), the `use_hdr_2d` color result (3.4), mirror cost figures, reflection probe costs, the first-run transient, and the GDScript `CompositorEffect` were not re-run.
- Everything about the High tier on a discrete GPU remains **[UNVERIFIED]**.
