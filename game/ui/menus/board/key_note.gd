class_name KeyNote
extends HBoxContainer
## The keys that work a form, printed at its foot like any other small print: the key's name,
## then what it does. No boxes, so they are not mistaken for buttons.

## Space between two entries.
const APART: int = 26


## Prints [param keys] with what they do, [param text_keys] (translation keys), in order.
func setup(keys: Array[String], text_keys: Array[String]) -> void:
	add_theme_constant_override(&"separation", APART)
	for index: int in keys.size():
		var entry: HBoxContainer = UiBuild.hbox(8)
		var key: Label = UiBuild.value_label(keys[index], &"PrintGaugeSmallLabel")
		key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(key)
		var words: Label = UiBuild.label(text_keys[index], &"PrintCaptionLabel")
		words.add_theme_font_size_override(&"font_size", UiStyle.SIZE_SMALL)
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(words)
		add_child(entry)
