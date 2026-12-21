class_name ClipboardClip
extends Control
## The brass clip at the top of the clipboard, drawn: a pressed-metal plate with a rolled
## hinge, two rivets and a wire loop, lit from above with a worn highlight along its edge.

## Size the clip is drawn at.
const CLIP_SIZE: Vector2 = Vector2(190.0, 64.0)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = CLIP_SIZE
	size = CLIP_SIZE


func _draw() -> void:
	var brass: Color = UiStyle.BRASS
	var dark: Color = brass.darkened(0.55)
	var plate: Rect2 = Rect2(Vector2(10.0, 18.0), Vector2(CLIP_SIZE.x - 20.0, 40.0))
	var shadow: StyleBoxFlat = StyleBoxFlat.new()
	shadow.bg_color = Color(UiStyle.INK, 0.0)
	shadow.shadow_color = Color(UiStyle.INK, 0.45)
	shadow.shadow_size = 10
	shadow.shadow_offset = Vector2(0.0, 5.0)
	shadow.set_corner_radius_all(8)
	draw_style_box(shadow, plate)
	var body: StyleBoxFlat = StyleBoxFlat.new()
	body.bg_color = brass.darkened(0.08)
	body.border_color = dark
	body.set_border_width_all(1)
	body.corner_radius_bottom_left = 14
	body.corner_radius_bottom_right = 14
	body.corner_radius_top_left = 4
	body.corner_radius_top_right = 4
	body.anti_aliasing = true
	draw_style_box(body, plate)
	# Pressed ridge and the worn top edge.
	var ridge: Rect2 = plate.grow_individual(-14.0, -14.0, -14.0, -10.0)
	draw_rect(ridge, Color(dark, 0.35), false, 1.0, true)
	draw_line(
		plate.position + Vector2(6.0, 1.5),
		Vector2(plate.end.x - 6.0, plate.position.y + 1.5),
		brass.lightened(0.45),
		1.5,
		true
	)
	# Rolled hinge.
	var hinge: Rect2 = Rect2(Vector2(26.0, 8.0), Vector2(CLIP_SIZE.x - 52.0, 14.0))
	var roll: StyleBoxFlat = StyleBoxFlat.new()
	roll.bg_color = brass.darkened(0.2)
	roll.border_color = dark
	roll.set_border_width_all(1)
	roll.set_corner_radius_all(7)
	roll.anti_aliasing = true
	draw_style_box(roll, hinge)
	draw_line(
		hinge.position + Vector2(6.0, 4.0),
		Vector2(hinge.end.x - 6.0, hinge.position.y + 4.0),
		Color(brass.lightened(0.5), 0.8),
		1.0,
		true
	)
	# Wire loop.
	var center: Vector2 = Vector2(CLIP_SIZE.x * 0.5, 8.0)
	draw_arc(center, 22.0, PI, TAU, 32, Color(UiStyle.ASH, 0.9), 2.5, true)
	# Rivets.
	for x: float in [plate.position.x + 22.0, plate.end.x - 22.0]:
		var rivet: Vector2 = Vector2(x, plate.position.y + 22.0)
		draw_circle(rivet, 4.5, dark)
		draw_circle(rivet + Vector2(-0.8, -0.8), 3.2, brass.lightened(0.2))
