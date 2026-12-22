class_name PlaytestLocker
extends PlaytestProp
## A tall steel locker (archetype [code]leaning_locker[/code]) that has begun to lean and will
## be on the floor in three hours. Standing it is too tall to climb; aged past
## [code]fallen[/code] it lies along the foot of the ledge and makes a step. It leans a little
## further the closer it gets, so its future can be read before it is spent.
##
## The origin is the bottom-left-front edge it tips over, as in [PlaytestCabinet].

const WIDTH: float = 0.85
const HEIGHT: float = 1.8
const DEPTH: float = 0.6
const TIP_RATE: float = 8.0
const PAINT: Color = Color(0.55, 0.36, 0.2)
## Lean in degrees when it enters the room and just before it goes.
const LEAN_FROM: float = 3.0
const LEAN_TO: float = 9.0

var _angle: float = 0.0
var _angle_target: float = 0.0


func _ready() -> void:
	super._ready()
	_angle = _angle_target
	_pose()


func _process(delta: float) -> void:
	_angle = PlaytestProp.approach(_angle, _angle_target, TIP_RATE, delta)
	_pose()


## True once it is down (its phase, not its motion).
func is_fallen() -> bool:
	return vessel.state.phase() == &"fallen"


func _build_visual() -> void:
	var paint: ShaderMaterial = PlaytestKit.prop_material(PAINT, 0.5, 0.3)
	var gap: ShaderMaterial = PlaytestKit.prop_material(PAINT, 0.7, 0.2, 0.3)
	var chrome: ShaderMaterial = PlaytestKit.prop_material(Color(0.8, 0.8, 0.78), 0.25, 1.0)
	PlaytestKit.box(
		visual,
		"Body",
		Vector3(WIDTH * 0.5, HEIGHT * 0.5, -DEPTH * 0.5),
		Vector3(WIDTH, HEIGHT, DEPTH),
		paint,
		PlaytestKit.LAYER_INTERACTABLE
	)
	for side: int in 2:
		var x: float = WIDTH * (0.25 + 0.5 * side)
		var leaf: Vector3 = Vector3(WIDTH * 0.5 - 0.035, HEIGHT - 0.1, 0.02)
		_part("Leaf", Vector3(x, HEIGHT * 0.5, 0.01), leaf, paint)
		var hinge_side: float = -1.0 if side == 0 else 1.0
		for height: float in [0.3, 0.9, 1.5]:
			var hinge: Vector3 = Vector3(x + hinge_side * (WIDTH * 0.25 - 0.03), height, 0.026)
			_part("Hinge", hinge, Vector3(0.018, 0.07, 0.014), chrome)
		for slot: int in 5:
			var at: Vector3 = Vector3(x, 1.52 + slot * 0.036, 0.021)
			_part("Vent", at, Vector3(0.2, 0.012, 0.004), gap)
		_part(
			"Handle",
			Vector3(x - hinge_side * 0.14, 0.95, 0.036),
			Vector3(0.02, 0.15, 0.028),
			chrome
		)
	_part(
		"Seam", Vector3(WIDTH * 0.5, HEIGHT * 0.5, 0.012), Vector3(0.008, HEIGHT - 0.1, 0.02), gap
	)


func _part(part_name: String, at: Vector3, size: Vector3, material: Material) -> void:
	PlaytestKit.box(visual, part_name, at, size, material, PlaytestKit.NO_COLLISION)


func _apply_age(age_ms: int, _level: float, phase: StringName) -> void:
	if phase == &"fallen":
		_angle_target = 90.0
		return
	var hours: float = float(age_ms) / float(TimeUnits.MS_PER_HOUR)
	_angle_target = lerpf(LEAN_FROM, LEAN_TO, clampf((hours - 20.0) / 3.0, 0.0, 1.0))


func _pose() -> void:
	if visual != null:
		visual.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(_angle)), Vector3.ZERO)
