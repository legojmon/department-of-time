extends GdUnitTestSuite
## Tests for JumpModel: the late-jump (coyote) and early-jump (buffer) windows at their
## exact tick boundaries, one jump per stay on the floor, and the conversion of the windows
## from seconds to ticks.

var _model: JumpModel


func before_test() -> void:
	_model = JumpModel.new()
	_model.configure(PlayerFeel.new(), 60)


func test_windows_are_seven_ticks_at_sixty_hertz() -> void:
	# 0.12 s is 7.2 ticks: seven fit, the eighth (133 ms) is too late.
	assert_int(_model.coyote_ticks).is_equal(7)
	assert_int(_model.buffer_ticks).is_equal(7)


func test_ticks_for_rounds_down_to_whole_ticks() -> void:
	assert_int(JumpModel.ticks_for(0.12, 60)).is_equal(7)
	assert_int(JumpModel.ticks_for(0.1, 60)).is_equal(6)
	assert_int(JumpModel.ticks_for(0.12, 120)).is_equal(14)
	assert_int(JumpModel.ticks_for(0.12, 30)).is_equal(3)
	assert_int(JumpModel.ticks_for(0.0, 60)).is_equal(0)
	assert_int(JumpModel.ticks_for(-1.0, 60)).is_equal(0)


func test_a_press_on_the_floor_jumps_on_that_tick() -> void:
	assert_bool(_model.tick(true)).is_false()
	_model.press()
	assert_bool(_model.tick(true)).is_true()
	assert_bool(_model.is_buffered()).is_false()


func test_no_press_no_jump() -> void:
	for _tick: int in 20:
		assert_bool(_model.tick(true)).is_false()


func test_late_jump_works_on_the_last_tick_of_the_window() -> void:
	_model.tick(true)
	_air(_model.coyote_ticks - 1)
	_model.press()
	# This is air tick 7 of 7.
	assert_bool(_model.tick(false)).is_true()
	assert_int(_model.air_ticks()).is_equal(7)


func test_late_jump_fails_one_tick_after_the_window() -> void:
	_model.tick(true)
	_air(_model.coyote_ticks)
	_model.press()
	# Air tick 8: too late. The press stays buffered for the next landing instead.
	assert_bool(_model.tick(false)).is_false()
	assert_int(_model.air_ticks()).is_equal(8)
	assert_bool(_model.is_buffered()).is_true()


func test_every_tick_inside_the_late_window_jumps() -> void:
	for air_tick: int in range(1, 8):
		var model: JumpModel = JumpModel.new()
		model.configure(PlayerFeel.new(), 60)
		model.tick(true)
		for _tick: int in air_tick - 1:
			model.tick(false)
		model.press()
		(
			assert_bool(model.tick(false))
			. override_failure_message("air tick %d should still jump" % air_tick)
			. is_true()
		)


func test_a_late_jump_cannot_follow_a_jump() -> void:
	_model.press()
	assert_bool(_model.tick(true)).is_true()
	# In the air because of the jump: pressing again must not jump a second time.
	_model.press()
	for _tick: int in 12:
		assert_bool(_model.tick(false)).is_false()


func test_buffered_press_jumps_on_landing_at_the_edge_of_the_window() -> void:
	_fall_past_the_late_window()
	_model.press()
	# The press is seen on this tick and waits buffer_ticks more: the landing on the
	# seventh tick after it still jumps.
	for _tick: int in _model.buffer_ticks:
		assert_bool(_model.tick(false)).is_false()
	assert_bool(_model.tick(true)).is_true()


func test_buffered_press_is_forgotten_one_tick_later() -> void:
	_fall_past_the_late_window()
	_model.press()
	for _tick: int in _model.buffer_ticks + 1:
		assert_bool(_model.tick(false)).is_false()
	assert_bool(_model.is_buffered()).is_false()
	assert_bool(_model.tick(true)).is_false()


func test_every_tick_inside_the_buffer_window_jumps_on_landing() -> void:
	for wait: int in range(0, 8):
		var model: JumpModel = JumpModel.new()
		model.configure(PlayerFeel.new(), 60)
		model.tick(true)
		for _tick: int in 20:
			model.tick(false)
		model.press()
		for _tick: int in wait:
			assert_bool(model.tick(false)).is_false()
		(
			assert_bool(model.tick(true))
			. override_failure_message("a press %d ticks before landing should jump" % wait)
			. is_true()
		)


func test_holding_does_not_bounce() -> void:
	# One press, one jump: landing again without a new press stays on the floor.
	_model.press()
	assert_bool(_model.tick(true)).is_true()
	_air(30)
	for _tick: int in 10:
		assert_bool(_model.tick(true)).is_false()


func test_can_jump_again_after_standing() -> void:
	_model.press()
	assert_bool(_model.tick(true)).is_true()
	_air(30)
	_model.tick(true)
	_model.press()
	assert_bool(_model.tick(true)).is_true()


func test_a_second_press_restarts_the_buffer() -> void:
	_fall_past_the_late_window()
	_model.press()
	_air(5)
	_model.press()
	_air(7)
	assert_bool(_model.tick(true)).is_true()


func test_cancel_press_forgets_the_press_only() -> void:
	_model.tick(true)
	_air(3)
	_model.press()
	_model.cancel_press()
	assert_bool(_model.tick(false)).is_false()
	assert_int(_model.air_ticks()).is_equal(4)
	_model.press()
	assert_bool(_model.tick(false)).is_true()


func test_reset_forgets_everything() -> void:
	_fall_past_the_late_window()
	_model.press()
	_model.reset()
	assert_bool(_model.is_buffered()).is_false()
	assert_int(_model.air_ticks()).is_equal(0)
	assert_bool(_model.tick(true)).is_false()


func test_zero_windows_allow_only_floor_jumps() -> void:
	var feel: PlayerFeel = PlayerFeel.new()
	feel.coyote_time = 0.0
	feel.jump_buffer_time = 0.0
	_model.configure(feel, 60)
	_model.tick(true)
	_model.press()
	assert_bool(_model.tick(false)).is_false()
	assert_bool(_model.tick(true)).is_false()
	_model.press()
	assert_bool(_model.tick(true)).is_true()


## Ticks [param count] times in the air.
func _air(count: int) -> void:
	for _tick: int in count:
		_model.tick(false)


func _fall_past_the_late_window() -> void:
	_model.tick(true)
	_air(_model.coyote_ticks + 5)
