class_name ScreenInk
extends RefCounted
## How the interface writes on its picture tubes: one near-black ground, one phosphor white,
## solid blocks of white with the lettering cut out of them for whatever has the word, and bar
## codes for amounts. Blue and orange ([UiStyle]) stay the two sides of a transfer.
## The head-up display and the menus draw with these and nothing else.

## The tube's light, and the glass where nothing is written.
const LIGHT: Color = Color(0.925, 0.94, 0.905)
const DIM: Color = Color(0.925, 0.94, 0.905, 0.62)
const GROUND: Color = Color(0.022, 0.027, 0.028, 0.93)
## Lettering cut out of a lit block.
const CUT: Color = Color(0.03, 0.035, 0.035)

const TUBE: Shader = preload("res://ui/screen/phosphor.gdshader")

static var plain: Font = UiStyle.font(UiStyle.Face.SCREEN)
static var bold: Font = UiStyle.font(UiStyle.Face.SCREEN_BOLD)
static var figures: Font = UiStyle.font(UiStyle.Face.SCREEN)


## A layer whose children are shown on a picture tube.
static func tube() -> CanvasGroup:
	var group: CanvasGroup = CanvasGroup.new()
	group.fit_margin = 16.0
	group.clear_margin = 16.0
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = TUBE
	group.material = look
	return group


## Width of [param text].
static func width(font: Font, text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Writes one line with its baseline at [param at]; returns its width.
# gdlint:ignore=function-arguments-number
static func line(
	on: CanvasItem,
	font: Font,
	at: Vector2,
	text: String,
	size: int,
	ink: Color = LIGHT,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> float:
	var long: float = width(font, text, size)
	on.draw_string(font, _start(at, long, align), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
	return long


## Writes [param ms] with its largest unit in figures of [param big] pixels and what is left
## in [param small]; returns its width. "22년 97일" reads as 22 first.
# gdlint:ignore=function-arguments-number
static func amount(
	on: CanvasItem, at: Vector2, ms: int, big: int, small: int, ink: Color = LIGHT
) -> float:
	var x: float = at.x
	var size: int = big
	for word: String in TimeUnits.format_amount(ms).split(" ", false):
		var digits: int = 0
		while digits < word.length() and word[digits].is_valid_int():
			digits += 1
		var unit: String = word.substr(digits)
		if digits > 0:
			x += line(on, plain, Vector2(x, at.y), word.left(digits), size, ink)
		if unit != "":
			x += line(on, bold, Vector2(x, at.y), unit, small - 8, Color(ink, 0.85 * ink.a))
		x += small * 0.28
		size = small
	return x - at.x


## The same, straight on the game's picture: a dark edge keeps it legible anywhere.
# gdlint:ignore=function-arguments-number
static func over_picture(
	on: CanvasItem,
	font: Font,
	at: Vector2,
	text: String,
	size: int,
	ink: Color = LIGHT,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> float:
	var long: float = width(font, text, size)
	var start: Vector2 = _start(at, long, align)
	var edge: Color = Color(0.0, 0.0, 0.0, 0.7 * ink.a)
	on.draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, edge)
	on.draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
	return long


## Width a key takes when drawn by [method key].
static func key_width(label: String) -> float:
	return maxf(32.0, width(bold, label, 19) + 20.0)


## A key: a lit block with its name cut out, the left edge at [param at] and centred on that
## height. While [param down] it sits lower and loses its foot. On a tube that glows
## ([param glass]) the cap is dim and the name is lit instead. Returns its width.
static func key(
	on: CanvasItem, at: Vector2, label: String, down: bool = false, glass: bool = false
) -> float:
	var long: float = key_width(label)
	var cap: Rect2 = Rect2(at.x, at.y - 17.0, long, 30.0)
	if down:
		cap.position.y += 4.0
	else:
		slab(
			on,
			Rect2(cap.position + Vector2(0.0, 4.0), cap.size),
			8,
			Color(0.42, 0.43, 0.41) if not glass else Color(0.1, 0.1, 0.1)
		)
	slab(on, cap, 8, LIGHT if not glass else Color(0.24, 0.245, 0.235))
	line(
		on,
		bold,
		Vector2(cap.get_center().x, cap.position.y + 22.0),
		label,
		19,
		LIGHT if glass else CUT,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	return long


## A mouse with one button lit in [param button]; same placing as [method key].
static func mouse(on: CanvasItem, at: Vector2, left: bool, button: Color) -> float:
	var middle: float = at.x + 12.0
	var body: Color = Color(0.36, 0.37, 0.36, button.a)
	for side: bool in [true, false]:
		var part: StyleBoxFlat = _slab_box(button if side == left else body, 0)
		part.corner_radius_top_left = 10 if side else 0
		part.corner_radius_top_right = 0 if side else 10
		var x: float = at.x if side else middle + 1.0
		on.draw_style_box(part, Rect2(x, at.y - 17.0, 11.0, 15.0))
	var palm: StyleBoxFlat = _slab_box(body, 0)
	palm.corner_radius_bottom_left = 11
	palm.corner_radius_bottom_right = 11
	on.draw_style_box(palm, Rect2(at.x, at.y, 24.0, 18.0))
	return 24.0


## A filled shape with the corners of a tube.
static func slab(on: CanvasItem, area: Rect2, corner: int, ink: Color) -> void:
	on.draw_style_box(_slab_box(ink, corner), area)


## A key and what it does on one dark strip, centred on [param at]. "<" and ">" stand for the
## mouse buttons; "" leaves only the words.
static func prompt(on: CanvasItem, at: Vector2, label: String, words: String) -> void:
	var cap: float = 0.0
	if label == "<" or label == ">":
		cap = 24.0
	elif label != "":
		cap = key_width(label)
	var gap: float = 12.0 if label != "" else 0.0
	var long: float = cap + gap + width(plain, words, 22)
	var strip: Rect2 = Rect2(at.x - long * 0.5 - 12.0, at.y - 24.0, long + 26.0, 48.0)
	slab(on, Rect2(strip.position.round(), strip.size.round()), 16, Color(GROUND, 0.86))
	var left: Vector2 = Vector2(at.x - long * 0.5, at.y).round()
	if label == "<" or label == ">":
		mouse(on, left, label == "<", UiStyle.PAST if label == "<" else UiStyle.FUTURE)
	elif label != "":
		key(on, left, label)
	line(on, plain, left + Vector2(cap + gap, 7.0), words, 22)


## An amount as a bar code: lit up to [param level] (0 to 1), faint after it.
# gdlint:ignore=function-arguments-number
static func bars(
	on: CanvasItem,
	area: Rect2,
	level: float,
	seed_value: int,
	ink: Color = LIGHT,
	unlit: float = 0.2
) -> void:
	var strip: PackedFloat32Array = BarcodePattern.layout(area.size.x, seed_value)
	var until: float = clampf(level, 0.0, 1.0) * area.size.x
	for index: int in range(0, strip.size(), 2):
		var lit: bool = strip[index] + strip[index + 1] * 0.5 <= until
		var bar: Rect2 = Rect2(
			area.position + Vector2(strip[index], 0.0), Vector2(strip[index + 1], area.size.y)
		)
		on.draw_rect(bar, ink if lit else Color(ink, unlit * ink.a))


static func _slab_box(ink: Color, corner: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = ink
	box.set_corner_radius_all(corner)
	return box


static func _start(at: Vector2, long: float, align: HorizontalAlignment) -> Vector2:
	var start: Vector2 = at
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		start.x -= long
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		start.x -= long * 0.5
	return start.round()
