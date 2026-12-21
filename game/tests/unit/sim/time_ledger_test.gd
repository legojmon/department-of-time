extends GdUnitTestSuite
## Unit tests for TimeLedger: registration, exact transfers, conservation and irreversible
## floors.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const INT_MAX: int = 9_223_372_036_854_775_807

var _cabinet: VesselState
var _cake: VesselState
var _clock: VesselState
var _ledger: TimeLedger


func before_test() -> void:
	_cabinet = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	_cake = Fixtures.vessel(&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE)
	_clock = Fixtures.vessel(&"clock", 18 * HOUR, 6 * HOUR, ObjectClass.Kind.STORAGE)
	_ledger = Fixtures.ledger([_cabinet, _cake, _clock])


func test_register_and_look_up() -> void:
	assert_bool(_ledger.has_state(&"cake")).is_true()
	assert_object(_ledger.get_state(&"cake")).is_same(_cake)
	assert_bool(_ledger.has_state(&"ghost")).is_false()
	assert_object(_ledger.get_state(&"ghost")).is_null()


func test_states_keep_registration_order() -> void:
	var states: Array[VesselState] = _ledger.states()
	assert_int(states.size()).is_equal(3)
	assert_object(states[0]).is_same(_cabinet)
	assert_object(states[1]).is_same(_cake)
	assert_object(states[2]).is_same(_clock)


func test_states_is_a_copy() -> void:
	_ledger.states().clear()
	assert_int(_ledger.states().size()).is_equal(3)


func test_duplicate_id_is_rejected() -> void:
	var impostor: VesselState = Fixtures.vessel(&"cake", DAY, DAY)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await (
		assert_error(func() -> void: _ledger.register(impostor))
		. is_push_error("TimeLedger: vessel 'cake' is already registered")
	)
	assert_object(_ledger.get_state(&"cake")).is_same(_cake)
	assert_int(_ledger.total_ms()).is_equal(22 * YEAR + 8 * HOUR)


func test_null_and_nameless_states_are_rejected() -> void:
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await (
		assert_error(func() -> void: _ledger.register(null))
		. is_push_error("TimeLedger: cannot register a null vessel")
	)
	var nameless: VesselState = Fixtures.vessel(&"", DAY, DAY)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await (
		assert_error(func() -> void: _ledger.register(nameless))
		. is_push_error("TimeLedger: cannot register a vessel without an id")
	)
	assert_int(_ledger.states().size()).is_equal(3)


func test_unregister_removes_the_vessel_and_its_age() -> void:
	_ledger.unregister(&"cabinet")
	assert_bool(_ledger.has_state(&"cabinet")).is_false()
	assert_int(_ledger.total_ms()).is_equal(8 * HOUR)
	_ledger.unregister(&"ghost")
	assert_int(_ledger.states().size()).is_equal(2)


func test_total_is_the_sum_of_ages_and_remitted() -> void:
	assert_int(_ledger.total_ms()).is_equal(22 * YEAR + 2 * HOUR + 6 * HOUR)
	_ledger.remitted_ms = 5
	assert_int(_ledger.total_ms()).is_equal(22 * YEAR + 8 * HOUR + 5)


func test_transfer_moves_the_exact_amount_both_ways() -> void:
	var total: int = _ledger.total_ms()
	assert_int(_ledger.transfer(&"cabinet", &"cake", 2 * DAY)).is_equal(2 * DAY)
	assert_int(_cabinet.age_ms).is_equal(22 * YEAR - 2 * DAY)
	assert_int(_cake.age_ms).is_equal(2 * DAY + 2 * HOUR)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_transfer_of_one_millisecond() -> void:
	assert_int(_ledger.transfer(&"cake", &"clock", 1)).is_equal(1)
	assert_int(_cake.age_ms).is_equal(2 * HOUR - 1)
	assert_int(_clock.age_ms).is_equal(6 * HOUR + 1)


func test_transfer_stops_at_the_future_end() -> void:
	assert_int(_ledger.transfer(&"cabinet", &"clock", 2 * DAY)).is_equal(12 * HOUR)
	assert_int(_clock.age_ms).is_equal(18 * HOUR)
	assert_int(_clock.headroom_ms()).is_equal(0)
	assert_int(_ledger.transfer(&"cabinet", &"clock", 1)).is_equal(0)


func test_transfer_stops_at_the_past_balance() -> void:
	assert_int(_ledger.transfer(&"cake", &"cabinet", DAY)).is_equal(2 * HOUR)
	assert_int(_cake.age_ms).is_equal(0)
	assert_int(_ledger.transfer(&"cake", &"cabinet", DAY)).is_equal(0)


func test_requests_that_are_not_positive_move_nothing() -> void:
	var changes: Array[PackedInt64Array] = Fixtures.record_ages(_cake)
	assert_int(_ledger.transfer(&"cabinet", &"cake", 0)).is_equal(0)
	assert_int(_ledger.transfer(&"cabinet", &"cake", -DAY)).is_equal(0)
	assert_int(_cake.age_ms).is_equal(2 * HOUR)
	assert_array(changes).is_empty()


func test_invalid_pairs_move_nothing() -> void:
	var total: int = _ledger.total_ms()
	assert_int(_ledger.transfer(&"ghost", &"cake", DAY)).is_equal(0)
	assert_int(_ledger.transfer(&"cabinet", &"ghost", DAY)).is_equal(0)
	assert_int(_ledger.transfer(&"cake", &"cake", DAY)).is_equal(0)
	_cake.locked = true
	assert_int(_ledger.transfer(&"cabinet", &"cake", DAY)).is_equal(0)
	_cake.locked = false
	_cabinet.registered = false
	assert_int(_ledger.transfer(&"cabinet", &"cake", DAY)).is_equal(0)
	assert_int(_ledger.total_ms()).is_equal(total)
	assert_int(_cake.age_ms).is_equal(2 * HOUR)


func test_transfer_emits_age_changes_and_transferred() -> void:
	var cabinet_changes: Array[PackedInt64Array] = Fixtures.record_ages(_cabinet)
	var cake_changes: Array[PackedInt64Array] = Fixtures.record_ages(_cake)
	var transfers: Array = []
	_ledger.transferred.connect(
		func(past_id: StringName, future_id: StringName, moved: int) -> void:
			transfers.append([past_id, future_id, moved])
	)
	_ledger.transfer(&"cabinet", &"cake", DAY)
	assert_array(cabinet_changes).is_equal([PackedInt64Array([22 * YEAR, 22 * YEAR - DAY])])
	assert_array(cake_changes).is_equal([PackedInt64Array([2 * HOUR, 2 * HOUR + DAY])])
	assert_array(transfers).is_equal([[&"cabinet", &"cake", DAY]])


func test_failed_transfer_emits_nothing() -> void:
	var transfers: Array = []
	_ledger.transferred.connect(
		func(past_id: StringName, future_id: StringName, moved: int) -> void:
			transfers.append([past_id, future_id, moved])
	)
	_ledger.transfer(&"cabinet", &"ghost", DAY)
	assert_array(transfers).is_empty()


func test_time_received_by_an_irreversible_vessel_cannot_be_rewound() -> void:
	var paper: VesselState = Fixtures.vessel(&"paper", YEAR, DAY, ObjectClass.Kind.IRREVERSIBLE)
	_ledger.register(paper)
	assert_int(_ledger.transfer(&"cabinet", &"paper", 3 * DAY)).is_equal(3 * DAY)
	assert_int(paper.rewind_floor_ms).is_equal(4 * DAY)
	assert_int(paper.rewindable_ms()).is_equal(0)
	assert_int(_ledger.transfer(&"paper", &"cabinet", DAY)).is_equal(0)
	assert_int(paper.age_ms).is_equal(4 * DAY)


func test_irreversible_lifeline_floor_rises_with_every_amount() -> void:
	var candle: VesselState = Fixtures.vessel(
		&"candle", 4 * HOUR, 0, ObjectClass.Kind.CONSUMABLE, true
	)
	_ledger.register(candle)
	_ledger.transfer(&"cake", &"candle", HOUR)
	assert_int(candle.rewind_floor_ms).is_equal(HOUR)
	_ledger.transfer(&"clock", &"candle", 30 * TimeUnits.MS_PER_MINUTE)
	assert_int(candle.rewind_floor_ms).is_equal(HOUR + 30 * TimeUnits.MS_PER_MINUTE)
	assert_int(candle.rewindable_ms()).is_equal(0)


func test_reversible_floor_does_not_move() -> void:
	_ledger.transfer(&"cabinet", &"cake", DAY)
	assert_int(_cake.rewind_floor_ms).is_equal(0)
	assert_int(_ledger.transfer(&"cake", &"cabinet", DAY)).is_equal(DAY)


func test_huge_requests_near_three_hundred_years() -> void:
	var oak: VesselState = Fixtures.vessel(&"oak", 300 * YEAR, 300 * YEAR)
	var beam: VesselState = Fixtures.vessel(&"beam", 300 * YEAR, 0)
	var ledger: TimeLedger = Fixtures.ledger([oak, beam])
	var total: int = ledger.total_ms()
	assert_int(ledger.transfer(&"oak", &"beam", INT_MAX)).is_equal(300 * YEAR)
	assert_int(oak.age_ms).is_equal(0)
	assert_int(beam.age_ms).is_equal(300 * YEAR)
	assert_int(ledger.total_ms()).is_equal(total)
	assert_int(ledger.transfer(&"beam", &"oak", 300 * YEAR - 1)).is_equal(300 * YEAR - 1)
	assert_int(oak.age_ms).is_equal(300 * YEAR - 1)
	assert_int(beam.age_ms).is_equal(1)
