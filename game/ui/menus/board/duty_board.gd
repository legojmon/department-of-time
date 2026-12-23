class_name DutyBoard
extends PanelContainer
## The clipboard every menu lies on: a hardboard, a steel clip and a duty form over its
## carbon copies. Children are laid out on the form.
##
## The form stays square to the screen, so its text is ordinary, sharp text. Depth comes from
## the thickness and shadows of the parts and from [member lean]: the board and the clip shift
## against the form by a few pixels.

const BOARD_SHADER: String = "res://ui/menus/board/duty_board.gdshader"
const BACKDROP_SHADER: String = "res://ui/menus/board/menu_backdrop.gdshader"
const CLIP_TEXTURE: String = "res://ui/menus/board/clip.png"
## Size of the clip's picture on the interface, shadow included.
const CLIP_SIZE: Vector2 = Vector2(336.0, 168.0)
## The point of the clip's picture that lies on the middle of the form's top edge.
const CLIP_ANCHOR: Vector2 = Vector2(168.0, 92.0)
## Room around the form for the board and its shadow.
const MARGIN: float = 96.0
## Shift of the board and of the clip at full lean, in interface pixels.
const BOARD_SHIFT: Vector2 = Vector2(-3.0, -2.0)
const CLIP_SHIFT: Vector2 = Vector2(2.4, 1.4)

## Space between the edge of the form and its children (left, top, right, bottom).
@export var padding: Vector4 = Vector4(40.0, 40.0, 40.0, 30.0):
	set(value):
		padding = value
		_apply_padding()
## Height of the teal band across the head of the form (0 = none).
@export_range(0.0, 200.0, 1.0) var band_px: float = 0.0:
	set(value):
		band_px = value
		_sync()
## Varies the paper between forms.
@export var grain_seed: float = 0.0:
	set(value):
		grain_seed = value
		_sync()
## Whether the lower corner of the form has lifted.
@export var corner_lift_px: float = 62.0:
	set(value):
		corner_lift_px = value
		_sync()

## Where the eye has moved to, -1..1 on each axis.
var lean: Vector2 = Vector2.ZERO:
	set(value):
		if value.is_equal_approx(lean):
			return
		lean = value
		_sync_lean()

var _material: ShaderMaterial
var _clip: Sprite2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = load(BOARD_SHADER) as Shader
	_material.set_shader_parameter(&"margin_px", MARGIN)
	material = _material
	_apply_padding()
	# A Node2D: containers leave it where it is put.
	_clip = Sprite2D.new()
	_clip.name = "Clip"
	_clip.texture = load(CLIP_TEXTURE) as Texture2D
	_clip.centered = false
	_clip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_clip.scale = CLIP_SIZE / _clip.texture.get_size()
	add_child(_clip, false, Node.INTERNAL_MODE_BACK)
	resized.connect(_sync)
	minimum_size_changed.connect(_fit_content)
	_sync()


func _draw() -> void:
	draw_rect(Rect2(-Vector2.ONE * MARGIN, size + Vector2.ONE * MARGIN * 2.0), Color.WHITE)


## Small print of a form: a label of [param variation], large enough to read at 1280x720.
static func small_print(text_key: String, variation: StringName) -> Label:
	var label: Label = UiBuild.label(text_key, variation)
	label.add_theme_font_size_override(&"font_size", UiStyle.SIZE_SMALL)
	return label


## The layer behind a menu: the running game, out of focus, drained and darkened.
static func backdrop() -> ColorRect:
	var layer: ColorRect = ColorRect.new()
	layer.name = "Backdrop"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = load(BACKDROP_SHADER) as Shader
	layer.material = look
	return layer


## Outside a container nothing shrinks a control to its content; do it here so the form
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


func _sync() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"size_px", size)
	_material.set_shader_parameter(&"band_px", band_px)
	_material.set_shader_parameter(&"seed", grain_seed)
	_material.set_shader_parameter(&"lift_px", maxf(corner_lift_px, 1.0))
	_sync_lean()
	queue_redraw()


func _sync_lean() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"parallax", lean * BOARD_SHIFT)
	_clip.position = Vector2(size.x * 0.5, 0.0) - CLIP_ANCHOR + lean * CLIP_SHIFT
