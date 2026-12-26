extends GdUnitTestSuite
## Tests for PlayerFeel: the jump arc derived from apex height and rise time (the apex is
## within 5% of the configured height at any tick rate, and the fall is faster than the
## rise), air control, and the validation of unusable values.

var _feel: PlayerFeel


func before_test() -> void:
	_feel = PlayerFeel.new()


func test_defaults_are_the_design_values() -> void:
	assert_float(_feel.walk_speed).is_equal(3.2)
	assert_float(_feel.sprint_speed).is_equal(5.2)
	assert_float(_feel.jump_apex_height).is_equal(1.0)
	assert_float(_feel.coyote_time).is_equal(0.12)
	assert_float(_feel.jump_buffer_time).is_equal(0.12)
	assert_float(_feel.air_control).is_equal(0.35)
	assert_float(_feel.max_step_height).is_equal(0.3)
	assert_array(Array(_feel.validate())).is_empty()


func test_jump_speed_and_gravity_reach_the_apex_exactly() -> void:
	# v^2 / (2 g) is the height a launch at v reaches under gravity g.
	var height: float = _feel.jump_speed() ** 2 / (2.0 * _feel.rise_gravity())
	assert_float(height).is_equal_approx(_feel.jump_apex_height, 1e-6)
	assert_float(_feel.jump_speed() / _feel.rise_gravity()).is_equal_approx(
		_feel.jump_rise_time, 1e-6
	)


func test_the_fall_is_faster_than_the_rise() -> void:
	assert_float(_feel.fall_gravity()).is_greater(_feel.rise_gravity())
	var fall_time: float = sqrt(2.0 * _feel.jump_apex_height / _feel.fall_gravity())
	assert_float(fall_time).is_less(_feel.jump_rise_time)


func test_simulated_apex_is_within_five_percent_at_every_tick_rate() -> void:
	for ticks_per_second: int in [30, 60, 90, 120, 144]:
		var apex: float = _simulate_apex(_feel, ticks_per_second)
		(
			assert_float(apex)
			. override_failure_message("apex %.4f m at %d Hz" % [apex, ticks_per_second])
			. is_between(_feel.jump_apex_height * 0.95, _feel.jump_apex_height * 1.05)
		)


func test_simulated_apex_follows_the_configured_height() -> void:
	for height: float in [0.5, 1.0, 1.4]:
		_feel.jump_apex_height = height
		assert_float(_simulate_apex(_feel, 60)).is_between(height * 0.95, height * 1.05)


func test_air_acceleration_is_a_share_of_the_ground() -> void:
	assert_float(_feel.air_acceleration()).is_equal_approx(_feel.ground_acceleration * 0.35, 1e-6)
	_feel.air_control = 0.0
	assert_float(_feel.air_acceleration()).is_equal(0.0)


func test_validate_reports_unusable_values() -> void:
	_feel.sprint_speed = 1.0
	_feel.fall_gravity_scale = 0.5
	_feel.transfer_fov_punch_degrees = 4.0
	_feel.stride_length = 0.0
	var problems: PackedStringArray = _feel.validate()
	assert_int(problems.size()).is_equal(4)


func test_fov_punches_stay_under_the_ceiling() -> void:
	assert_float(_feel.latch_fov_punch_degrees).is_less_equal(PlayerFeel.MAX_FOV_PUNCH_DEGREES)
	assert_float(_feel.transfer_fov_punch_degrees).is_less_equal(PlayerFeel.MAX_FOV_PUNCH_DEGREES)
	assert_float(PlayerFeel.MAX_FOV_PUNCH_DEGREES).is_equal(1.5)


## Highest point of a jump integrated the way the controller does it: half the tick's
## gravity before the move and half after, rise gravity while moving up.
static func _simulate_apex(feel: PlayerFeel, ticks_per_second: int) -> float:
	var delta: float = 1.0 / ticks_per_second
	var height: float = 0.0
	var speed: float = feel.jump_speed()
	var apex: float = 0.0
	for _tick: int in ticks_per_second * 2:
		var gravity: float = feel.rise_gravity() if speed > 0.0 else feel.fall_gravity()
		speed -= gravity * delta * 0.5
		height += speed * delta
		speed -= gravity * delta * 0.5
		apex = maxf(apex, height)
		if height <= 0.0:
			break
	return apex
