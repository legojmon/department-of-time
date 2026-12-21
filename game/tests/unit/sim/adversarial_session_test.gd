extends GdUnitTestSuite
## Adversarial tests for TransferSession (docs/tech/CONTRACTS.md §3): the ramp against an
## exact integer reference at every scale rate, degenerate step sizes, release and resume,
## swapping the pair mid-transfer, locks, and several sessions sharing vessels in one frame.
##
## Every scenario checks after each step that the ledger total has not changed, that no age
## left [rewind_floor_ms, life_ms], and that the sessions' moved_ms add up to what the
## vessels actually gained and lost.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const SECOND: int = TimeUnits.MS_PER_SECOND
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const FRAME: float = 1.0 / 60.0
## Microseconds one 60 Hz frame is rounded to by the session.
const FRAME_US: int = 16_667
## 2 x ramp (0.4 s in microseconds) x microseconds per second: the ramp integral is
## rate x t^2 / RAMP_DENOMINATOR for t in microseconds.
const RAMP_DENOMINATOR: int = 800_000_000_000
const RAMP_US: int = 400_000
## The edu_01 rate, 12 hours per second.
const EDU_RATE: int = 12 * HOUR

var _violations: PackedStringArray = []


func before_test() -> void:
	_violations.clear()


func test_ramp_matches_the_exact_integral_at_every_room_rate() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 0x7101
	# 137.5 ms and 27.5 ms are where a float evaluation of the ramp lands just below a
	# whole millisecond at the year and century rates.
	var samples: Array[int] = [1, 999, 27_500, 137_500, 200_000, 399_999, RAMP_US]
	for _index: int in 200:
		samples.append(random.randi_range(1, RAMP_US))
	for rate: int in _room_rates():
		for elapsed_us: int in samples:
			var ledger: TimeLedger = _big_pair()
			var session: TransferSession = TransferSession.new(ledger, &"giver", &"taker", rate)
			session.step(float(elapsed_us) / 1_000_000.0)
			var expected: int = _exact_ramp_ms(rate, elapsed_us)
			if session.moved_ms != expected:
				_violations.append(
					(
						"rate %d after %d us: moved %d, exact %d"
						% [rate, elapsed_us, session.moved_ms, expected]
					)
				)
	_assert_no_violations()


func test_ramp_is_exact_at_sixty_frames_per_second() -> void:
	for rate: int in _room_rates():
		var ledger: TimeLedger = _big_pair()
		var session: TransferSession = TransferSession.new(ledger, &"giver", &"taker", rate)
		var frames: int = 0
		while frames < 24:
			session.step(FRAME)
			frames += 1
			var expected: int = _exact_ramp_ms(rate, roundi(frames * FRAME * 1_000_000.0))
			if session.moved_ms != expected:
				_violations.append(
					(
						"rate %d frame %d: moved %d, exact %d"
						% [rate, frames, session.moved_ms, expected]
					)
				)
	_assert_no_violations()


func test_microsecond_steps_add_up_to_one_large_step() -> void:
	var rate: int = ScaleClass.rate_ms_per_s(ScaleClass.Scale.CENTURIES)
	var small: TimeLedger = _big_pair()
	var stepped: TransferSession = TransferSession.new(small, &"giver", &"taker", rate)
	var summed: int = 0
	for _index: int in 1000:
		var moved: int = stepped.step(0.000001)
		if moved < 0:
			_violations.append("a microsecond step moved %d" % moved)
		summed += moved
	var large: TransferSession = TransferSession.new(_big_pair(), &"giver", &"taker", rate)
	large.step(0.001)
	assert_int(stepped.moved_ms).is_equal(large.moved_ms)
	assert_int(stepped.moved_ms).is_equal(_exact_ramp_ms(rate, 1000))
	assert_int(summed).is_equal(stepped.moved_ms)
	assert_int(small.get_state(&"taker").age_ms).is_equal(stepped.moved_ms)
	_assert_no_violations()


func test_vanishing_steps_move_nothing_and_keep_running() -> void:
	var ledger: TimeLedger = _big_pair()
	var rate: int = ScaleClass.rate_ms_per_s(ScaleClass.Scale.CENTURIES)
	var session: TransferSession = TransferSession.new(ledger, &"giver", &"taker", rate)
	for delta: float in [1.0e-300, 5.0e-324, 1.0e-12, 4.0e-7]:
		assert_int(session.step(delta)).is_equal(0)
	assert_int(session.stop).is_equal(TransferSession.Stop.RUNNING)
	assert_int(ledger.get_state(&"taker").age_ms).is_equal(0)


