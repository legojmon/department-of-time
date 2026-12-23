class_name PlaytestIce
extends PlaytestProp
## The frozen floor of the basin in B1-10 (archetype [code]ice_floor[/code]). Below
## [code]melted[/code] it fills the basin and can be walked on, and hides what stands under
## it from the aim; at [code]melted[/code] only a sheet of water on the bottom is left, still
## selectable, and rewinding that freezes the floor again. The origin is the middle of the
## basin at floor level.
## [br][br]
## The picture is one surface (basin.gdshader) that turns from ice to water and sinks, with
## broken pieces left floating. The water answers whoever wades in it with rings, and the
## pieces drift out of their way.

const MAPS: String = "res://assets/materials/ice/"
const SINK_RATE: float = 2.6
const MELT_RATE: float = 4.0
const WATER_DEPTH: float = 0.12
## Where the water is drawn: a little over the shins of its collider.
const WATER_LEVEL: float = 0.17
const RINGS: int = 8
const RING_LIFE_S: float = 3.0
## A wader starts a new ring every so many metres.
const RING_STRIDE: float = 0.5
const FLOES: int = 26

## Inner size of the basin; set before [method PlaytestProp.setup].
var basin: Vector3 = Vector3(16.0, 2.4, 7.0)

var _surface: MeshInstance3D
var _material: ShaderMaterial
var _frozen_shape: CollisionShape3D
var _fill: float = 1.0
var _fill_target: float = 1.0
var _melt: float = 0.0
var _rings: PackedVector4Array = PackedVector4Array()
var _next_ring: int = 0
var _last_wade: Vector3 = Vector3.INF
var _floes: Array[MeshInstance3D] = []
var _drift: Array[Vector3] = []
var _clock: float = 0.0


func _ready() -> void:
	super._ready()
	_fill = _fill_target
	_melt = 1.0 - roundf(_fill_target)
	var west: float = global_position.x - basin.x * 0.5
	var north: float = global_position.z - basin.z * 0.5
	_material.set_shader_parameter(&"basin", Vector4(west, north, west + basin.x, north + basin.z))
	_pose()


func _process(delta: float) -> void:
	_clock += delta
	var goal: float = 0.0 if is_frozen() else 1.0
	_melt = PlaytestProp.approach(_melt, goal, MELT_RATE, delta)
	# It goes soft first and sinks after; coming back it rises first and sets last.
	if is_frozen() or _melt > 0.55:
		_fill = PlaytestProp.approach(_fill, _fill_target, SINK_RATE, delta)
	_material.set_shader_parameter(&"melt", _melt)
	_pose()
	if _melt > 0.05:
		_stir(delta)


## Tells the ice where a lamp shines under it (world position).
func set_glow(at: Vector3, energy: float) -> void:
	_material.set_shader_parameter(&"glow_at", at)
	_material.set_shader_parameter(&"glow_energy", energy)


## True while the floor carries weight.
func is_frozen() -> bool:
	return _fill_target > 0.5


## Starts a ring on the water at [param at] (world), [param strength] about 0.2 for a step.
func ring(at: Vector3, strength: float) -> void:
	_rings[_next_ring] = Vector4(at.x, at.z, 0.0, strength)
	_next_ring = (_next_ring + 1) % RINGS


func _build_visual() -> void:
	_material = ShaderMaterial.new()
	_material.shader = preload("res://stages/playtest/materials/basin.gdshader")
	_material.set_shader_parameter(&"crack_field", load(MAPS + "crack_field.exr"))
	_material.set_shader_parameter(&"surface_map", load(MAPS + "ice_surface.png"))
	_material.set_shader_parameter(&"wave_map", load(MAPS + "water_normal.png"))
	_material.set_shader_parameter(&"caustic_map", load(MAPS + "caustics.png"))
	_rings.resize(RINGS)
	var sheet: PlaneMesh = PlaneMesh.new()
	sheet.size = Vector2(basin.x, basin.z)
	_surface = PlaytestKit.mesh_instance(visual, "Surface", sheet, _material)
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ice: BoxShape3D = BoxShape3D.new()
	ice.size = basin
	_frozen_shape = _solid("Frozen", ice, -basin.y * 0.5)
	var water: BoxShape3D = BoxShape3D.new()
	water.size = Vector3(basin.x, WATER_DEPTH, basin.z)
	_solid("Water", water, -basin.y + WATER_DEPTH * 0.5)
	_build_floes()


func _solid(body_name: String, shape: BoxShape3D, height: float) -> CollisionShape3D:
	var carrier: Node3D = Node3D.new()
	carrier.name = body_name
	carrier.position = Vector3(0.0, height, 0.0)
	visual.add_child(carrier)
	var body: StaticBody3D = PlaytestKit.add_collider(
		carrier, shape, PlaytestKit.LAYER_INTERACTABLE
	)
	return body.get_child(0) as CollisionShape3D


