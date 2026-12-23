class_name PlaytestIce
extends PlaytestProp
## The frozen floor of the basin in B1-10 (archetype [code]ice_floor[/code]). Below
## [code]melted[/code] it fills the basin and can be walked on, and hides what stands under
## it from the aim; at [code]melted[/code] only a sheet of water on the bottom is left, still
## selectable, and rewinding that freezes the floor again. The origin is the middle of the
## basin at floor level.

const SINK_RATE: float = 6.0
const WATER_DEPTH: float = 0.12

## Inner size of the basin; set before [method PlaytestProp.setup].
var basin: Vector3 = Vector3(16.0, 2.4, 7.0)

var _block: MeshInstance3D
var _material: ShaderMaterial
var _frozen_shape: CollisionShape3D
var _fill: float = 1.0
var _fill_target: float = 1.0


func _ready() -> void:
	super._ready()
	_fill = _fill_target
	_pose()


func _process(delta: float) -> void:
	_fill = PlaytestProp.approach(_fill, _fill_target, SINK_RATE, delta)
	_pose()


## Tells the ice where a lamp shines under it (world position).
func set_glow(at: Vector3, energy: float) -> void:
	_material.set_shader_parameter(&"glow_at", at)
	_material.set_shader_parameter(&"glow_energy", energy)


## True while the floor carries weight.
func is_frozen() -> bool:
	return _fill_target > 0.5


func _build_visual() -> void:
	_material = ShaderMaterial.new()
	_material.shader = preload("res://stages/playtest/materials/ice.gdshader")
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 1647
	noise.frequency = 0.012
	var texture: NoiseTexture2D = NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	_material.set_shader_parameter(&"noise_map", texture)
	_block = PlaytestKit.box(
		visual,
		"Block",
		Vector3(0.0, -basin.y * 0.5, 0.0),
		basin,
		_material,
		PlaytestKit.LAYER_INTERACTABLE
	)
	# The collider must not follow the sinking picture, so it moves to its own node.
	var body: Node = _block.get_node(^"Collider")
	_block.remove_child(body)
	var carrier: Node3D = Node3D.new()
	carrier.name = "Frozen"
	carrier.position = Vector3(0.0, -basin.y * 0.5, 0.0)
	visual.add_child(carrier)
	carrier.add_child(body)
	_frozen_shape = body.get_child(0) as CollisionShape3D
	var water: BoxShape3D = BoxShape3D.new()
	water.size = Vector3(basin.x, WATER_DEPTH, basin.z)
	var pool: Node3D = Node3D.new()
	pool.name = "Water"
	pool.position = Vector3(0.0, -basin.y + WATER_DEPTH * 0.5, 0.0)
	visual.add_child(pool)
	PlaytestKit.add_collider(pool, water, PlaytestKit.LAYER_INTERACTABLE)


func _apply_age(age_ms: int, _level: float, phase: StringName) -> void:
	var frozen: bool = phase != &"melted"
	_fill_target = 1.0 if frozen else WATER_DEPTH / basin.y
	if _frozen_shape != null:
		_frozen_shape.set_deferred(&"disabled", not frozen)
	if _material != null:
		var hours: float = float(age_ms) / float(TimeUnits.MS_PER_HOUR)
		# While it carries weight it keeps its frost: solid and liquid never look alike.
		var thaw: float = 0.45 * clampf((hours - 2.0) / 4.0, 0.0, 1.0)
		_material.set_shader_parameter(&"melt", thaw if frozen else 1.0)


func _pose() -> void:
	if _block == null:
		return
	_block.scale = Vector3(1.0, _fill, 1.0)
	_block.position = Vector3(0.0, -basin.y + basin.y * _fill * 0.5, 0.0)
	# The port rides on the surface, down to the water when the floor goes.
	port_marker().position.y = -basin.y + basin.y * _fill + 0.03
