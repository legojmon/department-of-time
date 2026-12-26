extends GdUnitTestSuite
## The jump in physics (DECISIONS C20): the apex is a metre and the fall is faster than the
## rise, the late-jump window after walking off an edge and the early-jump window before a
## landing end on exactly the tick the rules say, there is no double jump and no bounce,
## steering in the air is a third of the ground's, hopping gains no speed, and a landing
## dips the camera.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const MOVE_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump"
]

var _stage: StageRoot
var _player: PlayerController
var _jumps: int = 0
var _landings: Array[float] = []


func before_test() -> void:
	_jumps = 0
	_landings.clear()
	_stage = auto_free(PlayerRoom.stage())
	add_child(_stage)


func after_test() -> void:
	for action: StringName in MOVE_ACTIONS:
		Input.action_release(action)


func test_the_apex_is_one_metre_and_the_fall_is_faster_than_the_rise() -> void:
	await _spawn(Vector3.ZERO)
	assert_bool(_player.run_command(PlayerInput.Command.JUMP)).is_true()
	var highest: float = 0.0
	var rise_ticks: int = 0
	var fall_ticks: int = 0
	var last: float = _player.global_position.y
	for _tick: int in 120:
		await _physics_frames(1)
		if not _landings.is_empty():
			break
		var height: float = _player.global_position.y
		if height > last + 1e-5:
			rise_ticks += 1
		elif height < last - 1e-5:
			fall_ticks += 1
		highest = maxf(highest, height)
		last = height
	var apex: float = _player.feel.jump_apex_height
	assert_float(apex).is_equal(1.0)
	assert_float(highest).is_between(apex * 0.95, apex * 1.05)
	# 0.32 s up (19 ticks), about 0.25 s down.
	assert_int(rise_ticks).is_between(18, 20)
	assert_int(fall_ticks).is_less(rise_ticks)
	assert_int(_jumps).is_equal(1)
	assert_int(_landings.size()).is_equal(1)
	# v = sqrt(2 g h) with the fall gravity.
	var expected: float = sqrt(2.0 * _player.feel.fall_gravity() * apex)
	assert_float(_landings[0]).is_equal_approx(expected, 0.4)
	assert_bool(_player.is_on_floor()).is_true()


func test_a_press_read_from_the_action_state_jumps_too() -> void:
	await _spawn(Vector3.ZERO)
	Input.action_press(&"jump")
	await _physics_frames(2)
	Input.action_release(&"jump")
	assert_int(_jumps).is_equal(1)
	assert_float(_player.vertical_speed()).is_greater(0.0)


func test_holding_jump_does_not_bounce() -> void:
	await _spawn(Vector3.ZERO)
	Input.action_press(&"jump")
	await _physics_frames(120)
	Input.action_release(&"jump")
	assert_int(_jumps).is_equal(1)
	assert_int(_landings.size()).is_equal(1)


func test_there_is_no_second_jump_in_the_air() -> void:
	await _spawn(Vector3.ZERO)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(3)
	# Well inside the late-jump window by the count of ticks, but this air time is a jump.
	assert_int(_player.air_ticks()).is_between(1, 3)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(12)
	assert_int(_jumps).is_equal(1)


func test_a_late_jump_works_on_the_last_tick_of_the_window() -> void:
	# Pressed after six ticks in the air: the press is handled on air tick seven of seven.
	var jumped: bool = await _walk_off_and_press_after(6)
	assert_bool(jumped).is_true()
	assert_float(_player.vertical_speed()).is_greater(4.0)


func test_a_late_jump_fails_one_tick_after_the_window() -> void:
	var jumped: bool = await _walk_off_and_press_after(7)
	assert_bool(jumped).is_false()
	assert_float(_player.vertical_speed()).is_less(0.0)
	# Nor does the press become a jump on landing: the drop is longer than the buffer.
	await _physics_frames(40)
	assert_int(_jumps).is_equal(0)
	assert_bool(_player.is_on_floor()).is_true()


func test_a_press_seven_ticks_before_landing_jumps_on_landing() -> void:
	await _spawn(Vector3.ZERO)
	var air_time: int = await _measure_air_time()
	# Twice the same: the arc is deterministic, which the boundary below relies on.
	assert_int(await _measure_air_time()).is_equal(air_time)
	assert_int(air_time).is_between(30, 40)
	_jumps = 0
	# The press is handled on air tick (air_time - 6); the floor comes 7 ticks later.
	await _jump_and_press_after(air_time - 7)
	assert_int(_jumps).is_equal(2)


