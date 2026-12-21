extends GdUnitTestSuite
## Unit tests for TimeLedger remittance and snapshots: what is remitted and what is kept,
## and restore(snapshot()) as the identity, also through JSON.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _cabinet: VesselState
var _cake: VesselState
var _clock: VesselState
var _ledger: TimeLedger


func before_test() -> void:
	_cabinet = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	_cake = Fixtures.vessel(&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE)
	_clock = Fixtures.vessel(&"clock", 18 * HOUR, 6 * HOUR, ObjectClass.Kind.STORAGE)
	_ledger = Fixtures.ledger([_cabinet, _cake, _clock])


func test_remit_rewinds_registered_vessels_to_their_floor() -> void:
	var total: int = _ledger.total_ms()
	var amount: int = _ledger.remit()
	assert_int(amount).is_equal(22 * YEAR + 8 * HOUR)
	assert_int(_cabinet.age_ms).is_equal(0)
	assert_int(_cake.age_ms).is_equal(0)
	assert_int(_clock.age_ms).is_equal(0)
	assert_int(_ledger.remitted_ms).is_equal(amount)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_remit_leaves_unregistered_exempt_and_irreversible_time() -> void:
	var paper: VesselState = Fixtures.vessel(&"paper", YEAR, DAY, ObjectClass.Kind.IRREVERSIBLE)
	var watch: VesselState = Fixtures.vessel(&"watch", 9 * HOUR, 9 * HOUR)
	watch.exempt_from_remit = true
	_ledger.register(paper)
	_ledger.register(watch)
	_clock.registered = false
	var total: int = _ledger.total_ms()
	assert_int(_ledger.remit()).is_equal(22 * YEAR + 2 * HOUR)
	assert_int(paper.age_ms).is_equal(DAY)
	assert_int(watch.age_ms).is_equal(9 * HOUR)
	assert_int(_clock.age_ms).is_equal(6 * HOUR)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_remit_stops_at_a_raised_floor() -> void:
	_cake.rewind_floor_ms = HOUR
	_ledger.remit()
	assert_int(_cake.age_ms).is_equal(HOUR)


func test_remit_emits_once_and_only_for_changed_vessels() -> void:
	var cake_changes: Array[PackedInt64Array] = Fixtures.record_ages(_cake)
	var fresh: VesselState = Fixtures.vessel(&"fresh", DAY, 0)
	var fresh_changes: Array[PackedInt64Array] = Fixtures.record_ages(fresh)
	_ledger.register(fresh)
	var amounts: Array[int] = []
	_ledger.remitted.connect(func(amount: int) -> void: amounts.append(amount))
	_ledger.remit()
	assert_array(cake_changes).is_equal([PackedInt64Array([2 * HOUR, 0])])
	assert_array(fresh_changes).is_empty()
	assert_array(amounts).is_equal([22 * YEAR + 8 * HOUR])


func test_second_remit_finds_nothing() -> void:
	_ledger.remit()
	var amounts: Array[int] = []
	_ledger.remitted.connect(func(amount: int) -> void: amounts.append(amount))
	assert_int(_ledger.remit()).is_equal(0)
	assert_array(amounts).is_equal([0])


func test_snapshot_is_plain_data() -> void:
	_cake.rewind_floor_ms = HOUR
	_ledger.remitted_ms = 7
	var expected: Dictionary = {
		"remitted_ms": 7,
		"vessels":
		{
			"cabinet": {"age_ms": 22 * YEAR, "rewind_floor_ms": 0},
			"cake": {"age_ms": 2 * HOUR, "rewind_floor_ms": HOUR},
			"clock": {"age_ms": 6 * HOUR, "rewind_floor_ms": 0},
		},
	}
	assert_dict(_ledger.snapshot()).is_equal(expected)


func test_restore_of_a_fresh_snapshot_is_the_identity() -> void:
	var changes: Array[PackedInt64Array] = Fixtures.record_ages(_cake)
	var saved: Dictionary = _ledger.snapshot()
	_ledger.restore(saved)
	assert_dict(_ledger.snapshot()).is_equal(saved)
	assert_array(changes).is_empty()


