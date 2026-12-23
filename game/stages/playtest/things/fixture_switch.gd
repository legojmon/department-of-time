class_name FixtureSwitch
extends Fixture
## A switch for one or more lamps: the lever on a wall plate, or a desk lamp's own.

## Lamps it feeds, with the brightness each has when on.
var lamps: Dictionary[Light3D, float] = {}
## Glowing surfaces that go with them.
var glows: Array[StandardMaterial3D] = []
## The part that tips over, if there is one, and by how much (degrees about X).
var lever: Node3D
var throw_degrees: float = 24.0
var is_on: bool = true


func _ready() -> void:
	_show(false)


func _on_used(_actor: Node) -> void:
	is_on = not is_on
	_announce(&"switch_on" if is_on else &"switch_off")
	_show(true)


func _show(animated: bool) -> void:
	interactable.verb_key = "verb.switch_off" if is_on else "verb.switch_on"
	for lamp: Light3D in lamps:
		lamp.visible = is_on
	for glow: StandardMaterial3D in glows:
		glow.emission_enabled = is_on
	if lever == null:
		return
	var tip: float = deg_to_rad(-throw_degrees if is_on else throw_degrees)
	if animated:
		_motion().tween_property(lever, ^"rotation:x", tip, 0.07)
	else:
		lever.rotation.x = tip
