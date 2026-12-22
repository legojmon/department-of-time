extends GdUnitTestSuite
## Tests for ViewSpring: critical damping returns without overshoot, the motion does not
## depend on the frame rate, a kick peaks where it was asked to, and the under- and
## over-damped branches behave as their names say.


func test_critically_damped_spring_reaches_its_target_without_overshoot() -> void:
	var spring: ViewSpring = ViewSpring.new(5.0, 1.0)
	spring.target = Vector3(1.0, 0.0, 0.0)
	var highest: float = 0.0
	for _frame: int in 240:
		highest = maxf(highest, spring.step(1.0 / 60.0).x)
	assert_float(highest).is_less_equal(1.0 + 1e-6)
	assert_float(spring.value.x).is_equal_approx(1.0, 1e-4)
	assert_bool(spring.is_settled(0.001)).is_true()


func test_the_motion_is_the_same_at_any_frame_rate() -> void:
	var reference: float = _value_after(5.0, 1.0, 0.25, 1000)
	for frames_per_second: int in [24, 30, 60, 144, 240]:
		(
			assert_float(_value_after(5.0, 1.0, 0.25, frames_per_second))
			. override_failure_message("%d fps" % frames_per_second)
			. is_equal_approx(reference, 1e-4)
		)


func test_under_and_over_damped_are_frame_rate_independent_too() -> void:
	for damping: float in [0.4, 2.0]:
		var reference: float = _value_after(4.0, damping, 0.3, 1000)
		assert_float(_value_after(4.0, damping, 0.3, 30)).is_equal_approx(reference, 1e-4)


func test_one_long_step_equals_many_short_ones() -> void:
	var one: ViewSpring = ViewSpring.new(3.0, 1.0)
	one.target = Vector3(2.0, -1.0, 0.5)
	one.step(0.5)
	var many: ViewSpring = ViewSpring.new(3.0, 1.0)
	many.target = Vector3(2.0, -1.0, 0.5)
	for _frame: int in 500:
		many.step(0.001)
	assert_vector(one.value).is_equal_approx(many.value, Vector3.ONE * 1e-4)
	assert_vector(one.velocity).is_equal_approx(many.velocity, Vector3.ONE * 1e-3)


func test_kick_to_peak_peaks_at_the_requested_displacement() -> void:
	var spring: ViewSpring = ViewSpring.new(8.0, 1.0)
	spring.kick_to_peak(Vector3(0.0, 0.0, 0.02))
	var peak: float = 0.0
	for _frame: int in 2000:
		peak = maxf(peak, spring.step(0.0005).z)
	assert_float(peak).is_equal_approx(0.02, 0.0002)
	assert_bool(spring.is_settled(0.0001)).is_true()


func test_a_kick_returns_to_rest_without_crossing_zero_when_critical() -> void:
	var spring: ViewSpring = ViewSpring.new(8.0, 1.0)
	spring.kick_to_peak(Vector3(1.0, 0.0, 0.0))
	var lowest: float = 0.0
	for _frame: int in 600:
		lowest = minf(lowest, spring.step(1.0 / 120.0).x)
	assert_float(lowest).is_greater_equal(-1e-6)


func test_under_damped_spring_overshoots() -> void:
	var spring: ViewSpring = ViewSpring.new(5.0, 0.3)
	spring.target = Vector3(1.0, 0.0, 0.0)
	var highest: float = 0.0
	for _frame: int in 240:
		highest = maxf(highest, spring.step(1.0 / 60.0).x)
	assert_float(highest).is_greater(1.1)
	assert_float(spring.value.x).is_equal_approx(1.0, 0.01)


func test_over_damped_spring_is_slower_than_critical() -> void:
	assert_float(_value_after(5.0, 2.5, 0.1, 60)).is_less(_value_after(5.0, 1.0, 0.1, 60))


func test_snap_puts_the_spring_at_rest() -> void:
	var spring: ViewSpring = ViewSpring.new(5.0, 1.0)
	spring.kick(Vector3.ONE * 4.0)
	spring.step(0.02)
	spring.snap(Vector3(0.5, 0.0, 0.0))
	assert_vector(spring.value).is_equal(Vector3(0.5, 0.0, 0.0))
	assert_vector(spring.velocity).is_equal(Vector3.ZERO)
	assert_bool(spring.is_settled()).is_true()
	spring.step(0.5)
	assert_vector(spring.value).is_equal_approx(Vector3(0.5, 0.0, 0.0), Vector3.ONE * 1e-6)


func test_zero_or_negative_steps_change_nothing() -> void:
	var spring: ViewSpring = ViewSpring.new(5.0, 1.0)
	spring.target = Vector3.ONE
	spring.step(0.0)
	spring.step(-1.0)
	assert_vector(spring.value).is_equal(Vector3.ZERO)


## Value on x after [param seconds] of pulling from 0 to 1 at [param frames_per_second].
static func _value_after(
	hz: float, damping: float, seconds: float, frames_per_second: int
) -> float:
	var spring: ViewSpring = ViewSpring.new(hz, damping)
	spring.target = Vector3(1.0, 0.0, 0.0)
	var steps: int = roundi(seconds * frames_per_second)
	for _frame: int in steps:
		spring.step(seconds / steps)
	return spring.value.x
