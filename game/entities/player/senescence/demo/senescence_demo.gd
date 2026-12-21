class_name SenescenceDemo
extends Node3D
## Test room for the ageing body: a tall monochrome room seen from one fixed spot through a
## camera that a [SenescenceController] moves and whose view it ages.
##
## In the room: an eye chart on the far wall, bright ceiling lights, a desk with a card of
## small print at arm's length, a door frame with a height scale and a pointer that rides
## at the wearer's eye level, two coloured registered objects, and a stand-in forearm
## device with a dial close to the eye. Run the scene to watch the age sweep from 31 to 90
## and back; the capture driver sets [member age_years] itself.

const ROOM_WIDTH: float = 8.0
const ROOM_HEIGHT: float = 6.0
const ROOM_NEAR_Z: float = 3.5
const ROOM_FAR_Z: float = -6.0
const CAMERA_Z: float = 1.5
const BASE_FOV: float = 70.0
const SCALE_X: float = -1.05
const SCALE_Z: float = -0.2
const LAMP_Y: float = 3.6
const SWEEP_SECONDS: float = 14.0
const INK: Color = Color(0.04, 0.04, 0.04)

## Sweep the age from 31 to 90 and back, for ever.
@export var sweep: bool = true
## Age shown when [member sweep] is off.
@export_range(31.0, 90.0, 0.1) var age_years: float = AgeProfile.PRINT_AGE:
	set(value):
		age_years = value
		if controller != null:
			controller.age_years = value

## The body the camera hangs on.
var controller: SenescenceController
## The camera the room is seen through.
var camera: Camera3D

var _head: Node3D
var _forearm: Node3D
var _forearm_rest: Transform3D
var _pointer: Node3D
var _age_readout: Label3D
var _needle: Node3D
var _bars: Array[MeshInstance3D] = []
var _clock: float = 0.0


func _ready() -> void:
	_build_environment()
	_build_room()
	_build_lights()
	_build_chart()
	_build_door_frame()
	_build_desk()
	_build_rig()
	controller.age_years = age_years
	controller.snap()
	_apply(controller)


func _process(delta: float) -> void:
	if sweep:
		_clock += delta
		var phase: float = fposmod(_clock / SWEEP_SECONDS, 1.0)
		var up: float = smoothstep(0.05, 0.45, phase) - smoothstep(0.55, 0.95, phase)
		age_years = lerpf(AgeProfile.PRINT_AGE, AgeProfile.END_AGE, up)


func _apply(body: SenescenceController) -> void:
	_head.position.y = body.eye_height_m
	camera.rotation.x = -deg_to_rad(body.head_pitch_deg)
	camera.fov = BASE_FOV * body.fov_scale
	_forearm.transform = (
		Transform3D(
			Basis.from_euler(body.tremor_rotation_degrees * (PI / 180.0)), body.tremor_position
		)
		* _forearm_rest
	)
	_pointer.position.y = body.eye_height_m
	_age_readout.text = "%02d" % roundi(body.age_years)
	var level: float = inverse_lerp(AgeProfile.PRINT_AGE, AgeProfile.END_AGE, body.age_years)
	_needle.rotation.z = lerpf(2.2, -2.2, level)
	for index: int in _bars.size():
		var filled: bool = float(index) / float(_bars.size()) < 1.0 - level
		_bars[index].visible = filled


func _build_environment() -> void:
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.02, 0.02, 0.02)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.62, 0.62)
	environment.ambient_light_energy = 0.3
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.5
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.2
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var probe: ReflectionProbe = ReflectionProbe.new()
	probe.size = Vector3(ROOM_WIDTH, ROOM_HEIGHT, ROOM_NEAR_Z - ROOM_FAR_Z)
	probe.position = Vector3(0.0, ROOM_HEIGHT * 0.5, (ROOM_NEAR_Z + ROOM_FAR_Z) * 0.5)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)


