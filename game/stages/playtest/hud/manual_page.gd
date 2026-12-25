class_name ManualPage
extends Control
## F1: every key on one screen. The test keys stand apart at the foot.

const EXTENT: Vector2 = Vector2(740.0, 730.0)
const ROW: float = 45.0
## Keys and the text key of what they do; "" leaves half a line.
const ROWS: Array[Array] = [
	[["W", "A", "S", "D"], "manual.walk"],
	[["Shift"], "manual.run"],
	[["Space"], "manual.jump"],
	[],
	[["<"], "manual.out"],
	[[">"], "manual.in"],
	[["F"], "manual.move"],
	[["Q"], "manual.swap"],
	[["R"], "manual.reset"],
	[],
	[["E"], "manual.use"],
	[["G"], "manual.toss"],
	[["Esc"], "manual.mouse"],
	[["F3"], "manual.quality"],
]

var _screen: GlassScreen
var _page: Node2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_screen = GlassScreen.new()
	_screen.extent = EXTENT
	_screen.position = EXTENT * -0.5
	add_child(_screen)
	_page = _screen.page
	_page.draw.connect(_draw_page)


func _process(delta: float) -> void:
	_screen.power = move_toward(_screen.power, 1.0, delta / 0.24) if visible else 0.0
	_screen.refresh()


func _draw_page() -> void:
	var left: float = 48.0
	var right: float = EXTENT.x - 48.0
	var y: float = 66.0
	ScreenInk.line(_page, ScreenInk.bold, Vector2(left, y), tr("manual.title"), 36)
	ScreenInk.line(
		_page,
		ScreenInk.plain,
		Vector2(right, y - 1.0),
		tr("manual.close"),
		21,
		ScreenInk.DIM,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	y += 54.0
	for row: Array in ROWS:
		if row.is_empty():
			y += ROW * 0.35
			continue
		var keys: Array = row[0]
		var text_key: String = row[1]
		var x: float = left
		for label: String in keys:
			if label == "<" or label == ">":
				var out: bool = label == "<"
				x += ScreenInk.mouse(
					_page, Vector2(x, y), out, UiStyle.PAST if out else UiStyle.FUTURE
				)
			else:
				x += ScreenInk.key(_page, Vector2(x, y), label, false, true) + 6.0
		ScreenInk.line(_page, ScreenInk.bold, Vector2(left + 196.0, y + 7.0), tr(text_key), 22)
		y += ROW * 0.93
	ScreenInk.line(
		_page, ScreenInk.plain, Vector2(left, EXTENT.y - 34.0), tr("manual.test"), 18, ScreenInk.DIM
	)
