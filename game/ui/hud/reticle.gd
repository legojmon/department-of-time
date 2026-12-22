class_name Reticle
extends Control
## The aim mark at the centre of the screen. Over nothing it is a small open cross; over a
## registered object it closes into a ring shaped like a port fitting (four bolts); over a
## plain interactable it becomes corner brackets. An object that is a selected target tints
## the ring with its side's colour and shows the side's glyph beside it. A beam shot sends
## one ring outwards. All changes ease over about 180 ms.

enum Mode { CROSS, PORT, INTERACT }

## Radius of the port ring.
const RING_RADIUS: float = 17.0
## Gap between the centre and the cross arms.
const CROSS_GAP: float = 5.0
## Length of the cross arms.
const CROSS_ARM: float = 7.0

var _mode: Mode = Mode.CROSS
var _morph: float = 0.0
var _morph_target: float = 0.0
var _role: UiStyle.Role = UiStyle.Role.NEUTRAL
var _struck: bool = false
var _pulse_t: float = -1.0
var _pulse_role: UiStyle.Role = UiStyle.Role.NEUTRAL
var _verb: String = ""
var _verb_key: String = "E"
var _font: Font
var _key_font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(160.0, 96.0)


func _ready() -> void:
	_font = UiStyle.font(UiStyle.Face.BODY_SEMIBOLD)
	_key_font = UiStyle.font(UiStyle.Face.GAUGE)


func _process(delta: float) -> void:
	_morph = UiMotion.approach(_morph, _morph_target, delta, 22.0)
	if _pulse_t >= 0.0:
		_pulse_t += delta
		if _pulse_t > UiStyle.MOTION_SLOW * 1.6:
			_pulse_t = -1.0
	if absf(_morph - _morph_target) < 0.002 and _pulse_t < 0.0:
		_morph = _morph_target
		set_process(false)
	queue_redraw()


## Shows the reticle for [param mode]: [constant Mode.PORT] over a registered object,
## [constant Mode.INTERACT] over an interactable, [constant Mode.CROSS] over nothing. A
## non-empty [param verb] (already translated) is shown under the mark with the keycap
## [param key_label].
func set_mode(mode: Mode, verb: String = "", key_label: String = "E") -> void:
	_mode = mode
	_verb = verb
	_verb_key = key_label
	_morph_target = 0.0 if mode == Mode.CROSS else 1.0
	set_process(true)


## Tints the ring for a selected target ([enum UiStyle.Role]).
func set_role(role: UiStyle.Role) -> void:
	_role = role
	queue_redraw()


## Shows the aimed object as struck off: the ring greys and is crossed out.
func set_struck(struck: bool) -> void:
	_struck = struck
	queue_redraw()


## Sends one ring outwards in the colour of the side a beam marked.
func pulse(role: UiStyle.Role) -> void:
	_pulse_role = role
	_pulse_t = 0.0
	set_process(true)


## Current mode.
func current_mode() -> Mode:
	return _mode


## Current role tint.
func current_role() -> UiStyle.Role:
	return _role


func _draw() -> void:
	var center: Vector2 = (size * 0.5).floor() + Vector2(0.5, 0.5)
	var color: Color = _main_color()
	var shadow: Color = Color(UiStyle.INK, 0.6)
	var morph: float = ease(_morph, 0.6)
	if _mode == Mode.INTERACT:
		_draw_brackets(center, morph, color, shadow)
	else:
		_draw_cross_to_ring(center, morph, color, shadow)
	_draw_pulse(center)
	if _mode == Mode.PORT and _role != UiStyle.Role.NEUTRAL and not _struck:
		_draw_role_glyph(center, morph)
	if not _verb.is_empty():
		_draw_verb(center, morph)


