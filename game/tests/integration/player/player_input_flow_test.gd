extends GdUnitTestSuite
## Input to action, through the viewport and the player's own _input and _unhandled_input:
## mouse motion turns the view in the call that delivers it, a click selects under a view
## that has just turned, the transfer key starts the flow in the frame of the press and a
## tap between two ticks still moves one tick, Space jumps on the next tick, and the
## latency probe counts zero frames from a select or transfer press to the tool's answer.
## Events are pushed into the root viewport, which also works under --headless.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")

var _stage: StageRoot
var _player: PlayerController
var _cabinet: TimeVessel
var _cake: TimeVessel
var _events: Array = []
var _jumps: int = 0
var _accumulated_before: bool = true


func before_test() -> void:
	_events.clear()
	_jumps = 0
	_accumulated_before = Input.use_accumulated_input
	_stage = auto_free(PlayerRoom.stage())
	_cabinet = PlayerRoom.add_prop(_stage, "Cabinet", &"fallen_cabinet", Vector3(-1.2, 1.0, -4.0))
	_cake = PlayerRoom.add_prop(_stage, "Cake", &"birthday_cake", Vector3(1.2, 1.0, -4.0))
	add_child(_stage)
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	# The suites run without a captured mouse (and without a window under --headless).
	_player.look_requires_capture = false
	_player.jumped.connect(func() -> void: _jumps += 1)
	Events.beam_fired.connect(_on_beam)
	Events.coupling_changed.connect(_on_coupling)
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(_on_progress)
	Events.transfer_stopped.connect(_on_stopped)
	await _physics_frames(4)


func after_test() -> void:
	Input.action_release(&"transfer")
	Events.beam_fired.disconnect(_on_beam)
	Events.coupling_changed.disconnect(_on_coupling)
	Events.transfer_started.disconnect(_on_started)
	Events.transfer_progress.disconnect(_on_progress)
	Events.transfer_stopped.disconnect(_on_stopped)


func test_mouse_motion_turns_the_view_in_the_call_that_delivers_it() -> void:
	var per_pixel: float = Settings.get_float(&"input", &"mouse_sensitivity")
	var flip: float = -1.0 if Settings.get_bool(&"input", &"invert_y") else 1.0
	_player.set_look(0.0, 0.0)
	_push(_motion(Vector2(100.0, -50.0)))
	# No frame and no tick has run: right is a turn to the right, up is a look up.
	var angles: Vector2 = _player.look_angles()
	assert_float(angles.x).is_equal_approx(-100.0 * per_pixel, 1e-4)
	assert_float(angles.y).is_equal_approx(50.0 * per_pixel * flip, 1e-4)
	var forward: Vector3 = -_player.camera().global_transform.basis.z
	var expected: Vector3 = (
		Basis(Vector3.UP, deg_to_rad(angles.x))
		* Basis(Vector3.RIGHT, deg_to_rad(angles.y))
		* Vector3.FORWARD
	)
	assert_vector(forward).is_equal_approx(expected, Vector3.ONE * 1e-5)
	assert_float(forward.x).is_greater(0.0)


func test_look_uses_screen_relative_motion() -> void:
	var per_pixel: float = Settings.get_float(&"input", &"mouse_sensitivity")
	_player.set_look(0.0, 0.0)
	var motion: InputEventMouseMotion = _motion(Vector2(10.0, 0.0))
	# What the window's stretch made of it must not matter.
	motion.relative = Vector2(999.0, 999.0)
	_push(motion)
	assert_float(_player.look_angles().x).is_equal_approx(-10.0 * per_pixel, 1e-4)
	assert_float(_player.look_angles().y).is_equal_approx(0.0, 1e-4)


func test_every_motion_event_counts() -> void:
	var per_pixel: float = Settings.get_float(&"input", &"mouse_sensitivity")
	_player.set_look(0.0, 0.0)
	for _event: int in 25:
		_push(_motion(Vector2(4.0, 0.0)))
	assert_float(_player.look_angles().x).is_equal_approx(-100.0 * per_pixel, 1e-3)


