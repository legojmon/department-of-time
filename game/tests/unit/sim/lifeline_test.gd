extends GdUnitTestSuite
## Unit tests for Lifeline and LifelineEvent: level, the chroma mapping of
## docs/story/04-time-units.md §5, phases and validation.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const DAY: int = TimeUnits.MS_PER_DAY


func test_event_constructor_sets_fields() -> void:
	var event: LifelineEvent = LifelineEvent.new(5, &"mold", "event.x.mold")
	assert_int(event.at_ms).is_equal(5)
	assert_str(event.id).is_equal("mold")
	assert_str(event.label_key).is_equal("event.x.mold")
	assert_str(LifelineEvent.new().id).is_empty()


func test_level_is_the_fraction_lived() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY)
	assert_float(line.level(0)).is_equal(0.0)
	assert_float(line.level(3 * DAY)).is_equal_approx(0.25, 1e-9)
	assert_float(line.level(12 * DAY)).is_equal(1.0)


func test_level_is_clamped() -> void:
	var line: Lifeline = Fixtures.lifeline(DAY)
	assert_float(line.level(-DAY)).is_equal(0.0)
	assert_float(line.level(5 * DAY)).is_equal(1.0)


func test_level_of_an_empty_line_is_zero() -> void:
	assert_float(Lifeline.new().level(0)).is_equal(0.0)
	assert_float(Lifeline.new().level(1000)).is_equal(0.0)


func test_chroma_is_zero_only_at_age_zero() -> void:
	var line: Lifeline = Fixtures.lifeline(DAY)
	assert_float(line.chroma(0)).is_equal(0.0)
	assert_float(line.chroma(-1)).is_equal(0.0)
	assert_float(line.chroma(1)).is_greater_equal(Lifeline.CHROMA_MIN)
	assert_float(line.chroma(1)).is_less(Lifeline.CHROMA_MIN + 0.01)


func test_chroma_follows_the_power_curve() -> void:
	var line: Lifeline = Fixtures.lifeline(1000)
	for age: int in [1, 100, 250, 500, 999, 1000]:
		var expected: float = lerpf(0.15, 1.0, pow(age / 1000.0, 0.6))
		assert_float(line.chroma(age)).is_equal_approx(expected, 1e-9)
	assert_float(line.chroma(1000)).is_equal(1.0)
	assert_float(line.chroma(5000)).is_equal(1.0)


func test_chroma_never_decreases_with_age() -> void:
	var line: Lifeline = Fixtures.lifeline(40 * TimeUnits.MS_PER_YEAR)
	var previous: float = 0.0
	for step: int in 101:
		@warning_ignore("integer_division")
		var value: float = line.chroma(line.life_ms * step / 100)
		assert_float(value).is_greater_equal(previous)
		previous = value


func test_low_levels_still_read_as_colour() -> void:
	# Level 0.1 must already be clearly coloured (docs/story/04-time-units.md §5).
	assert_float(Fixtures.lifeline(1000).chroma(100)).is_greater(0.3)


func test_phase_before_the_first_event_is_empty() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 2 * DAY])
	assert_str(line.phase_at(0)).is_empty()
	assert_str(line.phase_at(DAY - 1)).is_empty()


func test_phase_is_the_last_event_reached() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 2 * DAY, 12 * DAY])
	assert_str(line.phase_at(DAY)).is_equal("e0")
	assert_str(line.phase_at(2 * DAY - 1)).is_equal("e0")
	assert_str(line.phase_at(2 * DAY)).is_equal("e1")
	assert_str(line.phase_at(12 * DAY)).is_equal("e2")
	assert_str(line.phase_at(99 * DAY)).is_equal("e2")


func test_phase_of_events_at_the_same_age_is_the_later_entry() -> void:
	var line: Lifeline = Fixtures.lifeline(10, [5, 5])
	assert_str(line.phase_at(5)).is_equal("e1")


func test_phase_ignores_empty_slots_and_order() -> void:
	var line: Lifeline = Fixtures.lifeline(10, [8, 2])
	line.events.append(null)
	assert_str(line.phase_at(5)).is_equal("e1")
	assert_str(line.phase_at(9)).is_equal("e0")


func test_phase_of_a_line_without_events_is_empty() -> void:
	assert_str(Fixtures.lifeline(10).phase_at(5)).is_empty()


func test_valid_line_has_no_problems() -> void:
	assert_array(Fixtures.lifeline(12 * DAY, [0, DAY, 12 * DAY]).validate()).is_empty()


func test_life_must_be_positive() -> void:
	assert_array(Lifeline.new().validate()).has_size(1)
	assert_array(Fixtures.lifeline(-5).validate()).has_size(1)


func test_event_problems_are_reported() -> void:
	var line: Lifeline = Fixtures.lifeline(10)
	line.events = [
		null,
		LifelineEvent.new(1, &"", "key"),
		LifelineEvent.new(2, &"a", ""),
		LifelineEvent.new(3, &"a", "key"),
		LifelineEvent.new(11, &"late", "key"),
		LifelineEvent.new(-1, &"early", "key"),
	]
	var problems: PackedStringArray = line.validate()
	assert_array(problems).has_size(7)
	assert_str(problems[0]).contains("events[0] is empty")
	assert_str(problems[1]).contains("no id")
	assert_str(problems[2]).contains("label_key is empty")
	assert_str(problems[3]).contains("duplicate id")
	assert_str(problems[4]).contains("outside")
	assert_str(problems[5]).contains("outside")
	assert_str(problems[6]).contains("not sorted")
