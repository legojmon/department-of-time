class_name TickChoice
extends Control
## A one-of-several choice: the words side by side, the chosen one in a solid block. It takes
## focus; left and right move the choice, a click picks a word.

## Emitted when the user picks the option at [param index].
signal selected(index: int)

const APART: float = 10.0
const PAD: float = 14.0
const TYPE_SIZE: int = 21

## 0..1 as the line under it lights up; set by its [FormField].
var highlight: float = 0.0:
	set(value):
		highlight = value
		queue_redraw()

var _keys: Array[String] = []
var _index: int = -1


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)


func _get_minimum_size() -> Vector2:
	return Vector2(200.0, 40.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_left", true):
		pick(maxi(_index - 1, 0))
		accept_event()
	elif event.is_action_pressed(&"ui_right", true):
		pick(mini(_index + 1, _keys.size() - 1))
		accept_event()
	elif event.is_action_pressed(&"ui_accept", false, true) and not _keys.is_empty():
		pick((_index + 1) % _keys.size())
		accept_event()
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		var hit: int = _option_at(button.position.x)
		if hit >= 0:
			pick(hit)
		accept_event()


func _draw() -> void:
	var ink: Color = ScreenInk.LIGHT.lerp(ScreenInk.CUT, smoothstep(0.1, 0.5, highlight))
	var paper: Color = ScreenInk.CUT.lerp(ScreenInk.LIGHT, smoothstep(0.1, 0.5, highlight))
	for option: int in _keys.size():
		var box: Rect2 = _option_rect(option)
		var here: bool = option == _index
		if here:
			ScreenInk.slab(self, box, 9, ink)
		ScreenInk.line(
			self,
			ScreenInk.bold,
			Vector2(box.get_center().x, size.y * 0.5 + 8.0),
			tr(_keys[option]),
			TYPE_SIZE,
			paper if here else Color(ink, 0.6),
			HORIZONTAL_ALIGNMENT_CENTER
		)


## Replaces the options with [param keys] (translation keys).
func set_options(keys: Array[String]) -> void:
	_keys = keys.duplicate()
	_index = -1
	queue_redraw()


## Chooses the option at [param index] without emitting [signal selected].
func select(index: int) -> void:
	_index = clampi(index, -1, _keys.size() - 1)
	queue_redraw()


## Index of the chosen option, -1 for none.
func selected_index() -> int:
	return _index


## Picks the option at [param index] as the player does, emitting [signal selected] when the
## choice changes.
func pick(index: int) -> void:
	if index == _index or index < 0 or index >= _keys.size():
		return
	_index = index
	queue_redraw()
	selected.emit(index)


func _option_rect(option: int) -> Rect2:
	var x: float = 0.0
	for index: int in option:
		x += _option_width(index) + APART
	return Rect2(x, size.y * 0.5 - 17.0, _option_width(option), 34.0)


func _option_width(option: int) -> float:
	return ScreenInk.width(ScreenInk.bold, tr(_keys[option]), TYPE_SIZE) + PAD * 2.0


func _option_at(x: float) -> int:
	for option: int in _keys.size():
		var box: Rect2 = _option_rect(option)
		if x >= box.position.x - APART * 0.5 and x < box.end.x + APART * 0.5:
			return option
	return -1


func _on_mouse_entered() -> void:
	if not has_focus():
		grab_focus()
