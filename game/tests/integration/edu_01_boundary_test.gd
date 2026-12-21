extends GdUnitTestSuite
## The first room's look and its clear_door objective read the same lifeline state at every
## boundary (docs/DECISIONS.md P32). A lifeline event applies from its own age on, so at
## exactly 22 years minus 2 days the cabinet has fallen, shows it, and the door is blocked;
## one millisecond younger it stands and the door is clear. The objective is tracked from the
## state with StageRoot.track_objective, never from a raw age.

const ROOM: String = "res://tests/integration/fixtures/edu_01_exchange_room.tscn"
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _room: StageRoot
var _cabinet: TimeVessel
var _cake: TimeVessel
## Phase the cabinet prop was last asked to show.
var _shown: StringName = &""
var _objective_events: Array = []


func before_test() -> void:
	_objective_events.clear()
	var scene: PackedScene = load(ROOM)
	_room = auto_free(scene.instantiate() as StageRoot)
	_cabinet = _room.get_node(^"FallenCabinet/TimeVessel") as TimeVessel
	_cake = _room.get_node(^"BirthdayCake/TimeVessel") as TimeVessel
	add_child(_room)
	_shown = _cabinet.state.phase()
	_cabinet.age_applied.connect(
		func(_age_ms: int, _level: float, phase: StringName) -> void: _shown = phase
	)
	Events.objective_changed.connect(_on_objective_changed)
	_room.track_objective(&"clear_door", _cabinet.state, &"fallen")


func after_test() -> void:
	Events.objective_changed.disconnect(_on_objective_changed)


func test_the_room_starts_with_the_door_blocked() -> void:
	assert_str(_shown).is_equal("fallen")
	assert_bool(_room.is_objective_done(&"clear_door")).is_false()
	assert_array(_objective_events).is_empty()


func test_look_and_objective_agree_one_millisecond_either_side_of_the_fall() -> void:
	var fell: int = _cabinet.state.lifeline.find_event(&"fallen").at_ms
	assert_int(fell).is_equal(22 * YEAR - 2 * DAY)
	for age: int in [fell + 1, fell, fell - 1, fell, fell + 1, fell - 1, fell]:
		_set_cabinet_age(age)
		var label: String = "age %d (fell at %d)" % [age, fell]
		var looks_fallen: bool = _shown == &"fallen"
		assert_bool(looks_fallen).override_failure_message(label).is_equal(age >= fell)
		var door_clear: bool = _room.is_objective_done(&"clear_door")
		assert_bool(door_clear).override_failure_message(label).is_equal(not looks_fallen)


func test_each_crossing_is_announced_once() -> void:
	var fell: int = _cabinet.state.lifeline.find_event(&"fallen").at_ms
	for age: int in [fell, fell - 1, fell - DAY, fell, fell + 5, fell - 1]:
		_set_cabinet_age(age)
	assert_array(_objective_events).is_equal(
		[["clear_door", true], ["clear_door", false], ["clear_door", true]]
	)


func test_reset_blocks_the_door_again() -> void:
	_set_cabinet_age(22 * YEAR - 3 * DAY)
	assert_bool(_room.is_objective_done(&"clear_door")).is_true()
	_room.reset_room()
	assert_str(_shown).is_equal("fallen")
	assert_bool(_room.is_objective_done(&"clear_door")).is_false()


func test_an_objective_can_be_done_once_an_event_is_reached() -> void:
	_room.track_objective(&"exit", _cake.state, &"mold", true)
	assert_bool(_room.is_objective_done(&"exit")).is_false()
	var mould: int = _cake.state.lifeline.find_event(&"mold").at_ms
	_room.ledger.transfer(_cabinet.state.id, _cake.state.id, mould - 1 - _cake.state.age_ms)
	assert_bool(_room.is_objective_done(&"exit")).is_false()
	_room.ledger.transfer(_cabinet.state.id, _cake.state.id, 1)
	assert_str(_cake.state.phase()).is_equal("mold")
	assert_bool(_room.is_objective_done(&"exit")).is_true()


func test_tracking_again_replaces_the_earlier_tracking() -> void:
	_room.track_objective(&"clear_door", _cake.state, &"mold", true)
	_set_cabinet_age(22 * YEAR - 3 * DAY)
	assert_bool(_room.is_objective_done(&"clear_door")).is_false()


func test_unknown_objectives_and_events_are_ignored() -> void:
	_room.track_objective(&"win_the_lottery", _cabinet.state, &"fallen")
	_room.track_objective(&"exit", _cabinet.state, &"no_such_event")
	_room.track_objective(&"exit", null, &"fallen")
	_set_cabinet_age(22 * YEAR - 3 * DAY)
	assert_bool(_room.is_objective_done(&"exit")).is_false()
	assert_bool(_room.is_objective_done(&"win_the_lottery")).is_false()


## Moves time between the cabinet and the cake until the cabinet is [param age] old.
func _set_cabinet_age(age: int) -> void:
	var delta: int = _cabinet.state.age_ms - age
	var ledger: TimeLedger = _room.ledger
	if delta > 0:
		assert_int(ledger.transfer(_cabinet.state.id, _cake.state.id, delta)).is_equal(delta)
	elif delta < 0:
		assert_int(ledger.transfer(_cake.state.id, _cabinet.state.id, -delta)).is_equal(-delta)
	assert_int(_cabinet.state.age_ms).is_equal(age)


func _on_objective_changed(_stage_id: StringName, objective_id: StringName, done: bool) -> void:
	_objective_events.append([objective_id, done])
