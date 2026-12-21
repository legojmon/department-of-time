extends GdUnitTestSuite
## Adversarial tests for TimeLedger and ExchangeCheck (docs/tech/CONTRACTS.md §3,
## docs/story/00-world.md laws 3 and 5, docs/design/10-time-exchange.md §6): remittance after
## partial and irreversible transfers, restores after remittance and through JSON, the
## PERSON lock, the unregistered pocket watch, and ages at the limits of an int.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const INT_MAX: int = 9_223_372_036_854_775_807

var _cabinet: VesselState
var _cake: VesselState
var _candle: VesselState
var _paper: VesselState
var _watch: VesselState
var _tag: VesselState
var _clerk: VesselState
var _ledger: TimeLedger


func before_test() -> void:
	_cabinet = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	_cake = Fixtures.vessel(&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE)
	_candle = Fixtures.vessel(&"candle", 4 * HOUR, HOUR, ObjectClass.Kind.CONSUMABLE, true)
	_paper = Fixtures.vessel(&"paper", 5 * YEAR, YEAR, ObjectClass.Kind.IRREVERSIBLE)
	_watch = Fixtures.vessel(&"watch", 9 * HOUR, 3 * HOUR, ObjectClass.Kind.STORAGE)
	_tag = Fixtures.vessel(&"tag", DAY, 12 * HOUR)
	_clerk = Fixtures.vessel(&"clerk", 90 * YEAR, 31 * YEAR, ObjectClass.Kind.PERSON)
	_watch.exempt_from_remit = true
	_tag.registered = false
	_ledger = Fixtures.ledger([_cabinet, _cake, _candle, _paper, _watch, _tag, _clerk])


func test_remit_after_partial_transfers_takes_exactly_what_can_come_back() -> void:
	var total: int = _ledger.total_ms()
	assert_int(_ledger.transfer(&"cabinet", &"cake", DAY)).is_equal(DAY)
	assert_int(_ledger.transfer(&"cabinet", &"candle", 90 * 60_000)).is_equal(90 * 60_000)
	assert_int(_ledger.transfer(&"cake", &"watch", 2 * HOUR)).is_equal(2 * HOUR)
	assert_int(_ledger.transfer(&"cabinet", &"paper", DAY)).is_equal(DAY)
	# Remittance never takes people (docs/DECISIONS.md P29): the clerk keeps his 31 years.
	# The candle, the paper (irreversible), the exempt watch and the unregistered tag give
	# nothing either.
	var expected: int = _cabinet.age_ms + _cake.age_ms
	var candle_age: int = _candle.age_ms
	var paper_age: int = _paper.age_ms
	assert_int(_ledger.remit()).is_equal(expected)
	assert_int(_ledger.remitted_ms).is_equal(expected)
	assert_int(_ledger.total_ms()).is_equal(total)
	assert_int(_cabinet.age_ms).is_equal(0)
	assert_int(_cake.age_ms).is_equal(0)
	assert_int(_candle.age_ms).is_equal(candle_age)
	assert_int(_paper.age_ms).is_equal(paper_age)
	assert_int(_watch.age_ms).is_equal(5 * HOUR)
	assert_int(_tag.age_ms).is_equal(12 * HOUR)
	assert_int(_clerk.age_ms).is_equal(31 * YEAR)
	assert_int(_ledger.remit()).is_equal(0)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_restore_after_remit_brings_back_ages_floors_and_remitted() -> void:
	_ledger.transfer(&"cabinet", &"candle", HOUR)
	_ledger.transfer(&"cabinet", &"paper", 2 * DAY)
	var start: Dictionary = _ledger.snapshot()
	var total: int = _ledger.total_ms()
	var remitted: int = _ledger.remit()
	assert_int(remitted).is_greater(0)
	_ledger.restore(start)
	assert_dict(_ledger.snapshot()).is_equal(start)
	assert_int(_ledger.total_ms()).is_equal(total)
	assert_int(_candle.rewind_floor_ms).is_equal(2 * HOUR)
	assert_int(_ledger.transfer(&"candle", &"cabinet", HOUR)).is_equal(0)
	assert_int(_ledger.transfer(&"cabinet", &"cake", HOUR)).is_equal(HOUR)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_restore_of_a_remitted_book_through_json_is_exact() -> void:
	var oak: VesselState = Fixtures.vessel(&"oak", 300 * YEAR, 300 * YEAR - 1)
	var beam: VesselState = Fixtures.vessel(&"beam", 300 * YEAR, 7)
	var ash: VesselState = Fixtures.vessel(&"ash", 300 * YEAR, YEAR, ObjectClass.Kind.IRREVERSIBLE)
	var ledger: TimeLedger = Fixtures.ledger([oak, beam, ash])
	ledger.transfer(&"oak", &"beam", 123 * YEAR + 45 * DAY + 6789)
	ledger.transfer(&"oak", &"ash", 17 * YEAR + 1)
	var saved: Dictionary = ledger.snapshot()
	var total: int = ledger.total_ms()
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(saved))
	ledger.remit()
	ledger.restore(parsed)
	assert_dict(ledger.snapshot()).is_equal(saved)
	assert_int(ledger.total_ms()).is_equal(total)
	assert_int(ash.rewind_floor_ms).is_equal(18 * YEAR + 1)
	assert_int(ledger.transfer(&"ash", &"beam", DAY)).is_equal(0)