func _build_room() -> void:
	var length: float = ROOM_NEAR_Z - ROOM_FAR_Z
	var middle_z: float = (ROOM_NEAR_Z + ROOM_FAR_Z) * 0.5
	var concrete: StandardMaterial3D = _material(Color(0.5, 0.5, 0.5), 0.92)
	var paint: StandardMaterial3D = _material(Color(0.2, 0.2, 0.2), 0.32)
	var floor_wax: StandardMaterial3D = _material(Color(0.3, 0.3, 0.3), 0.22)
	_box(Vector3(ROOM_WIDTH, 0.2, length), Vector3(0.0, -0.1, middle_z), floor_wax)
	_box(Vector3(ROOM_WIDTH, 0.2, length), Vector3(0.0, ROOM_HEIGHT + 0.1, middle_z), concrete)
	for side: float in [-1.0, 1.0]:
		var x: float = side * (ROOM_WIDTH * 0.5 + 0.1)
		_box(Vector3(0.2, ROOM_HEIGHT, length), Vector3(x, ROOM_HEIGHT * 0.5, middle_z), concrete)
		# Waist-high band of gloss paint, as in the offices upstairs.
		_box(
			Vector3(0.02, 1.1, length),
			Vector3(side * (ROOM_WIDTH * 0.5 - 0.01), 0.55, middle_z),
			paint
		)
	_box(
		Vector3(ROOM_WIDTH, ROOM_HEIGHT, 0.2),
		Vector3(0.0, ROOM_HEIGHT * 0.5, ROOM_FAR_Z - 0.1),
		concrete
	)
	_box(
		Vector3(ROOM_WIDTH, ROOM_HEIGHT, 0.2),
		Vector3(0.0, ROOM_HEIGHT * 0.5, ROOM_NEAR_Z + 0.1),
		concrete
	)
	_box(Vector3(ROOM_WIDTH, 1.1, 0.02), Vector3(0.0, 0.55, ROOM_FAR_Z + 0.01), paint)
	# Panel joints on the far wall, so the wall has a scale.
	var joint: StandardMaterial3D = _material(Color(0.22, 0.22, 0.22), 0.9)
	for index: int in range(1, 4):
		_box(
			Vector3(ROOM_WIDTH, 0.015, 0.012),
			Vector3(0.0, 1.1 + 1.2 * float(index), ROOM_FAR_Z + 0.006),
			joint
		)
	for index: int in range(-1, 2):
		_box(
			Vector3(0.015, ROOM_HEIGHT - 1.1, 0.012),
			Vector3(2.0 * float(index), 1.1 + (ROOM_HEIGHT - 1.1) * 0.5, ROOM_FAR_Z + 0.006),
			joint
		)


func _build_lights() -> void:
	var lamp: StandardMaterial3D = StandardMaterial3D.new()
	lamp.albedo_color = Color.WHITE
	lamp.emission_enabled = true
	lamp.emission = Color.WHITE
	lamp.emission_energy_multiplier = 9.0
	var housing: StandardMaterial3D = _material(Color(0.12, 0.12, 0.12), 0.5)
	var rows: Array[float] = [1.2, -1.6, -4.4]
	for index: int in rows.size():
		for side: float in [-1.0, 1.0]:
			var place: Vector3 = Vector3(side * 1.7, LAMP_Y, rows[index])
			_box(Vector3(1.5, 0.06, 0.26), place + Vector3(0.0, 0.05, 0.0), housing)
			_box(Vector3(1.4, 0.04, 0.18), place, lamp)
			# The rods the fixture hangs on.
			for rod: float in [-0.6, 0.6]:
				var rod_length: float = ROOM_HEIGHT - LAMP_Y - 0.08
				_box(
					Vector3(0.012, rod_length, 0.012),
					place + Vector3(rod, 0.08 + rod_length * 0.5, 0.0),
					housing
				)
		var light: OmniLight3D = OmniLight3D.new()
		light.position = Vector3(0.0, LAMP_Y - 0.35, rows[index])
		light.omni_range = 11.0
		light.omni_attenuation = 1.3
		light.light_energy = 1.7
		light.shadow_enabled = index == 1
		add_child(light)


