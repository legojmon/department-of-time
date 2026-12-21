extends GdUnitTestSuite
## Unit tests for TransferSession stops: bounds, release, and pairs that are or turn
## invalid.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
## The edu_01 rate: 12 hours per real second.
const RATE: int = 12 * HOUR
const FRAME: float = 1.0 / 60.0

var _cabinet: VesselState
var _cake: VesselState
var _clock: VesselState
var _ledger: TimeLedger


func before_test() -> void:
	_cabinet = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	_cake = Fixtures.vessel(&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE)
	_clock = Fixtures.vessel(&"clock", 18 * HOUR, 6 * HOUR, ObjectClass.Kind.STORAGE)
	_ledger = Fixtures.ledger([_cabinet, _cake, _clock])


func test_stops_when_the_past_is_empty() -> void:
	var session: TransferSession = _session(&"clock", &"cake")
	var frames: int = _run(session, 600)
	assert_int(session.stop).is_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(session.moved_ms).is_equal(6 * HOUR)
	assert_int(_clock.age_ms).is_equal(0)
	assert_int(_cake.age_ms).is_equal(8 * HOUR)
	assert_int(frames).is_less(600)


func test_stops_when_the_future_is_full() -> void:
	var session: TransferSession = _session(&"cabinet", &"clock")
	_run(session, 600)
	assert_int(session.stop).is_equal(TransferSession.Stop.FUTURE_FULL)
	assert_int(session.moved_ms).is_equal(12 * HOUR)
	assert_int(_clock.age_ms).is_equal(18 * HOUR)
	assert_int(_cabinet.age_ms).is_equal(22 * YEAR - 12 * HOUR)


func test_both_bounds_at_once_report_the_past() -> void:
	var giver: VesselState = Fixtures.vessel(&"giver", DAY, HOUR)
	var taker: VesselState = Fixtures.vessel(&"taker", HOUR, 0)
	var session: TransferSession = TransferSession.new(
		Fixtures.ledger([giver, taker]), &"giver", &"taker", RATE
	)
	session.step(10.0)
	assert_int(session.stop).is_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(session.moved_ms).is_equal(HOUR)


func test_stopped_session_moves_nothing() -> void:
	var session: TransferSession = _session(&"clock", &"cake")
	_run(session, 600)
	var ages: Dictionary = _ledger.snapshot()
	assert_int(session.step(1.0)).is_equal(0)
	assert_dict(_ledger.snapshot()).is_equal(ages)


func test_release_stops_on_the_spot() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	session.step(1.0)
	var moved: int = session.moved_ms
	session.release()
	assert_int(session.stop).is_equal(TransferSession.Stop.RELEASED)
	assert_int(session.step(1.0)).is_equal(0)
	assert_int(session.moved_ms).is_equal(moved)
	assert_int(_cabinet.age_ms).is_equal(22 * YEAR - moved)


func test_release_keeps_an_earlier_stop_reason() -> void:
	var session: TransferSession = _session(&"cabinet", &"clock")
	_run(session, 600)
	session.release()
	assert_int(session.stop).is_equal(TransferSession.Stop.FUTURE_FULL)


func test_invalid_pairs_start_stopped() -> void:
	assert_int(TransferSession.new(null, &"cabinet", &"cake", RATE).stop).is_equal(
		TransferSession.Stop.INVALID
	)
	assert_int(_session(&"cabinet", &"cake", 0).stop).is_equal(TransferSession.Stop.INVALID)
	assert_int(_session(&"cabinet", &"cake", -RATE).stop).is_equal(TransferSession.Stop.INVALID)
	assert_int(_session(&"ghost", &"cake").stop).is_equal(TransferSession.Stop.INVALID)
	assert_int(_session(&"cake", &"cake").stop).is_equal(TransferSession.Stop.INVALID)
	_cake.locked = true
	assert_int(_session(&"cabinet", &"cake").stop).is_equal(TransferSession.Stop.INVALID)
	_cake.locked = false
	_cake.registered = false
	assert_int(_session(&"cabinet", &"cake").stop).is_equal(TransferSession.Stop.INVALID)


func test_empty_or_full_pairs_start_stopped_with_their_reason() -> void:
	_ledger.register(Fixtures.vessel(&"fresh", DAY, 0))
	_ledger.register(Fixtures.vessel(&"dust", DAY, DAY))
	assert_int(_session(&"fresh", &"cake").stop).is_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(_session(&"cabinet", &"dust").stop).is_equal(TransferSession.Stop.FUTURE_FULL)


func test_session_turns_invalid_when_a_side_is_locked() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	session.step(0.5)
	var moved: int = session.moved_ms
	_cake.locked = true
	assert_int(session.step(0.5)).is_equal(0)
	assert_int(session.stop).is_equal(TransferSession.Stop.INVALID)
	assert_int(session.moved_ms).is_equal(moved)


func test_session_turns_invalid_when_a_side_leaves_the_ledger() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	session.step(0.5)
	_ledger.unregister(&"cabinet")
	assert_int(session.step(0.5)).is_equal(0)
	assert_int(session.stop).is_equal(TransferSession.Stop.INVALID)


func _session(past_id: StringName, future_id: StringName, rate: int = RATE) -> TransferSession:
	return TransferSession.new(_ledger, past_id, future_id, rate)


## Steps [param session] at 60 frames per second until it stops or [param max_frames] ran;
## returns the frames run.
func _run(session: TransferSession, max_frames: int) -> int:
	var frames: int = 0
	while session.stop == TransferSession.Stop.RUNNING and frames < max_frames:
		session.step(FRAME)
		frames += 1
	return frames