func test_restoring_older_and_newer_snapshots_in_turn_conserves() -> void:
	var total: int = _ledger.total_ms()
	var first: Dictionary = _ledger.snapshot()
	_ledger.transfer(&"cabinet", &"cake", 3 * DAY)
	_ledger.transfer(&"cake", &"candle", HOUR)
	_ledger.remit()
	var second: Dictionary = _ledger.snapshot()
	for saved: Dictionary in [first, second, first, second]:
		_ledger.restore(saved)
		assert_dict(_ledger.snapshot()).is_equal(saved)
		assert_int(_ledger.total_ms()).is_equal(total)


func test_pocket_watch_hides_time_from_remittance_and_spends_it_later() -> void:
	var total: int = _ledger.total_ms()
	assert_int(ExchangeCheck.evaluate(_cabinet, _watch)).is_equal(ExchangeCheck.Reason.OK)
	assert_int(_ledger.transfer(&"cabinet", &"watch", DAY)).is_equal(6 * HOUR)
	var remitted: int = _ledger.remit()
	assert_int(_watch.age_ms).is_equal(9 * HOUR)
	assert_int(remitted).is_equal(22 * YEAR - 6 * HOUR + 2 * HOUR)
	assert_int(_ledger.transfer(&"watch", &"cake", 4 * HOUR)).is_equal(4 * HOUR)
	assert_int(_watch.age_ms).is_equal(5 * HOUR)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_unregistered_vessel_neither_trades_nor_pays() -> void:
	var total: int = _ledger.total_ms()
	_assert_refused(&"tag", &"cake", ExchangeCheck.Reason.NOT_REGISTERED)
	_assert_refused(&"cabinet", &"tag", ExchangeCheck.Reason.NOT_REGISTERED)
	_ledger.remit()
	assert_int(_tag.age_ms).is_equal(12 * HOUR)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_person_is_locked_both_ways_until_unlocked() -> void:
	assert_bool(_clerk.locked).is_true()
	_assert_refused(&"clerk", &"cake", ExchangeCheck.Reason.LOCKED)
	_assert_refused(&"cabinet", &"clerk", ExchangeCheck.Reason.LOCKED)
	assert_int(_clerk.age_ms).is_equal(31 * YEAR)
	_clerk.locked = false
	assert_int(_ledger.transfer(&"clerk", &"cake", DAY)).is_equal(DAY)
	assert_int(_ledger.transfer(&"cabinet", &"clerk", 2 * DAY)).is_equal(2 * DAY)
	assert_int(_clerk.age_ms).is_equal(31 * YEAR + DAY)


