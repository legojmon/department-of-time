class_name KeyRow
extends Control
## The keys that work a menu, in one row at the foot of the screen.

const APART: float = 34.0

var _keys: Array[String] = []
var _words: Array[String] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows [param keys] with what they do, [param text_keys] (translation keys), in order.
func setup(keys: Array[String], text_keys: Array[String]) -> void:
	_keys = keys
	_words = text_keys
	custom_minimum_size = Vector2(0.0, 40.0)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	var x: float = 2.0
	for index: int in _keys.size():
		x += ScreenInk.key(self, Vector2(x, 19.0), _keys[index]) + 12.0
		x += ScreenInk.over_picture(
			self, ScreenInk.plain, Vector2(x, 26.0), tr(_words[index]), 20, ScreenInk.LIGHT
		)
		x += APART