func _apply_age(age_ms: int, _level: float, phase: StringName) -> void:
	var frozen: bool = phase != &"melted"
	_fill_target = 1.0 if frozen else WATER_LEVEL / basin.y
	if _frozen_shape != null:
		_frozen_shape.set_deferred(&"disabled", not frozen)
	if _material != null:
		var hours: float = float(age_ms) / float(TimeUnits.MS_PER_HOUR)
		_material.set_shader_parameter(&"thaw", clampf((hours - 2.0) / 4.0, 0.0, 1.0))


func _pose() -> void:
	if _surface == null:
		return
	var level: float = -basin.y + basin.y * _fill
	_surface.position.y = level
	# The port rides on the surface, down to the water when the floor goes.
	port_marker().position.y = level + 0.03
	var broken: bool = _melt > 0.5
	for index: int in _floes.size():
		var floe: MeshInstance3D = _floes[index]
		floe.visible = broken
		var sway: float = _clock * 0.9 + index * 1.7
		floe.position.y = level + 0.012 * sin(sway)
		floe.rotation.x = 0.025 * sin(sway * 0.8)
		floe.rotation.z = 0.025 * cos(sway * 0.7)


## Rings and drifting pieces round whoever stands in the water.
func _stir(delta: float) -> void:
	for index: int in RINGS:
		var aged: Vector4 = _rings[index]
		aged.z += delta
		if aged.z > RING_LIFE_S:
			aged.w = 0.0
		_rings[index] = aged
	_material.set_shader_parameter(&"rings", _rings)
	var wader: Vector3 = _wader()
	if wader != Vector3.INF and wader.distance_to(_last_wade) > RING_STRIDE:
		ring(wader, 0.32)
		_last_wade = wader
	var half: Vector3 = basin * 0.5 - Vector3.ONE * 0.35
	for index: int in _floes.size():
		var floe: MeshInstance3D = _floes[index]
		if wader != Vector3.INF:
			var away: Vector3 = floe.global_position - wader
			away.y = 0.0
			var near: float = 1.0 - away.length() / 0.75
			if near > 0.0:
				_drift[index] += away.normalized() * near * 5.0 * delta
		_drift[index] *= exp(-0.9 * delta)
		floe.position += _drift[index] * delta
		floe.position.x = clampf(floe.position.x, -half.x, half.x)
		floe.position.z = clampf(floe.position.z, -half.z, half.z)
		floe.rotation.y += _drift[index].x * delta * 0.7


## Where somebody stands in the basin's water, or INF.
func _wader() -> Vector3:
	var view: Camera3D = get_viewport().get_camera_3d()
	if view == null:
		return Vector3.INF
	var local: Vector3 = to_local(view.global_position)
	if absf(local.x) > basin.x * 0.5 or absf(local.z) > basin.z * 0.5 or local.y > -0.2:
		return Vector3.INF
	return Vector3(view.global_position.x, 0.0, view.global_position.z)


## Pieces of the broken floor: flat, many-sided, thicker than they look.
func _build_floes() -> void:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 1647
	var material: StandardMaterial3D = PlaytestKit.plain_material(Color(0.62, 0.65, 0.66), 0.12)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color.a = 0.62
	material.normal_enabled = false
	material.roughness_texture = load(MAPS + "ice_surface.png") as Texture2D
	material.roughness = 0.5
	material.metallic_specular = 0.4
	material.uv1_triplanar = true
	for index: int in FLOES:
		var reach: float = dice.randf_range(0.1, 0.42)
		var floe: MeshInstance3D = PlaytestKit.mesh_instance(
			visual, "Floe%d" % index, _floe_mesh(dice, reach), material
		)
		floe.position = Vector3(
			dice.randf_range(-0.46, 0.46) * basin.x, 0.0, dice.randf_range(-0.42, 0.42) * basin.z
		)
		floe.rotation.y = dice.randf_range(0.0, TAU)
		floe.visible = false
		_floes.append(floe)
		_drift.append(Vector3.ZERO)


static func _floe_mesh(dice: RandomNumberGenerator, reach: float) -> ArrayMesh:
	var sides: int = dice.randi_range(5, 8)
	var rim: PackedVector3Array = PackedVector3Array()
	for side: int in sides:
		var angle: float = TAU * (side + dice.randf_range(-0.3, 0.3)) / sides
		var out: float = reach * dice.randf_range(0.65, 1.1)
		rim.append(Vector3(cos(angle) * out, 0.0, sin(angle) * out))
	var top: Vector3 = Vector3.UP * 0.014
	var bottom: Vector3 = Vector3.DOWN * dice.randf_range(0.04, 0.08)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for side: int in sides:
		var here: Vector3 = rim[side]
		var next: Vector3 = rim[(side + 1) % sides]
		for corner: Vector3 in [
			top,
			here * 0.95 + top,
			next * 0.95 + top,
			here * 0.95 + top,
			here + bottom,
			next * 0.95 + top,
			next * 0.95 + top,
			here + bottom,
			next + bottom,
		]:
			tool.add_vertex(corner)
	tool.generate_normals()
	return tool.commit()
