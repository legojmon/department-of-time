extends Node3D
## A neutral room for the player module's visual captures (tests/visual/scenes/player_*.tscn):
## painted plaster walls, a waxed dark floor, one ceiling lamp and a window-side fill, a
## filing cabinet lying on its side (fallen_cabinet) and a birthday cake on a side table, with
## the player standing in the doorway holding the T-01.
##
## [member mode] picks what the capture shows: the tool at rest, both targets selected, a
## transfer in progress (the transfer action held), or the player's mirror body seen by an
## observer camera. The room is built in code so each capture scene is one line of settings.

enum Mode { IDLE, SELECTED, TRANSFER, BODY }

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const PLAYER_SCENE: PackedScene = preload("res://entities/player/player.tscn")
const ROOM_SIZE: Vector3 = Vector3(7.0, 3.1, 8.0)

## What the capture shows.
@export var mode: Mode = Mode.IDLE
## View direction of the player in degrees (yaw left of -Z, pitch up).
@export var look_degrees: Vector2 = Vector2(4.0, -6.0)

## The room's stage root.
var stage: StageRoot
## The player in the room.
var player: PlayerController
## The fallen cabinet (past target).
var cabinet: TemporalProp
## The birthday cake (future target).
var cake: TemporalProp


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	stage = PropFactory.stage(&"edu_01")
	add_child(stage)
	_add_environment()
	_add_room()
	_add_lights()
	cabinet = _add_cabinet()
	cake = _add_cake()
	player = PLAYER_SCENE.instantiate() as PlayerController
	stage.add_child(player)
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.15, 0.0, 1.2)))
	player.set_look(look_degrees.x, look_degrees.y)
	if mode != Mode.IDLE:
		player.t01().select_past(PropFactory.vessel_of(cabinet))
		player.t01().select_future(PropFactory.vessel_of(cake))
	if mode == Mode.TRANSFER:
		Input.action_press(&"transfer")
	if mode == Mode.BODY:
		_add_observer()


func _physics_process(_delta: float) -> void:
	# Pressed again every tick: a window focus change releases held actions, and the capture
	# must not depend on focus.
	if mode == Mode.TRANSFER:
		Input.action_press(&"transfer")


func _exit_tree() -> void:
	if mode == Mode.TRANSFER:
		Input.action_release(&"transfer")


func _add_environment() -> void:
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.03, 0.03, 0.03)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.5, 0.5, 0.5)
	environment.ambient_light_energy = 0.12
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.05
	environment.ssao_enabled = true
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 1.6
	environment.ssr_enabled = false
	environment.glow_enabled = true
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 0.9
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	stage.add_child(world)
	var probe: ReflectionProbe = ReflectionProbe.new()
	probe.name = "ReflectionProbe"
	probe.size = ROOM_SIZE
	probe.position = Vector3(0.0, ROOM_SIZE.y * 0.5, 0.0)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.5, 0.5, 0.5)
	probe.ambient_color_energy = 0.1
	stage.add_child(probe)


func _add_room() -> void:
	var floor_material: StandardMaterial3D = _surface(Color(0.16, 0.16, 0.155), 0.3)
	var wall_material: StandardMaterial3D = _surface(Color(0.52, 0.515, 0.5), 0.88)
	var skirting_material: StandardMaterial3D = _surface(Color(0.1, 0.1, 0.1), 0.5)
	var ceiling_material: StandardMaterial3D = _surface(Color(0.62, 0.62, 0.61), 0.95)
	var half: Vector3 = ROOM_SIZE * 0.5
	_add_slab(
		"Floor", Vector3(0.0, -0.05, 0.0), Vector3(ROOM_SIZE.x, 0.1, ROOM_SIZE.z), floor_material
	)
	_add_slab(
		"Ceiling",
		Vector3(0.0, ROOM_SIZE.y + 0.05, 0.0),
		Vector3(ROOM_SIZE.x, 0.1, ROOM_SIZE.z),
		ceiling_material
	)
	_add_slab(
		"WallBack",
		Vector3(0.0, half.y, -half.z - 0.05),
		Vector3(ROOM_SIZE.x, ROOM_SIZE.y, 0.1),
		wall_material
	)
	_add_slab(
		"WallFront",
		Vector3(0.0, half.y, half.z + 0.05),
		Vector3(ROOM_SIZE.x, ROOM_SIZE.y, 0.1),
		wall_material
	)
	_add_slab(
		"WallLeft",
		Vector3(-half.x - 0.05, half.y, 0.0),
		Vector3(0.1, ROOM_SIZE.y, ROOM_SIZE.z),
		wall_material
	)
	_add_slab(
		"WallRight",
		Vector3(half.x + 0.05, half.y, 0.0),
		Vector3(0.1, ROOM_SIZE.y, ROOM_SIZE.z),
		wall_material
	)
	_add_slab(
		"SkirtingBack",
		Vector3(0.0, 0.06, -half.z + 0.01),
		Vector3(ROOM_SIZE.x, 0.12, 0.02),
		skirting_material
	)
	_add_slab(
		"SkirtingLeft",
		Vector3(-half.x + 0.01, 0.06, 0.0),
		Vector3(0.02, 0.12, ROOM_SIZE.z),
		skirting_material
	)
	_add_slab(
		"SkirtingRight",
		Vector3(half.x - 0.01, 0.06, 0.0),
		Vector3(0.02, 0.12, ROOM_SIZE.z),
		skirting_material
	)
	var table_material: StandardMaterial3D = _surface(Color(0.2, 0.19, 0.18), 0.55)
	_add_slab("TableTop", Vector3(1.0, 0.74, -2.4), Vector3(0.9, 0.04, 0.6), table_material)
	for corner: Vector2 in [
		Vector2(-0.4, -0.25), Vector2(0.4, -0.25), Vector2(-0.4, 0.25), Vector2(0.4, 0.25)
	]:
		_add_slab(
			"TableLeg",
			Vector3(1.0 + corner.x, 0.36, -2.4 + corner.y),
			Vector3(0.04, 0.72, 0.04),
			table_material
		)


