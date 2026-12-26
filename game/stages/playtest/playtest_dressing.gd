class_name PlaytestDressing
extends RefCounted
## The dressing of the play-test room that the rules never touch: the environment, the
## lights, signs and stencils, the observation window and the table. Static builders that
## [PlaytestRoom] calls once, and [method apply_quality] for the graphics presets.

## Graphics presets (F3 cycles them): LOW for integrated graphics, HIGH for captures.
enum Quality { LOW, BALANCED, HIGH }

## Share of the window each quality draws the 3D view at.
const SCALES: Array[float] = [0.67, 0.8, 1.0]
const QUALITY_COUNT: int = 3
## Group of the ceiling spots whose shadows the presets switch.
const SPOT_GROUP: StringName = &"playtest_ceiling_spot"


static func build_environment(room: Node3D) -> Environment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.016, 0.018)
	env.sky = PlaytestAir.bounce()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.3
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssil_enabled = true
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0085
	env.volumetric_fog_albedo = Color(0.88, 0.88, 0.88)
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_length = 40.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.22
	env.adjustment_saturation = 0.92
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	room.add_child(world)
	PlaytestAir.film(room)
	return env


## Applies preset [param quality] to [param env] and the ceiling spots of [param room].
## The two spots nearest the exit and the table keep their shadows in every preset.
static func apply_quality(room: Node3D, env: Environment, quality: Quality) -> void:
	env.ssil_enabled = quality == Quality.HIGH
	env.ssr_enabled = quality == Quality.HIGH
	env.ssao_enabled = quality != Quality.LOW
	env.volumetric_fog_enabled = quality != Quality.LOW
	env.volumetric_fog_density = 0.0085 if quality == Quality.HIGH else 0.0075
	# Contact shadows and fog are soft anyway: below High they are worked out at half size.
	var fine: bool = quality == Quality.HIGH
	RenderingServer.environment_set_ssao_quality(
		RenderingServer.ENV_SSAO_QUALITY_MEDIUM if fine else RenderingServer.ENV_SSAO_QUALITY_LOW,
		not fine,
		0.5,
		2,
		50.0,
		300.0
	)
	RenderingServer.environment_set_volumetric_fog_volume_size(
		64 if fine else 48, 64 if fine else 40
	)
	env.fog_enabled = quality == Quality.LOW
	env.fog_light_color = Color(0.5, 0.52, 0.55)
	env.fog_density = 0.004
	for node: Node in room.get_tree().get_nodes_in_group(SPOT_GROUP):
		var spot: SpotLight3D = node as SpotLight3D
		var always: bool = spot.position.z < -3.0
		spot.shadow_enabled = always or quality == Quality.HIGH
		spot.light_volumetric_fog_energy = 1.4 if quality != Quality.LOW else 0.0
	sharpen(room.get_viewport(), quality, Viewport.MSAA_4X)


## How finely [param viewport] is drawn, the same for every scene: below High the 3D view is
## smaller and upscaled (FSR 1), edges are smoothed, and soft shadows take more samples the
## better the preset (with few, their edges break up into dots).
static func sharpen(viewport: Viewport, quality: Quality, best_msaa: Viewport.MSAA) -> void:
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	viewport.scaling_3d_scale = SCALES[quality]
	viewport.msaa_3d = best_msaa if quality == Quality.HIGH else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = (
		Viewport.SCREEN_SPACE_AA_SMAA
		if quality != Quality.HIGH or best_msaa < Viewport.MSAA_4X
		else Viewport.SCREEN_SPACE_AA_DISABLED
	)
	var filters: Array[RenderingServer.ShadowQuality] = [
		RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH
	]
	RenderingServer.directional_soft_shadow_filter_set_quality(filters[quality])
	RenderingServer.environment_glow_set_use_bicubic_upscale(quality == Quality.HIGH)


## One still reflection of the whole room (inner size [param size], floor centre
## [param floor_centre]): the lamps lie in the waxed floor for the price of a texture.
static func build_reflection(room: Node3D, floor_centre: Vector3, size: Vector3) -> void:
	var probe: ReflectionProbe = ReflectionProbe.new()
	probe.name = "Reflection"
	# A little larger than the room: a surface on the very edge of the box gets nothing.
	probe.size = size + Vector3.ONE * 0.3
	probe.blend_distance = 0.0
	probe.position = floor_centre + Vector3.UP * size.y * 0.5
	probe.origin_offset = Vector3(0.0, 1.7 - size.y * 0.5, 0.0)
	probe.box_projection = true
	probe.interior = true
	probe.enable_shadows = false
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	room.add_child(probe)


