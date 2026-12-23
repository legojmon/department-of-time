extends GdUnitTestSuite
## The numbers behind the two longer play-test rooms, read from their data files: the room
## cannot be solved without its idea, can be solved with it, and never becomes unsolvable.
## The walking half (heights, sight lines) is checked by PlaytestHallAutopilot.

const HOUR: int = TimeUnits.MS_PER_HOUR
## Grid of the exhaustive search; every number in both rooms is a multiple of it.
const STEP: int = 1_800_000


func test_ledge_needs_the_tape_and_the_fallen_locker() -> void:
	var need: int = _to_open()
	var floor_room: int = _headroom(&"supply_clock") + _headroom(&"leaning_locker")
	assert_int(need).is_equal(12 * HOUR)
	assert_int(floor_room).is_less(need)
	assert_int(floor_room + _headroom(&"blank_reel")).is_greater_equal(need)
	# The clock cannot swallow what the locker needs to fall.
	assert_int(_to_event(&"leaning_locker", &"fallen")).is_less(_headroom(&"leaning_locker"))


func test_ice_needs_the_tape_and_a_refrozen_floor() -> void:
	var need: int = _to_open()
	var without_tape: int = _headroom(&"ice_floor") + _headroom(&"supply_clock")
	assert_int(without_tape).is_less(need)
	assert_int(_to_event(&"ice_floor", &"melted")).is_less_equal(_headroom(&"ice_floor"))
	# With the shutter up there is room to keep the ice under its melting age.
	var elsewhere: int = _headroom(&"supply_clock") + _headroom(&"blank_reel")
	assert_int(need - elsewhere).is_less(_to_event(&"ice_floor", &"melted"))


func test_no_vessel_can_be_destroyed_or_locked() -> void:
	for id: StringName in [
		&"jammed_shutter", &"leaning_locker", &"supply_clock", &"blank_reel", &"ice_floor"
	]:
		var archetype: ObjectArchetype = Database.archetype(id)
		assert_array(archetype.validate()).is_empty()
		var state: VesselState = VesselState.new(
			id, archetype.kind, archetype.lifeline, archetype.lifeline.life_ms
		)
		assert_bool(state.is_struck_off()).is_false()
		assert_bool(state.is_irreversible()).is_false()
		assert_bool(state.locked).is_false()


## Walks every state of the ice room on a half-hour grid. The tape can be traded only while
## the floor is melted (the aim cannot reach it), and leaving needs shutter up, floor frozen.
func test_every_reachable_state_of_the_ice_room_can_still_be_solved() -> void:
	var ids: Array[StringName] = [&"jammed_shutter", &"ice_floor", &"blank_reel", &"supply_clock"]
	var start: PackedInt64Array = PackedInt64Array()
	var life: PackedInt64Array = PackedInt64Array()
	for id: StringName in ids:
		var archetype: ObjectArchetype = Database.archetype(id)
		start.append(_steps(archetype.default_age_ms()))
		life.append(_steps(archetype.lifeline.life_ms))
	var melted: int = _steps(_event_age(&"ice_floor", &"melted"))
	var open: int = _steps(_event_age(&"jammed_shutter", &"jammed") - 1)
	var forward: Dictionary[PackedInt64Array, bool] = {start: true}
	var backward: Dictionary[PackedInt64Array, Array] = {}
	var queue: Array[PackedInt64Array] = [start]
	while not queue.is_empty():
		var state: PackedInt64Array = queue.pop_back()
		for next: PackedInt64Array in _moves(state, life, melted):
			if not backward.has(next):
				backward[next] = []
			backward[next].append(state)
			if not forward.has(next):
				forward[next] = true
				queue.append(next)
	var solvable: Dictionary[PackedInt64Array, bool] = {}
	for state: PackedInt64Array in forward:
		if state[0] <= open and state[1] < melted:
			solvable[state] = true
			queue.append(state)
	assert_int(queue.size()).is_greater(0)
	assert_bool(solvable.has(start)).is_false()
	while not queue.is_empty():
		var state: PackedInt64Array = queue.pop_back()
		for previous: PackedInt64Array in backward.get(state, []):
			if not solvable.has(previous):
				solvable[previous] = true
				queue.append(previous)
	assert_int(solvable.size()).is_equal(forward.size())


## Whole grid steps in [param age_ms].
static func _steps(age_ms: int) -> int:
	@warning_ignore("integer_division")
	return age_ms / STEP


## States one grid step away from [param state].
static func _moves(
	state: PackedInt64Array, life: PackedInt64Array, melted: int
) -> Array[PackedInt64Array]:
	var found: Array[PackedInt64Array] = []
	for from: int in state.size():
		for to: int in state.size():
			if from == to or state[from] == 0 or state[to] == life[to]:
				continue
			if (from == 2 or to == 2) and state[1] < melted:
				continue
			var next: PackedInt64Array = state.duplicate()
			next[from] -= 1
			next[to] += 1
			found.append(next)
	return found


static func _headroom(id: StringName) -> int:
	var archetype: ObjectArchetype = Database.archetype(id)
	return archetype.lifeline.life_ms - archetype.default_age_ms()


static func _event_age(id: StringName, event_id: StringName) -> int:
	return Database.archetype(id).lifeline.find_event(event_id).at_ms


static func _to_event(id: StringName, event_id: StringName) -> int:
	return _event_age(id, event_id) - Database.archetype(id).default_age_ms()


## Hours to take off the exit shutter before it rolls up.
static func _to_open() -> int:
	return (
		Database.archetype(&"jammed_shutter").default_age_ms()
		- (_event_age(&"jammed_shutter", &"jammed") - 1)
	)
