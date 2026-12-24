class_name GaugeSlider
extends Range
## A setting drawn as a bar code: lit up to its value, with the reading to the right. It takes
## focus and steps with left and right; the mouse sets it by pressing or dragging on the track.

## How the reading is printed.
enum Readout { PERCENT, DECIMAL }

## Width kept for the reading on the right.
const READOUT_WIDTH: float = 76.0
## Height of the control.
const HEIGHT: float = 48.0
## Number of tick intervals along the track.
const TICKS: int = 20

## How the value is printed.
@export var readout: Readout = Readout.PERCENT:
	set(value):
		readout = value
		queue_redraw()

## 0..1 as the line under it lights up; set by its [FormField].
var highlight: float = 0.0:
	set(value):
		highlight = value
		queue_redraw()

var _dragging: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_changed.connect(_on_value_changed)
	mouse_entered.connect(_on_mouse_entered)


func _ready() -> void:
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
	var ink: Color = ScreenInk.LIGHT.lerp(ScreenInk.CUT, smoothstep(0.1, 0.5, highlight))
	var strip: Rect2 = Rect2(0.0, size.y * 0.5 - 9.0, _track_right(), 18.0)
	ScreenInk.bars(self, strip, ratio, 47, ink, 0.24)
	var here: float = strip.size.x * ratio
	draw_rect(Rect2(here - 2.0, strip.position.y - 6.0, 4.0, 30.0), ink)
	ScreenInk.line(
		self,
		ScreenInk.figures,
		Vector2(size.x, size.y * 0.5 + 8.0),
		reading(),
		22,
		ink,
		HORIZONTAL_ALIGNMENT_RIGHT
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
	ratio = clampf(x / maxf(right, 1.0), 0.0, 1.0)


func _on_value_changed(_new_value: float) -> void:
	queue_redraw()


func _on_mouse_entered() -> void:
	if not has_focus():
		grab_focus()
