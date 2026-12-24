class_name MenuBackdrop
## The layer behind a menu: the running game, out of focus, drained and darkened.

const SHADER: String = "res://ui/screen/menu_backdrop.gdshader"


static func make() -> ColorRect:
	var layer: ColorRect = ColorRect.new()
	layer.name = "Backdrop"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = load(SHADER) as Shader
	layer.material = look
	return layer
