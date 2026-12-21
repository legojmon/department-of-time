class_name FormField
extends HBoxContainer
## A labelled line of a paper form: the field name on the left and its control on the
## right. While the control has focus the line is washed and marked in red in the margin,
## the same way a [FormRow] shows focus.

## Width kept for the field name.
const NAME_WIDTH: float = 160.0
## Height of the line.
const HEIGHT: float = 46.0

## 0..1 while the focus wash fades in or out.
var highlight: float = 0.0:
	set(value):
		highlight = value
		queue_redraw()

var _name: Label
var _control: Control
var _fade: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, HEIGHT)
	add_theme_constant_override(&"separation", 18)
	_name = UiBuild.label("", &"PrintLabel")
	_name.custom_minimum_size = Vector2(NAME_WIDTH, 0.0)
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_name)


func _draw() -> void:
	if highlight <= 0.0:
		return
	draw_rect(Rect2(-12.0, 0.0, size.x + 24.0, size.y), Color(UiStyle.PRINT, 0.05 * highlight))
	draw_rect(Rect2(-22.0, 8.0, 4.0, size.y - 16.0), Color(UiStyle.STAMP_RED, highlight))


## Names the line [param name_key] and puts [param field_control] in it.
func setup(name_key: String, field_control: Control) -> void:
	_name.text = name_key
	if _control != null:
		remove_child(_control)
	_control = field_control
	_control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_control)
	_control.focus_entered.connect(_fade_highlight.bind(1.0))
	_control.focus_exited.connect(_fade_highlight.bind(0.0))


## The control of the line.
func control() -> Control:
	return _control


func _fade_highlight(target: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, ^"highlight", target, UiStyle.MOTION_FAST)
