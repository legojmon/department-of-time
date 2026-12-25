class_name FormField
extends Control
## A setting on the tube: its name on the left, its control on the right. While the control
## has the focus the whole line is a lit block, like a [MenuLine].

## Where the control starts.
const CONTROL_LEFT: float = 440.0
## Height of the line.
const HEIGHT: float = 48.0
const PAD: float = 18.0

## 0..1 while the block opens or closes.
var highlight: float = 0.0:
	set(value):
		highlight = value
		queue_redraw()
		if _control != null:
			_control.set(&"highlight", value)

var _name_key: String = ""
var _control: Control
var _fade: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(0.0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resized.connect(_lay_out)
	mouse_entered.connect(_on_mouse_entered)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	if highlight > 0.0:
		ScreenInk.slab(self, Rect2(0.0, 1.0, size.x * highlight, size.y - 2.0), 12, ScreenInk.LIGHT)
	var ink: Color = ScreenInk.LIGHT.lerp(ScreenInk.CUT, smoothstep(0.1, 0.5, highlight))
	ScreenInk.line(self, ScreenInk.bold, Vector2(PAD, 32.0), tr(_name_key), 23, ink)


## Names the line [param name_key] and puts [param field_control] in it.
func setup(name_key: String, field_control: Control) -> void:
	_name_key = name_key
	if _control != null:
		remove_child(_control)
	_control = field_control
	_control.accessibility_name = name_key
	add_child(_control)
	_control.focus_entered.connect(_open.bind(1.0))
	_control.focus_exited.connect(_open.bind(0.0))
	_lay_out()


## The control of the line.
func control() -> Control:
	return _control


func _lay_out() -> void:
	if _control == null:
		return
	_control.position = Vector2(CONTROL_LEFT, 0.0)
	_control.size = Vector2(maxf(size.x - CONTROL_LEFT - PAD, 0.0), HEIGHT)


func _open(goal: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, ^"highlight", goal, UiStyle.MOTION_FAST)


func _on_mouse_entered() -> void:
	if _control != null and not _control.has_focus():
		_control.grab_focus()
