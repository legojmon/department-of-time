class_name PlayerInput
extends RefCounted
## Turns input events into the player's commands (docs/design/12 section 2). One input does
## one thing, everywhere: left click selects the past target, right click the future target,
## Q swaps them, Esc clears them (and pauses when there is nothing to clear), E uses or picks
## up, G drops, H asks for a hint, Space jumps, and F starts the transfer when it goes down
## and stops it when it comes up.
##
## Presses are read from the events themselves, not polled, so a press that begins and ends
## between two physics ticks is still seen, and the response can start on the frame the
## event arrives. Movement, sprint and the reset_room hold are states and are read from
## [Input] on the physics tick. Analogue triggers bound to an action fire once when they
## cross the dead zone, not on every motion event, which is why this mapper keeps a little
## state.

enum Command {
	NONE,
	SELECT_PAST,
	SELECT_FUTURE,
	SWAP,
	CLEAR,
	INTERACT,
	DROP,
	HINT,
	JUMP,
	TRANSFER_PRESS,
	TRANSFER_RELEASE,
}

## Action name (CONTRACTS.md section 2) for each command given on a press.
const ACTIONS: Dictionary[StringName, Command] = {
	&"select_past": Command.SELECT_PAST,
	&"select_future": Command.SELECT_FUTURE,
	&"swap_targets": Command.SWAP,
	&"pause": Command.CLEAR,
	&"interact": Command.INTERACT,
	&"drop": Command.DROP,
	&"hint": Command.HINT,
	&"jump": Command.JUMP,
	&"transfer": Command.TRANSFER_PRESS,
}

## Command given when an action is released.
const RELEASES: Dictionary[StringName, Command] = {
	&"transfer": Command.TRANSFER_RELEASE,
}

## Commands the T-01 handles.
const TOOL_COMMANDS: Array[Command] = [
	Command.SELECT_PAST,
	Command.SELECT_FUTURE,
	Command.SWAP,
	Command.CLEAR,
	Command.TRANSFER_PRESS,
	Command.TRANSFER_RELEASE,
]

var _down: Dictionary[StringName, bool] = {}


## The command [param event] triggers, or [constant Command.NONE]. Echoes and repeated
## motion of an analogue trigger that is already past its dead zone trigger nothing; a
## release triggers only the commands in [constant RELEASES].
func command_for(event: InputEvent) -> Command:
	if event.is_echo():
		return Command.NONE
	for action: StringName in ACTIONS:
		if not InputMap.has_action(action) or not event.is_action(action):
			continue
		var pressed: bool = event.is_action_pressed(action, false)
		var was_down: bool = _down.get(action, false)
		_down[action] = pressed
		if event is InputEventJoypadMotion and pressed == was_down:
			return Command.NONE
		if pressed:
			return ACTIONS[action]
		return RELEASES.get(action, Command.NONE) if was_down else Command.NONE
	return Command.NONE


## Forgets which actions are held (call when input is re-enabled).
func reset() -> void:
	_down.clear()


## True for the commands the T-01 handles.
static func is_tool_command(command: Command) -> bool:
	return command in TOOL_COMMANDS


## Look change in degrees (x = yaw to the right, y = pitch down) for a mouse motion of
## [param screen_relative] pixels at [param sensitivity] degrees per pixel.
static func look_delta(screen_relative: Vector2, sensitivity: float, invert_y: bool) -> Vector2:
	var delta: Vector2 = screen_relative * sensitivity
	if invert_y:
		delta.y = -delta.y
	return delta
