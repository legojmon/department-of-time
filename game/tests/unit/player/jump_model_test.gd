extends GdUnitTestSuite
## Tests for JumpModel, the forgiving jump (C20): the late-jump window after walking off an
## edge (coyote time), the early-jump window before landing (jump buffer), no double jump,
## and the windows rounded to whole 60 Hz ticks.

var _jump: JumpModel


func before_test() -> void:
	_jump = JumpModel.new()
	var feel: PlayerFeel = PlayerFeel.new()
	feel.coyote_time = 0.12
	feel.jump_buffer_time = 0.12
	_jump.configure(feel, 60)


func test_windows_round_down_to_whole_ticks() -> void:
	assert_int(_jump.coyote_ticks).is_equal(7)
	assert_int(_jump.buffer_ticks).is_equal(7)
	assert_int(JumpModel.ticks_for(0.1, 60)).is_equal(6)
	assert_int(JumpModel.ticks_for(0.0, 60)).is_equal(0)


func test_a_press_on_the_floor_jumps_on_the_next_tick() -> void:
	_jump.press()
	assert_bool(_jump.tick(true)).is_true()


func test_a_late_press_after_walking_off_an_edge_still_jumps() -> void:
	_jump.tick(true)
	# Six ticks in the air without a press; the seventh is the last one that may jump.
	for _air: int in 6:
		assert_bool(_jump.tick(false)).is_false()
	_jump.press()
	assert_bool(_jump.tick(false)).is_true()


func test_a_press_after_the_coyote_window_waits_for_the_floor() -> void:
	_jump.tick(true)
	for _air: int in 7:
		_jump.tick(false)
	_jump.press()
	assert_bool(_jump.tick(false)).is_false()
	assert_bool(_jump.is_buffered()).is_true()


func test_an_early_press_before_landing_jumps_on_touchdown() -> void:
	_jump.tick(true)
	for _air: int in 30:
		_jump.tick(false)
	_jump.press()
	for _wait: int in 6:
		assert_bool(_jump.tick(false)).is_false()
	assert_bool(_jump.tick(true)).is_true()


func test_a_press_too_early_is_forgotten() -> void:
	_jump.tick(true)
	for _air: int in 30:
		_jump.tick(false)
	_jump.press()
	for _wait: int in 8:
		_jump.tick(false)
	assert_bool(_jump.is_buffered()).is_false()
	assert_bool(_jump.tick(true)).is_false()


func test_no_second_jump_in_the_air() -> void:
	_jump.press()
	assert_bool(_jump.tick(true)).is_true()
	_jump.press()
	for _air: int in 3:
		assert_bool(_jump.tick(false)).is_false()


func test_holding_the_key_does_not_bounce() -> void:
	_jump.press()
	assert_bool(_jump.tick(true)).is_true()
	# Still touching the floor on the take-off tick's successor: the jump is spent only
	# until the body has stood on the floor again, and no new press came.
	assert_bool(_jump.tick(true)).is_false()


func test_reset_forgets_a_waiting_press() -> void:
	_jump.tick(true)
	for _air: int in 20:
		_jump.tick(false)
	_jump.press()
	_jump.reset()
	assert_bool(_jump.tick(true)).is_false()
