class_name HairRule
extends Control
## A printed rule on a form or a hairline on an instrument: a filled strip as wide and as
## tall as the control, but never thinner than one pixel of the screen. Where the window
## scales the interface down (1280x720 shows it at two thirds), a plain 1 px rule falls
## between pixel rows and vanishes; this one stays (see [method UiBuild.hairline]).

## Colour of the rule.
@export var color: Color = UiStyle.PRINT_RULE:
	set(value):
		color = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	get_viewport().size_changed.connect(queue_redraw)


func _draw() -> void:
	var least: float = UiBuild.hairline(self, 0.0)
	var drawn: Vector2 = Vector2(maxf(size.x, least), maxf(size.y, least))
	draw_rect(Rect2((size - drawn) * 0.5, drawn), color)
