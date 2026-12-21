extends GdUnitTestSuite
## Unit tests for ExchangeCheck: every reason, the order they are checked in, and the
## largest possible transfer.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const DAY: int = TimeUnits.MS_PER_DAY

var _past: VesselState
var _future: VesselState


func before_test() -> void:
	_past = Fixtures.vessel(&"cabinet", 40 * TimeUnits.MS_PER_YEAR, 22 * TimeUnits.MS_PER_YEAR)
	_future = Fixtures.vessel(&"cake", 12 * DAY, 2 * TimeUnits.MS_PER_HOUR)


func test_valid_pair() -> void:
	assert_int(ExchangeCheck.evaluate(_past, _future)).is_equal(ExchangeCheck.Reason.OK)


func test_missing_side() -> void:
	assert_int(ExchangeCheck.evaluate(null, _future)).is_equal(ExchangeCheck.Reason.MISSING)
	assert_int(ExchangeCheck.evaluate(_past, null)).is_equal(ExchangeCheck.Reason.MISSING)
	assert_int(ExchangeCheck.evaluate(null, null)).is_equal(ExchangeCheck.Reason.MISSING)


func test_same_object() -> void:
	assert_int(ExchangeCheck.evaluate(_past, _past)).is_equal(ExchangeCheck.Reason.SAME_OBJECT)


func test_same_id_counts_as_the_same_object() -> void:
	var twin: VesselState = Fixtures.vessel(&"cabinet", DAY, 0)
	assert_int(ExchangeCheck.evaluate(_past, twin)).is_equal(ExchangeCheck.Reason.SAME_OBJECT)


func test_not_registered() -> void:
	_future.registered = false
	assert_int(ExchangeCheck.evaluate(_past, _future)).is_equal(ExchangeCheck.Reason.NOT_REGISTERED)
	_future.registered = true
	_past.registered = false
	assert_int(ExchangeCheck.evaluate(_past, _future)).is_equal(ExchangeCheck.Reason.NOT_REGISTERED)


func test_locked() -> void:
	_past.locked = true
	assert_int(ExchangeCheck.evaluate(_past, _future)).is_equal(ExchangeCheck.Reason.LOCKED)
	_past.locked = false
	_future.locked = true
	assert_int(ExchangeCheck.evaluate(_past, _future)).is_equal(ExchangeCheck.Reason.LOCKED)


func test_person_is_locked() -> void:
	var person: VesselState = Fixtures.vessel(
		&"clerk", 90 * TimeUnits.MS_PER_YEAR, DAY, ObjectClass.Kind.PERSON
	)
	assert_int(ExchangeCheck.evaluate(person, _future)).is_equal(ExchangeCheck.Reason.LOCKED)
	assert_int(ExchangeCheck.evaluate(_past, person)).is_equal(ExchangeCheck.Reason.LOCKED)


func test_past_empty_at_age_zero() -> void:
	var fresh: VesselState = Fixtures.vessel(&"fresh", DAY, 0)
	assert_int(ExchangeCheck.evaluate(fresh, _future)).is_equal(ExchangeCheck.Reason.PAST_EMPTY)


func test_past_empty_at_the_floor() -> void:
	var paper: VesselState = Fixtures.vessel(&"paper", DAY, DAY - 1, ObjectClass.Kind.IRREVERSIBLE)
	assert_int(ExchangeCheck.evaluate(paper, _future)).is_equal(ExchangeCheck.Reason.PAST_EMPTY)


func test_future_full_at_the_end_of_its_line() -> void:
	var dust: VesselState = Fixtures.vessel(&"dust", 12 * DAY, 12 * DAY)
	assert_int(ExchangeCheck.evaluate(_past, dust)).is_equal(ExchangeCheck.Reason.FUTURE_FULL)


func test_conditions_are_checked_in_order() -> void:
	_past.registered = false
	_past.locked = true
	assert_int(ExchangeCheck.evaluate(_past, _past)).is_equal(ExchangeCheck.Reason.SAME_OBJECT)
	assert_int(ExchangeCheck.evaluate(_past, _future)).is_equal(ExchangeCheck.Reason.NOT_REGISTERED)
	var empty_locked: VesselState = Fixtures.vessel(&"e", DAY, 0)
	empty_locked.locked = true
	assert_int(ExchangeCheck.evaluate(empty_locked, _future)).is_equal(ExchangeCheck.Reason.LOCKED)
	var empty: VesselState = Fixtures.vessel(&"empty", DAY, 0)
	var full: VesselState = Fixtures.vessel(&"full", DAY, DAY)
	assert_int(ExchangeCheck.evaluate(empty, full)).is_equal(ExchangeCheck.Reason.PAST_EMPTY)


func test_max_transfer_is_limited_by_the_future_headroom() -> void:
	assert_int(ExchangeCheck.max_transfer_ms(_past, _future)).is_equal(
		12 * DAY - 2 * TimeUnits.MS_PER_HOUR
	)


func test_max_transfer_is_limited_by_the_past_balance() -> void:
	var small: VesselState = Fixtures.vessel(&"small", DAY, 1000)
	assert_int(ExchangeCheck.max_transfer_ms(small, _future)).is_equal(1000)


func test_max_transfer_respects_the_floor() -> void:
	_past.rewind_floor_ms = _past.age_ms - 5
	assert_int(ExchangeCheck.max_transfer_ms(_past, _future)).is_equal(5)


func test_max_transfer_is_zero_for_an_invalid_pair() -> void:
	_future.locked = true
	assert_int(ExchangeCheck.max_transfer_ms(_past, _future)).is_equal(0)
	assert_int(ExchangeCheck.max_transfer_ms(null, _future)).is_equal(0)