func test_irreversible_floor_tracks_every_amount_received() -> void:
	var total: int = _ledger.total_ms()
	for piece: int in [1, 7, 60_000, HOUR, 3]:
		_ledger.transfer(&"cabinet", &"paper", piece)
		_ledger.transfer(&"cabinet", &"candle", piece)
		assert_int(_paper.rewind_floor_ms).is_equal(_paper.age_ms)
		assert_int(_candle.rewind_floor_ms).is_equal(_candle.age_ms)
		for giver: StringName in [&"paper", &"candle"]:
			for taker: StringName in [&"cabinet", &"cake", &"watch"]:
				assert_int(_ledger.transfer(giver, taker, INT_MAX)).is_equal(0)
		assert_int(ExchangeCheck.max_transfer_ms(_paper, _cake)).is_equal(0)
	_ledger.remit()
	assert_int(_paper.age_ms).is_equal(_paper.rewind_floor_ms)
	assert_int(_candle.age_ms).is_equal(_candle.rewind_floor_ms)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_irreversible_vessel_filled_to_its_end_stays_full() -> void:
	assert_int(_ledger.transfer(&"cabinet", &"candle", DAY)).is_equal(3 * HOUR)
	assert_int(_candle.headroom_ms()).is_equal(0)
	assert_int(_candle.rewindable_ms()).is_equal(0)
	assert_int(ExchangeCheck.evaluate(_cabinet, _candle)).is_equal(ExchangeCheck.Reason.FUTURE_FULL)
	assert_int(ExchangeCheck.evaluate(_candle, _cabinet)).is_equal(ExchangeCheck.Reason.PAST_EMPTY)


func test_ages_at_the_int_limit_move_exactly() -> void:
	var full: VesselState = Fixtures.vessel(&"full", INT_MAX, INT_MAX)
	var empty: VesselState = Fixtures.vessel(&"empty", INT_MAX, 0)
	var ledger: TimeLedger = Fixtures.ledger([full, empty])
	assert_int(full.rewindable_ms()).is_equal(INT_MAX)
	assert_int(empty.headroom_ms()).is_equal(INT_MAX)
	assert_int(ledger.transfer(&"full", &"empty", INT_MAX)).is_equal(INT_MAX)
	assert_int(ledger.transfer(&"empty", &"full", INT_MAX - 1)).is_equal(INT_MAX - 1)
	assert_int(full.age_ms).is_equal(INT_MAX - 1)
	assert_int(empty.age_ms).is_equal(1)
	assert_int(ledger.total_ms()).is_equal(INT_MAX)
	assert_int(ledger.remit()).is_equal(INT_MAX)
	assert_int(ledger.total_ms()).is_equal(INT_MAX)
	(
		assert_dict(ledger.snapshot()[TimeLedger.SNAPSHOT_VESSELS])
		. is_equal(
			{
				"full": {TimeLedger.SNAPSHOT_AGE: 0, TimeLedger.SNAPSHOT_FLOOR: 0},
				"empty": {TimeLedger.SNAPSHOT_AGE: 0, TimeLedger.SNAPSHOT_FLOOR: 0},
			}
		)
	)


func test_a_vessel_that_would_overflow_the_total_is_refused() -> void:
	var full: VesselState = Fixtures.vessel(&"full", INT_MAX, INT_MAX)
	var ledger: TimeLedger = Fixtures.ledger([full])
	var more: VesselState = Fixtures.vessel(&"more", 300 * YEAR, 1)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await (
		assert_error(func() -> void: ledger.register(more))
		. is_push_error("TimeLedger: vessel 'more' would take the room total past the int range")
	)
	assert_bool(ledger.has_state(&"more")).is_false()
	assert_int(ledger.total_ms()).is_equal(INT_MAX)
	assert_int(ledger.remit()).is_equal(INT_MAX)
	ledger.register(Fixtures.vessel(&"empty", 300 * YEAR, 0))
	assert_bool(ledger.has_state(&"empty")).is_true()
	assert_int(ledger.total_ms()).is_equal(INT_MAX)


## Asserts that [param past_id] cannot give to [param future_id] for [param reason] and that
## the ledger moves nothing between them.
func _assert_refused(
	past_id: StringName, future_id: StringName, reason: ExchangeCheck.Reason
) -> void:
	var past: VesselState = _ledger.get_state(past_id)
	var future: VesselState = _ledger.get_state(future_id)
	assert_int(ExchangeCheck.evaluate(past, future)).is_equal(reason)
	assert_int(_ledger.transfer(past_id, future_id, DAY)).is_equal(0)
