class_name KeyCap
extends Control
## A key or mouse button as it appears in key hints: a small engraved keycap with the key's
## label in the gauge face, or a mouse outline with the pressed button filled. A "hold" key
## gets a bar under it.

enum Device { KEY, MOUSE_LEFT, MOUSE_RIGHT }

const _HEIGHT: float = 24.0
const _FONT_SIZE: int = UiStyle.SIZE_CAPTION

## What to draw.
@export var device: Device = Device.KEY:
	set(value):
		device = value
		update_minimum_size()
		queue_redraw()
## Label on the keycap ("F", "Tab", "Esc").
@export var label: String = "":
	set(value):
		label = value
		update_minimum_size()
		queue_redraw()
## Draws a bar under the key: the action needs the key held.
@export var hold: bool = false:
	set(value):
		hold = value
		queue_redraw()
## Colour of the outline and the label.
@export var tint: Color = Color(UiStyle.PAPER, 0.92):
	set(value):
		tint = value
		queue_redraw()
## Colour inside the keycap (dark glass by default; nearly clear on paper).
@export var fill: Color = Color(UiStyle.INK, 0.55):
	set(value):
		fill = value
		queue_redraw()
## Draws the key held down: filled with [member tint], the label in ink.
@export var pressed: bool = false:
	set(value):
		if pressed != value:
			pressed = value
			queue_redraw()

var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_font = UiStyle.font(UiStyle.Face.GAUGE)
	update_minimum_size()


func _get_minimum_size() -> Vector2:
	if device != Device.KEY:
		return Vector2(18.0, _HEIGHT)
	var text_width: float = 0.0
	if _font != null:
		text_width = _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _FONT_SIZE).x
	return Vector2(maxf(_HEIGHT, text_width + 14.0), _HEIGHT)


func _draw() -> void:
	if device == Device.KEY:
		_draw_key()
	else:
		_draw_mouse()


func _draw_key() -> void:
	var rect: Rect2 = Rect2(Vector2(0.5, 0.5), Vector2(size.x - 1.0, _HEIGHT - 3.0))
	var face: StyleBoxFlat = StyleBoxFlat.new()
	face.bg_color = tint if pressed else fill
	face.border_color = tint
	face.set_border_width_all(1)
	face.border_width_bottom = 2
	face.set_corner_radius_all(3)
	face.anti_aliasing = true
	draw_style_box(face, rect)
	var text_size: Vector2 = _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _FONT_SIZE)
	var baseline: float = rect.get_center().y + _font.get_ascent(_FONT_SIZE) * 0.38
	draw_string(
		_font,
		Vector2(rect.get_center().x - text_size.x * 0.5, baseline),
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		_FONT_SIZE,
		UiStyle.INK if pressed else tint
	)
	if hold:
		draw_line(
			Vector2(rect.position.x + 4.0, _HEIGHT - 0.5),
			Vector2(rect.end.x - 4.0, _HEIGHT - 0.5),
			Color(tint, 0.7),
			1.0
		)


func _draw_mouse() -> void:
	var body: Rect2 = Rect2(Vector2(3.0, 2.0), Vector2(12.0, 19.0))
	var shell: StyleBoxFlat = StyleBoxFlat.new()
	shell.bg_color = fill
	shell.border_color = tint
	shell.set_border_width_all(1)
	shell.set_corner_radius_all(6)
	shell.anti_aliasing = true
	draw_style_box(shell, body)
	var split_y: float = body.position.y + 8.0
	var mid_x: float = body.get_center().x
	var left_button: bool = device == Device.MOUSE_LEFT
	var button: Rect2 = Rect2(
		Vector2(body.position.x + 1.5 if left_button else mid_x + 0.5, body.position.y + 1.5),
		Vector2(mid_x - body.position.x - 2.0, split_y - body.position.y - 2.0)
	)
	var button_fill: StyleBoxFlat = StyleBoxFlat.new()
	button_fill.bg_color = tint
	if left_button:
		button_fill.corner_radius_top_left = 5
	else:
		button_fill.corner_radius_top_right = 5
	button_fill.anti_aliasing = true
	draw_style_box(button_fill, button)
	draw_line(Vector2(mid_x, body.position.y + 1.0), Vector2(mid_x, split_y), tint, 1.0)
	draw_line(
		Vector2(body.position.x + 1.0, split_y), Vector2(body.end.x - 1.0, split_y), tint, 1.0
	)
