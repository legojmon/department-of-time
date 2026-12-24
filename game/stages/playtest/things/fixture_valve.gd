class_name FixtureValve
extends Fixture
## A handwheel with its pressure gauge. Each E gives it a third of a turn and the needle
## climbs; at the top the relief valve blows off steam and the needle falls back.

const TURN_S: float = 0.7
const TURNS_TO_TOP: int = 4
const NEEDLE_LOW: float = 135.0
const NEEDLE_HIGH: float = -118.0

var wheel: Node3D
var needle: Node3D
var steam: GPUParticles3D

var _turns: int = 0


func _ready() -> void:
	interactable.verb_key = "verb.turn"
	needle.rotation.z = deg_to_rad(_needle_angle())


## How far the pressure is up, 0 to 1.
func pressure() -> float:
	return float(_turns) / TURNS_TO_TOP


func _on_used(_actor: Node) -> void:
	_turns += 1
	_announce(&"valve_turn")
	var motion: Tween = _motion()
	var turned: float = wheel.rotation.z - TAU / 3.0
	motion.tween_property(wheel, ^"rotation:z", turned, TURN_S).set_trans(Tween.TRANS_SINE)
	(
		motion
		. parallel()
		. tween_property(needle, ^"rotation:z", deg_to_rad(_needle_angle()), TURN_S * 1.4)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	if _turns >= TURNS_TO_TOP:
		motion.tween_callback(_blow_off)


func _blow_off() -> void:
	_turns = 0
	if steam != null:
		steam.restart()
		steam.emitting = true
	_announce(&"steam")
	var motion: Tween = _motion()
	motion.tween_property(needle, ^"rotation:z", deg_to_rad(_needle_angle()), 1.6)


func _needle_angle() -> float:
	return lerpf(NEEDLE_LOW, NEEDLE_HIGH, minf(0.18 + pressure() * 0.8, 1.0))
