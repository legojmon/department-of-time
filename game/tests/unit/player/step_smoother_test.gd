extends GdUnitTestSuite
## Tests for StepSmoother: a stair taken in one physics tick never makes the eye jump, at
## any frame rate; ramps, jumps and falls are left alone; the eye catches up smoothly, never
## trails by more than the limit and closes the last millimetres in finite time.

const TICK: float = 1.0 / 60.0
## The most a walkable slope rises in one tick of walking, as the controller passes it.
const RAMP: float = 0.07
const SMOOTHING: float = 12.0

var _steps: StepSmoother


func before_test() -> void:
	_steps = StepSmoother.new()


func test_level_ground_adds_nothing() -> void:
	_steps.note_tick(true, 0.0, false, RAMP)
	assert_float(_steps.eye_offset(0.0)).is_equal(0.0)
	assert_float(_steps.eye_offset(1.0)).is_equal(0.0)
	assert_bool(_steps.is_settling()).is_false()


func test_a_ramp_is_followed_as_it_is() -> void:
	_steps.note_tick(true, RAMP * 0.9, false, RAMP)
	_steps.note_tick(true, -RAMP * 0.9, false, RAMP)
	assert_bool(_steps.is_settling()).is_false()


func test_jumps_and_falls_are_not_steps() -> void:
	_steps.note_tick(false, 0.4, false, RAMP)
	_steps.note_tick(false, -1.5, false, RAMP)
	assert_bool(_steps.is_settling()).is_false()


func test_the_eye_stays_where_it_was_through_the_tick_of_a_step() -> void:
	var rise: float = 0.3
	_steps.note_tick(true, rise, true, RAMP)
	# The body is drawn at fraction * rise above the old floor; the eye must not have moved.
	for fraction: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		assert_float(fraction * rise + _steps.eye_offset(fraction)).is_equal_approx(0.0, 1e-6)


func test_a_drop_onto_a_lower_tread_counts_without_the_stepper() -> void:
	_steps.note_tick(true, -0.25, false, RAMP)
	assert_bool(_steps.is_settling()).is_true()
	assert_float(_steps.eye_offset(1.0)).is_equal_approx(0.25, 1e-6)
	assert_float(-0.25 * 0.5 + _steps.eye_offset(0.5)).is_equal_approx(0.0, 1e-6)


func test_the_eye_climbs_a_step_smoothly_at_any_frame_rate() -> void:
	for frames_per_tick: int in [1, 2, 4, 16]:
		_steps.reset()
		var fastest: float = _fastest_eye_speed([0.3], frames_per_tick)
		# Never faster than the smoothing allows: the debt of 0.3 m at 12 per second.
		(
			assert_float(fastest)
			. override_failure_message("%d frames per tick: %.2f m/s" % [frames_per_tick, fastest])
			. is_less_equal(0.3 * SMOOTHING + 0.01)
		)
		assert_bool(_steps.is_settling()).is_false()


func test_a_flight_of_stairs_never_outruns_the_limit() -> void:
	# A step every fourth tick, as when sprinting up a stair.
	var rises: Array[float] = []
	for tick: int in 24:
		rises.append(0.2 if tick % 4 == 0 else 0.0)
	var fastest: float = _fastest_eye_speed(rises, 4)
	assert_float(fastest).is_less_equal(StepSmoother.OFFSET_MAX * SMOOTHING + 0.01)
	# The feet themselves moved at 12 m/s in each of those ticks.
	assert_float(0.2 / TICK).is_greater(fastest * 2.0)


func test_the_eye_never_trails_by_more_than_the_limit() -> void:
	for _step: int in 5:
		_steps.note_tick(true, 0.3, true, RAMP)
	assert_float(_steps.eye_offset(1.0)).is_equal(-StepSmoother.OFFSET_MAX)
	for _step: int in 5:
		_steps.note_tick(true, -0.3, false, RAMP)
	assert_float(_steps.eye_offset(1.0)).is_equal(StepSmoother.OFFSET_MAX)


func test_the_last_of_a_step_closes_in_finite_time() -> void:
	_steps.note_tick(true, 0.01, true, RAMP)
	_steps.note_tick(true, 0.0, false, RAMP)
	# At 12 per second alone this would take for ever; the floor speed finishes it.
	_steps.advance(0.01 / StepSmoother.SETTLE_SPEED + 0.001, SMOOTHING)
	assert_float(_steps.eye_offset(1.0)).is_equal(0.0)
	assert_bool(_steps.is_settling()).is_false()


func test_reset_forgets_the_step() -> void:
	_steps.note_tick(true, 0.3, true, RAMP)
	_steps.reset()
	assert_float(_steps.eye_offset(0.0)).is_equal(0.0)
	assert_bool(_steps.is_settling()).is_false()


## Walks through [param rises] (the rise of the feet in each tick, a step when not zero),
## drawing [param frames_per_tick] frames a tick and then half a second more, and returns
## the fastest the eye moved between two frames, in m/s.
func _fastest_eye_speed(rises: Array[float], frames_per_tick: int) -> float:
	var frame: float = TICK / frames_per_tick
	var floor_before: float = 0.0
	var floor_now: float = 0.0
	var eye_before: float = 0.0
	var fastest: float = 0.0
	for tick: int in rises.size() + 30:
		var rise: float = rises[tick] if tick < rises.size() else 0.0
		floor_before = floor_now
		floor_now += rise
		_steps.note_tick(true, rise, not is_zero_approx(rise), RAMP)
		for drawn: int in frames_per_tick:
			# The frame is drawn part-way through the tick that just ran.
			var fraction: float = float(drawn) / frames_per_tick
			_steps.advance(frame, SMOOTHING)
			var body: float = lerpf(floor_before, floor_now, fraction)
			var eye: float = body + _steps.eye_offset(fraction)
			fastest = maxf(fastest, absf(eye - eye_before) / frame)
			eye_before = eye
	return fastest
