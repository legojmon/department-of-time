extends GdUnitTestSuite
## Integration tests of the room exit (docs/DECISIONS.md P28, ADR 0010): carrying a traded
## object out of a room closes that room's books. The room takes a fresh baseline of every
## vessel still in it, the leaving vessel is settled, and R returns to the newest baseline.
## A vessel that comes back joins with the age it has then. Whatever is carried where, the
## world total over every room (and the props between rooms) never changes, before or after
## any R.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _office: StageRoot
var _corridor: StageRoot
var _cabinet: TimeVessel
var _cake: TimeVessel
var _clock: TimeVessel
var _crate: TimeVessel
## A node outside both rooms, where carried props are between rooms.
var _hands: Node3D
var _notices: Array[String] = []
var _world_total: int = 0


func before_test() -> void:
	_notices.clear()
	_office = auto_free(PropFactory.stage())
	_office.name = "Office"
	_cabinet = _add_prop(_office, "Cabinet", &"fallen_cabinet")
	_cake = _add_prop(_office, "Cake", &"birthday_cake")
	_clock = _add_prop(_office, "Clock", &"wall_clock")
	_corridor = auto_free(PropFactory.stage())
	_corridor.name = "Corridor"
	_crate = _add_prop(_corridor, "Crate", &"fallen_cabinet", "30y")
	_hands = auto_free(Node3D.new())
	_hands.name = "Hands"
	add_child(_office)
	add_child(_corridor)
	add_child(_hands)
	Events.notice.connect(_on_notice)
	_world_total = _world()
	assert_int(_world_total).is_equal(22 * YEAR + 2 * HOUR + 6 * HOUR + 30 * YEAR)


func after_test() -> void:
	Events.notice.disconnect(_on_notice)


func test_carry_out_then_reset_keeps_what_left() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	await _carry(_cake, _corridor)
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_check_world()
	_office.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 2 * DAY)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + 2 * DAY)
	_check_world()
	_corridor.reset_room()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + 2 * DAY)
	_check_world()


func test_reset_after_carry_out_returns_to_the_newest_baseline() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	_transfer(_office, _clock, _cabinet, 4 * HOUR)
	await _carry(_cake, _corridor)
	_transfer(_office, _cabinet, _clock, 10 * HOUR)
	_office.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 2 * DAY + 4 * HOUR)
	assert_int(_clock.state.age_ms).is_equal(2 * HOUR)
	_check_world()


func test_carry_in_then_reset_conserves_both_rooms() -> void:
	var lamp: TimeVessel = _add_prop(_corridor, "Lamp", &"wall_clock", "1h")
	_world_total += HOUR
	_transfer(_corridor, _crate, lamp, 3 * HOUR)
	await _carry(lamp, _office)
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_check_world()
	_transfer(_office, lamp, _cake, 2 * HOUR)
	_transfer(_office, _cabinet, lamp, 8 * HOUR)
	_office.reset_room()
	assert_int(lamp.state.age_ms).is_equal(4 * HOUR)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	_check_world()
	_corridor.reset_room()
	assert_int(_crate.state.age_ms).is_equal(30 * YEAR - 3 * HOUR)
	_check_world()


func test_carry_out_and_back_then_reset_conserves() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	await _carry(_cake, _corridor)
	_transfer(_corridor, _crate, _cake, DAY)
	await _carry(_cake, _office)
	assert_array(_notices).is_equal(
		[StageRoot.CARRY_OUT_NOTICE_KEY, StageRoot.CARRY_OUT_NOTICE_KEY]
	)
	_check_world()
	_transfer(_office, _cabinet, _cake, DAY)
	_office.reset_room()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + 3 * DAY)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 2 * DAY)
	_check_world()
	_corridor.reset_room()
	assert_int(_crate.state.age_ms).is_equal(30 * YEAR - DAY)
	_check_world()


func test_carried_between_rooms_the_prop_is_still_in_the_world() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	await _carry(_cake, _hands)
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_office.reset_room()
	_check_world()
	await _carry(_cake, _corridor)
	_corridor.reset_room()
	_check_world()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + 2 * DAY)


func test_an_untraded_prop_leaves_without_closing_the_books() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	await _carry(_clock, _corridor)
	assert_array(_notices).is_empty()
	_office.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	_check_world()


