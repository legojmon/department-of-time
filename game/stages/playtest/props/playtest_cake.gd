class_name PlaytestCake
extends PlaytestProp
## A two-tier birthday cake on a side table (archetype [code]birthday_cake[/code]). Its look
## follows the lifeline: the cream collapses ([code]cream_fallen[/code]), the sponge dries
## and cracks ([code]cracked[/code]), mould spreads ([code]mold[/code]), and at
## [code]dust[/code] it is struck off. The origin is the centre of the cake's base.

const BASE_RADIUS: float = 0.17
const TOP_RADIUS: float = 0.115
const BASE_HEIGHT: float = 0.11
const TOP_HEIGHT: float = 0.09

var _base: MeshInstance3D
var _top: MeshInstance3D
var _plate_material: ShaderMaterial
var _cream: ShaderMaterial
var _sponge: ShaderMaterial
var _mould: MeshInstance3D
var _sag: float = 0.0
var _sag_target: float = 0.0


func _process(delta: float) -> void:
	_sag = PlaytestProp.approach(_sag, _sag_target, 5.0, delta)
	_pose()


func _ready() -> void:
	super._ready()
	_sag = _sag_target
	_pose()


func _build_visual() -> void:
	_plate_material = PlaytestKit.prop_material(Color(0.9, 0.9, 0.88), 0.2, 0.0)
	_cream = PlaytestKit.prop_material(Color(0.96, 0.74, 0.82), 0.55)
	_sponge = PlaytestKit.prop_material(Color(0.96, 0.86, 0.7), 0.8)
	PlaytestKit.cylinder(visual, "Plate", Vector3(0.0, 0.006, 0.0), 0.23, 0.012, _plate_material)
	_base = PlaytestKit.cylinder(
		visual,
		"Base",
		Vector3(0.0, 0.012 + BASE_HEIGHT * 0.5, 0.0),
		BASE_RADIUS,
		BASE_HEIGHT,
		_cream,
		PlaytestKit.LAYER_INTERACTABLE,
		40
	)
	_top = PlaytestKit.cylinder(
		visual,
		"Top",
		Vector3(0.0, 0.012 + BASE_HEIGHT + TOP_HEIGHT * 0.5, 0.0),
		TOP_RADIUS,
		TOP_HEIGHT,
		_cream,
		PlaytestKit.NO_COLLISION,
		40
	)
	for index: int in 12:
		var angle: float = TAU * index / 12.0
		var dollop: SphereMesh = SphereMesh.new()
		dollop.radius = 0.018
		dollop.height = 0.03
		var piece: MeshInstance3D = PlaytestKit.mesh_instance(
			_base, "Dollop%d" % index, dollop, _cream
		)
		piece.position = Vector3(
			cos(angle) * (BASE_RADIUS - 0.012),
			BASE_HEIGHT * 0.5,
			sin(angle) * (BASE_RADIUS - 0.012)
		)
	var mould_mesh: SphereMesh = SphereMesh.new()
	mould_mesh.radius = TOP_RADIUS * 0.9
	mould_mesh.height = 0.05
	_mould = PlaytestKit.mesh_instance(
		visual, "Mould", mould_mesh, PlaytestKit.prop_material(Color(0.42, 0.5, 0.3), 0.95)
	)
	_mould.position = Vector3(0.02, 0.012 + BASE_HEIGHT + TOP_HEIGHT, 0.01)
	_mould.visible = false


func _apply_age(_age_ms: int, level: float, phase: StringName) -> void:
	var stage: int = _stage_of(phase)
	_sag_target = 0.0 if stage < 1 else 1.0
	var dry: float = clampf(level * 2.0, 0.0, 1.0)
	var cream_colour: Color = Color(0.96, 0.74, 0.82).lerp(Color(0.8, 0.66, 0.6), dry)
	if stage >= 2:
		cream_colour = cream_colour.darkened(0.25)
	_cream.set_shader_parameter(&"albedo_color", cream_colour)
	_cream.set_shader_parameter(&"roughness_value", 0.95 if stage >= 2 else 0.55)
	if _mould != null:
		_mould.visible = stage >= 3


func _pose() -> void:
	if _top == null:
		return
	# The collapsed cream: the top tier slumps and spreads.
	var squash: float = lerpf(1.0, 0.55, _sag)
	var spread: float = lerpf(1.0, 1.12, _sag)
	_top.scale = Vector3(spread, squash, spread)
	_top.position.y = 0.012 + BASE_HEIGHT + TOP_HEIGHT * squash * 0.5


## 0 fresh, 1 cream fallen, 2 cracked, 3 mould, 4 dust.
static func _stage_of(phase: StringName) -> int:
	match phase:
		&"cream_fallen":
			return 1
		&"cracked":
			return 2
		&"mold":
			return 3
		&"dust":
			return 4
	return 0
