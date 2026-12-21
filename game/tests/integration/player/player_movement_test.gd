extends GdUnitTestSuite
## The player's movement in physics: walking speed, sliding along a wall, stepping up a
## low step but not a high one, jumping onto a low ledge only, and footsteps.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const MOVE_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump"
]

var _stage: StageRoot
var _player: PlayerController


func before_test() -> void:
	_stage = auto_free(PlayerRoom.stage())
	add_child(_stage)


func after_test() -> void:
	for action: StringName in MOVE_ACTIONS:
		Input.action_release(action)


func test_walks_at_walking_speed_and_sprints_faster() -> void:
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(40)
	assert_float(_horizontal_speed()).is_equal_approx(_player.feel.walk_speed, 0.05)
	assert_float(_player.global_position.z).is_less(-1.0)
	Input.action_press(&"sprint")
	await _physics_frames(40)
	assert_float(_horizontal_speed()).is_equal_approx(_player.feel.sprint_speed, 0.05)
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _physics_frames(30)
	assert_float(_horizontal_speed()).is_less(0.01)
	assert_float(_player.global_position.y).is_equal_approx(0.0, 0.01)


func test_slides_along_a_wall() -> void:
	# A wall across the way, 1 m ahead; walk at it diagonally.
	PlayerRoom.add_box(_stage, "Wall", Vector3(0.0, 1.5, -1.6), Vector3(10.0, 3.0, 0.4))
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO, -45.0)
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(90)
	var feet: Vector3 = _player.global_position
	# Stopped by the wall face (z = -1.4) at the capsule radius, still sliding sideways.
	assert_float(feet.z).is_greater(-1.4 + 0.3)
	assert_float(feet.z).is_less(-1.0)
	assert_float(feet.x).is_greater(1.5)
	assert_float(_player.get_real_velocity().x).is_greater(1.5)
	assert_float(feet.y).is_equal_approx(0.0, 0.01)


func test_climbs_a_low_step_without_jumping() -> void:
	PlayerRoom.add_box(_stage, "Step", Vector3(0.0, 0.125, -6.0), Vector3(4.0, 0.25, 8.0))
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	await _physics_frames(5)
	var landings: Array = []
	_player.landed.connect(func(fall_speed: float) -> void: landings.append(fall_speed))
	Input.action_press(&"move_forward")
	await _physics_frames(75)
	assert_float(_player.global_position.y).is_equal_approx(0.25, 0.02)
	assert_float(_player.global_position.z).is_less(-2.2)
	assert_bool(_player.is_on_floor()).is_true()
	# Stepped, not fallen or jumped: speed kept and no landing.
	assert_float(_horizontal_speed()).is_greater(_player.feel.walk_speed * 0.8)
	assert_array(landings).is_empty()


func test_walks_up_and_down_stairs_with_a_smooth_eye() -> void:
	# Five 0.18 m risers with 0.3 m treads up from z = -1, a 1 m landing, and the same down
	# again: stacked boxes, each 0.6 m shorter than the one below, all centred on z = -2.7.
	for index: int in 5:
		var top: float = 0.18 * (index + 1)
		PlayerRoom.add_box(
			_stage,
			"Step%d" % index,
			Vector3(0.0, top * 0.5, -2.7),
			Vector3(3.0, top, 3.4 - 0.6 * index)
		)
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	await _physics_frames(5)
	var landings: Array = []
	_player.landed.connect(func(fall_speed: float) -> void: landings.append(fall_speed))
	Input.action_press(&"move_forward")
	var highest: float = 0.0
	var eye_jump: float = 0.0
	var last_eye: float = _drawn_eye()
	for _frame: int in 150:
		await _physics_frames(1)
		# The eye as drawn: the interpolated body plus the offsets set in _process.
		await get_tree().process_frame
		var eye: float = _drawn_eye()
		eye_jump = maxf(eye_jump, absf(eye - last_eye))
		last_eye = eye
		highest = maxf(highest, _player.global_position.y)
	assert_float(highest).is_equal_approx(0.9, 0.02)
	# Back on the floor beyond the far side, never in the air for long.
	assert_float(_player.global_position.y).is_equal_approx(0.0, 0.02)
	assert_bool(_player.is_on_floor()).is_true()
	assert_array(landings).is_empty()
	# The feet rise 0.18 m in a tick; the drawn eye follows over several frames.
	assert_float(eye_jump).is_less(0.09)


