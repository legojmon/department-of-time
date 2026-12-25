class_name GlassScreen
extends Node2D
## A small picture tube hanging in the air. Whoever owns it draws on [member page] in
## interface pixels; the glass bulges, leans towards what it is about ([member lean]) and
## glows in one [member hue].

## Room around the screen for its light.
const MARGIN: float = 56.0
## Distance of the eye from the screen, in interface pixels: smaller leans look deeper.
const EYE: float = 980.0
const GLASS: Shader = preload("res://ui/screen/glass_screen.gdshader")
## Sharpness of the picture against the pixels it lands on.
const FINENESS: float = 1.3

## What is drawn on the tube.
var page: Node2D
## Size of the screen seen straight on.
var extent: Vector2 = Vector2(430.0, 240.0)
## Turn to the side and up, in radians.
var lean: Vector2 = Vector2.ZERO
var hue: Color = ScreenInk.LIGHT
## How far it has come on, 0 to 1, and how loose its lines are.
var power: float = 1.0
var tear: float = 0.0

var _viewport: SubViewport
var _glass: ColorRect
var _look: ShaderMaterial
var _warp: Basis = Basis.IDENTITY


func _init() -> void:
	_viewport = SubViewport.new()
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.gui_disable_input = true
	_viewport.size_2d_override_stretch = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var ground: ColorRect = ColorRect.new()
	ground.color = Color.BLACK
	ground.size = Vector2(4096.0, 4096.0)
	_viewport.add_child(ground)
	page = Node2D.new()
	_viewport.add_child(page)
	_look = ShaderMaterial.new()
	_look.shader = GLASS
	_glass = ColorRect.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.material = _look
	add_child(_glass)


func _ready() -> void:
	_look.set_shader_parameter(&"picture", _viewport.get_texture())
	refresh()


## Brings the picture up to date; call once a frame while it shows.
func refresh() -> void:
	var on: bool = is_visible_in_tree() and power > 0.0
	_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	)
	if not on:
		return
	var scale_now: float = get_viewport().get_stretch_transform().get_scale().x * FINENESS
	var pixels: Vector2i = Vector2i((extent * scale_now).ceil()).max(Vector2i(8, 8))
	if _viewport.size != pixels:
		_viewport.size = pixels
	_viewport.size_2d_override = Vector2i(extent.ceil())
	var turned: Basis = Basis.from_euler(Vector3(lean.y, lean.x, 0.0))
	var along: Vector3 = turned.x * extent.x
	var down: Vector3 = turned.y * extent.y
	var from: Vector3 = (along + down) * -0.5
	_warp = Basis(_seen(along, 0.0), _seen(down, 0.0), _seen(from, EYE))
	_glass.position = Vector2(-MARGIN, -MARGIN)
	_glass.size = extent + Vector2(MARGIN, MARGIN) * 2.0
	_look.set_shader_parameter(&"unwarp", _warp.inverse())
	_look.set_shader_parameter(&"extent", extent)
	_look.set_shader_parameter(&"rect_size", _glass.size)
	_look.set_shader_parameter(&"margin", MARGIN)
	_look.set_shader_parameter(&"hue", hue)
	_look.set_shader_parameter(&"power", power)
	_look.set_shader_parameter(&"tear", tear)
	page.queue_redraw()


## Where the point [param part] of the screen (0 to 1 each way) stands in the parent.
func edge(part: Vector2) -> Vector2:
	var seen: Vector3 = _warp * Vector3(part.x, part.y, 1.0)
	return position + Vector2(seen.x, seen.y) / maxf(seen.z, 1.0)


## [param point] as the eye sees it, before dividing by its depth.
func _seen(point: Vector3, depth: float) -> Vector3:
	var away: float = depth + point.z
	return Vector3(
		extent.x * 0.5 * away + EYE * point.x, extent.y * 0.5 * away + EYE * point.y, away
	)
