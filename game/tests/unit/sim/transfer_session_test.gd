extends GdUnitTestSuite
## Unit tests for TransferSession: the 0.4 s ramp, exact integration with carried
## remainders, and overflow safety.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const INT_MAX: int = 9_223_372_036_854_775_807
## The edu_01 rate: 12 hours per real second.
const RATE: int = 12 * HOUR
## Moved after 0.1 s of the ramp: R t^2 / 2T = R / 80.
const RAMP_0_1_S: int = 540_000
## Moved by the end of the ramp (0.4 s): R T / 2 = R / 5.
const RAMP_END: int = 8_640_000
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


func test_valid_pair_starts_running() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	assert_int(session.stop).is_equal(TransferSession.Stop.RUNNING)
	assert_int(session.moved_ms).is_equal(0)


func test_rate_ramps_up_over_the_first_0_4_seconds() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	assert_int(session.step(0.1)).is_equal(RAMP_0_1_S)
	assert_int(session.moved_ms).is_equal(RAMP_0_1_S)
	session.step(0.3)
	assert_int(session.moved_ms).is_equal(RAMP_END)
	session.step(1.0)
	assert_int(session.moved_ms).is_equal(RAMP_END + RATE)


func test_full_rate_after_the_ramp() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	session.step(0.4)
	assert_int(session.step(0.5)).is_equal(6 * HOUR)
	assert_int(session.step(0.25)).is_equal(3 * HOUR)


func test_two_days_take_4_2_seconds_at_sixty_frames() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	for _frame: int in 252:
		session.step(FRAME)
	assert_int(session.moved_ms).is_equal(2 * DAY)
	assert_int(_cabinet.age_ms).is_equal(22 * YEAR - 2 * DAY)
	assert_int(_cake.age_ms).is_equal(2 * DAY + 2 * HOUR)
	assert_int(session.stop).is_equal(TransferSession.Stop.RUNNING)


func test_many_small_steps_equal_one_large_step() -> void:
	var small: TransferSession = _session(&"cabinet", &"cake")
	for _frame: int in 60:
		small.step(FRAME)
	var other: TimeLedger = Fixtures.ledger(
		[Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR), Fixtures.vessel(&"cake", 12 * DAY, 0)]
	)
	var large: TransferSession = TransferSession.new(other, &"cabinet", &"cake", RATE)
	large.step(1.0)
	assert_int(small.moved_ms).is_equal(large.moved_ms)
	assert_int(large.moved_ms).is_equal(RAMP_END + 25_920_000)


func test_uneven_steps_integrate_exactly() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 1848
	var session: TransferSession = _session(&"cabinet", &"cake")
	var elapsed_s: float = 0.0
	var summed_ms: int = 0
	for _index: int in 500:
		var delta: float = random.randf_range(0.0005, 0.02)
		elapsed_s += delta
		summed_ms += session.step(delta)
	var elapsed_us: int = roundi(elapsed_s * 1_000_000.0)
	@warning_ignore("integer_division")
	var expected: int = RATE * (elapsed_us - 200_000) / 1_000_000
	assert_int(session.moved_ms).is_equal(expected)
	assert_int(summed_ms).is_equal(expected)


func test_fractions_of_a_millisecond_are_carried() -> void:
	# 2 s per second in steps of 0.1 ms moves 0.2 ms per step at full rate: nothing would ever
	# move if each step were floored on its own.
	var door: VesselState = Fixtures.vessel(&"door", 3 * HOUR, 0, ObjectClass.Kind.DEVICE)
	var lift: VesselState = Fixtures.vessel(&"lift", 3 * HOUR, 3 * HOUR, ObjectClass.Kind.DEVICE)
	var ledger: TimeLedger = Fixtures.ledger([lift, door])
	var session: TransferSession = TransferSession.new(ledger, &"lift", &"door", 2000)
	var largest_step: int = 0
	for _index: int in 14_000:
		largest_step = maxi(largest_step, session.step(0.0001))
	assert_int(session.moved_ms).is_equal(2400)
	assert_int(door.age_ms).is_equal(2400)
	assert_int(largest_step).is_equal(1)


func test_steps_that_are_not_positive_or_finite_are_ignored() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	for delta: float in [0.0, -1.0, NAN, INF, -INF]:
		assert_int(session.step(delta)).is_equal(0)
	assert_int(session.stop).is_equal(TransferSession.Stop.RUNNING)
	assert_int(session.step(0.1)).is_equal(RAMP_0_1_S)


func test_rate_factor_follows_the_ramp() -> void:
	var session: TransferSession = _session(&"cabinet", &"cake")
	assert_float(session.rate_factor()).is_equal(0.0)
	session.step(0.2)
	assert_float(session.rate_factor()).is_equal_approx(0.5, 1e-9)
	session.step(0.3)
	assert_float(session.rate_factor()).is_equal(1.0)
	session.release()
	assert_float(session.rate_factor()).is_equal(0.0)


func test_three_hundred_years_at_the_century_rate() -> void:
	var oak: VesselState = Fixtures.vessel(&"oak", 300 * YEAR, 300 * YEAR)
	var beam: VesselState = Fixtures.vessel(&"beam", 300 * YEAR, 0)
	var ledger: TimeLedger = Fixtures.ledger([oak, beam])
	var rate: int = ScaleClass.rate_ms_per_s(ScaleClass.Scale.CENTURIES)
	var session: TransferSession = TransferSession.new(ledger, &"oak", &"beam", rate)
	_run(session, 6000)
	assert_int(session.moved_ms).is_equal(300 * YEAR)
	assert_int(beam.age_ms).is_equal(300 * YEAR)
	assert_int(ledger.total_ms()).is_equal(300 * YEAR)


func test_absurd_rates_and_steps_do_not_overflow() -> void:
	for rate: int in [INT_MAX, 4_611_686_018_427_387_903, 1]:
		var oak: VesselState = Fixtures.vessel(&"oak", 300 * YEAR, 300 * YEAR)
		var beam: VesselState = Fixtures.vessel(&"beam", 300 * YEAR, 0)
		var ledger: TimeLedger = Fixtures.ledger([oak, beam])
		var session: TransferSession = TransferSession.new(ledger, &"oak", &"beam", rate)
		session.step(0.3)
		session.step(1.0e12)
		session.step(1.0e12)
		assert_int(beam.age_ms).is_between(0, 300 * YEAR)
		assert_int(oak.age_ms + beam.age_ms).is_equal(300 * YEAR)
		assert_int(session.moved_ms).is_equal(beam.age_ms)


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