func test_look_waits_for_the_captured_mouse_unless_told_otherwise() -> void:
	_player.look_requires_capture = true
	_player.set_look(0.0, 0.0)
	_push(_motion(Vector2(100.0, 0.0)))
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	assert_bool(is_zero_approx(_player.look_angles().x)).is_equal(not captured)


func test_look_is_ignored_while_the_controls_are_off() -> void:
	_player.set_look(0.0, 0.0)
	_player.set_controls_enabled(false)
	_push(_motion(Vector2(100.0, 0.0)))
	assert_float(_player.look_angles().x).is_equal(0.0)
	_player.set_controls_enabled(true)


func test_mouse_motion_is_not_merged_while_the_player_exists() -> void:
	assert_bool(_player.feel.unmerged_mouse_events).is_true()
	assert_bool(Input.use_accumulated_input).is_false()
	_player.free()
	assert_bool(Input.use_accumulated_input).is_equal(_accumulated_before)


func test_a_click_selects_under_a_view_that_has_just_turned() -> void:
	# Aim and click with no physics tick in between: the click casts the ray itself.
	PlayerRoom.aim_at(_player, _centre(_cabinet))
	_push(_click(MOUSE_BUTTON_LEFT))
	assert_object(_player.t01().past_target).is_same(_cabinet)
	PlayerRoom.aim_at(_player, _centre(_cake))
	_push(_click(MOUSE_BUTTON_RIGHT))
	assert_object(_player.t01().future_target).is_same(_cake)
	assert_array(_kinds()).is_equal(["beam", "coupling", "beam", "coupling"])
	var first_beam: Array = _events[0]
	var second_beam: Array = _events[2]
	assert_array(first_beam.slice(0, 2)).is_equal(["beam", true])
	assert_object(first_beam[3]).is_same(_cabinet)
	assert_array(_events[1]).is_equal(["coupling", _cabinet, null])
	assert_array(second_beam.slice(0, 2)).is_equal(["beam", false])
	assert_array(_events[3]).is_equal(["coupling", _cabinet, _cake])


func test_releasing_a_mouse_button_does_nothing() -> void:
	PlayerRoom.aim_at(_player, _centre(_cabinet))
	var release: InputEventMouseButton = _click(MOUSE_BUTTON_LEFT)
	release.pressed = false
	_push(release)
	assert_array(_events).is_empty()


func test_the_tool_answers_a_click_in_the_frame_of_the_click() -> void:
	await get_tree().process_frame
	# Here a frame has begun and no node has processed yet, as when the engine delivers input.
	PlayerRoom.aim_at(_player, _centre(_cabinet))
	_player.viewmodel().snap_to_rest()
	_push(_click(MOUSE_BUTTON_LEFT))
	await get_tree().process_frame
	var latency: InputLatencyProbe = _player.latency
	assert_int(latency.count(InputLatencyProbe.Channel.SELECT)).is_equal(1)
	assert_int(latency.last_frames(InputLatencyProbe.Channel.SELECT)).is_equal(0)
	assert_int(latency.worst_ticks(InputLatencyProbe.Channel.SELECT)).is_less_equal(1)


func test_a_dry_click_and_a_tip_going_dark_are_answers_too() -> void:
	var latency: InputLatencyProbe = _player.latency
	await get_tree().process_frame
	# Nothing under the aim: the dry click is the answer.
	_player.set_look(180.0, 60.0)
	_push(_click(MOUSE_BUTTON_LEFT))
	await get_tree().process_frame
	assert_object(_player.t01().past_target).is_null()
	assert_int(latency.count(InputLatencyProbe.Channel.SELECT)).is_equal(1)
	assert_int(latency.last_frames(InputLatencyProbe.Channel.SELECT)).is_equal(0)
	# Selecting, then selecting the same object again: the tip going dark is the answer.
	PlayerRoom.aim_at(_player, _centre(_cabinet))
	_push(_click(MOUSE_BUTTON_LEFT))
	await get_tree().process_frame
	assert_object(_player.t01().past_target).is_same(_cabinet)
	_push(_click(MOUSE_BUTTON_LEFT))
	await get_tree().process_frame
	assert_object(_player.t01().past_target).is_null()
	assert_int(latency.count(InputLatencyProbe.Channel.SELECT)).is_equal(3)
	assert_int(latency.worst_frames(InputLatencyProbe.Channel.SELECT)).is_equal(0)
	assert_bool(latency.is_pending(InputLatencyProbe.Channel.SELECT)).is_false()


