class_name FixtureButton
extends Fixture
## A round push button in a steel plate. E presses it; it stays lit for as long as
## [member lit] says.

signal pressed

const TRAVEL_M: float = 0.005

var lit: bool = false:
	set(value):
		lit = value
		if _glass != null:
			_glass.albedo_color = Color(0.95, 0.94, 0.92) if lit else Color(0.16, 0.16, 0.16)

var _cap: MeshInstance3D
var _glass: StandardMaterial3D


func _init() -> void:
	super._init()
	interactable.verb_key = "verb.press"
	_glass = PlaytestKit.emissive_material(Color(0.16, 0.16, 0.16), 1.0)
	var rim: StandardMaterial3D = PlaytestKit.plain_material(Color(0.5, 0.5, 0.5), 0.35, 0.8)
	var ring: MeshInstance3D = PlaytestKit.cylinder(self, "Ring", Vector3.ZERO, 0.027, 0.012, rim)
	ring.rotation.x = PI * 0.5
	_cap = PlaytestKit.cylinder(self, "Cap", Vector3(0.0, 0.0, 0.007), 0.019, 0.014, _glass)
	_cap.rotation.x = PI * 0.5
	_solid(Vector3.ZERO, Vector3(0.11, 0.11, 0.05))


func _on_used(_actor: Node) -> void:
	_announce(&"switch_on")
	var motion: Tween = _motion()
	motion.tween_property(_cap, ^"position:z", 0.007 - TRAVEL_M, 0.05)
	motion.tween_property(_cap, ^"position:z", 0.007, 0.12)
	pressed.emit()