func _add_lights() -> void:
	var lamp: SpotLight3D = SpotLight3D.new()
	lamp.name = "CeilingLamp"
	lamp.position = Vector3(0.2, ROOM_SIZE.y - 0.15, -1.2)
	lamp.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	lamp.spot_range = 6.0
	lamp.spot_angle = 62.0
	lamp.spot_angle_attenuation = 0.8
	lamp.light_energy = 6.0
	lamp.light_color = Color(1.0, 0.98, 0.95)
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.5
	stage.add_child(lamp)
	var fill: OmniLight3D = OmniLight3D.new()
	fill.name = "WindowFill"
	fill.position = Vector3(-2.6, 2.0, 0.4)
	fill.omni_range = 6.5
	fill.light_energy = 0.9
	fill.light_color = Color(0.96, 0.98, 1.0)
	fill.shadow_enabled = true
	stage.add_child(fill)
	var rim: OmniLight3D = OmniLight3D.new()
	rim.name = "BackRim"
	rim.position = Vector3(1.8, 2.4, 2.8)
	rim.omni_range = 4.5
	rim.light_energy = 0.7
	rim.shadow_enabled = false
	stage.add_child(rim)


func _add_cabinet() -> TemporalProp:
	var prop: TemporalProp = PropFactory.prop("FilingCabinet", &"fallen_cabinet")
	prop.position = Vector3(-1.0, 0.0, -3.2)
	prop.rotation = Vector3(0.0, 0.35, 0.0)
	var size: Vector3 = Vector3(1.32, 0.47, 0.62)
	_shape_prop(
		prop, size, Vector3(0.0, size.y * 0.5, 0.0), _surface(Color(0.36, 0.37, 0.36), 0.45, 0.6)
	)
	var drawer_material: StandardMaterial3D = _surface(Color(0.3, 0.31, 0.3), 0.5, 0.6)
	for drawer: int in 4:
		var front: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(0.3, 0.4, 0.02)
		front.mesh = box
		front.material_override = drawer_material
		front.position = Vector3(-0.48 + drawer * 0.32, size.y * 0.5, size.z * 0.5 + 0.01)
		prop.add_child(front)
	(prop.get_node(^"Port") as Node3D).position = Vector3(0.0, size.y, size.z * 0.5)
	stage.add_child(prop)
	return prop


func _add_cake() -> TemporalProp:
	var prop: TemporalProp = PropFactory.prop("BirthdayCake", &"birthday_cake")
	prop.position = Vector3(1.0, 0.76, -2.45)
	var cylinder: CylinderMesh = CylinderMesh.new()
	cylinder.top_radius = 0.13
	cylinder.bottom_radius = 0.13
	cylinder.height = 0.11
	PropFactory.mesh_of(prop).mesh = cylinder
	PropFactory.mesh_of(prop).position = Vector3(0.0, 0.055, 0.0)
	PropFactory.mesh_of(prop).material_override = _surface(Color(0.8, 0.79, 0.76), 0.6)
	var shape: CollisionShape3D = PropFactory.collider_of(prop) as CollisionShape3D
	var box: BoxShape3D = shape.shape as BoxShape3D
	box.size = Vector3(0.26, 0.11, 0.26)
	shape.position = Vector3(0.0, 0.055, 0.0)
	var plate: MeshInstance3D = MeshInstance3D.new()
	var plate_mesh: CylinderMesh = CylinderMesh.new()
	plate_mesh.top_radius = 0.17
	plate_mesh.bottom_radius = 0.16
	plate_mesh.height = 0.008
	plate.mesh = plate_mesh
	plate.material_override = _surface(Color(0.85, 0.85, 0.84), 0.2)
	prop.add_child(plate)
	(prop.get_node(^"Port") as Node3D).position = Vector3(0.0, 0.12, 0.0)
	stage.add_child(prop)
	return prop


func _add_observer() -> void:
	var observer: Camera3D = Camera3D.new()
	observer.name = "Observer"
	observer.fov = 50.0
	observer.cull_mask = 0xFFFFF & ~(1 << 2)
	stage.add_child(observer)
	observer.look_at_from_position(Vector3(1.3, 1.45, -1.3), Vector3(0.1, 1.05, 1.2))
	observer.make_current()


func _shape_prop(prop: TemporalProp, size: Vector3, centre: Vector3, material: Material) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var mesh: MeshInstance3D = PropFactory.mesh_of(prop)
	mesh.mesh = box
	mesh.position = centre
	mesh.material_override = material
	var shape: CollisionShape3D = PropFactory.collider_of(prop) as CollisionShape3D
	(shape.shape as BoxShape3D).size = size
	shape.position = centre


func _add_slab(slab_name: String, centre: Vector3, size: Vector3, material: Material) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = slab_name
	body.position = centre
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	body.add_child(mesh)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box_shape: BoxShape3D = BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	stage.add_child(body)


static func _surface(albedo: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = albedo
	material.roughness = roughness
	material.metallic = metallic
	return material