func test_a_transfer_press_that_changes_nothing_is_forgotten() -> void:
	var latency: InputLatencyProbe = _player.latency
	_select_both()
	# Held, as the key is: a tick must not let go between the two presses.
	Input.action_press(&"transfer")
	await get_tree().process_frame
	_push(_key(KEY_F, true))
	await get_tree().process_frame
	assert_int(latency.count(InputLatencyProbe.Channel.TRANSFER)).is_equal(1)
	# Pressed again while time already flows (a second binding, a bouncing switch).
	_push(_key(KEY_F, true))
	assert_bool(latency.is_pending(InputLatencyProbe.Channel.TRANSFER)).is_true()
	await get_tree().process_frame
	assert_bool(_player.t01().is_transferring()).is_true()
	assert_bool(latency.is_pending(InputLatencyProbe.Channel.TRANSFER)).is_false()
	assert_int(latency.count(InputLatencyProbe.Channel.TRANSFER)).is_equal(1)


func test_the_transfer_key_starts_the_flow_in_the_frame_of_the_press() -> void:
	_select_both()
	_events.clear()
	await get_tree().process_frame
	_push(_key(KEY_F, true))
	# In the call of the press: the session runs and Events said so; no time has moved yet.
	assert_bool(_player.t01().is_transferring()).is_true()
	assert_array(_events).is_equal([["started", _cabinet, _cake]])
	await get_tree().process_frame
	var latency: InputLatencyProbe = _player.latency
	assert_int(latency.count(InputLatencyProbe.Channel.TRANSFER)).is_equal(1)
	assert_int(latency.last_frames(InputLatencyProbe.Channel.TRANSFER)).is_equal(0)


func test_a_tap_between_two_ticks_still_moves_one_tick_of_time() -> void:
	_select_both()
	_events.clear()
	var total: int = _stage.ledger.total_ms()
	var cabinet_age: int = _cabinet.state.age_ms
	# Down and up before the next physics tick; the action state never shows it held.
	_push(_key(KEY_F, true))
	_push(_key(KEY_F, false))
	await _physics_frames(4)
	assert_array(_kinds()).is_equal(["started", "progress", "stopped"])
	var moved: int = _events[2][1]
	assert_int(moved).is_greater(0)
	assert_int(_events[2][2]).is_equal(TransferSession.Stop.RELEASED)
	assert_int(cabinet_age - _cabinet.state.age_ms).is_equal(moved)
	assert_int(_stage.ledger.total_ms()).is_equal(total)


func test_holding_the_transfer_key_flows_until_it_is_released() -> void:
	_select_both()
	_events.clear()
	# What the engine does with a real key: the action state and the event.
	Input.action_press(&"transfer")
	_push(_key(KEY_F, true))
	await _physics_frames(12)
	assert_bool(_player.t01().is_transferring()).is_true()
	Input.action_release(&"transfer")
	_push(_key(KEY_F, false))
	await _physics_frames(2)
	assert_bool(_player.t01().is_transferring()).is_false()
	var kinds: Array = _kinds()
	# Started once, by the event; the tick that follows does not start it again.
	assert_int(kinds.count("started")).is_equal(1)
	assert_int(kinds.count("stopped")).is_equal(1)
	assert_int(kinds.count("progress")).is_between(11, 13)
	assert_str(kinds[0]).is_equal("started")
	assert_str(kinds.back()).is_equal("stopped")


