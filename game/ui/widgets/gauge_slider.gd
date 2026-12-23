class_name GaugeSlider
extends Range
## A setting drawn as a printed gauge on a form: a ruled track with ticks, the filled part
## in ink, a pointer, and the reading to the right in the gauge face. It takes focus and
## steps with left and right; the mouse sets it by pressing or dragging on the track.

## How the reading is printed.
enum Readout { PERCENT, DECIMAL }

## Width kept for the reading on the right.
const READOUT_WIDTH: float = 76.0
## Height of the control.
const HEIGHT: float = 34.0
## Number of tick intervals along the track.
const TICKS: int = 20

## How the value is printed.
@export var readout: Readout = Readout.PERCENT:
	set(value):
		readout = value
		queue_redraw()

## 0..1 while the focus colour fades in or out.
var highlight: float = 0.0:
	set(value):
		highlight = value
		queue_redraw()

var _dragging: bool = false
var _font: Font
var _fade: Tween


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_changed.connect(_on_value_changed)
	focus_entered.connect(_fade_highlight.bind(1.0))
	focus_exited.connect(_fade_highlight.bind(0.0))
	mouse_entered.connect(_on_mouse_entered)


func _ready() -> void:
	_font = UiStyle.font(UiStyle.Face.GAUGE)
	get_viewport().size_changed.connect(queue_redraw)


func _get_minimum_size() -> Vector2:
	return Vector2(220.0, HEIGHT)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_left", true):
		value -= _step_size()
		accept_event()
	elif event.is_action_pressed(&"ui_right", true):
		value += _step_size()
		accept_event()
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
			if button.pressed:
				grab_focus()
				_set_from_x(button.position.x)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var motion: InputEventMouseMotion = event
		_set_from_x(motion.position.x)
		accept_event()


func _draw() -> void:
	var left: float = 2.0
	var right: float = _track_right()
	var y: float = size.y * 0.5 + 2.0
	# Ink all through; red is kept for the seal of approval.
	var accent: Color = UiStyle.PRINT
	var hair: float = UiBuild.hairline(self)
	draw_line(Vector2(left, y), Vector2(right, y), UiStyle.PRINT_RULE, hair)
	for index: int in TICKS + 1:
		var x: float = lerpf(left, right, float(index) / float(TICKS))
		var tall: float = 7.0 if index % 5 == 0 else 3.5
		draw_line(Vector2(x, y), Vector2(x, y - tall), Color(UiStyle.PRINT, 0.4), hair)
	var x_value: float = lerpf(left, right, ratio)
	draw_line(Vector2(left, y), Vector2(x_value, y), accent, 3.0 + highlight)
	var pointer: PackedVector2Array = [
		Vector2(x_value, y - 4.0),
		Vector2(x_value - 6.0, y - 13.0),
		Vector2(x_value + 6.0, y - 13.0),
	]
	draw_colored_polygon(pointer, accent)
	draw_line(Vector2(x_value, y - 4.0), Vector2(x_value, y + 6.0), accent, 2.0)
	var text: String = reading()
	var font_size: int = UiStyle.SIZE_BODY
	var text_width: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	# On the line of the words beside it, not of the scale.
	var baseline: float = size.y * 0.5 + _font.get_ascent(font_size) * 0.35
	draw_string(
		_font,
		Vector2(size.x - text_width, baseline),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		accent
	)


## The value as printed on the right.
func reading() -> String:
	if readout == Readout.DECIMAL:
		return "%.2f" % value
	return "%d%%" % roundi(value * 100.0)


func _track_right() -> float:
	return maxf(size.x - READOUT_WIDTH - 14.0, 10.0)


func _step_size() -> float:
	return step if step > 0.0 else (max_value - min_value) / float(TICKS)


func _set_from_x(x: float) -> void:
	var right: float = _track_right()
	ratio = clampf((x - 2.0) / maxf(right - 2.0, 1.0), 0.0, 1.0)


func _on_value_changed(_new_value: float) -> void:
	queue_redraw()


func _fade_highlight(target: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, ^"highlight", target, UiStyle.MOTION_FAST)


func _on_mouse_entered() -> void:
	if not has_focus():
		grab_focus()
