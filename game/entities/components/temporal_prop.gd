class_name TemporalProp
extends Node3D
## Base script of prop roots (docs/tech/CONTRACTS.md §5): finds the prop's [TimeVessel]
## child and calls [method _apply_age] with every age the vessel applies, starting with the
## age the prop enters the stage with. A prop's look is a function of its age alone, so the
## same age always shows the same prop and every transfer can be undone.

## The prop's vessel; null when the prop has no [TimeVessel] child.
var vessel: TimeVessel


func _ready() -> void:
	for child: Node in get_children():
		if child is TimeVessel:
			vessel = child as TimeVessel
			break
	if vessel == null:
		Log.warn(&"exchange", "%s has no TimeVessel child" % name)
		return
	vessel.age_applied.connect(_apply_age)
	if vessel.state != null:
		_apply_age(vessel.state.age_ms, vessel.state.level(), vessel.state.phase())


## Override to show the prop at [param age_ms]: [param level] is the fraction of the
## lifeline lived (0..1) and [param phase] the id of the last lifeline event reached
## ([code]&""[/code] before the first). Drive meshes, animation and lights from these; colour
## is the [ChromaDriver]'s job. The base prop does nothing.
func _apply_age(_age_ms: int, _level: float, _phase: StringName) -> void:
	pass
