extends GdUnitTestSuite
## Unit tests for the lifeline state rules of docs/DECISIONS.md P30 and P32: an event applies
## from its own age on (half-open intervals), has_reached() reads the same state that
## phase_at() names, and an event that destroys the object strikes it off from its age on.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const DAY: int = TimeUnits.MS_PER_DAY


func test_destroys_defaults_to_false() -> void:
	assert_bool(LifelineEvent.new().destroys).is_false()
	assert_bool(LifelineEvent.new(5, &"mold", "key").destroys).is_false()
	assert_bool(LifelineEvent.new(5, &"dust", "key", true).destroys).is_true()


func test_find_event_by_id() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 2 * DAY])
	assert_object(line.find_event(&"e1")).is_same(line.events[1])
	assert_object(line.find_event(&"nope")).is_null()
	assert_object(line.find_event(&"")).is_null()


func test_event_at_is_the_event_that_phase_at_names() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 2 * DAY])
	assert_object(line.event_at(DAY - 1)).is_null()
	assert_object(line.event_at(DAY)).is_same(line.events[0])
	assert_object(line.event_at(2 * DAY - 1)).is_same(line.events[0])
	assert_object(line.event_at(2 * DAY)).is_same(line.events[1])
	assert_object(line.event_at(99 * DAY)).is_same(line.events[1])


func test_has_reached_agrees_with_phase_at_on_both_sides_of_every_boundary() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [0, DAY, 2 * DAY, 4 * DAY, 12 * DAY])
	for index: int in line.events.size():
		var event: LifelineEvent = line.events[index]
		for age: int in [event.at_ms - 1, event.at_ms, event.at_ms + 1]:
			var label: String = "%s at %d" % [event.id, age]
			var reached: bool = line.has_reached(event.id, age)
			assert_bool(reached).override_failure_message(label).is_equal(age >= event.at_ms)
			# The phase shown is this event or a later one exactly when it has been reached.
			var shown: int = _index_of(line, line.phase_at(age))
			assert_bool(shown >= index).override_failure_message(label).is_equal(reached)


func test_has_reached_an_unknown_event_is_false() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY])
	assert_bool(line.has_reached(&"nope", 12 * DAY)).is_false()


func test_events_at_the_same_age_are_reached_together() -> void:
	var line: Lifeline = Fixtures.lifeline(10, [5, 5])
	assert_bool(line.has_reached(&"e0", 4)).is_false()
	assert_bool(line.has_reached(&"e1", 4)).is_false()
	assert_bool(line.has_reached(&"e0", 5)).is_true()
	assert_bool(line.has_reached(&"e1", 5)).is_true()


func test_a_line_without_destroying_events_never_strikes_off() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 12 * DAY])
	assert_int(line.destruction_ms()).is_equal(-1)
	assert_bool(line.is_struck_off_at(12 * DAY)).is_false()
	assert_bool(Lifeline.new().is_struck_off_at(0)).is_false()


func test_struck_off_from_the_destroying_event_on() -> void:
	var line: Lifeline = Fixtures.lifeline(10 * DAY, [DAY, 6 * DAY, 8 * DAY], false, [1])
	assert_int(line.destruction_ms()).is_equal(6 * DAY)
	assert_bool(line.is_struck_off_at(0)).is_false()
	assert_bool(line.is_struck_off_at(6 * DAY - 1)).is_false()
	assert_bool(line.is_struck_off_at(6 * DAY)).is_true()
	assert_bool(line.is_struck_off_at(6 * DAY + 1)).is_true()
	# Later events do not undo it, and neither does the end of the line.
	assert_bool(line.is_struck_off_at(8 * DAY)).is_true()
	assert_bool(line.is_struck_off_at(10 * DAY)).is_true()


func test_the_earliest_destroying_event_counts() -> void:
	var line: Lifeline = Fixtures.lifeline(10 * DAY, [DAY, 6 * DAY, 8 * DAY], false, [1, 2])
	assert_int(line.destruction_ms()).is_equal(6 * DAY)
	var unsorted: Lifeline = Fixtures.lifeline(10 * DAY, [8 * DAY, 3 * DAY], false, [0, 1])
	unsorted.events.append(null)
	assert_int(unsorted.destruction_ms()).is_equal(3 * DAY)


func test_a_destroying_event_at_the_end_of_the_line_strikes_off_only_there() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 4 * DAY, 12 * DAY], false, [2])
	assert_bool(line.is_struck_off_at(12 * DAY - 1)).is_false()
	assert_bool(line.is_struck_off_at(12 * DAY)).is_true()
	assert_str(line.phase_at(12 * DAY)).is_equal("e2")


func test_destroying_events_validate_like_any_other() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 12 * DAY], false, [1])
	assert_array(line.validate()).is_empty()


static func _index_of(line: Lifeline, event_id: StringName) -> int:
	if event_id == &"":
		return -1
	for index: int in line.events.size():
		if line.events[index].id == event_id:
			return index
	return -1