func test_one_enormous_step_stops_at_the_bounds() -> void:
	var giver: VesselState = Fixtures.vessel(&"giver", 300 * YEAR, 300 * YEAR)
	var taker: VesselState = Fixtures.vessel(&"taker", 300 * YEAR, 0)
	var ledger: TimeLedger = Fixtures.ledger([giver, taker])
	var session: TransferSession = TransferSession.new(ledger, &"giver", &"taker", YEAR)
	assert_int(session.step(1.0e300)).is_equal(300 * YEAR)
	assert_int(session.stop).is_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(session.step(1.0e300)).is_equal(0)
	assert_int(ledger.total_ms()).is_equal(300 * YEAR)
	assert_int(giver.age_ms).is_equal(0)
	assert_int(taker.age_ms).is_equal(300 * YEAR)


func test_release_and_resume_never_make_or_lose_time() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 0x5E55
	var ledger: TimeLedger = _room_ledger()
	var total: int = ledger.total_ms()
	var ids: Array[StringName] = [&"cabinet", &"cake", &"clock"]
	for round_index: int in 60:
		var past_id: StringName = ids[random.randi_range(0, 2)]
		var future_id: StringName = ids[random.randi_range(0, 2)]
		var start: Dictionary = ledger.snapshot()
		var session: TransferSession = TransferSession.new(ledger, past_id, future_id, EDU_RATE)
		var first: int = session.step(FRAME)
		var running: bool = session.stop == TransferSession.Stop.RUNNING
		if running and first != _exact_ramp_ms(EDU_RATE, FRAME_US):
			_violations.append("round %d: the ramp did not restart (%d)" % [round_index, first])
		for _frame: int in random.randi_range(0, 40):
			session.step(FRAME)
		session.release()
		if session.step(FRAME) != 0:
			_violations.append("round %d: a released session moved time" % round_index)
		_check_pair(ledger, start, past_id, future_id, session.moved_ms, round_index)
		_check_book(ledger, total, "round %d" % round_index)
	_assert_no_violations()


func test_swapping_the_pair_mid_transfer_returns_exactly() -> void:
	for frames: int in [1, 7, 24, 25, 100, 251]:
		var ledger: TimeLedger = _room_ledger()
		var entry: Dictionary = ledger.snapshot()
		var forward: TransferSession = TransferSession.new(ledger, &"cabinet", &"cake", EDU_RATE)
		for _frame: int in frames:
			forward.step(FRAME)
		forward.release()
		var back: TransferSession = TransferSession.new(ledger, &"cake", &"cabinet", EDU_RATE)
		for _frame: int in frames:
			back.step(FRAME)
		back.release()
		assert_int(back.moved_ms).is_equal(forward.moved_ms)
		assert_dict(ledger.snapshot()).is_equal(entry)


func test_swapping_onto_an_irreversible_vessel_gives_nothing_back() -> void:
	var cabinet: VesselState = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	var candle: VesselState = Fixtures.vessel(
		&"candle", 4 * HOUR, HOUR, ObjectClass.Kind.CONSUMABLE, true
	)
	var ledger: TimeLedger = Fixtures.ledger([cabinet, candle])
	var forward: TransferSession = TransferSession.new(ledger, &"cabinet", &"candle", EDU_RATE)
	for _frame: int in 30:
		forward.step(FRAME)
	assert_int(forward.stop).is_equal(TransferSession.Stop.FUTURE_FULL)
	assert_int(candle.age_ms).is_equal(4 * HOUR)
	var back: TransferSession = TransferSession.new(ledger, &"candle", &"cabinet", EDU_RATE)
	assert_int(back.stop).is_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(back.step(FRAME)).is_equal(0)
	assert_int(candle.age_ms).is_equal(4 * HOUR)
	assert_int(candle.rewind_floor_ms).is_equal(4 * HOUR)
	assert_int(ledger.total_ms()).is_equal(22 * YEAR + HOUR)


func test_opposite_sessions_in_one_frame_cancel_out() -> void:
	var ledger: TimeLedger = _room_ledger()
	var entry: Dictionary = ledger.snapshot()
	var total: int = ledger.total_ms()
	var forward: TransferSession = TransferSession.new(ledger, &"cabinet", &"cake", EDU_RATE)
	var back: TransferSession = TransferSession.new(ledger, &"cake", &"cabinet", EDU_RATE)
	for frame: int in 120:
		forward.step(FRAME)
		back.step(FRAME)
		_check_book(ledger, total, "frame %d" % frame)
	assert_int(forward.moved_ms).is_equal(back.moved_ms)
	# Two seconds at 12 h/s, the first 0.4 s ramping: 1.8 s of the full rate.
	assert_int(forward.moved_ms).is_equal(21 * HOUR + 36 * 60_000)
	assert_dict(ledger.snapshot()).is_equal(entry)
	_assert_no_violations()


