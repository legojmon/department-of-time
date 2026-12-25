class_name MenuLine
extends Control
## One line of a menu: a word on the tube. With the focus on it the line lights up as a solid
## block with the word cut out and says at its right what it does. Choosing it makes the block
## blink before the choice is carried out.
## [br][br]
## Enter, Space or a click chooses it; the mouse focuses it on hover. A disabled line is faint
## and cannot be chosen.

## Emitted when the line is chosen, as the block starts to blink.
signal chosen

## Seconds the block blinks after a choice.
const BLINK_S: float = 0.24
const PAD: float = 20.0

## Translation key of the word.
@export var text_key: String = "":
	set(value):
		text_key = value
		accessibility_name = value
		queue_redraw()
## What it does: a translation key or text that is already translated.
@export var note: String = "":
	set(value):
		note = value
		queue_redraw()
## Height of the word.
@export var type_size: int = 34:
	set(value):
		type_size = value
		update_minimum_size()
		queue_redraw()
## Whether the line can be chosen.
@export var disabled: bool = false:
	set(value):
		disabled = value
		focus_mode = Control.FOCUS_NONE if value else Control.FOCUS_ALL
		queue_redraw()

## 0..1 while the block opens or closes.
var highlight: float = 0.0:
	set(value):
		highlight = value
		queue_redraw()

var _locked: bool = false
var _chosen: bool = false
var _blink: float = 0.0
var _fade: Tween


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_entered.connect(_open.bind(1.0))
	focus_exited.connect(_open.bind(0.0))
	mouse_entered.connect(_on_mouse_entered)


func _get_minimum_size() -> Vector2:
	return Vector2(160.0, roundf(type_size * 1.76))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _process(delta: float) -> void:
	if _blink > 0.0:
		_blink = maxf(_blink - delta, 0.0)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	var pressed: bool = event.is_action_pressed(&"ui_accept", false, true)
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		pressed = button.pressed and button.button_index == MOUSE_BUTTON_LEFT
	if pressed:
		accept_event()
		grab_focus()
		choose()


func _draw() -> void:
	var base: float = roundf(size.y * 0.5 + type_size * 0.36)
	var at: Vector2 = Vector2(PAD, base)
	var word: String = tr(text_key)
	if disabled:
		ScreenInk.line(self, ScreenInk.bold, at, word, type_size, Color(ScreenInk.LIGHT, 0.3))
		return
	var lit: bool = _blink <= 0.0 or fmod(_blink, 0.12) < 0.06
	var ink: Color = ScreenInk.LIGHT
	if highlight > 0.0 and lit:
		ScreenInk.slab(self, Rect2(0.0, 0.0, size.x * highlight, size.y), 14, ScreenInk.LIGHT)
		ink = ScreenInk.LIGHT.lerp(ScreenInk.CUT, smoothstep(0.1, 0.5, highlight))
	ScreenInk.line(self, ScreenInk.bold, at, word, type_size, ink)
	if note != "" and highlight > 0.5 and lit:
		ScreenInk.line(
			self,
			ScreenInk.plain,
			Vector2(size.x - PAD, base - type_size * 0.08),
			tr(note),
			20,
			Color(ScreenInk.CUT, highlight),
			HORIZONTAL_ALIGNMENT_RIGHT
		)


## Chooses the line. Does nothing while it is disabled or locked.
func choose() -> void:
	if disabled or _locked:
		return
	_chosen = true
	_blink = BLINK_S
	chosen.emit()


## Makes the line ready to be chosen again.
func reset() -> void:
	_chosen = false
	_blink = 0.0
	queue_redraw()


## While [param locked] the line ignores [method choose] (a menu locks its lines while a
## choice is carried out).
func set_locked(locked: bool) -> void:
	_locked = locked


## True from the moment the line is chosen until [method reset].
func is_chosen() -> bool:
	return _chosen


func _open(goal: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, ^"highlight", goal, UiStyle.MOTION_FAST)


func _on_mouse_entered() -> void:
	if not disabled and not has_focus():
		grab_focus()