func test_a_prop_traded_back_to_its_baseline_still_closes_the_books() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	_transfer(_office, _clock, _cabinet, HOUR)
	_transfer(_office, _cabinet, _clock, HOUR)
	assert_int(_clock.state.age_ms).is_equal(6 * HOUR)
	await _carry(_clock, _corridor)
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_office.reset_room()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + 2 * DAY)
	_check_world()


func test_moving_a_prop_inside_the_room_closes_nothing() -> void:
	var shelf: Node3D = Node3D.new()
	shelf.name = "Shelf"
	_office.add_child(shelf)
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	await _carry(_cake, shelf)
	assert_array(_notices).is_empty()
	_office.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	_check_world()


func test_taken_out_and_put_back_in_one_frame_is_a_move_inside() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	var prop: Node = _cake.get_parent()
	_office.remove_child(prop)
	_office.add_child(prop)
	await await_idle_frame()
	assert_array(_notices).is_empty()
	_office.reset_room()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	_check_world()


func test_reset_in_the_same_frame_as_the_carry_out_keeps_what_left() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	_cake.get_parent().reparent(_corridor)
	_office.reset_room()
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 2 * DAY)
	_check_world()
	await await_idle_frame()
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_check_world()


func test_two_traded_props_leaving_in_one_frame_close_the_books_once() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	_transfer(_office, _clock, _cabinet, HOUR)
	_cake.get_parent().reparent(_corridor)
	_clock.get_parent().reparent(_corridor)
	await await_idle_frame()
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_office.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 2 * DAY + HOUR)
	_check_world()


func test_remit_then_carry_out_then_reset_conserves() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	var remitted: int = _office.remit()
	assert_int(remitted).is_greater(0)
	await _carry(_clock, _corridor)
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_office.reset_room()
	assert_int(_office.ledger.remitted_ms).is_equal(remitted)
	assert_int(_cabinet.state.age_ms).is_equal(0)
	_check_world()


func test_reset_before_carrying_out_makes_the_prop_untraded() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	_office.reset_room()
	await _carry(_cake, _corridor)
	assert_array(_notices).is_empty()
	_check_world()


func test_unloading_the_room_closes_nothing() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	remove_child(_office)
	await await_idle_frame()
	assert_array(_notices).is_empty()
	add_child(_office)
	_office.reset_room()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	_check_world()


func test_a_freed_prop_takes_its_time_out_of_the_world() -> void:
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	var age: int = _cake.state.age_ms
	_cake.get_parent().free()
	await await_idle_frame()
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_world_total -= age
	_office.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 2 * DAY)
	_check_world()


func test_baseline_total_follows_the_ledger_total() -> void:
	assert_int(_office.baseline_ms()).is_equal(_office.ledger.total_ms())
	_transfer(_office, _cabinet, _cake, 2 * DAY)
	assert_int(_office.baseline_ms()).is_equal(_office.ledger.total_ms())
	await _carry(_cake, _corridor)
	assert_int(_office.baseline_ms()).is_equal(_office.ledger.total_ms())
	assert_int(_corridor.baseline_ms()).is_equal(_corridor.ledger.total_ms())


## Carries the prop of [param vessel] to [param destination] and waits for the frame to end.
func _carry(vessel: TimeVessel, destination: Node) -> void:
	vessel.get_parent().reparent(destination)
	await await_idle_frame()


## Moves up to [param request_ms] in [param stage] and returns what moved.
func _transfer(stage: StageRoot, past: TimeVessel, future: TimeVessel, request_ms: int) -> int:
	return stage.ledger.transfer(past.state.id, future.state.id, request_ms)


## Everything in both rooms (ages and remitted time) plus the props between rooms.
func _world() -> int:
	var total: int = _office.ledger.total_ms() + _corridor.ledger.total_ms()
	for candidate: Variant in [_cabinet, _cake, _clock, _crate]:
		if is_instance_valid(candidate):
			var vessel: TimeVessel = candidate
			if StageRoot.find(vessel) == null:
				total += vessel.state.age_ms
	return total


func _check_world() -> void:
	assert_int(_world()).is_equal(_world_total)
	for stage: StageRoot in [_office, _corridor]:
		assert_int(stage.baseline_ms()).is_equal(stage.ledger.total_ms())


func _add_prop(
	parent: Node, prop_name: String, archetype_id: StringName, initial_age: String = ""
) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype_id, initial_age)
	parent.add_child(prop)
	return PropFactory.vessel_of(prop)


func _on_notice(text_key: String, _seconds: float) -> void:
	_notices.append(text_key)