func _build_chart() -> void:
	var board: StandardMaterial3D = _material(Color(0.86, 0.86, 0.86), 0.7)
	var frame: StandardMaterial3D = _material(Color(0.1, 0.1, 0.1), 0.4)
	var centre: Vector3 = Vector3(0.0, 1.72, ROOM_FAR_Z + 0.04)
	_box(Vector3(1.9, 2.5, 0.03), centre + Vector3(0.0, 0.0, -0.01), frame)
	_box(Vector3(1.8, 2.4, 0.03), centre, board)
	var rows: Array[String] = [
		"E", "F P", "T O Z", "L P E D", "P E C F D", "E D F C Z P", "F E L O P Z D"
	]
	var heights: Array[float] = [0.34, 0.24, 0.17, 0.12, 0.085, 0.06, 0.042]
	var y: float = centre.y + 0.98
	for index: int in rows.size():
		y -= heights[index] * 0.5 + 0.07
		_label(self, rows[index], heights[index], Vector3(0.0, y, centre.z + 0.02), INK)
		y -= heights[index] * 0.5 + 0.04
	_label(
		self,
		"FORM 46-B  VISUAL FITNESS FOR DUTY",
		0.03,
		Vector3(0.0, centre.y - 1.12, centre.z + 0.02),
		INK
	)
	# A small spot on the chart: the brightest surface in the room.
	var spot: SpotLight3D = SpotLight3D.new()
	spot.position = Vector3(0.0, ROOM_HEIGHT - 1.4, ROOM_FAR_Z + 2.2)
	spot.look_at_from_position(spot.position, centre, Vector3.UP)
	spot.spot_range = 8.0
	spot.spot_angle = 26.0
	spot.light_energy = 3.0
	add_child(spot)


func _build_door_frame() -> void:
	var steel: StandardMaterial3D = _material(Color(0.16, 0.16, 0.16), 0.45)
	var enamel: StandardMaterial3D = _material(Color(0.8, 0.8, 0.8), 0.6)
	var brass: StandardMaterial3D = _material(Color(0.78, 0.6, 0.28), 0.35)
	brass.metallic = 0.9
	var x: float = SCALE_X
	var z: float = SCALE_Z
	for side: float in [0.0, -1.0]:
		_box(Vector3(0.14, 2.3, 0.14), Vector3(x + side * 1.1, 1.15, z), steel)
	_box(Vector3(1.24, 0.12, 0.14), Vector3(x - 0.55, 2.3, z), steel)
	# The scale: an enamel strip on the face of the near post, a tick every 5 cm.
	_box(Vector3(0.125, 1.3, 0.004), Vector3(x, 1.55, z + 0.072), enamel)
	var ink: StandardMaterial3D = _material(INK, 0.6)
	for step: int in range(0, 25):
		var height: float = 0.95 + 0.05 * float(step)
		var whole: bool = step % 2 == 1
		var width: float = 0.06 if whole else 0.03
		_box(Vector3(width, 0.005, 0.002), Vector3(x + 0.06 - width * 0.5, height, z + 0.075), ink)
		if whole:
			_label(
				self,
				"%d" % roundi(height * 100.0),
				0.024,
				Vector3(x - 0.028, height, z + 0.076),
				INK
			)
	# The pointer rides at the wearer's eye level, like the headpiece of a stadiometer.
	_pointer = Node3D.new()
	_pointer.position = Vector3(x, 1.6, z + 0.085)
	add_child(_pointer)
	_box(Vector3(0.26, 0.012, 0.02), Vector3(0.08, 0.0, 0.0), brass, _pointer)
	_box(Vector3(0.012, 0.07, 0.02), Vector3(0.205, 0.0, 0.0), brass, _pointer)
	_label(_pointer, "EYE", 0.035, Vector3(0.29, 0.0, 0.0), Color(0.9, 0.9, 0.9))


