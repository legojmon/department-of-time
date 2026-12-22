class_name BureauPanel
extends PanelContainer
## A container drawn as one of the bureau's two surfaces: a sheet of office paper (badge
## slip, documents, forms) or instrument glass (readouts and meters over the room).
##
## The surface is a shader on this node's own drawing ([code]ui/shaders/paper.gdshader[/code]
## or [code]glass.gdshader[/code]), drawn over the panel plus a shadow margin, so it has grain,
## a bevel and a soft shadow instead of a flat web box. Children keep their own materials and
## are laid out inside [member padding].

enum Surface { PAPER, GLASS }

const PAPER_SHADER: String = "res://ui/shaders/paper.gdshader"
const GLASS_SHADER: String = "res://ui/shaders/glass.gdshader"

## Which surface to draw.
@export var surface: Surface = Surface.GLASS:
	set(value):
		surface = value
		_rebuild_material()
## Space between the panel edge and its children (left, top, right, bottom).
@export var padding: Vector4 = Vector4(18.0, 14.0, 18.0, 14.0):
	set(value):
		padding = value
		_apply_padding()
## Width of the shadow drawn around the panel.
@export_range(0.0, 64.0, 1.0) var shadow_px: float = 18.0:
	set(value):
		shadow_px = value
		_sync()
## Paper: a teal header band of this height (0 = none).
@export_range(0.0, 200.0, 1.0) var band_px: float = 0.0:
	set(value):
		band_px = value
		_sync()
## Paper: varies the grain pattern between sheets.
@export var grain_seed: float = 0.0:
	set(value):
		grain_seed = value
		_sync()
## Glass: brass ticks on the corners.
@export var corner_ticks: bool = true:
	set(value):
		corner_ticks = value
		_sync()
## Glass: how much of the room shows through (0 = opaque ink).
@export_range(0.0, 1.0, 0.01) var clarity: float = 1.0:
	set(value):
		clarity = value
		_sync()

var _material: ShaderMaterial
var _is_set_up: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_apply_padding()
	resized.connect(_sync)
	minimum_size_changed.connect(_fit_content)
	_is_set_up = true
	_rebuild_material()


func _draw() -> void:
	var margin: Vector2 = Vector2(shadow_px, shadow_px)
	draw_rect(Rect2(-margin, size + margin * 2.0), Color.WHITE)


## The shader material of the surface, for callers that tune a parameter.
func surface_material() -> ShaderMaterial:
	return _material


## Outside a container nothing shrinks a control to its content; do it here so a panel
## follows its content both ways.
func _fit_content() -> void:
	if get_parent() is not Container:
		reset_size()


func _apply_padding() -> void:
	var box: StyleBoxEmpty = StyleBoxEmpty.new()
	box.content_margin_left = padding.x
	box.content_margin_top = padding.y
	box.content_margin_right = padding.z
	box.content_margin_bottom = padding.w
	add_theme_stylebox_override(&"panel", box)


func _rebuild_material() -> void:
	if not _is_set_up:
		return
	_material = ShaderMaterial.new()
	_material.shader = load(PAPER_SHADER if surface == Surface.PAPER else GLASS_SHADER) as Shader
	material = _material
	_sync()


func _sync() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"size_px", size)
	_material.set_shader_parameter(&"shadow_px", shadow_px)
	if surface == Surface.PAPER:
		_material.set_shader_parameter(&"band_px", band_px)
		_material.set_shader_parameter(&"seed", grain_seed)
	else:
		_material.set_shader_parameter(&"tick_len", 10.0 if corner_ticks else 0.0)
		_material.set_shader_parameter(&"clarity", clarity)
	queue_redraw()