func test_two_sessions_draining_one_vessel_split_it_exactly() -> void:
	var giver: VesselState = Fixtures.vessel(&"giver", 12 * DAY, 3 * DAY)
	var left: VesselState = Fixtures.vessel(&"left", 12 * DAY, 0)
	var right: VesselState = Fixtures.vessel(&"right", 12 * DAY, 0)
	var ledger: TimeLedger = Fixtures.ledger([giver, left, right])
	var to_left: TransferSession = TransferSession.new(ledger, &"giver", &"left", EDU_RATE)
	var to_right: TransferSession = TransferSession.new(ledger, &"giver", &"right", EDU_RATE)
	var frames: int = 0
	while _any_running([to_left, to_right]) and frames < 1000:
		to_left.step(FRAME)
		to_right.step(FRAME)
		frames += 1
		_check_book(ledger, 3 * DAY, "frame %d" % frames)
	assert_int(to_left.stop).is_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(to_right.stop).is_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(giver.age_ms).is_equal(0)
	assert_int(left.age_ms).is_equal(to_left.moved_ms)
	assert_int(right.age_ms).is_equal(to_right.moved_ms)
	assert_int(to_left.moved_ms + to_right.moved_ms).is_equal(3 * DAY)
	_assert_no_violations()


func test_two_sessions_filling_one_vessel_stop_at_its_end() -> void:
	var ledger: TimeLedger = _room_ledger()
	var total: int = ledger.total_ms()
	var cake: VesselState = ledger.get_state(&"cake")
	var from_cabinet: TransferSession = TransferSession.new(ledger, &"cabinet", &"cake", EDU_RATE)
	var from_clock: TransferSession = TransferSession.new(ledger, &"clock", &"cake", EDU_RATE)
	var frames: int = 0
	while _any_running([from_cabinet, from_clock]) and frames < 2000:
		from_cabinet.step(FRAME)
		from_clock.step(FRAME)
		frames += 1
		_check_book(ledger, total, "frame %d" % frames)
	assert_int(cake.age_ms).is_equal(12 * DAY)
	assert_int(from_cabinet.stop).is_equal(TransferSession.Stop.FUTURE_FULL)
	assert_int(from_clock.moved_ms + from_cabinet.moved_ms).is_equal(12 * DAY - 2 * HOUR)
	assert_int(ledger.get_state(&"clock").age_ms).is_equal(6 * HOUR - from_clock.moved_ms)
	_assert_no_violations()


func test_a_chain_of_sessions_in_one_frame_keeps_every_bound() -> void:
	var first: VesselState = Fixtures.vessel(&"first", 4 * DAY, 4 * DAY)
	var middle: VesselState = Fixtures.vessel(&"middle", DAY, 6 * HOUR)
	var last: VesselState = Fixtures.vessel(&"last", 4 * DAY, 0)
	var ledger: TimeLedger = Fixtures.ledger([first, middle, last])
	var total: int = ledger.total_ms()
	var into_middle: TransferSession = TransferSession.new(ledger, &"first", &"middle", EDU_RATE)
	var out_of_middle: TransferSession = TransferSession.new(
		ledger, &"middle", &"last", 2 * EDU_RATE
	)
	var frames: int = 0
	while _any_running([into_middle, out_of_middle]) and frames < 2000:
		into_middle.step(FRAME)
		out_of_middle.step(FRAME)
		frames += 1
		_check_book(ledger, total, "frame %d" % frames)
	assert_int(first.age_ms).is_equal(4 * DAY - into_middle.moved_ms)
	assert_int(last.age_ms).is_equal(out_of_middle.moved_ms)
	assert_int(middle.age_ms).is_equal(6 * HOUR + into_middle.moved_ms - out_of_middle.moved_ms)
	assert_bool(_any_running([into_middle, out_of_middle])).is_false()
	_assert_no_violations()


