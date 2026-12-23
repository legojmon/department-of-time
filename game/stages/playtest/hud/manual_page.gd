class_name ManualPage
extends Control
## F1: every key on one printed page. The test keys stand apart at the foot.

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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _draw() -> void:
	var page: Rect2 = Rect2(-EXTENT * 0.5, EXTENT)
	SlipPrint.sheet(self, page)
	var left: float = page.position.x + 56.0
	var right: float = page.end.x - 56.0
	var y: float = page.position.y + 66.0
	SlipPrint.line(self, SlipPrint.title, Vector2(left, y), tr("manual.title"), 32, SlipPrint.INK)
	SlipPrint.line(
		self,
		SlipPrint.plain,
		Vector2(right, y),
		tr("manual.close"),
		18,
		SlipPrint.FAINT,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	draw_line(Vector2(left, y + 18.0), Vector2(right, y + 18.0), SlipPrint.INK, 2.0)
	y += 52.0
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
				var ink: Color = SlipPrint.OUT_INK if out else SlipPrint.IN_INK
				x += SlipPrint.mouse(self, Vector2(x, y), out, SlipPrint.INK, ink)
			else:
				x += SlipPrint.key(self, Vector2(x, y), label, SlipPrint.INK) + 5.0
		SlipPrint.line(
			self, SlipPrint.body, Vector2(left + 190.0, y + 7.0), tr(text_key), 20, SlipPrint.INK
		)
		y += ROW * 0.93
	SlipPrint.line(
		self,
		SlipPrint.plain,
		Vector2(left, page.end.y - 26.0),
		tr("manual.test"),
		15,
		SlipPrint.FAINT
	)
