class_name UiBuild
## Small constructors for the controls the interface builds in code, so widgets read as a
## list of parts rather than property assignments. Labels pick their look with a theme
## type variation from bureau_theme.tres; only run-time role colours are set per node.

const DIM_SHADER: String = "res://ui/shaders/dim.gdshader"


## A label showing [param text] (a translation key or literal text) in [param variation].
static func label(text: String, variation: StringName = &"BodyLabel") -> Label:
	var node: Label = Label.new()
	node.text = text
	node.theme_type_variation = variation
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## A label that never translates its text (numbers, names already translated).
static func value_label(text: String, variation: StringName = &"GaugeLabel") -> Label:
	var node: Label = label(text, variation)
	node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return node


## A horizontal box with [param separation] pixels between children.
static func hbox(separation: int = 8) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override(&"separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


## A vertical box with [param separation] pixels between children.
static func vbox(separation: int = 6) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


## An empty control that takes the free space of a box.
static func spacer() -> Control:
	var node: Control = Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## A hairline rule of [param color], [param thickness] pixels thick, that stays visible
## however far the window scales the interface down.
static func rule(color: Color, thickness: float = 1.0) -> HairRule:
	var line: HairRule = HairRule.new()
	line.color = color
	line.custom_minimum_size = Vector2(0.0, thickness)
	return line


## Width, in interface pixels, of a line [param thickness] pixels thick drawn by
## [param item], never less than one pixel of the screen. Where the window scales the
## interface down (at 1280x720 a pixel here is two thirds of a screen pixel) a 1 px line
## would otherwise fall between pixel rows and vanish.
static func hairline(item: CanvasItem, thickness: float = 1.0) -> float:
	if not item.is_inside_tree():
		return thickness
	var stretch: Vector2 = item.get_viewport().get_stretch_transform().get_scale()
	return maxf(thickness, 1.0 / maxf(minf(stretch.x, stretch.y), 0.01))


## A small filled tag (for example "비가역" on stamp red) with paper-coloured tracked text.
static func tag(text: String, fill: Color) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(2)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	box.add_theme_stylebox_override(&"panel", style)
	box.add_child(label(text, &"TagLabel"))
	return box


## A full-screen layer that blurs, darkens and greys what is behind it (menus, papers).
## [param amount] is how much ink covers it, [param blur_lod] how soft it gets.
static func dimmer(amount: float = 0.6, blur_lod: float = 3.0) -> ColorRect:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim_material: ShaderMaterial = ShaderMaterial.new()
	dim_material.shader = load(DIM_SHADER) as Shader
	dim_material.set_shader_parameter(&"amount", amount)
	dim_material.set_shader_parameter(&"blur_lod", blur_lod)
	dim.material = dim_material
	return dim


## Sets a run-time role colour (past, future, warning) on [param node]. Setting the colour it
## already has does nothing: an override makes the label shape its text again, and the meter
## calls this every frame.
static func tint(node: Label, color: Color) -> void:
	if node.has_theme_color_override(&"font_color"):
		if node.get_theme_color(&"font_color").is_equal_approx(color):
			return
	node.add_theme_color_override(&"font_color", color)
