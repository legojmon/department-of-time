class_name PlaytestShutter
extends PlaytestProp
## The roll-up steel shutter of the third training room (archetype [code]seized_shutter[/code]):
## painted bureau teal when it was fitted, it rusted shut nine years later and has hung in the
## exit for thirty-six. Rewound below [code]seized[/code] it rolls up into the lintel and the
## way out is free; the rust follows the age continuously, the opening follows the phase.
##
## The room has no stock items to pay with ("비치 물품 없음"), so the price is employee-borne
## (P33): select only the shutter as the past side and hold F, and the wearer lives the years
## it gives back.
##
## The prop's origin is the middle of the opening on the floor, in the wall's plane; the
## curtain spans x -[constant WIDTH]/2..[constant WIDTH]/2 and y 0..[constant HEIGHT]. Guide
## rails, the brass port and the hood stay put; the curtain slides up into the wall.

const WIDTH: float = 3.0
const HEIGHT: float = 3.2
const SLATS: int = 16
const SLAT_DEPTH: float = 0.05
## Speed of the rolling motion (the state itself changes at once).
const ROLL_RATE: float = 2.6
const PAINT: Color = Color(0.27, 0.47, 0.55)
const RUST: Color = Color(0.43, 0.22, 0.12)
## Ages (years) between which the rust spreads over the paint.
const RUST_FROM_YEARS: float = 6.0
const RUST_FULL_YEARS: float = 34.0

## False for a shutter that is only hours stuck: its paint does not follow the age.
var rusts: bool = true
## The curtain: slats, bottom bar and its collider; moved up to open.
var curtain: Node3D

var _roll: float = 0.0
var _roll_target: float = 0.0
var _paint: ShaderMaterial


func _process(delta: float) -> void:
	_roll = PlaytestProp.approach(_roll, _roll_target, ROLL_RATE, delta)
	_pose()


## True while the shutter is rolled up (its phase, not its motion).
func is_open() -> bool:
	return _roll_target > 0.5


func _build_visual() -> void:
	_paint = PlaytestKit.prop_material(PAINT, 0.55, 0.35)
	var groove: ShaderMaterial = PlaytestKit.prop_material(PAINT, 0.7, 0.3, 0.45)
	var steel: StandardMaterial3D = PlaytestKit.plain_material(Color(0.2, 0.2, 0.21), 0.45, 0.8)
	curtain = Node3D.new()
	curtain.name = "Curtain"
	visual.add_child(curtain)
	var pitch: float = HEIGHT / SLATS
	for index: int in SLATS:
		var y: float = pitch * (index + 0.5)
		PlaytestKit.box(
			curtain,
			"Slat%d" % index,
			Vector3(0.0, y, 0.0),
			Vector3(WIDTH, pitch - 0.03, SLAT_DEPTH),
			_paint,
			PlaytestKit.NO_COLLISION
		)
		PlaytestKit.box(
			curtain,
			"Groove%d" % index,
			Vector3(0.0, y + pitch * 0.5, 0.0),
			Vector3(WIDTH, 0.032, SLAT_DEPTH * 0.6),
			groove,
			PlaytestKit.NO_COLLISION
		)
	var bar: MeshInstance3D = PlaytestKit.box(
		curtain,
		"BottomBar",
		Vector3(0.0, 0.05, 0.0),
		Vector3(WIDTH, 0.1, SLAT_DEPTH + 0.04),
		steel,
		PlaytestKit.NO_COLLISION
	)
	bar.set_meta(&"surface", &"steel")
	# One collider for the curtain on the interactable layer: the aim finds the shutter and
	# the player cannot walk through it.
	var body: MeshInstance3D = PlaytestKit.box(
		curtain,
		"Blocker",
		Vector3(0.0, HEIGHT * 0.5, 0.0),
		Vector3(WIDTH, HEIGHT, SLAT_DEPTH + 0.06),
		_paint,
		PlaytestKit.LAYER_INTERACTABLE
	)
	body.visible = false
	for side: float in [-1.0, 1.0]:
		PlaytestKit.box(
			visual,
			"Rail",
			Vector3(side * (WIDTH * 0.5 + 0.05), HEIGHT * 0.5, 0.0),
			Vector3(0.1, HEIGHT, 0.16),
			steel,
			PlaytestKit.LAYER_WORLD
		)
	PlaytestKit.box(
		visual,
		"Hood",
		Vector3(0.0, HEIGHT + 0.22, 0.12),
		Vector3(WIDTH + 0.3, 0.44, 0.3),
		steel,
		PlaytestKit.LAYER_WORLD
	)


func _apply_age(age_ms: int, _level: float, phase: StringName) -> void:
	_roll_target = 1.0 if phase == &"" else 0.0
	if not rusts:
		return
	var years: float = float(age_ms) / float(TimeUnits.MS_PER_YEAR)
	var rust: float = smoothstep(RUST_FROM_YEARS, RUST_FULL_YEARS, years)
	if _paint != null:
		_paint.set_shader_parameter(&"albedo_color", PAINT.lerp(RUST, rust))
		_paint.set_shader_parameter(&"roughness_value", lerpf(0.55, 0.92, rust))
		_paint.set_shader_parameter(&"metallic_value", lerpf(0.35, 0.05, rust))


func _ready() -> void:
	super._ready()
	_roll = _roll_target
	_pose()


func _pose() -> void:
	if curtain == null:
		return
	curtain.position = Vector3(0.0, _roll * (HEIGHT + 0.1), 0.0)