static func build_signage(parent: Node3D) -> void:
	room_number(parent, "07", Vector3(PlaytestRoom.HALF_WIDTH - 0.012, 5.0, 2.0))
	# Safety hatching on the floor in front of the exit.
	var paint: StandardMaterial3D = PlaytestKit.plain_material(PlaytestTone.LINE_PAINT, 0.7)
	for index: int in 9:
		var stripe: MeshInstance3D = PlaytestKit.box(
			parent,
			"Hatch%d" % index,
			Vector3(-1.6 + index * 0.4, 0.004, -PlaytestRoom.HALF_LENGTH + 1.4),
			Vector3(0.12, 0.008, 0.9),
			paint,
			PlaytestKit.NO_COLLISION
		)
		stripe.rotation = Vector3(0.0, 0.6, 0.0)


static func build_observation_window(parent: Node3D) -> void:
	var glow: StandardMaterial3D = PlaytestKit.emissive_material(Color(0.28, 0.285, 0.29), 0.8)
	var frame: StandardMaterial3D = PlaytestKit.plain_material(Color(0.07, 0.07, 0.07), 0.4, 0.7)
	var centre: Vector3 = Vector3(3.0, 6.3, PlaytestRoom.HALF_LENGTH - 0.03)
	PlaytestKit.box(
		parent, "ObservationGlass", centre, Vector3(6.0, 1.8, 0.02), glow, PlaytestKit.NO_COLLISION
	)
	for index: int in 7:
		PlaytestKit.box(
			parent,
			"Mullion%d" % index,
			centre + Vector3(-3.0 + index * 1.0, 0.0, -0.03),
			Vector3(0.08, 1.9, 0.06),
			frame,
			PlaytestKit.NO_COLLISION
		)
	for sign_y: float in [-1.0, 1.0]:
		PlaytestKit.box(
			parent,
			"Sill",
			centre + Vector3(0.0, sign_y * 0.95, -0.05),
			Vector3(6.2, 0.1, 0.12),
			frame,
			PlaytestKit.NO_COLLISION
		)


static func build_furniture(room: Node3D) -> void:
	var furniture: Node3D = _group(room, "Furniture")
	var top: StandardMaterial3D = PlaytestKit.plain_material(Color(0.42, 0.42, 0.41), 0.5, 0.3)
	var leg: StandardMaterial3D = PlaytestKit.plain_material(Color(0.1, 0.1, 0.1), 0.4, 0.8)
	var table_centre: Vector3 = Vector3(-3.0, 0.0, -6.0)
	PlaytestKit.box(
		furniture, "TableTop", table_centre + Vector3(0, 0.75, 0), Vector3(1.4, 0.05, 0.8), top
	)
	for sign_x: float in [-1.0, 1.0]:
		for sign_z: float in [-1.0, 1.0]:
			PlaytestKit.box(
				furniture,
				"Leg",
				table_centre + Vector3(sign_x * 0.62, 0.36, sign_z * 0.32),
				Vector3(0.05, 0.72, 0.05),
				leg
			)


static func build_lights(room: Node3D) -> void:
	var lights: Node3D = _group(room, "Lights")
	PlaytestAir.roof(
		lights,
		Vector2(PlaytestRoom.HALF_WIDTH, PlaytestRoom.HALF_LENGTH),
		PlaytestRoom.CEILING,
		5.6
	)
	# The table is where the first lesson lies, so it has the best lamp; one is dead.
	var height: float = PlaytestRoom.CEILING - 2.3
	(
		PlaytestAir
		. lamps(
			lights,
			PlaytestRoom.CEILING,
			[
				Vector4(-3.0, height, -6.0, 12.0),
				Vector4(4.4, height, -6.0, 12.0),
				Vector4(-3.0, height, 1.0, 0.0),
				Vector4(4.4, height, 1.0, 14.0),
				Vector4(-3.0, height, 8.0, 13.0),
				Vector4(4.4, height, 8.0, 9.0),
			],
			50.0
		)
	)
	var door_lamp: SpotLight3D = SpotLight3D.new()
	door_lamp.name = "DoorLamp"
	door_lamp.position = Vector3(0.0, 4.2, -PlaytestRoom.HALF_LENGTH + 2.5)
	door_lamp.rotation = Vector3(-0.95, 0.0, 0.0)
	door_lamp.light_color = PlaytestTone.WAY_OUT
	door_lamp.light_energy = 4.0
	door_lamp.spot_range = 8.0
	door_lamp.spot_angle = 35.0
	door_lamp.shadow_enabled = true
	lights.add_child(door_lamp)


## The room's number stencilled once on the east wall. Rooms carry no written explanations:
## what a room is and what it asks for is on the display and in the objects themselves.
static func room_number(parent: Node3D, number: String, at: Vector3) -> void:
	var label: Label3D = text_label(
		parent, number, PlaytestRoom.DISPLAY_FONT, 760, Color(0.24, 0.24, 0.24)
	)
	label.position = at
	label.rotation = Vector3(0.0, -PI * 0.5, 0.0)


static func text_label(
	parent: Node3D, text: String, font: Font, font_size: int, color: Color
) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font = font
	label.font_size = font_size
	label.pixel_size = 0.002
	label.modulate = color
	label.shaded = true
	label.double_sided = false
	parent.add_child(label)
	return label


static func _group(room: Node3D, group_name: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = group_name
	room.add_child(node)
	return node
