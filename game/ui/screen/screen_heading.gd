class_name ScreenHeading
extends Control
## A heading on the tube: one line of heavy lettering.

@export var text_key: String = "":
	set(value):
		text_key = value
		queue_redraw()
@export var type_size: int = 52:
	set(value):
		type_size = value
		update_minimum_size()
		queue_redraw()
var ink: Color = ScreenInk.LIGHT


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _get_minimum_size() -> Vector2:
	return Vector2(0.0, roundf(type_size * 0.96 + 26.0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	ScreenInk.line(
		self,
		ScreenInk.bold,
		Vector2(MenuLine.PAD - 2.0, size.y - 11.0),
		tr(text_key),
		type_size,
		ink
	)
