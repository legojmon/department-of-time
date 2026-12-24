extends GdUnitTestSuite
## Tests for T01NeedleSpring: the closed-form damped spring behind the T-01 dial needle.

const STEP: float = 1.0 / 60.0


func _simulate(spring: T01NeedleSpring, target: float, seconds: float) -> float:
	var peak: float = spring.value
	var steps: int = roundi(seconds / STEP)
	for _i: int in steps:
		peak = maxf(peak, spring.step(target, STEP))
	return peak


func test_settles_on_the_target() -> void:
	var spring: T01NeedleSpring = T01NeedleSpring.new()
	_simulate(spring, 0.8, 4.0)
	assert_float(spring.value).is_equal_approx(0.8, 0.0005)
	assert_float(spring.velocity).is_equal_approx(0.0, 0.005)


func test_underdamped_overshoot_matches_the_damping_ratio() -> void:
	var spring: T01NeedleSpring = T01NeedleSpring.new()
	spring.frequency_hz = 4.5
	spring.damping_ratio = 0.42
	var peak: float = _simulate(spring, 1.0, 2.0)
	var expected: float = 1.0 + exp(-PI * 0.42 / sqrt(1.0 - 0.42 * 0.42))
	assert_float(peak).is_equal_approx(expected, 0.01)


func test_critical_damping_never_overshoots() -> void:
	var spring: T01NeedleSpring = T01NeedleSpring.new()
	spring.damping_ratio = 1.0
	var peak: float = _simulate(spring, 1.0, 3.0)
	assert_float(peak).is_less_equal(1.0)
	assert_float(spring.value).is_equal_approx(1.0, 0.001)


func test_one_long_step_equals_many_short_ones() -> void:
	var coarse: T01NeedleSpring = T01NeedleSpring.new()
	var fine: T01NeedleSpring = T01NeedleSpring.new()
	coarse.step(1.0, 0.5)
	for _i: int in 30:
		fine.step(1.0, STEP)
	assert_float(coarse.value).is_equal_approx(fine.value, 0.0001)
	assert_float(coarse.velocity).is_equal_approx(fine.velocity, 0.001)


func test_a_huge_step_lands_on_the_target() -> void:
	var spring: T01NeedleSpring = T01NeedleSpring.new()
	spring.velocity = 50.0
	assert_float(spring.step(0.3, 30.0)).is_equal_approx(0.3, 0.000001)


func test_zero_or_negative_step_changes_nothing() -> void:
	assert_vector(T01NeedleSpring.integrate(0.2, 1.5, 1.0, 4.5, 0.42, 0.0)).is_equal(
		Vector2(0.2, 1.5)
	)
	assert_vector(T01NeedleSpring.integrate(0.2, 1.5, 1.0, 4.5, 0.42, -1.0)).is_equal(
		Vector2(0.2, 1.5)
	)
	assert_vector(T01NeedleSpring.integrate(0.2, 1.5, 1.0, 0.0, 0.42, 0.1)).is_equal(
		Vector2(0.2, 1.5)
	)


func test_snap_puts_the_needle_at_rest() -> void:
	var spring: T01NeedleSpring = T01NeedleSpring.new()
	spring.step(1.0, 0.05)
	spring.snap(0.25)
	assert_float(spring.value).is_equal(0.25)
	assert_float(spring.velocity).is_equal(0.0)
	assert_float(spring.step(0.25, 0.2)).is_equal_approx(0.25, 0.000001)
