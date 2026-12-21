extends GdUnitTestSuite
## Unit tests for destruction (docs/DECISIONS.md P30): a vessel whose age reaches a destroying
## lifeline event is struck off the register. ExchangeCheck refuses it on either side and
## for selection, a transfer or a held session stops exactly at the crossing, remittance
## leaves its time as ash, and restoring an earlier age un-strikes it.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const FRAME: float = 1.0 / 60.0

var _cabinet: VesselState
## Ten-day line: stale at 1 d, mouldy at 3 d, dust at 6 d (destroys), scattered at 8 d.
var _bread: VesselState
var _ledger: TimeLedger


func before_test() -> void:
	_cabinet = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	var line: Lifeline = Fixtures.lifeline(10 * DAY, [DAY, 3 * DAY, 6 * DAY, 8 * DAY], false, [2])
	_bread = VesselState.new(&"bread", ObjectClass.Kind.CONSUMABLE, line, 2 * DAY)
	_ledger = Fixtures.ledger([_cabinet, _bread])


func test_vessel_is_struck_off_from_the_destroying_event_on() -> void:
	var line: Lifeline = _bread.lifeline
	for age: int in [0, 6 * DAY - 1]:
		var whole: VesselState = VesselState.new(&"b", ObjectClass.Kind.CONSUMABLE, line, age)
		assert_bool(whole.is_struck_off()).override_failure_message(str(age)).is_false()
	for age: int in [6 * DAY, 6 * DAY + 1, 10 * DAY]:
		var ash: VesselState = VesselState.new(&"b", ObjectClass.Kind.CONSUMABLE, line, age)
		assert_bool(ash.is_struck_off()).override_failure_message(str(age)).is_true()
	assert_bool(_cabinet.is_struck_off()).is_false()


func test_until_struck_off_counts_down_to_the_event() -> void:
	assert_int(_bread.until_struck_off_ms()).is_equal(4 * DAY)
	assert_int(_cabinet.until_struck_off_ms()).is_equal(TimeUnits.MAX_VESSEL_MS)
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	assert_int(_bread.until_struck_off_ms()).is_equal(0)


func test_check_refuses_a_struck_off_vessel_on_either_side() -> void:
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	var fresh: VesselState = Fixtures.vessel(&"fresh", DAY, 0)
	assert_int(ExchangeCheck.evaluate(_cabinet, _bread)).is_equal(ExchangeCheck.Reason.STRUCK_OFF)
	assert_int(ExchangeCheck.evaluate(_bread, fresh)).is_equal(ExchangeCheck.Reason.STRUCK_OFF)
	assert_int(ExchangeCheck.max_transfer_ms(_bread, fresh)).is_equal(0)


func test_selection_check() -> void:
	assert_int(ExchangeCheck.evaluate_selection(null)).is_equal(ExchangeCheck.Reason.MISSING)
	assert_int(ExchangeCheck.evaluate_selection(_bread)).is_equal(ExchangeCheck.Reason.OK)
	_bread.locked = true
	assert_int(ExchangeCheck.evaluate_selection(_bread)).is_equal(ExchangeCheck.Reason.LOCKED)
	_bread.locked = false
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	assert_int(ExchangeCheck.evaluate_selection(_bread)).is_equal(ExchangeCheck.Reason.STRUCK_OFF)
	_bread.registered = false
	assert_int(ExchangeCheck.evaluate_selection(_bread)).is_equal(
		ExchangeCheck.Reason.NOT_REGISTERED
	)


func test_struck_off_is_checked_after_registration_and_before_the_lock() -> void:
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	_bread.locked = true
	assert_int(ExchangeCheck.evaluate(_cabinet, _bread)).is_equal(ExchangeCheck.Reason.STRUCK_OFF)
	assert_int(ExchangeCheck.evaluate_selection(_bread)).is_equal(ExchangeCheck.Reason.STRUCK_OFF)
	_cabinet.registered = false
	assert_int(ExchangeCheck.evaluate(_cabinet, _bread)).is_equal(
		ExchangeCheck.Reason.NOT_REGISTERED
	)


func test_struck_off_reason_has_a_translation_key() -> void:
	assert_str(ExchangeCheck.STRUCK_OFF_KEY).is_equal("exchange.reason.struck_off")


func test_max_transfer_stops_at_the_destroying_event() -> void:
	# Headroom is 8 days, but the bread turns to dust 4 days from now.
	assert_int(_bread.headroom_ms()).is_equal(8 * DAY)
	assert_int(ExchangeCheck.max_transfer_ms(_cabinet, _bread)).is_equal(4 * DAY)


