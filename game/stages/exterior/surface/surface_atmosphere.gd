class_name SurfaceAtmosphere
extends RefCounted
## Sky, fog, the one light and the shafts of light of the frozen street.

const SKY_SHADER: String = "res://stages/exterior/shaders/exterior_sky.gdshader"
const CARD_SHADER: String = "res://stages/exterior/shaders/exterior_card.gdshader"
## Grey of the haze on the horizon; the fog and the skyline fade to it.
const HAZE_GREY: float = 0.46


## The environment of the street: overcast sky with its break, depth fog, no real-time GI.
static func environment() -> Environment:
	var sky_material: ShaderMaterial = ShaderMaterial.new()
	sky_material.shader = load(SKY_SHADER) as Shader
	sky_material.set_shader_parameter(&"cloud_noise", load(ExteriorKit.NOISE_TEXTURE))
	sky_material.set_shader_parameter(&"sun_dir", SurfacePlan.SUN_DIRECTION)
	sky_material.set_shader_parameter(&"horizon", HAZE_GREY)
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_white = 8.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(HAZE_GREY, HAZE_GREY, HAZE_GREY)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_density = 0.0042
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.0
	env.fog_height = 0.0
	env.fog_height_density = 0.0
	# No bloom on the street: it cost more than a millisecond for a halo round the cloud break.
	env.glow_enabled = false
	env.glow_intensity = 0.5
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# AgX alone leaves an overcast street milky: the print is pulled down to real blacks.
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.98
	env.adjustment_contrast = 1.22
	env.adjustment_saturation = 1.0
	return env


## The light through the break in the clouds: the only real-time light, with shadows.
static func sun() -> DirectionalLight3D:
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.name = "Sun"
	light.basis = Basis.looking_at(-SurfacePlan.SUN_DIRECTION, Vector3.UP)
	light.light_color = Color.WHITE
	light.light_energy = 4.2
	light.light_specular = 1.0
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 60.0
	light.directional_shadow_split_1 = 0.22
	light.directional_shadow_blend_splits = false
	light.shadow_bias = 0.06
	light.shadow_normal_bias = 1.6
	light.shadow_blur = 0.8
	light.light_bake_mode = Light3D.BAKE_DISABLED
	return light


## Additive sheets along the rays that fall into the pool of light at [param pool]
## (centre x, centre z, radius x, radius z).
static func light_shafts(pool: Vector4, count: int, seed_value: int) -> MeshInstance3D:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var along: Vector3 = SurfacePlan.SUN_DIRECTION.normalized()
	var across: Vector3 = along.cross(Vector3.UP).normalized()
	var over: Vector3 = across.cross(along).normalized()
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in count:
		var foot: Vector3 = Vector3(
			pool.x + rng.randf_range(-0.85, 0.85) * pool.z,
			0.0,
			pool.y + rng.randf_range(-0.8, 0.8) * pool.w
		)
		var roll: float = rng.randf_range(-0.5, 0.5) + (PI * 0.5 if index % 3 == 0 else 0.0)
		var side: Vector3 = (across * cos(roll) + over * sin(roll)) * rng.randf_range(4.0, 9.0)
		var length: float = rng.randf_range(120.0, 170.0)
		var top: Vector3 = foot + along * length
		# Sink the foot a little so the fade-out, not the ground, ends the shaft.
		var bottom: Vector3 = foot - along * 6.0
		var corners: Array[Vector3] = [top - side, top + side, bottom + side, bottom - side]
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var normal: Vector3 = side.cross(along).normalized()
		for corner: int in [0, 1, 2, 0, 2, 3]:
			tool.set_normal(normal)
			tool.set_uv(uvs[corner])
			tool.set_color(Color(rng.randf(), 0.0, 0.0))
			tool.add_vertex(corners[corner])
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(CARD_SHADER) as Shader
	material.set_shader_parameter(&"streak_noise", load(ExteriorKit.NOISE_TEXTURE))
	material.set_shader_parameter(&"energy", 0.11)
	material.set_shader_parameter(&"streak_scale", 2.0)
	material.set_shader_parameter(&"length_fade_in", 0.5)
	material.set_shader_parameter(&"length_fade_out", 0.12)
	material.set_shader_parameter(&"near_fade", 10.0)
	material.set_shader_parameter(&"toward", SurfacePlan.SUN_DIRECTION)
	material.set_shader_parameter(&"soft_depth", 6.0)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "LightShafts"
	node.mesh = tool.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