func _draw_cross_to_ring(center: Vector2, morph: float, color: Color, shadow: Color) -> void:
	var radius: float = lerpf(CROSS_GAP + CROSS_ARM, RING_RADIUS, morph)
	var arm_in: float = lerpf(CROSS_GAP, RING_RADIUS + 3.0, morph)
	var arm_out: float = lerpf(CROSS_GAP + CROSS_ARM, RING_RADIUS + 7.0, morph)
	for index: int in 4:
		var direction: Vector2 = Vector2.from_angle(PI * 0.5 * float(index))
		var from: Vector2 = center + direction * arm_in
		var to: Vector2 = center + direction * arm_out
		draw_line(from + Vector2(0.0, 1.0), to + Vector2(0.0, 1.0), shadow, 3.0, true)
		draw_line(from, to, color, 1.5, true)
	if morph > 0.02:
		var ring_color: Color = Color(color, color.a * morph)
		draw_arc(center, radius + 0.5, 0.0, TAU, 64, Color(shadow, shadow.a * morph), 3.5, true)
		draw_arc(center, radius, 0.0, TAU, 64, ring_color, 1.75, true)
		for index: int in 4:
			var bolt: Vector2 = center + Vector2.from_angle(PI * 0.25 + PI * 0.5 * float(index))
			bolt = center + (bolt - center) * radius
			draw_circle(bolt, 2.2 * morph, ring_color)
		if _struck:
			var slash: float = radius * 0.7
			draw_line(
				center + Vector2(-slash, slash),
				center + Vector2(slash, -slash),
				ring_color,
				1.5,
				true
			)
	draw_circle(center, 1.6, shadow)
	draw_circle(center, 1.1, color)


func _draw_brackets(center: Vector2, morph: float, color: Color, shadow: Color) -> void:
	var half: float = lerpf(CROSS_GAP + CROSS_ARM, 14.0, morph)
	var leg: float = 6.0
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip: Vector2 = center + corner * half
		var points: PackedVector2Array = [
			tip - Vector2(corner.x * leg, 0.0), tip, tip - Vector2(0.0, corner.y * leg)
		]
		var offset: PackedVector2Array = []
		for point: Vector2 in points:
			offset.append(point + Vector2(0.0, 1.0))
		draw_polyline(offset, shadow, 3.0, true)
		draw_polyline(points, color, 1.5, true)
	draw_circle(center, 1.6, shadow)
	draw_circle(center, 1.1, color)


func _draw_pulse(center: Vector2) -> void:
	if _pulse_t < 0.0:
		return
	var t: float = clampf(_pulse_t / (UiStyle.MOTION_SLOW * 1.6), 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - t, 3.0)
	var color: Color = UiStyle.role_color(_pulse_role, UiStyle.PAPER)
	color.a = (1.0 - t) * 0.9
	draw_arc(center, RING_RADIUS + 26.0 * eased, 0.0, TAU, 72, color, 2.0 * (1.0 - t) + 0.5, true)


func _draw_role_glyph(center: Vector2, morph: float) -> void:
	var color: Color = UiStyle.role_color(_role, UiStyle.PAPER)
	color.a *= morph
	var side: float = -1.0 if _role == UiStyle.Role.PAST else 1.0
	var tip: Vector2 = center + Vector2(side * (RING_RADIUS + 20.0), 0.0)
	var back: float = -side * 8.0
	var triangle: PackedVector2Array = [tip, tip + Vector2(back, -5.5), tip + Vector2(back, 5.5)]
	draw_colored_polygon(triangle, color)


func _draw_verb(center: Vector2, morph: float) -> void:
	var font_size: int = UiStyle.SIZE_SMALL
	var key_size: int = UiStyle.SIZE_CAPTION
	var key_width: float = (
		_key_font.get_string_size(_verb_key, HORIZONTAL_ALIGNMENT_LEFT, -1, key_size).x + 10.0
	)
	var verb_width: float = _font.get_string_size(_verb, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var total: float = key_width + 8.0 + verb_width
	var top: float = center.y + 26.0
	var left: float = center.x - total * 0.5
	var alpha: float = morph
	var box: Rect2 = Rect2(Vector2(left, top), Vector2(key_width, 20.0))
	draw_rect(box, Color(UiStyle.INK, 0.55 * alpha))
	draw_rect(box, Color(UiStyle.PAPER, 0.9 * alpha), false, 1.0)
	draw_string(
		_key_font,
		Vector2(left + 5.0, top + 14.5),
		_verb_key,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		key_size,
		Color(UiStyle.PAPER, alpha)
	)
	var baseline: float = top + 15.0
	var text_pos: Vector2 = Vector2(left + key_width + 8.0, baseline)
	draw_string_outline(
		_font,
		text_pos,
		_verb,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		4,
		Color(UiStyle.INK, 0.55 * alpha)
	)
	draw_string(
		_font,
		text_pos,
		_verb,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color(UiStyle.PAPER, alpha)
	)


func _main_color() -> Color:
	if _struck:
		return Color(UiStyle.ASH, 0.6)
	if _mode == Mode.PORT:
		if _role != UiStyle.Role.NEUTRAL:
			return UiStyle.role_color(_role)
		return UiStyle.BRASS.lightened(0.15)
	return Color(UiStyle.PAPER, 0.88)
