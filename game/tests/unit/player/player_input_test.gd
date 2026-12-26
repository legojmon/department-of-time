extends GdUnitTestSuite
## Tests for PlayerInput: which input event triggers which command, the transfer action as
## a press and a release, key repeats ignored, analogue triggers firing once per pull, and
## the mouse look conversion.

var _input: PlayerInput


func before_test() -> void:
	_input = PlayerInput.new()


func test_each_action_maps_to_its_command() -> void:
	var expected: Dictionary[StringName, PlayerInput.Command] = {
		&"select_past": PlayerInput.Command.SELECT_PAST,
		&"select_future": PlayerInput.Command.SELECT_FUTURE,
		&"swap_targets": PlayerInput.Command.SWAP,
		&"pause": PlayerInput.Command.CLEAR,
		&"interact": PlayerInput.Command.INTERACT,
		&"drop": PlayerInput.Command.DROP,
		&"hint": PlayerInput.Command.HINT,
		&"jump": PlayerInput.Command.JUMP,
		&"transfer": PlayerInput.Command.TRANSFER_PRESS,
	}
	for action: StringName in expected:
		(
			assert_int(_input.command_for(_action(action, true)))
			. override_failure_message("action %s" % action)
			. is_equal(expected[action])
		)


func test_every_mapped_action_exists_in_the_input_map() -> void:
	for action: StringName in PlayerInput.ACTIONS:
		(
			assert_bool(InputMap.has_action(action))
			. override_failure_message("no action %s" % action)
			. is_true()
		)
	for action: StringName in PlayerInput.RELEASES:
		assert_bool(PlayerInput.ACTIONS.has(action)).is_true()


func test_releases_and_other_actions_trigger_nothing() -> void:
	_input.command_for(_action(&"select_past", true))
	assert_int(_input.command_for(_action(&"select_past", false))).is_equal(
		PlayerInput.Command.NONE
	)
	_input.command_for(_action(&"jump", true))
	assert_int(_input.command_for(_action(&"jump", false))).is_equal(PlayerInput.Command.NONE)
	for state_action: StringName in [&"move_forward", &"sprint", &"reset_room"]:
		assert_int(_input.command_for(_action(state_action, true))).is_equal(
			PlayerInput.Command.NONE
		)


func test_transfer_is_a_press_and_a_release() -> void:
	assert_int(_input.command_for(_action(&"transfer", true))).is_equal(
		PlayerInput.Command.TRANSFER_PRESS
	)
	assert_int(_input.command_for(_action(&"transfer", false))).is_equal(
		PlayerInput.Command.TRANSFER_RELEASE
	)
	# A release without a press before it (the key went down in a menu) is nothing.
	assert_int(_input.command_for(_action(&"transfer", false))).is_equal(PlayerInput.Command.NONE)


func test_the_keyboard_keys_reach_their_commands() -> void:
	assert_int(_input.command_for(_key(KEY_SPACE))).is_equal(PlayerInput.Command.JUMP)
	assert_int(_input.command_for(_key(KEY_F))).is_equal(PlayerInput.Command.TRANSFER_PRESS)
	assert_int(_input.command_for(_key(KEY_Q))).is_equal(PlayerInput.Command.SWAP)


func test_key_repeats_trigger_nothing() -> void:
	assert_int(_input.command_for(_key(KEY_SPACE))).is_equal(PlayerInput.Command.JUMP)
	var repeat: InputEventKey = _key(KEY_SPACE)
	repeat.echo = true
	assert_int(_input.command_for(repeat)).is_equal(PlayerInput.Command.NONE)
	var held: InputEventKey = _key(KEY_F)
	_input.command_for(held)
	var held_repeat: InputEventKey = _key(KEY_F)
	held_repeat.echo = true
	assert_int(_input.command_for(held_repeat)).is_equal(PlayerInput.Command.NONE)


func test_mouse_buttons_select_past_and_future() -> void:
	assert_int(_input.command_for(_mouse(MOUSE_BUTTON_LEFT))).is_equal(
		PlayerInput.Command.SELECT_PAST
	)
	assert_int(_input.command_for(_mouse(MOUSE_BUTTON_RIGHT))).is_equal(
		PlayerInput.Command.SELECT_FUTURE
	)


func test_analogue_trigger_fires_once_per_pull() -> void:
	assert_int(_input.command_for(_trigger(JOY_AXIS_TRIGGER_LEFT, 0.9))).is_equal(
		PlayerInput.Command.SELECT_PAST
	)
	# Still held: more motion events do not fire again.
	assert_int(_input.command_for(_trigger(JOY_AXIS_TRIGGER_LEFT, 1.0))).is_equal(
		PlayerInput.Command.NONE
	)
	assert_int(_input.command_for(_trigger(JOY_AXIS_TRIGGER_LEFT, 0.05))).is_equal(
		PlayerInput.Command.NONE
	)
	assert_int(_input.command_for(_trigger(JOY_AXIS_TRIGGER_LEFT, 0.8))).is_equal(
		PlayerInput.Command.SELECT_PAST
	)
	assert_int(_input.command_for(_trigger(JOY_AXIS_TRIGGER_RIGHT, 0.8))).is_equal(
		PlayerInput.Command.SELECT_FUTURE
	)


func test_reset_forgets_held_triggers() -> void:
	_input.command_for(_trigger(JOY_AXIS_TRIGGER_LEFT, 0.9))
	_input.reset()
	assert_int(_input.command_for(_trigger(JOY_AXIS_TRIGGER_LEFT, 0.9))).is_equal(
		PlayerInput.Command.SELECT_PAST
	)


func test_tool_commands() -> void:
	for command: PlayerInput.Command in PlayerInput.TOOL_COMMANDS:
		assert_bool(PlayerInput.is_tool_command(command)).is_true()
	for command: PlayerInput.Command in [
		PlayerInput.Command.NONE,
		PlayerInput.Command.INTERACT,
		PlayerInput.Command.DROP,
		PlayerInput.Command.HINT,
		PlayerInput.Command.JUMP,
	]:
		assert_bool(PlayerInput.is_tool_command(command)).is_false()
	assert_bool(PlayerInput.is_tool_command(PlayerInput.Command.TRANSFER_PRESS)).is_true()
	assert_bool(PlayerInput.is_tool_command(PlayerInput.Command.TRANSFER_RELEASE)).is_true()


func test_look_delta_scales_by_sensitivity() -> void:
	assert_vector(PlayerInput.look_delta(Vector2(10.0, -4.0), 0.12, false)).is_equal_approx(
		Vector2(1.2, -0.48), Vector2.ONE * 1e-6
	)


func test_look_delta_inverts_pitch_only() -> void:
	assert_vector(PlayerInput.look_delta(Vector2(10.0, -4.0), 0.12, true)).is_equal_approx(
		Vector2(1.2, 0.48), Vector2.ONE * 1e-6
	)


static func _action(action: StringName, pressed: bool) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


static func _key(physical: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical
	event.pressed = true
	return event


static func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	return event


static func _trigger(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event
