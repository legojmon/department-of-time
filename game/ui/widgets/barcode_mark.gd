class_name BarcodeMark
extends Control
## A barcode printed on a form: the bureau files everything, people included, under a code.
## Bars come from [BarcodePattern], so the mark shares its rhythm with the level strips of
## the HUD and the T-01 (C21). An optional caption under the bars is set in the gauge face.

## Picks the bar pattern; forms use their document number.
@export var code_seed: int = 1:
	set(value):
		code_seed = value
		queue_redraw()
## Text under the bars (already translated; usually digits). Empty for none.
@export var caption: String = "":
	set(value):
		caption = value
		update_minimum_size()
		queue_redraw()
## Size of the bars alone.
@export var bars_size: Vector2 = Vector2(132.0, 20.0):
	set(value):
		bars_size = value
		update_minimum_size()
		queue_redraw()
## Ink the mark is printed in.
@export var ink_color: Color = Color(UiStyle.PRINT, 0.82):
	set(value):
		ink_color = value
		queue_redraw()

var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_font = UiStyle.font(UiStyle.Face.GAUGE)


func _get_minimum_size() -> Vector2:
	var height: float = bars_size.y
	if not caption.is_empty():
		height += float(UiStyle.SIZE_CAPTION) + 3.0
	return Vector2(bars_size.x, height)


func _draw() -> void:
	# Right-aligned, so a mark in a header column ends flush with the text under it.
	var left: float = size.x - bars_size.x
	var bars: PackedFloat32Array = BarcodePattern.layout(bars_size.x, code_seed)
	for index: int in range(0, bars.size(), 2):
		draw_rect(Rect2(left + bars[index], 0.0, bars[index + 1], bars_size.y), ink_color)
	if caption.is_empty() or _font == null:
		return
	var size_px: int = UiStyle.SIZE_CAPTION
	var width: float = _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string(
		_font,
		Vector2(size.x - width, bars_size.y + 2.0 + _font.get_ascent(size_px)),
		caption,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		size_px,
		Color(ink_color, ink_color.a * 0.8)
	)
