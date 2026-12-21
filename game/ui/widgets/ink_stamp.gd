class_name InkStamp
extends Control
## A rubber stamp impression: a ring or a box with a word inside, printed in uneven ink
## ([code]ui/shaders/ink.gdshader[/code]). Used for approvals on the title form, "완료" on
## the badge, "말소" on a struck-off target and the stage-clear mark.
##
## [method strike] stamps it with the motion of doc 20 §6: it comes down, lands hard and
## stays. [method lift] takes it away.

## Emitted when a strike has landed.
signal landed

enum Shape { RING, DOUBLE_RING, BOX, DOUBLE_BOX }

const INK_SHADER: String = "res://ui/shaders/ink.gdshader"

## Translation key (or literal text) printed in the middle.
@export var text: String = "":
	set(value):
		text = value
		queue_redraw()
## Smaller line printed under the main text; empty for none.
@export var sub_text: String = "":
	set(value):
		sub_text = value
		queue_redraw()
@export var shape: Shape = Shape.DOUBLE_RING:
	set(value):
		shape = value
		queue_redraw()
@export var ink_color: Color = UiStyle.STAMP_RED:
	set(value):
		ink_color = value
		queue_redraw()
@export var face: UiStyle.Face = UiStyle.Face.OFFICIAL_BOLD:
	set(value):
		face = value
		_font = UiStyle.font(face)
		queue_redraw()
@export var font_size: int = UiStyle.SIZE_LEAD:
	set(value):
		font_size = value
		queue_redraw()
@export var stamp_size: Vector2 = Vector2(72.0, 72.0):
	set(value):
		stamp_size = value
		update_minimum_size()
		queue_redraw()
## Resting angle of the impression in degrees.
@export var tilt_degrees: float = -6.0
## Varies the ink pattern between stamps.
@export var ink_seed: float = 0.0

var _font: Font
var _small_font: Font
var _material: ShaderMaterial


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_font = UiStyle.font(face)
	_small_font = UiStyle.font(UiStyle.Face.TRACKED)
	_material = ShaderMaterial.new()
	_material.shader = load(INK_SHADER) as Shader
	_material.set_shader_parameter(&"seed", ink_seed)
	material = _material
	pivot_offset = stamp_size * 0.5
	rotation = deg_to_rad(tilt_degrees)
	resized.connect(_on_resized)


func _get_minimum_size() -> Vector2:
	return stamp_size


## Stamps the impression with the strike motion; [signal landed] follows.
func strike() -> void:
	pivot_offset = size * 0.5
	var tween: Tween = UiMotion.strike(self, deg_to_rad(tilt_degrees))
	tween.chain().tween_callback(landed.emit)


## Shows the impression at rest without motion.
func show_now() -> void:
	visible = true
	scale = Vector2.ONE
	rotation = deg_to_rad(tilt_degrees)
	modulate.a = 1.0


## Removes the impression with a short fade.
func lift() -> void:
	if not visible:
		return
	var tween: Tween = UiMotion.fade(self, 0.0, UiStyle.MOTION_FAST)
	tween.tween_callback(hide)


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	var center: Vector2 = rect.get_center()
	var stroke: float = maxf(2.0, size.y * 0.04)
	match shape:
		Shape.RING, Shape.DOUBLE_RING:
			var radius: float = minf(size.x, size.y) * 0.5 - stroke
			draw_arc(center, radius, 0.0, TAU, 64, ink_color, stroke, true)
			if shape == Shape.DOUBLE_RING:
				draw_arc(center, radius - stroke * 2.2, 0.0, TAU, 64, ink_color, stroke * 0.5, true)
		Shape.BOX, Shape.DOUBLE_BOX:
			var inset: Rect2 = rect.grow(-stroke * 0.5)
			draw_rect(inset, ink_color, false, stroke, true)
			if shape == Shape.DOUBLE_BOX:
				draw_rect(inset.grow(-stroke * 2.0), ink_color, false, stroke * 0.5, true)
	_draw_words(center)


func _draw_words(center: Vector2) -> void:
	var main: String = tr(text)
	if main.is_empty():
		return
	var main_size: Vector2 = _font.get_string_size(main, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent: float = _font.get_ascent(font_size)
	var descent: float = _font.get_descent(font_size)
	var block: float = ascent + descent
	var sub: String = tr(sub_text)
	var sub_px: int = UiStyle.SIZE_CAPTION
	if not sub.is_empty():
		block += _small_font.get_height(sub_px) + 1.0
	var top: float = center.y - block * 0.5
	draw_string(
		_font,
		Vector2(center.x - main_size.x * 0.5, top + ascent),
		main,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		ink_color
	)
	if sub.is_empty():
		return
	var sub_width: float = _small_font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px).x
	draw_string(
		_small_font,
		Vector2(
			center.x - sub_width * 0.5, top + ascent + descent + _small_font.get_ascent(sub_px)
		),
		sub,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		sub_px,
		ink_color
	)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _on_resized() -> void:
	pivot_offset = size * 0.5
	queue_redraw()