func _build_desk() -> void:
	var steel: StandardMaterial3D = _material(Color(0.24, 0.24, 0.24), 0.4)
	var top: StandardMaterial3D = _material(Color(0.42, 0.42, 0.42), 0.3)
	var paper: StandardMaterial3D = _material(Color(0.88, 0.88, 0.88), 0.8)
	var centre: Vector3 = Vector3(0.85, 0.0, 0.55)
	_box(Vector3(1.5, 0.04, 0.75), centre + Vector3(0.0, 0.74, 0.0), top)
	for corner: Vector2 in [
		Vector2(-0.7, -0.33), Vector2(0.7, -0.33), Vector2(-0.7, 0.33), Vector2(0.7, 0.33)
	]:
		_box(Vector3(0.04, 0.72, 0.04), centre + Vector3(corner.x, 0.36, corner.y), steel)
	# Card of small print on a stand, at arm's length from the eye.
	var stand: Node3D = Node3D.new()
	stand.position = Vector3(0.36, 1.36, 0.88)
	stand.rotation = Vector3(deg_to_rad(-20.0), deg_to_rad(-22.0), 0.0)
	add_child(stand)
	_box(Vector3(0.3, 0.22, 0.006), Vector3.ZERO, paper, stand)
	_box(Vector3(0.02, 0.6, 0.02), Vector3(0.0, -0.3, -0.02), steel, stand)
	var lines: Array[String] = [
		"NOTICE OF SELF-TRANSFER",
		"The wearer has paid with his own time.",
		"Wrinkles are a rank. Congratulations on your service.",
		"Ref. 31-0047-B   Remit before the end of the shift",
		"Fine print: time paid is not refunded below the age of issue.",
	]
	var sizes: Array[float] = [0.014, 0.0085, 0.0065, 0.005, 0.0038]
	var y: float = 0.085
	for index: int in lines.size():
		_label(stand, lines[index], sizes[index], Vector3(0.0, y, 0.004), INK)
		y -= sizes[index] + 0.022
	# Two registered objects keep their colour: the lens tint shows on them, not on the room.
	var pink: StandardMaterial3D = _material(Color(0.93, 0.42, 0.55), 0.5)
	var blue: StandardMaterial3D = _material(Color(0.2, 0.45, 0.85), 0.35)
	_box(Vector3(0.5, 1.0, 0.5), Vector3(0.82, 0.5, -1.9), steel)
	_cylinder(0.12, 0.1, Vector3(0.74, 1.05, -1.85), pink)
	_cylinder(0.045, 0.26, Vector3(0.96, 1.13, -1.95), blue)


func _build_rig() -> void:
	controller = SenescenceController.new()
	controller.auto_advance = true
	add_child(controller)
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.6, CAMERA_Z)
	add_child(_head)
	camera = Camera3D.new()
	camera.fov = BASE_FOV
	camera.near = 0.05
	camera.far = 60.0
	camera.current = true
	_head.add_child(camera)
	controller.attach_camera(camera)
	controller.applied.connect(_apply)
	_build_forearm()


