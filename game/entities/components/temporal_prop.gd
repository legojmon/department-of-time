class_name TemporalProp
extends Node3D
## Base script of prop roots (docs/tech/CONTRACTS.md §5): finds the prop's [TimeVessel]
## child and calls [method _apply_age] with every age the vessel applies, starting with the
## age the prop enters the stage with, and [method _apply_struck_off] whenever the object
## is struck off or brought back. A prop's look is a function of its age alone, so the same
## age always shows the same prop and every transfer can be undone.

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
	vessel.struck_off_changed.connect(_apply_struck_off)
	if vessel.state != null:
		_apply_age(vessel.state.age_ms, vessel.state.level(), vessel.state.phase())
		_apply_struck_off(vessel.is_struck_off())


## Override to show the prop at [param age_ms]: [param level] is the fraction of the
## lifeline lived (0..1) and [param phase] the id of the last lifeline event reached
## ([code]&""[/code] before the first). Drive meshes, animation and lights from these; colour
## is the [ChromaDriver]'s job. The base prop does nothing.
## [br][br]
## Switch every discrete state (fallen or standing, whole or mouldy) on [param phase] alone:
## it is the state objectives read through [method VesselState.has_reached], so the look and
## the objective agree at every boundary (docs/DECISIONS.md P32). An event applies from its
## own age on; a continuous blend towards an event may move with the age but must not show
## the event's state before [param phase] names it, nor leave it while it still does.
func _apply_age(_age_ms: int, _level: float, _phase: StringName) -> void:
	pass


## Override to show the prop destroyed ([param _struck] true: ash, dust, a heap) or whole
## again after a reset (docs/DECISIONS.md P30). Called once from [method _ready] with the
## state the prop enters with, then on every change, after the [method _apply_age] of the
## same change. The base prop does nothing; greying out is the [ChromaDriver]'s job.
func _apply_struck_off(_struck: bool) -> void:
	pass
