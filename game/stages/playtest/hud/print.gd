class_name SlipPrint
extends RefCounted
## The paper that lies about in the rooms and is held up to be read: worn stock, black ink.
## The interface itself is written on tubes, not on paper ([ScreenInk]).

const PAPER: Color = Color(0.86, 0.855, 0.835)
const INK: Color = Color(0.095, 0.095, 0.1)

const STOCK: Texture2D = preload("res://assets/materials/paper_creased/paper_creased_albedo.jpg")


## A sheet of paper over [param area].
static func sheet(on: CanvasItem, area: Rect2) -> void:
	var outline: PackedVector2Array = PackedVector2Array()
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