## A stand-in for the forearm-mounted T-01: a sleeve, a ceramic plate, a dial that shows
## the wearer's age and barcode strips of the time he has left.
func _build_forearm() -> void:
	var sleeve: StandardMaterial3D = _material(Color(0.13, 0.13, 0.13), 0.8)
	var ceramic: StandardMaterial3D = _material(Color(0.72, 0.72, 0.72), 0.3)
	var metal: StandardMaterial3D = _material(Color(0.3, 0.3, 0.3), 0.3)
	metal.metallic = 0.8
	_forearm = Node3D.new()
	_forearm_rest = Transform3D(
		Basis.from_euler(Vector3(deg_to_rad(38.0), deg_to_rad(22.0), deg_to_rad(-6.0))),
		Vector3(-0.115, -0.14, -0.3)
	)
	_forearm.transform = _forearm_rest
	camera.add_child(_forearm)
	_box(Vector3(0.09, 0.07, 0.34), Vector3(0.0, -0.045, 0.05), sleeve, _forearm)
	_box(Vector3(0.1, 0.012, 0.2), Vector3(0.0, 0.0, 0.0), ceramic, _forearm)
	# Dial.
	var dial: Node3D = Node3D.new()
	dial.position = Vector3(0.0, 0.0075, -0.045)
	dial.rotation.x = -PI * 0.5
	_forearm.add_child(dial)
	_cylinder(0.036, 0.006, Vector3(0.0, 0.004, -0.045), metal, _forearm)
	_cylinder(
		0.031, 0.007, Vector3(0.0, 0.0045, -0.045), _material(Color(0.9, 0.9, 0.9), 0.6), _forearm
	)
	for tick: int in 12:
		var angle: float = TAU * float(tick) / 12.0
		var mark: MeshInstance3D = _box(
			Vector3(0.0012, 0.005, 0.0005),
			Vector3(sin(angle), cos(angle), 0.0) * 0.026 + Vector3(0.0, 0.0, 0.0012),
			_material(INK, 0.6),
			dial
		)
		mark.rotation.z = -angle
	_needle = Node3D.new()
	_needle.position = Vector3(0.0, 0.0, 0.0018)
	dial.add_child(_needle)
	_box(Vector3(0.0014, 0.022, 0.0006), Vector3(0.0, 0.011, 0.0), _material(INK, 0.5), _needle)
	_age_readout = _label(dial, "31", 0.0085, Vector3(0.0, -0.012, 0.0014), INK)
	_label(dial, "T-01", 0.004, Vector3(0.0, 0.012, 0.0014), INK)
	# Barcode strips: time left, the future side in orange.
	var orange: StandardMaterial3D = StandardMaterial3D.new()
	orange.albedo_color = Color(1.0, 0.65, 0.35)
	orange.emission_enabled = true
	orange.emission = Color(1.0, 0.65, 0.35)
	orange.emission_energy_multiplier = 1.2
	for index: int in 16:
		var bar_width: float = 0.0016 if index % 3 != 0 else 0.0028
		var bar: MeshInstance3D = _box(
			Vector3(bar_width, 0.0012, 0.03),
			Vector3(-0.04 + 0.0052 * float(index), 0.0068, 0.055),
			orange,
			_forearm
		)
		_bars.append(bar)
	var blue: StandardMaterial3D = StandardMaterial3D.new()
	blue.albedo_color = Color(0.4, 0.73, 1.0)
	blue.emission_enabled = true
	blue.emission = Color(0.4, 0.73, 1.0)
	blue.emission_energy_multiplier = 1.2
	for index: int in 16:
		var bar_width: float = 0.0016 if index % 4 != 1 else 0.0028
		_box(
			Vector3(bar_width, 0.0012, 0.012),
			Vector3(-0.04 + 0.0052 * float(index), 0.0068, 0.082),
			blue,
			_forearm
		)


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _box(size: Vector3, at: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	var target: Node3D = parent if parent != null else self
	target.add_child(instance)
	return instance


func _cylinder(
	radius: float, height: float, at: Vector3, material: Material, parent: Node3D = null
) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	var target: Node3D = parent if parent != null else self
	target.add_child(instance)
	return instance


## Text [param cap_height] metres tall, centred on [param at].
func _label(parent: Node3D, text: String, cap_height: float, at: Vector3, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = cap_height / (96.0 * 0.7)
	label.modulate = color
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.position = at
	parent.add_child(label)
	return label