func test_transfer_stops_at_the_crossing_and_announces_it_once() -> void:
	var total: int = _ledger.total_ms()
	var signals: Array = []
	_bread.age_changed.connect(
		func(old_ms: int, new_ms: int) -> void: signals.append(["age", old_ms, new_ms])
	)
	_bread.struck_off_changed.connect(func(struck: bool) -> void: signals.append(["off", struck]))
	assert_int(_ledger.transfer(&"cabinet", &"bread", 3 * DAY)).is_equal(3 * DAY)
	assert_int(_ledger.transfer(&"cabinet", &"bread", 9 * DAY)).is_equal(DAY)
	assert_int(_bread.age_ms).is_equal(6 * DAY)
	assert_bool(_bread.is_struck_off()).is_true()
	assert_str(_bread.phase()).is_equal("e2")
	(
		assert_array(signals)
		. is_equal(
			[
				["age", 2 * DAY, 5 * DAY],
				["age", 5 * DAY, 6 * DAY],
				["off", true],
			]
		)
	)
	assert_int(_ledger.total_ms()).is_equal(total)
	assert_int(_ledger.transfer(&"cabinet", &"bread", DAY)).is_equal(0)


func test_a_struck_off_vessel_cannot_give_its_time_back() -> void:
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	assert_int(_ledger.transfer(&"bread", &"cabinet", DAY)).is_equal(0)
	assert_int(_bread.age_ms).is_equal(6 * DAY)


func test_session_stops_exactly_at_the_crossing() -> void:
	var total: int = _ledger.total_ms()
	var session: TransferSession = TransferSession.new(_ledger, &"cabinet", &"bread", 2 * DAY)
	var frames: int = 0
	while session.stop == TransferSession.Stop.RUNNING and frames < 600:
		session.step(FRAME)
		frames += 1
		assert_int(_ledger.total_ms()).is_equal(total)
	assert_int(session.stop).is_equal(TransferSession.Stop.STRUCK_OFF)
	assert_int(session.moved_ms).is_equal(4 * DAY)
	assert_int(_bread.age_ms).is_equal(6 * DAY)
	assert_int(_cabinet.age_ms).is_equal(22 * YEAR - 4 * DAY)
	assert_int(session.step(FRAME)).is_equal(0)
	session.release()
	assert_int(session.stop).is_equal(TransferSession.Stop.STRUCK_OFF)


func test_destroying_end_of_line_reports_struck_off_not_full() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 12 * DAY], false, [1])
	_ledger.register(VesselState.new(&"cake", ObjectClass.Kind.CONSUMABLE, line, 2 * HOUR))
	var session: TransferSession = TransferSession.new(_ledger, &"cabinet", &"cake", 2 * DAY)
	session.step(100.0)
	assert_int(session.stop).is_equal(TransferSession.Stop.STRUCK_OFF)
	assert_int(session.moved_ms).is_equal(12 * DAY - 2 * HOUR)


func test_session_with_a_struck_off_side_starts_stopped() -> void:
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	var sessions: Array[TransferSession] = [
		TransferSession.new(_ledger, &"cabinet", &"bread", DAY),
		TransferSession.new(_ledger, &"bread", &"cabinet", DAY),
	]
	for session: TransferSession in sessions:
		assert_int(session.stop).is_equal(TransferSession.Stop.STRUCK_OFF)
		assert_int(session.step(1.0)).is_equal(0)


func test_remit_leaves_a_struck_off_vessel_as_ash() -> void:
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	var total: int = _ledger.total_ms()
	assert_int(_ledger.remit()).is_equal(22 * YEAR - 4 * DAY)
	assert_int(_bread.age_ms).is_equal(6 * DAY)
	assert_bool(_bread.is_struck_off()).is_true()
	assert_int(_ledger.total_ms()).is_equal(total)
	assert_bool(_bread.is_remittable()).is_false()


func test_restore_un_strikes_and_announces_it() -> void:
	var entry: Dictionary = _ledger.snapshot()
	var struck: Array[bool] = []
	_bread.struck_off_changed.connect(func(value: bool) -> void: struck.append(value))
	_ledger.transfer(&"cabinet", &"bread", 4 * DAY)
	var total: int = _ledger.total_ms()
	_ledger.restore(entry)
	assert_bool(_bread.is_struck_off()).is_false()
	assert_int(_bread.age_ms).is_equal(2 * DAY)
	assert_array(struck).is_equal([true, false])
	assert_int(_ledger.total_ms()).is_equal(total)
	assert_int(ExchangeCheck.evaluate(_cabinet, _bread)).is_equal(ExchangeCheck.Reason.OK)


func test_restore_to_a_destroyed_age_strikes_off() -> void:
	_ledger.transfer(&"cabinet", &"bread", 5 * DAY)
	var ash: Dictionary = JSON.parse_string(JSON.stringify(_ledger.snapshot()))
	_ledger.restore({"vessels": {"bread": {"age_ms": 2 * DAY, "rewind_floor_ms": 0}}})
	var struck: Array[bool] = []
	_bread.struck_off_changed.connect(func(value: bool) -> void: struck.append(value))
	_ledger.restore(ash)
	assert_bool(_bread.is_struck_off()).is_true()
	assert_array(struck).is_equal([true])


func test_moves_that_stay_on_one_side_of_the_line_announce_nothing() -> void:
	var struck: Array[bool] = []
	_bread.struck_off_changed.connect(func(value: bool) -> void: struck.append(value))
	_ledger.transfer(&"cabinet", &"bread", DAY)
	_ledger.transfer(&"bread", &"cabinet", 2 * DAY)
	_ledger.restore(_ledger.snapshot())
	assert_array(struck).is_empty()
