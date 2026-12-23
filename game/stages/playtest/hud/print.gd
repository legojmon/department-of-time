class_name SlipPrint
extends RefCounted
## How the bureau's forms are printed: paper stock with a worn edge, black ink, blue ink for
## time taken out and orange ink for time put in, keys and mouse buttons as plain line
## drawings. Every slip on the display is drawn with these and nothing else.

const PAPER: Color = Color(0.86, 0.855, 0.835)
const INK: Color = Color(0.095, 0.095, 0.1)
const FAINT: Color = Color(0.095, 0.095, 0.1, 0.55)
const RULE: Color = Color(0.095, 0.095, 0.1, 0.3)
## The two inks. They only ever mean the side that gives time and the side that takes it.
const OUT_INK: Color = Color(0.09, 0.33, 0.6)
const IN_INK: Color = Color(0.72, 0.31, 0.05)
## Writing straight on the picture.
const LIGHT: Color = Color(0.94, 0.935, 0.915)

const STOCK: Texture2D = preload("res://assets/materials/paper_creased/paper_creased_albedo.jpg")

static var title: Font = load("res://ui/fonts/official_bold.tres") as Font
static var body: Font = load("res://ui/fonts/body_semibold.tres") as Font
static var plain: Font = load("res://ui/fonts/body.tres") as Font
static var gauge: Font = load("res://ui/fonts/gauge.tres") as Font


## A sheet of paper over [param area]. [param torn] bites perforation marks into the top edge.
static func sheet(on: CanvasItem, area: Rect2, torn: bool = false) -> void:
	var outline: PackedVector2Array = PackedVector2Array()
	if torn:
		var step: float = 11.0
		var teeth: int = int(area.size.x / step)
		for tooth: int in teeth + 1:
			var x: float = area.position.x + area.size.x * tooth / teeth
			outline.append(Vector2(x, area.position.y + (2.6 if tooth % 2 == 0 else 0.0)))
	else:
		outline.append(area.position)
		outline.append(Vector2(area.end.x, area.position.y))
	outline.append(area.end)
	outline.append(Vector2(area.position.x, area.end.y))
	for depth: float in [9.0, 4.0]:
		var shadow: PackedVector2Array = Transform2D(0.0, Vector2(depth * 0.4, depth)) * outline
		on.draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.22))
	var uvs: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in outline:
		uvs.append((corner - area.position) / 900.0 + Vector2(0.13, 0.21))
	on.draw_colored_polygon(outline, PAPER)
	# Only a breath of the stock: enough that it is not a flat rectangle.
	on.draw_colored_polygon(outline, Color(1.0, 1.0, 1.0, 0.2), uvs, STOCK)


## Prints one line with its baseline at [param at]; returns its width.
# gdlint:ignore=function-arguments-number
static func line(
	on: CanvasItem,
	font: Font,
	at: Vector2,
	text: String,
	size: int,
	ink: Color,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> float:
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var start: Vector2 = at
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		start.x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		start.x -= width * 0.5
	on.draw_string(font, start.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
	return width


## The same, on the picture instead of on paper: with a soft dark edge to stay legible.
# gdlint:ignore=function-arguments-number
static func over_picture(
	on: CanvasItem,
	font: Font,
	at: Vector2,
	text: String,
	size: int,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	ink: Color = LIGHT
) -> float:
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var start: Vector2 = at
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		start.x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		start.x -= width * 0.5
	start = start.round()
	var edge: Color = Color(0.0, 0.0, 0.0, 0.62 * ink.a)
	on.draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, edge)
	on.draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
	return width


## A key seen from above, its left edge at [param at] and centred on that height. Returns
## its width. [param down] prints it pressed.
static func key(
	on: CanvasItem, at: Vector2, label: String, ink: Color, down: bool = false
) -> float:
	var size: int = 18
	var text: float = body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var cap: Rect2 = Rect2(at.x, at.y - 15.0, maxf(30.0, text + 18.0), 30.0)
	if down:
		on.draw_rect(cap, ink)
	else:
		on.draw_rect(cap, Color(0.0, 0.0, 0.0, 0.35 if ink.v > 0.5 else 0.0))
		on.draw_rect(cap, ink, false, 1.5)
	var letter: Color = ink
	if down:
		letter = PAPER if ink.v < 0.5 else INK
	on.draw_string(
		body,
		Vector2(cap.get_center().x - text * 0.5, at.y + 6.5).round(),
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		size,
		letter
	)
	return cap.size.x


## A mouse with one button inked in; same placing as [method key].
static func mouse(on: CanvasItem, at: Vector2, left: bool, outline: Color, button: Color) -> float:
	var shell: Rect2 = Rect2(at.x, at.y - 15.0, 21.0, 30.0)
	var middle: float = shell.get_center().x
	var split: float = shell.position.y + 13.0
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in 33:
		var angle: float = TAU * index / 32.0
		var round_x: float = signf(cos(angle)) * pow(absf(cos(angle)), 0.6)
		var round_y: float = signf(sin(angle)) * pow(absf(sin(angle)), 0.75)
		points.append(shell.get_center() + Vector2(round_x * 10.5, round_y * 15.0))
	var pressed: PackedVector2Array = PackedVector2Array([Vector2(middle, split)])
	for point: Vector2 in points:
		if point.y <= split and (point.x <= middle if left else point.x >= middle):
			pressed.append(point)
	pressed = Geometry2D.convex_hull(pressed)
	if outline.v > 0.5:
		on.draw_colored_polygon(points.slice(0, 32), Color(0.0, 0.0, 0.0, 0.35))
	on.draw_colored_polygon(pressed, button)
	on.draw_polyline(points, outline, 1.5, true)
	on.draw_line(Vector2(shell.position.x, split), Vector2(shell.end.x, split), outline, 1.5)
	on.draw_line(Vector2(middle, shell.position.y), Vector2(middle, split), outline, 1.5)
	return shell.size.x


## The life of a thing as a printed bar code: solid up to its [param age] (0 to 1), faint
## after it, with a notch where something happens to it ([param marks], 0 to 1).
# gdlint:ignore=function-arguments-number
static func life(
	on: CanvasItem, area: Rect2, age: float, seed_value: int, ink: Color, marks: PackedFloat32Array
) -> void:
	var bars: PackedFloat32Array = BarcodePattern.layout(area.size.x, seed_value)
	var until: float = clampf(age, 0.0, 1.0) * area.size.x
	for index: int in range(0, bars.size(), 2):
		var left: float = bars[index]
		var lived: bool = left + bars[index + 1] * 0.5 <= until
		var bar: Rect2 = Rect2(
			area.position + Vector2(left, 0.0), Vector2(bars[index + 1], area.size.y)
		)
		on.draw_rect(bar, ink if lived else Color(ink, 0.17))
	for mark: float in marks:
		var x: float = area.position.x + clampf(mark, 0.0, 1.0) * area.size.x
		var foot: float = area.end.y + 3.0
		on.draw_colored_polygon(
			[Vector2(x, foot), Vector2(x - 4.5, foot + 7.0), Vector2(x + 4.5, foot + 7.0)], INK
		)
	var here: float = area.position.x + until
	on.draw_line(Vector2(here, area.position.y - 5.0), Vector2(here, area.end.y + 3.0), INK, 2.0)


## Where the marked moments of [param state] stand on its life, 0 to 1.
static func marks_of(state: VesselState) -> PackedFloat32Array:
	var marks: PackedFloat32Array = PackedFloat32Array()
	for event: LifelineEvent in state.lifeline.events:
		marks.append(event.at_ms / float(state.lifeline.life_ms))
	return marks
