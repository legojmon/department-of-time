class_name PlaytestDressing
extends RefCounted
## The dressing of the play-test room that the rules never touch: the environment, the
## lights, signs and stencils, the observation window and the table. Static builders that
## [PlaytestRoom] calls once, and [method apply_quality] for the graphics presets.

## Graphics presets (F3 cycles them): LOW for integrated graphics, HIGH for captures.
enum Quality { LOW, BALANCED, HIGH }

## Names shown when the preset changes.
const QUALITY_NAMES: PackedStringArray = ["낮음", "보통", "높음"]
## Group of the ceiling spots whose shadows the presets switch.
const SPOT_GROUP: StringName = &"playtest_ceiling_spot"


static func build_environment(room: Node3D) -> Environment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.016, 0.018)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.65, 0.68)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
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
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.85, 0.87, 0.9)
	env.volumetric_fog_length = 40.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.92
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	room.add_child(world)
	return env


## Applies preset [param quality] to [param env] and the ceiling spots of [param room].
## The two spots nearest the exit and the table keep their shadows in every preset.
static func apply_quality(room: Node3D, env: Environment, quality: Quality) -> void:
	env.ssil_enabled = quality == Quality.HIGH
	env.ssao_enabled = quality != Quality.LOW
	env.volumetric_fog_enabled = quality != Quality.LOW
	env.volumetric_fog_density = 0.012 if quality == Quality.HIGH else 0.008
	env.fog_enabled = quality == Quality.LOW
	env.fog_light_color = Color(0.5, 0.52, 0.55)
	env.fog_density = 0.004
	for node: Node in room.get_tree().get_nodes_in_group(SPOT_GROUP):
		var spot: SpotLight3D = node as SpotLight3D
		var always: bool = spot.position.z < -3.0
		spot.shadow_enabled = always or quality == Quality.HIGH
		spot.light_volumetric_fog_energy = 0.6 if quality != Quality.LOW else 0.0
	var viewport: Viewport = room.get_viewport()
	# Render the 3D view smaller and upscale it (FSR 1) where the GPU is the limit.
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	viewport.scaling_3d_scale = [0.67, 0.85, 1.0][quality]
	viewport.msaa_3d = Viewport.MSAA_4X if quality == Quality.HIGH else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = (
		Viewport.SCREEN_SPACE_AA_SMAA
		if quality != Quality.HIGH
		else Viewport.SCREEN_SPACE_AA_DISABLED
	)


static func build_signage(parent: Node3D) -> void:
	var room_number: Label3D = text_label(
		parent, "B1-07", PlaytestRoom.DISPLAY_FONT, 900, Color(0.2, 0.2, 0.2)
	)
	room_number.position = Vector3(PlaytestRoom.HALF_WIDTH - 0.02, 5.6, -2.0)
	room_number.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	var room_title: Label3D = text_label(
		parent, "신입교육 시험실  ·  시간관리국 지하 1층", PlaytestRoom.BODY_FONT, 120, Color(0.2, 0.2, 0.2)
	)
	room_title.position = Vector3(PlaytestRoom.HALF_WIDTH - 0.02, 3.7, -2.0)
	room_title.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	var rule: Label3D = text_label(
		parent, "시간은 만들어지지 않는다. 옮겨질 뿐이다.", PlaytestRoom.BODY_FONT, 96, Color(0.22, 0.22, 0.22)
	)
	rule.position = Vector3(-4.6, 4.2, PlaytestRoom.HALF_LENGTH - 0.02)
	rule.rotation = Vector3(0.0, PI, 0.0)
	var course: Label3D = text_label(
		parent, "도약 시험 구역", PlaytestRoom.BODY_FONT, 110, Color(0.62, 0.5, 0.12)
	)
	course.position = Vector3(PlaytestRoom.HALF_WIDTH - 0.02, 2.4, 6.0)
	course.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	# Safety hatching on the floor in front of the exit.
	var yellow: StandardMaterial3D = PlaytestKit.plain_material(Color(0.78, 0.6, 0.1), 0.7)
	for index: int in 9:
		var stripe: MeshInstance3D = PlaytestKit.box(
			parent,
			"Hatch%d" % index,
			Vector3(-1.6 + index * 0.4, 0.004, -PlaytestRoom.HALF_LENGTH + 1.4),
			Vector3(0.12, 0.008, 0.9),
			yellow,
			PlaytestKit.NO_COLLISION
		)
		stripe.rotation = Vector3(0.0, 0.6, 0.0)