func test_a_lock_mid_session_stops_it_for_good() -> void:
	var clerk: VesselState = Fixtures.vessel(
		&"clerk", 90 * YEAR, 31 * YEAR, ObjectClass.Kind.PERSON
	)
	var cake: VesselState = Fixtures.vessel(&"cake", 12 * DAY, 0, ObjectClass.Kind.CONSUMABLE)
	var ledger: TimeLedger = Fixtures.ledger([clerk, cake])
	var refused: TransferSession = TransferSession.new(ledger, &"clerk", &"cake", EDU_RATE)
	assert_int(refused.stop).is_equal(TransferSession.Stop.INVALID)
	clerk.locked = false
	var session: TransferSession = TransferSession.new(ledger, &"clerk", &"cake", EDU_RATE)
	for _frame: int in 30:
		session.step(FRAME)
	var moved: int = session.moved_ms
	assert_int(moved).is_greater(0)
	clerk.locked = true
	assert_int(session.step(FRAME)).is_equal(0)
	assert_int(session.stop).is_equal(TransferSession.Stop.INVALID)
	clerk.locked = false
	assert_int(session.step(FRAME)).is_equal(0)
	assert_int(session.moved_ms).is_equal(moved)
	assert_int(clerk.age_ms + cake.age_ms).is_equal(31 * YEAR)


## Exact floor(rate x t^2 / RAMP_DENOMINATOR) in integers, without overflow for any rate.
static func _exact_ramp_ms(rate: int, elapsed_us: int) -> int:
	@warning_ignore("integer_division")
	var whole: int = rate / RAMP_DENOMINATOR
	var rest_scaled: int = (rate % RAMP_DENOMINATOR) * elapsed_us
	@warning_ignore("integer_division")
	var carried: int = rest_scaled / RAMP_DENOMINATOR * elapsed_us
	@warning_ignore("integer_division")
	var tail: int = (rest_scaled % RAMP_DENOMINATOR) * elapsed_us / RAMP_DENOMINATOR
	return whole * elapsed_us * elapsed_us + carried + tail


## The rate of every scale, the edu_01 rate and an odd one.
static func _room_rates() -> Array[int]:
	var rates: Array[int] = [EDU_RATE, 123_456_789]
	for scale: int in ScaleClass.Scale.values():
		rates.append(ScaleClass.rate_ms_per_s(scale as ScaleClass.Scale))
	return rates


## Two plain vessels big enough that no ramp reaches a bound.
static func _big_pair() -> TimeLedger:
	return Fixtures.ledger(
		[
			Fixtures.vessel(&"giver", 1000 * YEAR, 1000 * YEAR),
			Fixtures.vessel(&"taker", 1000 * YEAR, 0)
		]
	)


## The three edu_01 vessels at their entry ages.
static func _room_ledger() -> TimeLedger:
	return (
		Fixtures
		. ledger(
			[
				Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR),
				Fixtures.vessel(&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE),
				Fixtures.vessel(&"clock", 18 * HOUR, 6 * HOUR, ObjectClass.Kind.STORAGE),
			]
		)
	)


static func _any_running(sessions: Array[TransferSession]) -> bool:
	for session: TransferSession in sessions:
		if session.stop == TransferSession.Stop.RUNNING:
			return true
	return false


## Records a violation when the total changed or an age left its bounds.
func _check_book(ledger: TimeLedger, total: int, where: String) -> void:
	if ledger.total_ms() != total:
		_violations.append("%s: total %d, expected %d" % [where, ledger.total_ms(), total])
	for state: VesselState in ledger.states():
		if state.age_ms < state.rewind_floor_ms or state.age_ms > state.lifeline.life_ms:
			_violations.append(
				(
					"%s: '%s' age %d outside [%d, %d]"
					% [where, state.id, state.age_ms, state.rewind_floor_ms, state.lifeline.life_ms]
				)
			)


## Records a violation unless the pair moved exactly [param moved] since [param start].
func _check_pair(
	ledger: TimeLedger,
	start: Dictionary,
	past_id: StringName,
	future_id: StringName,
	moved: int,
	round_index: int
) -> void:
	var vessels: Dictionary = start[TimeLedger.SNAPSHOT_VESSELS]
	var past_before: int = vessels[String(past_id)][TimeLedger.SNAPSHOT_AGE]
	var future_before: int = vessels[String(future_id)][TimeLedger.SNAPSHOT_AGE]
	var past_now: int = ledger.get_state(past_id).age_ms
	var future_now: int = ledger.get_state(future_id).age_ms
	if past_id == future_id:
		if moved != 0 or past_now != past_before:
			_violations.append("round %d: a vessel traded with itself" % round_index)
		return
	if past_before - past_now != moved or future_now - future_before != moved:
		_violations.append(
			(
				"round %d: moved %d but past -%d, future +%d"
				% [round_index, moved, past_before - past_now, future_now - future_before]
			)
		)


func _assert_no_violations() -> void:
	(
		assert_array(_violations.slice(0, 20))
		. override_failure_message(
			"%d violations:\n%s" % [_violations.size(), "\n".join(_violations.slice(0, 20))]
		)
		. is_empty()
	)
