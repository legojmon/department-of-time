class_name BureauSeal
extends Control
## The bureau's official seal (인장), drawn procedurally: a double ring with the bureau's
## name around the top, its English name around the bottom, a port fitting in the middle
## whose halves point back and forward, and twelve dial ticks. Printed in stamp ink.

## Main inscription along the upper arc (translation key or text).
@export var upper_text: String = "menu.seal.upper"
## Inscription along the lower arc.
@export var lower_text: String = "menu.seal.lower"
@export var ink_color: Color = UiStyle.STAMP_RED:
	set(value):
		ink_color = value
		queue_redraw()
@export var seal_size: float = 160.0:
	set(value):
		seal_size = value
		update_minimum_size()
		queue_redraw()
@export var ink_seed: float = 3.0

var _upper_font: Font
var _lower_font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_upper_font = UiStyle.font(UiStyle.Face.OFFICIAL_BOLD)
	_lower_font = UiStyle.font(UiStyle.Face.TRACKED)
	var ink: ShaderMaterial = ShaderMaterial.new()
	ink.shader = load(InkStamp.INK_SHADER) as Shader
	ink.set_shader_parameter(&"seed", ink_seed)
	ink.set_shader_parameter(&"erosion", 0.24)
	ink.set_shader_parameter(&"pattern_scale", 0.06)
	material = ink


func _get_minimum_size() -> Vector2:
	return Vector2(seal_size, seal_size)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - 2.0
	var unit: float = radius / 80.0
	draw_arc(center, radius, 0.0, TAU, 96, ink_color, 3.2 * unit, true)
	draw_arc(center, radius - 7.0 * unit, 0.0, TAU, 96, ink_color, 1.2 * unit, true)
	var inner: float = radius - 34.0 * unit
	draw_arc(center, inner, 0.0, TAU, 96, ink_color, 1.6 * unit, true)
	_draw_arc_text(
		tr(upper_text), _upper_font, roundi(17.0 * unit), center, radius - 22.0 * unit, true
	)
	_draw_arc_text(
		tr(lower_text), _lower_font, roundi(9.5 * unit), center, radius - 22.0 * unit, false
	)
	for side: float in [-1.0, 1.0]:
		var dot: Vector2 = center + Vector2(side * (radius - 22.0 * unit), 0.0)
		draw_circle(dot, 2.2 * unit, ink_color)
	_draw_emblem(center, inner, unit)


## The port fitting: a bolted ring split by a horizontal bar, the left half pointing back
## (past) and the right half forward (future), with twelve dial ticks around it.
func _draw_emblem(center: Vector2, inner: float, unit: float) -> void:
	for index: int in 12:
		var angle: float = TAU * float(index) / 12.0
		var direction: Vector2 = Vector2(cos(angle), sin(angle))
		var length: float = (5.0 if index % 3 == 0 else 2.5) * unit
		draw_line(
			center + direction * (inner - 3.0 * unit),
			center + direction * (inner - 3.0 * unit - length),
			ink_color,
			1.4 * unit,
			true
		)
	var ring: float = inner - 16.0 * unit
	draw_arc(center, ring, 0.0, TAU, 64, ink_color, 2.4 * unit, true)
	for index: int in 4:
		var angle: float = TAU * (float(index) + 0.5) / 4.0
		draw_circle(center + Vector2(cos(angle), sin(angle)) * ring, 2.6 * unit, ink_color)
	draw_line(
		center + Vector2(-ring * 0.62, 0.0),
		center + Vector2(ring * 0.62, 0.0),
		ink_color,
		1.6 * unit,
		true
	)
	var arm: float = ring * 0.42
	for side: float in [-1.0, 1.0]:
		var tip: Vector2 = center + Vector2(side * arm, -ring * 0.36)
		draw_colored_polygon(
			PackedVector2Array(
				[
					tip + Vector2(side * 6.0 * unit, 0.0),
					tip + Vector2(-side * 3.0 * unit, -5.5 * unit),
					tip + Vector2(-side * 3.0 * unit, 5.5 * unit)
				]
			),
			ink_color
		)
	draw_circle(center, 3.2 * unit, ink_color)


## Draws [param words] along a circle of [param radius] around [param center], centred on
## the top ([param upper] true, reading clockwise) or the bottom (reading left to right with
## the letters upright).
func _draw_arc_text(
	words: String, font: Font, font_size: int, center: Vector2, radius: float, upper: bool
) -> void:
	if words.is_empty():
		return
	var widths: PackedFloat32Array = []
	var total: float = 0.0
	for index: int in words.length():
		var width: float = font.get_char_size(words.unicode_at(index), font_size).x
		widths.append(width)
		total += width
	var sweep: float = total / radius
	var angle: float = (-PI * 0.5 - sweep * 0.5) if upper else (PI * 0.5 + sweep * 0.5)
	var ascent: float = font.get_ascent(font_size)
	for index: int in words.length():
		var step: float = widths[index] / radius
		var mid: float = angle + (step * 0.5 if upper else -step * 0.5)
		var place: Vector2 = center + Vector2(cos(mid), sin(mid)) * radius
		var glyph_angle: float = mid + PI * 0.5 if upper else mid - PI * 0.5
		draw_set_transform(place, glyph_angle, Vector2.ONE)
		var baseline_shift: float = ascent * 0.5 if upper else ascent * 0.35
		draw_char(
			font, Vector2(-widths[index] * 0.5, baseline_shift), words[index], font_size, ink_color
		)
		angle += step if upper else -step
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