func test_a_press_eight_ticks_before_landing_is_forgotten() -> void:
	await _spawn(Vector3.ZERO)
	var air_time: int = await _measure_air_time()
	_jumps = 0
	await _jump_and_press_after(air_time - 8)
	assert_int(_jumps).is_equal(1)
	assert_bool(_player.is_on_floor()).is_true()


func test_steering_in_the_air_is_a_third_of_the_ground() -> void:
	await _spawn(Vector3.ZERO)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(2)
	assert_bool(_player.is_on_floor()).is_false()
	Input.action_press(&"move_forward")
	var ticks: int = 12
	await _physics_frames(ticks)
	var seconds: float = float(ticks) / Engine.physics_ticks_per_second
	var feel: PlayerFeel = _player.feel
	var expected: float = feel.ground_acceleration * feel.air_control * seconds
	assert_float(feel.air_control).is_equal(0.35)
	assert_float(_horizontal_speed()).is_equal_approx(expected, expected * 0.1)
	# On the ground the same time reaches the full walking speed.
	assert_float(_horizontal_speed()).is_less(feel.walk_speed * 0.6)


func test_momentum_is_kept_in_the_air_without_input() -> void:
	await _spawn(Vector3.ZERO)
	Input.action_press(&"move_forward")
	await _physics_frames(40)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(2)
	Input.action_release(&"move_forward")
	await _physics_frames(15)
	assert_bool(_player.is_on_floor()).is_false()
	assert_float(_horizontal_speed()).is_equal_approx(_player.feel.walk_speed, 0.05)


func test_hopping_gains_no_speed() -> void:
	await _spawn(Vector3(0.0, 0.0, 15.0))
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _physics_frames(40)
	var fastest: float = 0.0
	for _tick: int in 240:
		await _physics_frames(1)
		# A press on every tick on the floor: the fastest hopping there is.
		if _player.is_on_floor():
			_player.run_command(PlayerInput.Command.JUMP)
		fastest = maxf(fastest, _horizontal_speed())
	assert_int(_jumps).is_greater_equal(5)
	assert_float(fastest).is_less_equal(_player.feel.sprint_speed + 0.02)
	assert_float(fastest).is_greater(_player.feel.sprint_speed - 0.1)


func test_jumps_onto_a_low_ledge_but_not_a_high_one() -> void:
	PlayerRoom.add_box(_stage, "Ledge", Vector3(-1.5, 0.25, -6.0), Vector3(2.0, 0.5, 8.0))
	PlayerRoom.add_box(_stage, "Shelf", Vector3(1.5, 0.65, -6.0), Vector3(2.0, 1.3, 8.0))
	await _spawn(Vector3(-1.5, 0.0, 0.0))
	Input.action_press(&"move_forward")
	await _physics_frames(20)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(70)
	assert_float(_player.global_position.y).is_equal_approx(0.5, 0.02)
	assert_float(_player.global_position.z).is_less(-2.2)

	Input.action_release(&"move_forward")
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(1.5, 0.0, 0.0)))
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(20)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(80)
	assert_float(_player.global_position.y).is_equal_approx(0.0, 0.02)
	assert_float(_player.global_position.z).is_greater(-2.0 + 0.3)


