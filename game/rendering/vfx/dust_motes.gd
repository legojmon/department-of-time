class_name DustMotes
extends MultiMeshInstance3D
## Dust hanging in a light shaft (docs/art/style-bible.md: dead zones are lit by one corridor
## light, with dust in its shaft). One [MultiMesh] of camera-facing quads, seeded once inside
## the box [member extents]; the shader lights each mote by its place in the shaft cone of
## [member light], so no per-frame script work runs.

const _SHADER: Shader = preload("res://rendering/shaders/dust_motes.gdshader")

static var _material: ShaderMaterial

## Number of motes; a few hundred is plenty.
@export_range(1, 8000, 1) var count: int = 600:
	set(value):
		count = value
		_rebuild()
## Half-size of the box the motes fill, in local metres.
@export var extents: Vector3 = Vector3(1.5, 1.0, 1.5):
	set(value):
		extents = value
		_rebuild()
## The light whose shaft reveals the motes (a spot light works best).
@export var light: Light3D
## Hang perfectly still even outside dead zones.
@export var freeze: bool = false:
	set(value):
		freeze = value
		_push_freeze()
## Seed of the mote placement.
@export var seed_value: int = 1:
	set(value):
		seed_value = value
		_rebuild()


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	material_override = shared_material()
	_rebuild()
	_push_freeze()
	_push_light()


func _process(_delta: float) -> void:
	_push_light()


## The shared dust material.
static func shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SHADER
	return _material


## Deterministic mote positions: [param amount] points inside the box of half-size
## [param half_size], from [param placement_seed].
static func scatter(amount: int, half_size: Vector3, placement_seed: int) -> PackedVector3Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = placement_seed
	var out: PackedVector3Array = []
	out.resize(amount)
	for i: int in amount:
		out[i] = Vector3(
			rng.randf_range(-half_size.x, half_size.x),
			rng.randf_range(-half_size.y, half_size.y),
			rng.randf_range(-half_size.z, half_size.z)
		)
	return out


func _rebuild() -> void:
	if not is_node_ready():
		return
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	var points: PackedVector3Array = scatter(count, extents, seed_value)
	for i: int in count:
		mm.set_instance_transform(i, Transform3D(Basis(), points[i]))
		mm.set_instance_custom_data(i, Color(float(i % 97) / 97.0, 0.0, 0.0, 0.0))
	mm.custom_aabb = AABB(-extents - Vector3.ONE * 0.1, extents * 2.0 + Vector3.ONE * 0.2)
	multimesh = mm
	custom_aabb = mm.custom_aabb


func _push_freeze() -> void:
	set_instance_shader_parameter(&"freeze", 1.0 if freeze else 0.0)


func _push_light() -> void:
	if light == null or not is_inside_tree() or not light.is_inside_tree():
		return
	var xf: Transform3D = light.global_transform
	set_instance_shader_parameter(&"shaft_origin", xf.origin)
	set_instance_shader_parameter(&"light_dir", -xf.basis.z.normalized())
	var c: Color = light.light_color * light.light_energy
	set_instance_shader_parameter(&"light_color", Vector3(c.r, c.g, c.b))
	if light is SpotLight3D:
		var spot: SpotLight3D = light as SpotLight3D
		var length: float = spot.spot_range
		set_instance_shader_parameter(&"shaft_length", length)
		set_instance_shader_parameter(&"shaft_radius", tan(deg_to_rad(spot.spot_angle)) * length)
		set_instance_shader_parameter(&"shaft_near_radius", 0.05)