func test_space_jumps_on_the_next_tick() -> void:
	_push(_key(KEY_SPACE, true))
	assert_int(_jumps).is_equal(0)
	await _physics_frames(2)
	assert_int(_jumps).is_equal(1)
	assert_float(_player.vertical_speed()).is_greater(0.0)
	_push(_key(KEY_SPACE, false))
	# The probe counts the answer once, with the first frame drawn with the eye higher. How
	# many frames and ticks that took depends on how fast this machine draws, so it is
	# measured in the latency bench and not asserted here.
	for _frame: int in 30:
		await get_tree().process_frame
		if _player.latency.count(InputLatencyProbe.Channel.JUMP) > 0:
			break
	assert_int(_player.latency.count(InputLatencyProbe.Channel.JUMP)).is_equal(1)


func test_a_held_key_repeating_does_not_press_again() -> void:
	_select_both()
	_events.clear()
	var repeat: InputEventKey = _key(KEY_Q, true)
	_push(repeat)
	var echo: InputEventKey = _key(KEY_Q, true)
	echo.echo = true
	_push(echo)
	_push(echo)
	# Swapped once, not three times.
	assert_object(_player.t01().past_target).is_same(_cake)
	assert_array(_kinds()).is_equal(["coupling"])


func test_the_tool_ignores_its_keys_while_a_menu_is_open_but_the_legs_do_not() -> void:
	_select_both()
	_events.clear()
	_player.set_menu_open(true)
	PlayerRoom.aim_at(_player, _centre(_cake))
	_push(_click(MOUSE_BUTTON_LEFT))
	_push(_key(KEY_Q, true))
	_push(_key(KEY_F, true))
	assert_array(_events).is_empty()
	assert_object(_player.t01().past_target).is_same(_cabinet)
	_push(_key(KEY_SPACE, true))
	await _physics_frames(2)
	assert_int(_jumps).is_equal(1)
	_player.set_menu_open(false)


func test_unbound_input_is_ignored() -> void:
	_push(_key(KEY_F9, true))
	var wheel: InputEventMouseButton = _click(MOUSE_BUTTON_WHEEL_UP)
	_push(wheel)
	await _physics_frames(2)
	assert_array(_events).is_empty()
	assert_int(_jumps).is_equal(0)


func _select_both() -> void:
	PlayerRoom.aim_at(_player, _centre(_cabinet))
	_push(_click(MOUSE_BUTTON_LEFT))
	PlayerRoom.aim_at(_player, _centre(_cake))
	_push(_click(MOUSE_BUTTON_RIGHT))
	assert_object(_player.t01().past_target).is_same(_cabinet)
	assert_object(_player.t01().future_target).is_same(_cake)


## Delivers [param event] the way the window does: to _input, the GUI and _unhandled_input.
func _push(event: InputEvent) -> void:
	get_tree().root.push_input(event)


static func _centre(vessel: TimeVessel) -> Vector3:
	return (vessel.get_parent() as Node3D).global_position


static func _motion(pixels: Vector2) -> InputEventMouseMotion:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.relative = pixels
	event.screen_relative = pixels
	event.position = Vector2(-50.0, -50.0)
	return event


static func _click(button: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	# Outside the window's rectangle, so no control can take it.
	event.position = Vector2(-50.0, -50.0)
	return event


static func _key(physical: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical
	event.keycode = physical
	event.pressed = pressed
	return event


func _kinds() -> Array:
	var kinds: Array = []
	for event: Array in _events:
		kinds.append(event[0])
	return kinds


func _physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _on_beam(rewind: bool, hit_position: Vector3, vessel: Node) -> void:
	_events.append(["beam", rewind, hit_position, vessel])


func _on_coupling(past: Node, future: Node) -> void:
	_events.append(["coupling", past, future])


func _on_started(past: Node, future: Node) -> void:
	_events.append(["started", past, future])


func _on_progress(moved_ms: int) -> void:
	_events.append(["progress", moved_ms])


func _on_stopped(moved_ms: int, reason: int) -> void:
	_events.append(["stopped", moved_ms, reason])