func test_restore_undoes_transfers_and_remittance() -> void:
	var paper: VesselState = Fixtures.vessel(&"paper", YEAR, 0, ObjectClass.Kind.IRREVERSIBLE)
	_ledger.register(paper)
	var saved: Dictionary = _ledger.snapshot()
	_ledger.transfer(&"cabinet", &"cake", 3 * DAY)
	_ledger.transfer(&"cabinet", &"paper", DAY)
	_ledger.remit()
	_ledger.restore(saved)
	assert_dict(_ledger.snapshot()).is_equal(saved)
	assert_int(paper.rewind_floor_ms).is_equal(0)
	assert_int(_ledger.remitted_ms).is_equal(0)


func test_restore_emits_age_changes_after_all_ages_are_set() -> void:
	var saved: Dictionary = _ledger.snapshot()
	_ledger.transfer(&"cabinet", &"cake", DAY)
	var totals_seen: Array[int] = []
	_cake.age_changed.connect(
		func(_old: int, _new: int) -> void: totals_seen.append(_ledger.total_ms())
	)
	var cake_changes: Array[PackedInt64Array] = Fixtures.record_ages(_cake)
	var clock_changes: Array[PackedInt64Array] = Fixtures.record_ages(_clock)
	_ledger.restore(saved)
	assert_array(cake_changes).is_equal([PackedInt64Array([2 * HOUR + DAY, 2 * HOUR])])
	assert_array(clock_changes).is_empty()
	assert_array(totals_seen).is_equal([22 * YEAR + 8 * HOUR])


func test_restore_reads_numbers_back_from_json() -> void:
	var saved: Dictionary = _ledger.snapshot()
	var from_json: Dictionary = JSON.parse_string(JSON.stringify(saved))
	_ledger.transfer(&"cabinet", &"cake", 5 * DAY)
	_ledger.restore(from_json)
	assert_dict(_ledger.snapshot()).is_equal(saved)


func test_restore_ignores_unknown_ids_and_keeps_unlisted_vessels() -> void:
	_ledger.transfer(&"cabinet", &"cake", DAY)
	var cake_age: int = _cake.age_ms
	(
		_ledger
		. restore(
			{
				"remitted_ms": 0,
				"vessels":
				{
					"ghost": {"age_ms": 5, "rewind_floor_ms": 0},
					"cabinet": {"age_ms": 22 * YEAR, "rewind_floor_ms": 0},
				},
			}
		)
	)
	assert_int(_cabinet.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.age_ms).is_equal(cake_age)
	assert_bool(_ledger.has_state(&"ghost")).is_false()


func test_restore_clamps_and_skips_bad_values() -> void:
	(
		_ledger
		. restore(
			{
				"remitted_ms": "lots",
				"vessels":
				{
					"cabinet": {"age_ms": 99 * YEAR, "rewind_floor_ms": 100 * YEAR},
					"cake": {"age_ms": -5.0, "rewind_floor_ms": 1.5},
					"clock": {"age_ms": "six", "rewind_floor_ms": null},
				},
			}
		)
	)
	assert_int(_ledger.remitted_ms).is_equal(0)
	assert_int(_cabinet.age_ms).is_equal(40 * YEAR)
	assert_int(_cabinet.rewind_floor_ms).is_equal(40 * YEAR)
	assert_int(_cake.age_ms).is_equal(0)
	assert_int(_cake.rewind_floor_ms).is_equal(0)
	assert_int(_clock.age_ms).is_equal(6 * HOUR)


func test_restore_of_an_empty_dictionary_changes_nothing() -> void:
	var saved: Dictionary = _ledger.snapshot()
	_ledger.restore({})
	_ledger.restore({"vessels": "not a dictionary"})
	assert_dict(_ledger.snapshot()).is_equal(saved)
