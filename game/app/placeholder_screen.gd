class_name PlaceholderScreen
extends Control
## Plain full-screen message the app shows while a real screen does not exist yet:
## a heading, an optional body line and an optional key hint, all given as translation keys.
##
## The body may carry named fields ([code]{id}[/code]) filled from [member body_fields];
## the text is rebuilt when the locale changes.

const INK: Color = Color("#08171d")
const PAPER: Color = Color("#f5f4e9")
const ASH: Color = Color("#a2b3b9")
const BRASS: Color = Color("#c79755")

## Translation key of the body line, or [code]""[/code].
var body_key: String = ""
## Named fields substituted into the translated body.
var body_fields: Dictionary = {}

var _body: Label


## Builds a placeholder. [param opaque] false draws a translucent backdrop over the game.
static func create(
	heading_key: String,
	body: String = "",
	hint_key: String = "",
	fields: Dictionary = {},
	opaque: bool = true
) -> PlaceholderScreen:
	var screen: PlaceholderScreen = PlaceholderScreen.new()
	screen.name = "Placeholder"
	screen.body_key = body
	screen.body_fields = fields
	screen._build(heading_key, hint_key, opaque)
	return screen


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _body != null:
		_refresh_body()


func _build(heading_key: String, hint_key: String, opaque: bool) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = INK if opaque else Color(INK, 0.75)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.set_anchors_preset(Control.PRESET_CENTER)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 18)
	add_child(column)

	column.add_child(_label(&"Heading", heading_key, 64, PAPER))
	var rule: ColorRect = ColorRect.new()
	rule.name = "Rule"
	rule.color = BRASS
	rule.custom_minimum_size = Vector2(320.0, 2.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(rule)
	if not body_key.is_empty():
		_body = _label(&"Body", "", 22, PAPER)
		_body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		column.add_child(_body)
		_refresh_body()
	if not hint_key.is_empty():
		column.add_child(_label(&"Hint", hint_key, 18, ASH))


func _label(node_name: StringName, text_key: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.text = text_key
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label


func _refresh_body() -> void:
	_body.text = tr(body_key).format(body_fields)
