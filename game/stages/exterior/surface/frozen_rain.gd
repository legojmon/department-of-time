class_name FrozenRain
extends Node3D
## The rain hanging in the air: real points in space the player walks through.
##
## Two [MultiMesh] layers of drops on a repeating lattice (see
## [code]shaders/exterior_rain.gdshader[/code]): a dense one around the viewer and a sparse,
## deep one behind it. The drops never fall. They are pushed aside where the viewer has just
## walked and drift back over about two seconds.

## Drops in the near layer at density 1.
const NEAR_COUNT: int = 42000
## Drops in the far layer at density 1.
const FAR_COUNT: int = 30000
## Highest density scale accepted by [member density].
const MAX_DENSITY: float = 2.0
const SHADER: String = "res://stages/exterior/shaders/exterior_rain.gdshader"
const _WAKE_POINTS: int = 8
const _WAKE_SPACING: float = 0.3
const _WAKE_SECONDS: float = 2.2

## Scale of the number of drops, 0 (no rain) to [constant MAX_DENSITY]. 1 is the default look.
var density: float = 1.0:
	set = set_density

## Node whose position pushes the drops aside. When null, the current camera is used.
var wake_source: Node3D = null
## Height of the wake source above the ground it stands on (a camera's eye height).
var wake_source_height: float = 1.65

var _near: MultiMeshInstance3D
var _far: MultiMeshInstance3D
var _materials: Array[ShaderMaterial] = []
var _wake: Array[Vector4] = []
var _last_point: Vector3 = Vector3.INF


func _ready() -> void:
	var seed_value: int = 1647
	_near = _layer(NEAR_COUNT * 2, Vector3(18.0, 13.0, 18.0), seed_value, false)
	_far = _layer(FAR_COUNT * 2, Vector3(64.0, 42.0, 64.0), seed_value + 1, true)
	_near.name = "NearDrops"
	_far.name = "FarDrops"
	for _index: int in _WAKE_POINTS:
		_wake.append(Vector4(0.0, -1000.0, 0.0, 0.0))
	set_density(density)


func _process(delta: float) -> void:
	var source: Node3D = wake_source
	if source == null or not is_instance_valid(source):
		source = get_viewport().get_camera_3d()
	if source == null:
		return
	var feet: Vector3 = source.global_position - Vector3(0.0, wake_source_height, 0.0)
	# Slot 0 follows the viewer. The others are points left behind, fading out.
	for index: int in range(1, _WAKE_POINTS):
		_wake[index].w = maxf(_wake[index].w - delta / _WAKE_SECONDS, 0.0)
	if _last_point == Vector3.INF or _last_point.distance_to(feet) > 20.0:
		_last_point = feet
	elif _last_point.distance_to(feet) >= _WAKE_SPACING:
		var weakest: int = 1
		for index: int in range(2, _WAKE_POINTS):
			if _wake[index].w < _wake[weakest].w:
				weakest = index
		_wake[weakest] = Vector4(_last_point.x, _last_point.y, _last_point.z, 1.0)
		_last_point = feet
	_wake[0] = Vector4(feet.x, feet.y, feet.z, 1.0)
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter(&"wake", _wake)


## Sets [member density], clamped to 0..[constant MAX_DENSITY].
func set_density(value: float) -> void:
	density = clampf(value, 0.0, MAX_DENSITY)
	if _near == null:
		return
	_near.multimesh.visible_instance_count = roundi(NEAR_COUNT * density)
	_far.multimesh.visible_instance_count = roundi(FAR_COUNT * density)
	_near.visible = density > 0.0
	_far.visible = density > 0.0


## Number of drops drawn at the current density.
func visible_drop_count() -> int:
	if _near == null:
		return 0
	return _near.multimesh.visible_instance_count + _far.multimesh.visible_instance_count


## Hands the rain the shelter map and the shared sun and fog values.
func configure(shelter: Texture2D, rect: Rect2, max_height: float, shared: Dictionary) -> void:
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter(&"shelter_tex", shelter)
		material.set_shader_parameter(
			&"shelter_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y)
		)
		material.set_shader_parameter(&"shelter_height", max_height)
		for key: StringName in shared:
			material.set_shader_parameter(key, shared[key])


## The strongest push at [param point] from the current wake, 0..1 (for tests and debugging).
func wake_strength_at(point: Vector3) -> float:
	var best: float = 0.0
	for entry: Vector4 in _wake:
		var away: float = Vector2(point.x - entry.x, point.z - entry.z).length()
		var inside: bool = point.y >= entry.y - 0.1 and point.y <= entry.y + 2.15
		if inside:
			best = maxf(best, entry.w * (1.0 - smoothstep(0.0, 0.75, away)))
	return best


func _layer(count: int, lattice: Vector3, seed_value: int, far: bool) -> MultiMeshInstance3D:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = count
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count * 16)
	for index: int in count:
		var at: int = index * 16
		buffer[at] = 1.0
		buffer[at + 3] = rng.randf() * lattice.x
		buffer[at + 5] = 1.0
		buffer[at + 7] = 0.03 + rng.randf() * lattice.y
		buffer[at + 10] = 1.0
		buffer[at + 11] = rng.randf() * lattice.z
		# Custom data: size, a random number, stretch.
		buffer[at + 12] = lerpf(0.6, 1.5, pow(rng.randf(), 1.6))
		buffer[at + 13] = rng.randf()
		buffer[at + 14] = lerpf(0.9, 1.7, rng.randf())
		buffer[at + 15] = 0.0
	multimesh.buffer = buffer
	# The shader moves every drop next to the camera, so the bounds follow nothing: make them
	# large enough never to be culled.
	multimesh.custom_aabb = AABB(Vector3(-2000.0, -10.0, -2000.0), Vector3(4000.0, 120.0, 4000.0))
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(SHADER) as Shader
	material.set_shader_parameter(&"lattice", lattice)
	material.set_shader_parameter(&"sun_noise", load(ExteriorKit.NOISE_TEXTURE))
	if far:
		material.set_shader_parameter(&"drop_width", 0.02)
		material.set_shader_parameter(&"drop_height", 0.07)
		material.set_shader_parameter(&"opacity", 0.4)
		material.set_shader_parameter(&"min_pixels", 1.0)
		material.set_shader_parameter(&"wake_push", 0.0)
	_materials.append(material)
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