static func build_observation_window(parent: Node3D) -> void:
	var glow: StandardMaterial3D = PlaytestKit.emissive_material(Color(0.2, 0.27, 0.3), 0.9)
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
	var sign_label: Label3D = text_label(
		parent, "관찰실", PlaytestRoom.BODY_FONT, 90, Color(0.3, 0.3, 0.3)
	)
	sign_label.position = centre + Vector3(-2.6, 1.25, -0.02)
	sign_label.rotation = Vector3(0.0, PI, 0.0)


static func build_furniture(room: Node3D) -> void:
	var furniture: Node3D = _group(room, "Furniture")
	var top: StandardMaterial3D = PlaytestKit.plain_material(Color(0.5, 0.47, 0.42), 0.55, 0.3)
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
	var card: Label3D = text_label(
		furniture, "교육용 시료 — 생일 케이크", PlaytestRoom.BODY_FONT, 40, Color(0.15, 0.15, 0.15)
	)
	card.position = table_centre + Vector3(0.0, 0.79, 0.3)
	card.rotation = Vector3(-PI * 0.5, 0.0, 0.0)


static func build_lights(room: Node3D) -> void:
	var lights: Node3D = _group(room, "Lights")
	var strip: StandardMaterial3D = PlaytestKit.emissive_material(Color(0.92, 0.95, 1.0), 2.6)
	for x: float in [-4.5, 0.0, 4.5]:
		PlaytestKit.box(
			lights,
			"Strip",
			Vector3(x, PlaytestRoom.CEILING - 0.03, 0.0),
			Vector3(0.35, 0.05, PlaytestRoom.HALF_LENGTH * 2.0 - 3.0),
			strip,
			PlaytestKit.NO_COLLISION
		)
	for x: float in [-4.5, 4.5]:
		for z: float in [-7.0, 0.0, 7.0]:
			var spot: SpotLight3D = SpotLight3D.new()
			spot.name = "Spot"
			spot.position = Vector3(x, PlaytestRoom.CEILING - 0.4, z)
			spot.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
			spot.light_color = Color(0.9, 0.94, 1.0)
			spot.light_energy = 5.5
			spot.spot_range = 14.0
			spot.spot_angle = 48.0
			spot.spot_angle_attenuation = 0.8
			spot.shadow_enabled = true
			spot.light_volumetric_fog_energy = 0.6
			spot.add_to_group(SPOT_GROUP)
			lights.add_child(spot)
	var door_lamp: SpotLight3D = SpotLight3D.new()
	door_lamp.name = "DoorLamp"
	door_lamp.position = Vector3(0.0, 4.2, -PlaytestRoom.HALF_LENGTH + 2.5)
	door_lamp.rotation = Vector3(-0.95, 0.0, 0.0)
	door_lamp.light_color = Color(1.0, 0.82, 0.6)
	door_lamp.light_energy = 4.0
	door_lamp.spot_range = 8.0
	door_lamp.spot_angle = 35.0
	door_lamp.shadow_enabled = true
	lights.add_child(door_lamp)
	var table_lamp: SpotLight3D = SpotLight3D.new()
	table_lamp.name = "TableLamp"
	table_lamp.position = Vector3(-3.0, 4.0, -6.0)
	table_lamp.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	table_lamp.light_color = Color(1.0, 0.9, 0.8)
	table_lamp.light_energy = 3.0
	table_lamp.spot_range = 6.0
	table_lamp.spot_angle = 22.0
	table_lamp.shadow_enabled = true
	lights.add_child(table_lamp)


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
