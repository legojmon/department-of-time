class_name SfxProps
extends Node
## Gives the room's objects their sounds from their age alone: what a lifeline event does
## when it is passed in either direction, what an object mutters on the way there, tape that
## winds while it is given hours, clocks that tick. Made by [method SfxDirector.bind].

## By archetype and lifeline event: the sound of reaching it and of going back before it.
## Each begins with the motion of the play-test prop.
const CROSSINGS: Dictionary[StringName, Dictionary] = {
	&"fallen_cabinet": {&"fallen": [&"cabinet_fall", &"cabinet_right"]},
	&"leaning_locker": {&"fallen": [&"locker_fall", &"locker_right"]},
	&"jammed_shutter": {&"jammed": [&"shutter_down", &"shutter_unjam"]},
	&"seized_shutter": {&"seized": [&"shutter_down", &"shutter_unjam"]},
	&"ice_floor": {&"melted": [&"ice_melt", &"ice_freeze"]},
	&"birthday_cake":
	{
		&"cream_fallen": [&"cake_decay", &"cake_decay"],
		&"cracked": [&"cake_decay", &"cake_decay"],
		&"mold": [&"cake_decay", &"cake_decay"],
	},
}
## By archetype: a sound every so many hours of age, while no event has been reached.
const STRAINS: Dictionary[StringName, StringName] = {
	&"leaning_locker": &"locker_lean", &"ice_floor": &"ice_crack"
}
const STRAIN_HOURS: float = 0.75
const STRAIN_GAP_S: float = 0.45
## Archetypes that run a loop while their age moves.
const WINDING: Dictionary[StringName, StringName] = {&"blank_reel": &"tape_wind"}
const WINDING_HOLD_S: float = 0.12
const CLOCKS: Array[StringName] = [&"wall_clock", &"supply_clock"]
## A real movement is never quite even.
const TICK_JITTER_S: float = 0.007

var _director: SfxDirector
var _watched: Array[_Watched] = []


class _Watched:
	extends RefCounted
	var vessel: TimeVessel
	var archetype: StringName
	var events: Array[StringName] = []
	var reached: Array[bool] = []
	var strain_step: int = 0
	var strain_wait: float = 0.0
	var loop: SfxVoice
	var loop_left: float = 0.0
	## Seconds to the next tick; negative for anything that is no clock.
	var tick_in: float = -1.0


func setup(director: SfxDirector) -> void:
	_director = director


## Listens to every object of [param stage] that is there now.
func watch_stage(stage: StageRoot) -> void:
	for node: Node in stage.get_tree().get_nodes_in_group(TimeVessel.GROUP):
		if stage.is_ancestor_of(node):
			watch(node as TimeVessel)


## Listens to [param vessel]; an object without a rule here stays silent.
func watch(vessel: TimeVessel) -> void:
	if vessel == null or vessel.state == null or is_watching(vessel):
		return
	var id: StringName = vessel.archetype_id
	var entry: _Watched = _Watched.new()
	entry.vessel = vessel
	entry.archetype = id
	if CROSSINGS.has(id):
		for event_id: StringName in CROSSINGS[id]:
			entry.events.append(event_id)
			entry.reached.append(vessel.state.has_reached(event_id))
	entry.strain_step = _strain_step(vessel.state.age_ms)
	if WINDING.has(id):
		entry.loop = _director.add_loop(WINDING[id], 0)
	if CLOCKS.has(id):
		# Two clocks in a room never tick together.
		entry.tick_in = randf()
	elif entry.events.is_empty() and entry.loop == null:
		return
	vessel.age_applied.connect(_on_age_applied.bind(entry))
	_watched.append(entry)


func is_watching(vessel: TimeVessel) -> bool:
	for entry: _Watched in _watched:
		if is_instance_valid(entry.vessel) and entry.vessel == vessel:
			return true
	return false


## Ice, or the water it became, for a player standing at [param feet] on [param collider];
## empty for any other floor ([param collider] may be null). The port of the ice rides on its
## surface, so feet below it in a melted basin are wet.
func wet_floor(collider: Node, feet: Vector3) -> StringName:
	for entry: _Watched in _watched:
		if entry.archetype != &"ice_floor" or not is_instance_valid(entry.vessel):
			continue
		if not entry.reached[0]:
			if collider != null and TimeVessel.find_for(collider) == entry.vessel:
				return &"ice"
			continue
		if feet.y < entry.vessel.port_global_position().y:
			return &"water"
	return &""


func _process(delta: float) -> void:
	advance(delta)


## Runs the clocks and lets loops die away; called every frame.
func advance(delta: float) -> void:
	for entry: _Watched in _watched:
		if not is_instance_valid(entry.vessel) or not entry.vessel.is_inside_tree():
			if entry.loop != null:
				entry.loop.wanted = 0.0
			continue
		entry.strain_wait = maxf(entry.strain_wait - delta, 0.0)
		if entry.loop != null:
			entry.loop_left = maxf(entry.loop_left - delta, 0.0)
			entry.loop.wanted = 1.0 if entry.loop_left > 0.0 else 0.0
			entry.loop.global_position = entry.vessel.port_global_position()
		if entry.tick_in >= 0.0:
			entry.tick_in -= delta
			if entry.tick_in < 0.0:
				entry.tick_in = maxf(
					entry.tick_in + 1.0 + randf_range(-1.0, 1.0) * TICK_JITTER_S, 0.0
				)
				_director.play_at(&"clock_tick", entry.vessel.port_global_position())


func _on_age_applied(age_ms: int, _level: float, _phase: StringName, entry: _Watched) -> void:
	entry.loop_left = WINDING_HOLD_S
	var crossed: bool = false
	var any_reached: bool = false
	for index: int in entry.events.size():
		var now: bool = entry.vessel.state.has_reached(entry.events[index])
		any_reached = any_reached or now
		if now == entry.reached[index]:
			continue
		entry.reached[index] = now
		if not crossed:
			# A reset can pass several events at once: one thing falls once.
			var pair: Array = CROSSINGS[entry.archetype][entry.events[index]]
			var id: StringName = pair[0 if now else 1]
			_director.play_at(id, entry.vessel.port_global_position())
		crossed = true
	var step: int = _strain_step(age_ms)
	if step == entry.strain_step:
		return
	entry.strain_step = step
	if crossed or any_reached or entry.strain_wait > 0.0 or not STRAINS.has(entry.archetype):
		return
	entry.strain_wait = STRAIN_GAP_S
	_director.play_at(STRAINS[entry.archetype], entry.vessel.port_global_position())


static func _strain_step(age_ms: int) -> int:
	return floori(float(age_ms) / (STRAIN_HOURS * TimeUnits.MS_PER_HOUR))
