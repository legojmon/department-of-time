class_name AfterimageVessel
extends TimeVessel
## The [TimeVessel] of an afterimage copy: shows the prop at a fixed target age and never
## joins a ledger, a stage or the vessel group, so gameplay cannot see or couple it. Used by
## [TimeAfterimage] only.

## The age the copy shows, in milliseconds.
var target_age_ms: int = 0


func _init() -> void:
	remove_from_group(GROUP)


func _enter_tree() -> void:
	pass


func _ready() -> void:
	archetype = Database.archetype(archetype_id)
	if archetype == null:
		return
	state = VesselState.new(&"", archetype.kind, archetype.lifeline, target_age_ms)
	var driver: ChromaDriver = chroma_driver()
	if driver != null:
		driver.set_chroma(state.chroma())
	age_applied.emit(state.age_ms, state.level(), state.phase())


func _exit_tree() -> void:
	pass
