class_name UiInput
## How an input action is drawn in hints: which device ([enum KeyCap.Device]) and which
## label, read from the InputMap so a rebinding shows up in the hints at once.


## The first keyboard or mouse binding of [param action] as a hint: a Dictionary with
## [code]device[/code] ([enum KeyCap.Device]) and [code]key[/code] (label for a key).
## Unknown or unbound actions give a key with the action's name.
static func binding(action: StringName) -> Dictionary:
	if not InputMap.has_action(action):
		return {"device": KeyCap.Device.KEY, "key": String(action)}
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			var button: InputEventMouseButton = event
			if button.button_index == MOUSE_BUTTON_LEFT:
				return {"device": KeyCap.Device.MOUSE_LEFT, "key": ""}
			if button.button_index == MOUSE_BUTTON_RIGHT:
				return {"device": KeyCap.Device.MOUSE_RIGHT, "key": ""}
		if event is InputEventKey:
			return {"device": KeyCap.Device.KEY, "key": key_label(event as InputEventKey)}
	return {"device": KeyCap.Device.KEY, "key": String(action)}


## Short label of [param key] on the current keyboard layout ("F", "Tab", "Esc").
static func key_label(key: InputEventKey) -> String:
	var code: Key = key.keycode
	if code == KEY_NONE and key.physical_keycode != KEY_NONE:
		code = DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
	match code:
		KEY_ESCAPE:
			return "Esc"
		KEY_SPACE:
			return "Space"
		KEY_SHIFT:
			return "Shift"
	return OS.get_keycode_string(code)


## A hint for [param action] with [param text_key]; see [KeyHints].
static func hint(
	id: StringName,
	action: StringName,
	text_key: String,
	role: UiStyle.Role = UiStyle.Role.NEUTRAL,
	hold: bool = false
) -> Dictionary:
	var bound: Dictionary = binding(action)
	return {
		"id": id,
		"device": bound["device"],
		"key": bound["key"],
		"text_key": text_key,
		"role": role,
		"hold": hold,
	}
