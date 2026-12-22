extends RefCounted
## A stand-in training room for the interface demos, built in code: a monochrome office
## with a terrazzo floor, a painted waist band, ceiling fluorescent fixtures, a door, a
## table and shelves, lit from above. It only exists so HUD captures can be judged over a
## real 3D image instead of a flat colour. Load with
## [code]const Room := preload("res://tests/visual/scenes/ui_demo_room.gd")[/code].

## Where the demo camera stands and what it looks at.
const CAMERA_FROM: Vector3 = Vector3(0.35, 1.62, 2.2)
const CAMERA_TO: Vector3 = Vector3(-0.15, 1.05, -3.0)


## Gives [param window] exactly the size named by the user argument [code]--size=WxH[/code]
## (for example [code]--size=1920x1080[/code]) by making it borderless, so the system does not
## shrink a capture window that is as large as the screen. Does nothing without the argument.
static func fit_window(window: Window) -> void:
	for argument: String in OS.get_cmdline_user_args():
		if not argument.begins_with("--size="):
			continue
		var parts: PackedStringArray = argument.trim_prefix("--size=").split("x")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		var where: Vector2i = window.position
		window.borderless = true
		window.size = Vector2i(parts[0].to_int(), parts[1].to_int())
		window.position = where


## Adds the room's environment, light, geometry and camera under [param parent].
static func build(parent: Node3D) -> Camera3D:
	parent.add_child(_environment())
	_add_shell(parent)
	_add_furniture(parent)
	_add_lights(parent)
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 70.0
	parent.add_child(camera)
	camera.look_at_from_position(CAMERA_FROM, CAMERA_TO)
	camera.current = true
	return camera


## A box of [param box_size] at [param where] in [param tone] (0 black .. 1 white).
static func box(
	parent: Node3D,
	box_size: Vector3,
	where: Vector3,
	tone: float,
	roughness: float = 0.8,
	tint: Color = Color.WHITE
) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = box_size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = where
	instance.material_override = material(tone, roughness, tint)
	parent.add_child(instance)
	return instance


## A grey material of [param tone] with a faint [param tint].
static func material(tone: float, roughness: float, tint: Color = Color.WHITE) -> Material:
	var surface: StandardMaterial3D = StandardMaterial3D.new()
	surface.albedo_color = Color(tone, tone, tone) * tint
	surface.roughness = roughness
	return surface


static func _environment() -> WorldEnvironment:
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.02, 0.02, 0.022)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.62, 0.6)
	environment.ambient_light_energy = 0.32
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.ssao_enabled = true
	environment.ssao_intensity = 1.6
	environment.ssr_enabled = true
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.5, 0.5, 0.49)
	environment.fog_density = 0.012
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 0.35
	environment.adjustment_contrast = 1.06
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = environment
	return world


static func _add_shell(parent: Node3D) -> void:
	var warm: Color = Color(1.0, 0.985, 0.96)
	box(parent, Vector3(12.0, 0.1, 12.0), Vector3(0.0, -0.05, -1.0), 0.42, 0.22, warm)
	box(parent, Vector3(12.0, 3.4, 0.2), Vector3(0.0, 1.7, -5.0), 0.66, 0.9, warm)
	box(parent, Vector3(0.2, 3.4, 12.0), Vector3(-4.6, 1.7, -1.0), 0.6, 0.9, warm)
	box(parent, Vector3(0.2, 3.4, 12.0), Vector3(4.6, 1.7, -1.0), 0.6, 0.9, warm)
	box(parent, Vector3(12.0, 0.1, 12.0), Vector3(0.0, 3.35, -1.0), 0.5, 0.9, warm)
	# Waist band in gloss paint and its rule.
	box(parent, Vector3(12.0, 1.0, 0.04), Vector3(0.0, 0.5, -4.88), 0.3, 0.25)
	box(parent, Vector3(0.04, 1.0, 12.0), Vector3(-4.48, 0.5, -1.0), 0.28, 0.25)
	box(parent, Vector3(0.04, 1.0, 12.0), Vector3(4.48, 0.5, -1.0), 0.28, 0.25)
	box(parent, Vector3(12.0, 0.04, 0.06), Vector3(0.0, 1.0, -4.86), 0.85, 0.3)
	# Door with frame and number plate.
	box(parent, Vector3(1.3, 2.3, 0.08), Vector3(2.2, 1.15, -4.86), 0.18, 0.5)
	box(parent, Vector3(1.0, 2.1, 0.1), Vector3(2.2, 1.05, -4.84), 0.34, 0.45)
	box(parent, Vector3(0.24, 0.12, 0.02), Vector3(2.2, 1.85, -4.78), 0.8, 0.3)


static func _add_furniture(parent: Node3D) -> void:
	# Table under the cake.
	box(parent, Vector3(1.4, 0.06, 0.8), Vector3(-1.3, 0.78, -2.6), 0.3, 0.35)
	for corner: Vector2 in [Vector2(-0.62, -0.32), Vector2(0.62, -0.32), Vector2(-0.62, 0.32)]:
		box(parent, Vector3(0.05, 0.76, 0.05), Vector3(-1.3 + corner.x, 0.38, -2.6 + corner.y), 0.2)
	box(parent, Vector3(0.05, 0.76, 0.05), Vector3(-0.68, 0.38, -2.28), 0.2)
	# Shelves along the left wall.
	for shelf: int in 3:
		var x: float = -4.2
		var z: float = -3.8 + float(shelf) * 1.1
		box(parent, Vector3(0.45, 2.0, 1.0), Vector3(x, 1.0, z), 0.4, 0.6)
		for row: int in 4:
			box(parent, Vector3(0.42, 0.03, 0.96), Vector3(x + 0.02, 0.3 + row * 0.5, z), 0.7)
			box(parent, Vector3(0.32, 0.3, 0.7), Vector3(x + 0.04, 0.47 + row * 0.5, z), 0.52)
	# Chairs in a row along the right wall.
	for chair: int in 3:
		var z: float = -3.6 + float(chair) * 0.75
		box(parent, Vector3(0.45, 0.05, 0.45), Vector3(3.9, 0.46, z), 0.25, 0.4)
		box(parent, Vector3(0.05, 0.5, 0.45), Vector3(4.1, 0.72, z), 0.25, 0.4)


static func _add_lights(parent: Node3D) -> void:
	for index: int in 3:
		var z: float = -3.8 + float(index) * 2.0
		box(parent, Vector3(0.3, 0.06, 1.4), Vector3(0.0, 3.27, z), 0.9, 0.5)
		var tube: MeshInstance3D = box(parent, Vector3(0.22, 0.02, 1.3), Vector3(0.0, 3.24, z), 1.0)
		var glow: StandardMaterial3D = StandardMaterial3D.new()
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.99, 0.96)
		glow.emission_energy_multiplier = 4.0
		tube.material_override = glow
		var lamp: SpotLight3D = SpotLight3D.new()
		lamp.position = Vector3(0.0, 3.15, z)
		lamp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		lamp.spot_angle = 70.0
		lamp.spot_range = 6.0
		lamp.light_energy = 2.4 if index != 2 else 1.4
		lamp.light_color = Color(1.0, 0.98, 0.94)
		lamp.shadow_enabled = true
		lamp.shadow_blur = 2.0
		parent.add_child(lamp)