func test_is_stopped_by_a_step_too_high_to_climb() -> void:
	PlayerRoom.add_box(_stage, "Ledge", Vector3(0.0, 0.25, -6.0), Vector3(4.0, 0.5, 8.0))
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(75)
	assert_float(_player.global_position.y).is_equal_approx(0.0, 0.02)
	assert_float(_player.global_position.z).is_greater(-2.0 + 0.3)


func test_jumps_onto_a_low_ledge_but_not_a_high_one() -> void:
	PlayerRoom.add_box(_stage, "Ledge", Vector3(-1.5, 0.25, -6.0), Vector3(2.0, 0.5, 8.0))
	# The jump peaks at about 1.0 m (DECISIONS C20), so the shelf it cannot reach is 1.4 m.
	PlayerRoom.add_box(_stage, "Shelf", Vector3(1.5, 0.7, -6.0), Vector3(2.0, 1.4, 8.0))
	_player = PlayerRoom.spawn_player(_stage, Vector3(-1.5, 0.0, 0.0))
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(20)
	Input.action_press(&"jump")
	await _physics_frames(1)
	Input.action_release(&"jump")
	await _physics_frames(60)
	assert_float(_player.global_position.y).is_equal_approx(0.5, 0.02)
	assert_float(_player.global_position.z).is_less(-2.2)

	Input.action_release(&"move_forward")
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(1.5, 0.0, 0.0)))
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(20)
	Input.action_press(&"jump")
	await _physics_frames(1)
	Input.action_release(&"jump")
	await _physics_frames(60)
	assert_float(_player.global_position.y).is_equal_approx(0.0, 0.02)
	assert_float(_player.global_position.z).is_greater(-2.0 + 0.3)


func test_footsteps_follow_the_stride() -> void:
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	await _physics_frames(5)
	var steps: Array = []
	_player.footstep.connect(
		func(foot: int, speed: float, _surface: StringName) -> void: steps.append([foot, speed])
	)
	var start: Vector3 = _player.global_position
	Input.action_press(&"move_forward")
	await _physics_frames(90)
	var walked: float = start.distance_to(_player.global_position)
	var expected: int = floori(walked / _player.feel.stride_length)
	assert_int(steps.size()).is_between(expected - 1, expected)
	for index: int in steps.size():
		assert_int(steps[index][0]).is_equal((index + 1) % 2)


func test_controls_off_stops_walking() -> void:
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(30)
	_player.set_controls_enabled(false)
	await _physics_frames(30)
	assert_float(_horizontal_speed()).is_less(0.01)
	var stopped_at: Vector3 = _player.global_position
	await _physics_frames(10)
	assert_vector(_player.global_position).is_equal_approx(stopped_at, Vector3.ONE * 0.001)
	_player.set_controls_enabled(true)


func test_look_is_clamped_and_wraps() -> void:
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	_player.set_look(190.0, 120.0)
	var angles: Vector2 = _player.look_angles()
	assert_float(angles.x).is_equal_approx(-170.0, 0.001)
	assert_float(angles.y).is_equal_approx(_player.feel.pitch_limit_degrees, 0.001)
	_player.add_look(Vector2(10.0, 200.0))
	assert_float(absf(_player.look_angles().x)).is_equal_approx(180.0, 0.001)
	assert_float(_player.look_angles().y).is_equal_approx(-_player.feel.pitch_limit_degrees, 0.001)


func _horizontal_speed() -> float:
	var real: Vector3 = _player.get_real_velocity()
	return Vector2(real.x, real.z).length()


func _drawn_eye() -> float:
	return _player.camera().get_global_transform_interpolated().origin.y


func _physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame
