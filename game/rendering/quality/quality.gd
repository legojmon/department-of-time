class_name Quality
extends RefCounted
## Rendering quality tiers and how they are applied (docs/tech/CONTRACTS.md section 7).
##
## Values come from the measured presets in docs/tech/research/spike.md section 7 and the
## per-tier table in rendering.md section 11.2. Where the two disagree, the value measured on
## the target GPU wins and the choice is noted next to the setting in [method settings].
## [br][br]
## Environments are authored with every effect the room wants (SSAO, SSIL, SSR, glow,
## volumetric fog); a tier only switches effects off. The authored state is remembered in the
## environment's metadata on the first [method apply], so tiers can be changed back and forth.
## A room that wants volumetric fog gets plain depth fog on tiers without it, at the density
## in the metadata [constant META_FALLBACK_FOG_DENSITY].

enum Tier { LOW, DEFAULT, HIGH }

## Group of the one or two shadowed key lights per room; their PCSS size follows the tier.
const KEY_LIGHT_GROUP: StringName = &"key_lights"
## Environment metadata: exponential depth-fog density used when volumetric fog is off.
const META_FALLBACK_FOG_DENSITY: StringName = &"dot_fallback_fog_density"
## Environment metadata written by [method apply]: the authored switches.
const META_AUTHORED: StringName = &"dot_authored"

## The tier last applied by [method apply]; mirrors read it every frame.
static var current_tier: Tier = Tier.DEFAULT


## Every value of [param tier], by name. Units: pixels for sizes and caps, metres for the key
## light size.
static func settings(tier: Tier) -> Dictionary[StringName, Variant]:
	match tier:
		Tier.LOW:
			return {
				# rendering.md 11.2: FSR 1.0 at 0.5 (1080p) / 0.67 (720p), FXAA, no MSAA.
				&"scaling_mode": Viewport.SCALING_3D_MODE_FSR,
				&"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
				&"msaa_3d": Viewport.MSAA_DISABLED,
				&"mesh_lod_threshold": 2.0,
				&"anisotropy": Viewport.ANISOTROPY_4X,
				# spike 7.2: Soft Very Low, atlas 2048.
				&"shadow_atlas": 2048,
				&"soft_shadows": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
				&"key_light_size": 0.0,
				# rendering.md 11.2 keeps SSAO on Low (half size, low quality); with the
				# half-resolution FSR buffer it costs a fraction of spike 7.2's native SSAO.
				&"ssao": true,
				&"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_LOW,
				&"ssao_half": true,
				&"ssil": false,
				&"ssr": false,
				&"ssr_half": true,
				&"glow": true,
				&"glow_bicubic": false,
				&"volumetric_fog": false,
				&"volumetric_size": 32,
				# spike 7.2: bicubic lightmap sampling off (0.46 ms, the first thing to drop).
				&"lightmap_bicubic": false,
				&"mirror_max_height": 360,
				&"mirror_density": 0.5,
				&"mirror_shadow_atlas": 0,
				&"mirror_ssao": false,
				&"mirror_lod_threshold": 4.0,
				&"max_active_mirrors": 1,
			}
		Tier.HIGH:
			return {
				# spike 7.3: native resolution, MSAA 4x + SMAA (rendering.md 11.2 proposes FSR
				# 2.2 instead; untested for ghosting on the colour flow, so not used).
				&"scaling_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				&"screen_space_aa": Viewport.SCREEN_SPACE_AA_SMAA,
				&"msaa_3d": Viewport.MSAA_4X,
				&"mesh_lod_threshold": 1.0,
				&"anisotropy": Viewport.ANISOTROPY_16X,
				&"shadow_atlas": 4096,
				&"soft_shadows": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
				&"key_light_size": 0.12,
				# rendering.md 11.2: SSAO high at full size, SSIL medium half, SSR full size.
				&"ssao": true,
				&"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_HIGH,
				&"ssao_half": false,
				&"ssil": true,
				&"ssr": true,
				&"ssr_half": false,
				&"glow": true,
				&"glow_bicubic": true,
				&"volumetric_fog": true,
				&"volumetric_size": 64,
				&"lightmap_bicubic": true,
				# spike 7.3: mirror cap 900-1080 px and SSAO kept in the mirror.
				&"mirror_max_height": 1080,
				&"mirror_density": 1.0,
				&"mirror_shadow_atlas": 2048,
				&"mirror_ssao": true,
				&"mirror_lod_threshold": 1.0,
				&"max_active_mirrors": 2,
			}
		_:
			return {
				# spike 7.1: 3D buffer capped at 720 lines with bilinear scaling, FXAA.
				&"scaling_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				&"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
				&"msaa_3d": Viewport.MSAA_DISABLED,
				&"mesh_lod_threshold": 1.0,
				&"anisotropy": Viewport.ANISOTROPY_4X,
				&"shadow_atlas": 4096,
				&"soft_shadows": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
				&"key_light_size": 0.0,
				&"ssao": true,
				&"ssao_quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
				&"ssao_half": true,
				&"ssil": false,
				&"ssr": false,
				&"ssr_half": true,
				&"glow": true,
				&"glow_bicubic": false,
				# spike 7.1: rooms that need haze get volumetric fog at 32^3 (+0.6 ms).
				&"volumetric_fog": true,
				&"volumetric_size": 32,
				# Spike 7.1 keeps bicubic lightmap sampling here, but calls it the first thing
				# to drop: in the lookdev chamber it costs 1.6 of 21 ms (16 texture reads per
				# pixel instead of 4) and at 20 texels/m bilinear shows no difference.
				&"lightmap_bicubic": false,
				&"mirror_max_height": 540,
				&"mirror_density": 1.0,
				&"mirror_shadow_atlas": 2048,
				&"mirror_ssao": false,
				&"mirror_lod_threshold": 2.0,
				&"max_active_mirrors": 1,
			}


## 3D resolution scale of [param tier] for an output [param height] in pixels.
## Low: FSR 1.0 at 0.67 up to 720 lines, 0.5 from 1080 lines (rendering.md 11.2), in between
## the 3D buffer stays near 482-540 lines. Default: the 3D buffer is capped at 720 lines
## (spike 7.1). High: native, 0.77 at 4K (rendering.md 11.2).
static func scale_for(tier: Tier, height: int) -> float:
	var h: float = float(maxi(height, 1))
	match tier:
		Tier.LOW:
			if h <= 720.0:
				return 0.67
			if h >= 1080.0:
				return 0.5
			return clampf(lerpf(0.67, 0.5, (h - 720.0) / 360.0), 0.5, 0.67)
		Tier.HIGH:
			return 0.77 if h >= 2160.0 else 1.0
		_:
			return minf(1.0, 720.0 / h)


## Applies [param tier] to [param viewport] (normally the root window), to
## [param environment] (may be null) and to the renderer-wide switches, and remembers it in
## [member current_tier].
static func apply(tier: Tier, viewport: Viewport, environment: Environment) -> void:
	var s: Dictionary[StringName, Variant] = settings(tier)
	current_tier = tier
	if viewport != null:
		_apply_viewport(tier, s, viewport)
	_apply_renderer(s)
	if environment != null:
		apply_environment(tier, environment)


## Applies the environment part of [param tier] to [param environment] only.
static func apply_environment(tier: Tier, environment: Environment) -> void:
	var s: Dictionary[StringName, Variant] = settings(tier)
	var authored: Dictionary = authored_state(environment)
	var wants_volumetric: bool = authored[&"volumetric_fog"]
	var volumetric: bool = wants_volumetric and s[&"volumetric_fog"]
	environment.ssao_enabled = authored[&"ssao"] and s[&"ssao"]
	environment.ssil_enabled = authored[&"ssil"] and s[&"ssil"]
	environment.ssr_enabled = authored[&"ssr"] and s[&"ssr"]
	environment.glow_enabled = authored[&"glow"] and s[&"glow"]
	environment.sdfgi_enabled = false
	environment.volumetric_fog_enabled = volumetric
	environment.fog_enabled = authored[&"fog"] or (wants_volumetric and not volumetric)
	if wants_volumetric and not volumetric:
		var density: Variant = environment.get_meta(META_FALLBACK_FOG_DENSITY, 0.0)
		if density is float and density > 0.0:
			environment.fog_density = density
	elif authored[&"fog"]:
		environment.fog_density = authored[&"fog_density"]


## The switches [param environment] was authored with, recorded in its metadata the first
## time it is asked for.
static func authored_state(environment: Environment) -> Dictionary:
	if environment.has_meta(META_AUTHORED):
		var saved: Variant = environment.get_meta(META_AUTHORED)
		if saved is Dictionary:
			return saved
	var state: Dictionary = {
		&"ssao": environment.ssao_enabled,
		&"ssil": environment.ssil_enabled,
		&"ssr": environment.ssr_enabled,
		&"glow": environment.glow_enabled,
		&"volumetric_fog": environment.volumetric_fog_enabled,
		&"fog": environment.fog_enabled,
		&"fog_density": environment.fog_density,
	}
	environment.set_meta(META_AUTHORED, state)
	return state


## Sets the PCSS size of every light in [constant KEY_LIGHT_GROUP] under [param tree].
static func apply_key_lights(tier: Tier, tree: SceneTree) -> void:
	if tree == null:
		return
	var size: float = settings(tier)[&"key_light_size"]
	for node: Node in tree.get_nodes_in_group(KEY_LIGHT_GROUP):
		if node is Light3D:
			(node as Light3D).light_size = size


## Output height in pixels of [param viewport]: the window size for a window, the render
## target size for a sub-viewport.
static func output_height(viewport: Viewport) -> int:
	if viewport is Window:
		return (viewport as Window).size.y
	if viewport is SubViewport:
		return (viewport as SubViewport).size.y
	return int(viewport.get_visible_rect().size.y)


static func _apply_viewport(
	tier: Tier, s: Dictionary[StringName, Variant], viewport: Viewport
) -> void:
	var scale: float = scale_for(tier, output_height(viewport))
	viewport.scaling_3d_mode = s[&"scaling_mode"]
	if tier == Tier.HIGH and scale < 1.0:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	viewport.scaling_3d_scale = scale
	viewport.fsr_sharpness = 0.2
	viewport.screen_space_aa = s[&"screen_space_aa"]
	viewport.msaa_3d = s[&"msaa_3d"]
	viewport.use_taa = false
	viewport.use_debanding = true
	viewport.mesh_lod_threshold = s[&"mesh_lod_threshold"]
	viewport.anisotropic_filtering_level = s[&"anisotropy"]
	viewport.positional_shadow_atlas_size = s[&"shadow_atlas"]


static func _apply_renderer(s: Dictionary[StringName, Variant]) -> void:
	var soft: RenderingServer.ShadowQuality = s[&"soft_shadows"]
	var bicubic_lightmap: bool = s[&"lightmap_bicubic"]
	var bicubic_glow: bool = s[&"glow_bicubic"]
	var ssao_quality: RenderingServer.EnvironmentSSAOQuality = s[&"ssao_quality"]
	var ssao_half: bool = s[&"ssao_half"]
	var ssr_half: bool = s[&"ssr_half"]
	var fog_size: int = s[&"volumetric_size"]
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.lightmaps_set_bicubic_filter(bicubic_lightmap)
	RenderingServer.environment_glow_set_use_bicubic_upscale(bicubic_glow)
	RenderingServer.environment_set_ssao_quality(ssao_quality, ssao_half, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(
		RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0
	)
	RenderingServer.environment_set_ssr_half_size(ssr_half)
	RenderingServer.environment_set_volumetric_fog_volume_size(fog_size, fog_size)