func test_a_landing_dips_the_camera_in_proportion_to_the_fall() -> void:
	await _spawn(Vector3.ZERO)
	# The camera's springs are stepped by hand below, so the depth does not depend on how
	# fast this machine draws frames.
	_player.set_process(false)
	_player.run_command(PlayerInput.Command.JUMP)
	await _until_landed()
	assert_int(_landings.size()).is_equal(1)
	var feel: PlayerFeel = _player.feel
	var expected: float = _landings[0] * feel.landing_dip_per_speed
	assert_float(expected).is_between(0.05, feel.landing_dip_max)
	assert_float(_deepest_dip()).is_equal_approx(expected, expected * 0.02)
	# Two seconds later the eye is back, and the camera node follows when frames run again.
	for _step: int in 400:
		_player.camera_feel().step(0.005)
	assert_float(_player.camera_feel().position_offset().y).is_equal_approx(0.0, 0.0005)
	_player.set_process(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_float(_player.camera().position.y).is_equal_approx(0.0, 0.002)


func test_a_harder_landing_dips_deeper_up_to_the_cap() -> void:
	PlayerRoom.add_box(_stage, "Platform", Vector3(0.0, 3.0, 0.0), Vector3(3.0, 6.0, 4.0))
	await _spawn(Vector3(0.0, 6.0, 0.0))
	_player.set_process(false)
	Input.action_press(&"move_forward")
	await _until_landed()
	Input.action_release(&"move_forward")
	assert_int(_landings.size()).is_equal(1)
	# A six metre drop lands at more than twice the speed of a jump.
	var feel: PlayerFeel = _player.feel
	assert_float(_landings[0]).is_greater(18.0)
	assert_float(_landings[0] * feel.landing_dip_per_speed).is_greater(feel.landing_dip_max)
	assert_float(_deepest_dip()).is_equal_approx(feel.landing_dip_max, 0.002)


func test_a_small_drop_does_not_dip() -> void:
	PlayerRoom.add_box(_stage, "Kerb", Vector3(0.0, 0.03, 0.0), Vector3(3.0, 0.06, 4.0))
	await _spawn(Vector3(0.0, 0.06, -1.0))
	_player.set_process(false)
	Input.action_press(&"move_forward")
	await _physics_frames(60)
	Input.action_release(&"move_forward")
	assert_float(_player.global_position.y).is_equal_approx(0.0, 0.01)
	assert_float(_deepest_dip()).is_equal(0.0)


func test_controls_off_forgets_a_buffered_jump() -> void:
	await _spawn(Vector3.ZERO)
	_player.run_command(PlayerInput.Command.JUMP)
	_player.set_controls_enabled(false)
	await _physics_frames(5)
	assert_int(_jumps).is_equal(0)
	assert_bool(_player.run_command(PlayerInput.Command.JUMP)).is_false()
	_player.set_controls_enabled(true)


## Spawns the player at [param feet] and lets it settle on the floor.
func _spawn(feet: Vector3) -> void:
	_player = PlayerRoom.spawn_player(_stage, feet)
	_player.jumped.connect(func() -> void: _jumps += 1)
	_player.landed.connect(func(fall_speed: float) -> void: _landings.append(fall_speed))
	await _physics_frames(8)
	assert_bool(_player.is_on_floor()).is_true()
	_landings.clear()


## Walks off the edge of a two metre platform and presses jump once the player has been in
## the air for [param air_ticks] ticks. Returns whether that press became a jump on the
## very next tick.
func _walk_off_and_press_after(air_ticks: int) -> bool:
	PlayerRoom.add_box(_stage, "Platform", Vector3(0.0, 1.0, 0.0), Vector3(3.0, 2.0, 4.0))
	await _spawn(Vector3(0.0, 2.0, -1.0))
	Input.action_press(&"move_forward")
	for _tick: int in 200:
		await _physics_frames(1)
		if _player.air_ticks() == air_ticks:
			break
	assert_int(_player.air_ticks()).is_equal(air_ticks)
	assert_int(_jumps).is_equal(0)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(1)
	# The tick that handles the press runs now; look after it.
	await _physics_frames(1)
	Input.action_release(&"move_forward")
	return _jumps == 1


## Jumps on the spot and returns the number of ticks that began in the air.
func _measure_air_time() -> int:
	await _physics_frames(10)
	_landings.clear()
	_player.run_command(PlayerInput.Command.JUMP)
	var longest: int = 0
	for _tick: int in 120:
		await _physics_frames(1)
		longest = maxi(longest, _player.air_ticks())
		if not _landings.is_empty() and _player.air_ticks() == 0:
			break
	return longest


## Jumps on the spot, presses jump again once [param air_ticks] ticks began in the air, and
## waits until the player has landed and had time to take off again.
func _jump_and_press_after(air_ticks: int) -> void:
	await _physics_frames(10)
	_player.run_command(PlayerInput.Command.JUMP)
	for _tick: int in 120:
		await _physics_frames(1)
		if _player.air_ticks() == air_ticks:
			break
	assert_int(_player.air_ticks()).is_equal(air_ticks)
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(14)


## Waits until the player has landed (at most four seconds).
func _until_landed() -> void:
	for _tick: int in 240:
		await _physics_frames(1)
		if not _landings.is_empty():
			return


## Steps the camera's springs through half a second and returns the deepest dip, in metres.
func _deepest_dip() -> float:
	var lowest: float = 0.0
	for _step: int in 500:
		_player.camera_feel().step(0.001)
		lowest = minf(lowest, _player.camera_feel().position_offset().y)
	return -lowest


func _horizontal_speed() -> float:
	var real: Vector3 = _player.get_real_velocity()
	return Vector2(real.x, real.z).length()


func _physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame
