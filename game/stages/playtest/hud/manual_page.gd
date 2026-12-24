class_name ManualPage
extends Control
## F1: every key on one screen. The test keys stand apart at the foot.

const EXTENT: Vector2 = Vector2(720.0, 700.0)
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

var _page: Node2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var tube: CanvasGroup = ScreenInk.tube()
	add_child(tube)
	_page = Node2D.new()
	_page.draw.connect(_draw_page)
	tube.add_child(_page)


func _draw_page() -> void:
	var page: Rect2 = Rect2(-EXTENT * 0.5, EXTENT)
	_page.draw_rect(page, ScreenInk.GROUND)
	_page.draw_rect(Rect2(page.position, Vector2(EXTENT.x, 56.0)), ScreenInk.LIGHT)
	var left: float = page.position.x + 40.0
	var right: float = page.end.x - 40.0
	var y: float = page.position.y + 38.0
	ScreenInk.line(_page, ScreenInk.bold, Vector2(left, y), tr("manual.title"), 28, ScreenInk.CUT)
	ScreenInk.line(
		_page,
		ScreenInk.plain,
		Vector2(right, y - 1.0),
		tr("manual.close"),
		20,
		ScreenInk.CUT,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	y += 62.0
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
				x += ScreenInk.key(_page, Vector2(x, y), label) + 6.0
		ScreenInk.line(_page, ScreenInk.plain, Vector2(left + 196.0, y + 7.0), tr(text_key), 22)
		y += ROW * 0.93
	ScreenInk.line(
		_page,
		ScreenInk.plain,
		Vector2(left, page.end.y - 24.0),
		tr("manual.test"),
		18,
		ScreenInk.DIM
	)
