class_name TickBox
extends Control
## A printed form box that gets ticked by hand: a thin square, and when [member ticked] a
## pen check mark in stamp red drawn in with a short stroke animation. Used for objectives
## on the badge and the work order, and for choices on the settings form.

## Whether the box is ticked.
@export var ticked: bool = false:
	set(value):
		if ticked == value:
			return
		ticked = value
		_draw_t = 0.0 if value else 1.0
		set_process(value and is_inside_tree())
		queue_redraw()
## Colour of the printed square.
@export var line_color: Color = UiStyle.PRINT
## Colour of the tick.
@export var tick_color: Color = UiStyle.STAMP_RED
## Side of the square.
@export var box_size: float = 16.0:
	set(value):
		box_size = value
		update_minimum_size()

var _draw_t: float = 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	set_process(_draw_t < 1.0)


func _get_minimum_size() -> Vector2:
	return Vector2(box_size + 6.0, box_size + 4.0)


func _process(delta: float) -> void:
	_draw_t = minf(_draw_t + delta / UiStyle.MOTION_BASE, 1.0)
	if _draw_t >= 1.0:
		set_process(false)
	queue_redraw()


## Ticks or clears the box at once, without the stroke animation.
func set_ticked_now(value: bool) -> void:
	ticked = value
	_draw_t = 1.0
	set_process(false)
	queue_redraw()


func _draw() -> void:
	var top_left: Vector2 = Vector2(1.0, (size.y - box_size) * 0.5)
	draw_rect(Rect2(top_left, Vector2(box_size, box_size)), line_color, false, 1.25, true)
	if not ticked:
		return
	var unit: float = box_size / 16.0
	var points: PackedVector2Array = [
		top_left + Vector2(3.0, 8.5) * unit,
		top_left + Vector2(7.0, 13.0) * unit,
		top_left + Vector2(19.0, -2.0) * unit,
	]
	var first: float = 0.35
	var t: float = ease(_draw_t, 0.5)
	if t <= first:
		var part: float = t / first
		draw_line(points[0], points[0].lerp(points[1], part), tick_color, 2.6 * unit, true)
		return
	var rest: float = (t - first) / (1.0 - first)
	draw_polyline(
		PackedVector2Array([points[0], points[1], points[1].lerp(points[2], rest)]),
		tick_color,
		2.6 * unit,
		true
	)
