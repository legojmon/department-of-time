class_name SettingsMenu
extends Control
## The settings: one list on the tube, over the picture out of focus, in four groups (화면,
## 소리, 조작, 표시). Every line writes to the [code]Settings[/code] autoload as soon as it
## changes, so the effect shows at once (quality emits [code]quality_changed[/code] through
## Settings, the UI scale and language apply live). Closing saves the settings to disk and
## [signal closed] follows.
## [br][br]
## Esc, the pause key or the last line close it; up and down move between lines, left and
## right adjust the one with the focus.

## Emitted after the list has closed and the settings are saved.
signal closed

## Left edge and width of the list.
const LEFT: float = 124.0
const LIST_WIDTH: float = 1080.0
## Locales offered, in the order of the language options.
const LOCALES: PackedStringArray = ["ko", "en"]
## Quality options, in the order of [code]video/quality_tier[/code].
const QUALITY_KEYS: Array[String] = [
	"menu.settings.quality_low", "menu.settings.quality_default", "menu.settings.quality_high"
]
## Language options, in the order of [constant LOCALES].
const LANGUAGE_KEYS: Array[String] = ["menu.settings.lang_ko", "menu.settings.lang_en"]
## Options of an on/off setting: off first.
const SWITCH_KEYS: Array[String] = ["menu.settings.off", "menu.settings.on"]

var _open: bool = false
var _syncing: bool = false
var _writing: bool = false
var _dim: ColorRect
var _tube: CanvasGroup
var _list: VBoxContainer
var _quality: TickChoice
var _language: TickChoice
var _sliders: Dictionary[StringName, GaugeSlider] = {}
var _switches: Dictionary[StringName, TickChoice] = {}
var _focus_chain: Array[Control] = []
var _reset_line: MenuLine
var _submit_line: MenuLine
var _motion: Tween


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	UiText.ensure_translations()
	if theme == null:
		theme = UiStyle.theme()
	_build()
	_link_focus()
	_sync_from_settings()
	Settings.changed.connect(_on_settings_changed)


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		close()


## Opens the form with the focus on its first field.
func open() -> void:
	_sync_from_settings()
	_open = true
	visible = true
	if _motion != null and _motion.is_valid():
		_motion.kill()
	_list.position = _rest()
	_tube.scale = Vector2(1.0, 0.02)
	_tube.position = Vector2(0.0, size.y * 0.49)
	_tube.modulate.a = 1.0
	_dim.modulate.a = 0.0
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_dim, ^"modulate:a", 1.0, UiStyle.MOTION_BASE)
	_motion.tween_property(_tube, ^"scale:y", 1.0, UiStyle.MOTION_BASE)
	_motion.tween_property(_tube, ^"position:y", 0.0, UiStyle.MOTION_BASE)
	_focus_chain[0].grab_focus()


## Submits the form: saves the settings and closes; [signal closed] follows.
func close() -> void:
	if not _open:
		return
	_open = false
	var error: Error = Settings.save_to_disk()
	if error != OK:
		Log.warn(&"ui", "settings were not saved: %s" % error_string(error))
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	if _motion != null and _motion.is_valid():
		_motion.kill()
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_motion.tween_property(_dim, ^"modulate:a", 0.0, UiStyle.MOTION_BASE)
	_motion.tween_property(_tube, ^"modulate:a", 0.0, UiStyle.MOTION_FAST)
	_motion.chain().tween_callback(_after_close)


## True while the form is open.
func is_open() -> bool:
	return _open


## The slider bound to [param key] ("section/key", for example "audio/master_volume").
func slider(key: StringName) -> GaugeSlider:
	return _sliders.get(key, null)


## The on/off choice bound to [param key] ("section/key", for example "video/fullscreen").
func switch(key: StringName) -> TickChoice:
	return _switches.get(key, null)


## The quality choice (low, default, high).
func quality_choice() -> TickChoice:
	return _quality


## The language choice (ko, en).
func language_choice() -> TickChoice:
	return _language


## Fields in focus order.
func fields() -> Array[Control]:
	return _focus_chain.duplicate()


func _build() -> void:
	_dim = MenuBackdrop.make()
	add_child(_dim)
	_tube = ScreenInk.tube()
	add_child(_tube)
	_list = UiBuild.vbox(0)
	_list.custom_minimum_size = Vector2(LIST_WIDTH, 0.0)
	_tube.add_child(_list)
	var heading: ScreenHeading = ScreenHeading.new()
	heading.text_key = "menu.settings.heading"
	heading.type_size = 52
	_list.add_child(heading)
	_build_video(_list)
	_build_audio(_list)
	_build_controls(_list)
	_build_interface(_list)
	_list.add_child(_gap(22.0))
	_list.add_child(_build_footer())


func _build_video(parent: VBoxContainer) -> void:
	var section: VBoxContainer = _section(parent, "menu.settings.video")
	_quality = TickChoice.new()
	_quality.set_options(QUALITY_KEYS)
	_quality.selected.connect(_on_quality_selected)
	_field(section, "menu.settings.quality", _quality)
	_add_switch(section, &"video/fullscreen", "menu.settings.fullscreen")
	_add_slider(section, &"interface/ui_scale", "menu.settings.ui_scale", 0.05)


func _build_controls(parent: VBoxContainer) -> void:
	var section: VBoxContainer = _section(parent, "menu.settings.controls")
	var sensitivity: GaugeSlider = _add_slider(
		section, &"input/mouse_sensitivity", "menu.settings.sensitivity", 0.01
	)
	sensitivity.readout = GaugeSlider.Readout.DECIMAL
	_add_switch(section, &"input/invert_y", "menu.settings.invert_y")


func _build_audio(parent: VBoxContainer) -> void:
	var section: VBoxContainer = _section(parent, "menu.settings.audio")
	_add_slider(section, &"audio/master_volume", "menu.settings.master", 0.05)
	_add_slider(section, &"audio/music_volume", "menu.settings.music", 0.05)
	_add_slider(section, &"audio/sfx_volume", "menu.settings.sfx", 0.05)


func _build_interface(parent: VBoxContainer) -> void:
	var section: VBoxContainer = _section(parent, "menu.settings.interface")
	_add_slider(section, &"interface/subtitle_scale", "menu.settings.subtitle_size", 0.05)
	_add_switch(section, &"interface/reduced_motion", "menu.settings.reduced_motion")
	_language = TickChoice.new()
	_language.set_options(LANGUAGE_KEYS)
	_language.selected.connect(_on_language_selected)
	_field(section, "menu.settings.language", _language)


func _build_footer() -> Control:
	var footer: HBoxContainer = UiBuild.hbox(16)
	_submit_line = _action("menu.settings.submit", 300.0)
	_submit_line.chosen.connect(close)
	footer.add_child(_submit_line)
	_reset_line = _action("menu.settings.reset", 220.0)
	_reset_line.chosen.connect(_on_reset_chosen)
	footer.add_child(_reset_line)
	return footer


func _section(parent: VBoxContainer, title_key: String) -> VBoxContainer:
	var title: ScreenHeading = ScreenHeading.new()
	title.text_key = title_key
	title.type_size = 19
	title.ink = ScreenInk.DIM
	parent.add_child(title)
	return parent


func _field(section: VBoxContainer, name_key: String, control: Control) -> void:
	var line: FormField = FormField.new()
	line.setup(name_key, control)
	section.add_child(line)
	_focus_chain.append(control)


func _add_switch(section: VBoxContainer, key: StringName, name_key: String) -> void:
	var parts: PackedStringArray = String(key).split("/")
	var choice: TickChoice = TickChoice.new()
	choice.set_options(SWITCH_KEYS)
	choice.selected.connect(_on_switch_selected.bind(StringName(parts[0]), StringName(parts[1])))
	_field(section, name_key, choice)
	_switches[key] = choice


func _add_slider(
	section: VBoxContainer, key: StringName, name_key: String, step_size: float
) -> GaugeSlider:
	var parts: PackedStringArray = String(key).split("/")
	var range_value: Vector2 = Settings.RANGES[key]
	var gauge: GaugeSlider = GaugeSlider.new()
	gauge.min_value = range_value.x
	gauge.max_value = range_value.y
	gauge.step = step_size
	gauge.value_changed.connect(_on_slider_changed.bind(StringName(parts[0]), StringName(parts[1])))
	_field(section, name_key, gauge)
	_sliders[key] = gauge
	return gauge


func _action(text_key: String, long: float) -> MenuLine:
	var line: MenuLine = MenuLine.new()
	line.text_key = text_key
	line.type_size = 26
	line.custom_minimum_size = Vector2(long, 0.0)
	return line


func _gap(height: float, width: float = 0.0) -> Control:
	var gap: Control = Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(width, height)
	return gap


func _link_focus() -> void:
	_focus_chain.append(_submit_line)
	_focus_chain.append(_reset_line)
	var count: int = _focus_chain.size()
	for index: int in count:
		var field: Control = _focus_chain[index]
		var previous: Control = _focus_chain[posmod(index - 1, count)]
		var next: Control = _focus_chain[posmod(index + 1, count)]
		field.focus_neighbor_top = field.get_path_to(previous)
		field.focus_neighbor_bottom = field.get_path_to(next)
		field.focus_previous = field.get_path_to(previous)
		field.focus_next = field.get_path_to(next)
	_submit_line.focus_neighbor_right = _submit_line.get_path_to(_reset_line)
	_reset_line.focus_neighbor_left = _reset_line.get_path_to(_submit_line)


func _sync_from_settings() -> void:
	_syncing = true
	for key: StringName in _sliders:
		var parts: PackedStringArray = String(key).split("/")
		_sliders[key].set_value_no_signal(
			Settings.get_float(StringName(parts[0]), StringName(parts[1]))
		)
		_sliders[key].queue_redraw()
	for key: StringName in _switches:
		var parts: PackedStringArray = String(key).split("/")
		var on: bool = Settings.get_bool(StringName(parts[0]), StringName(parts[1]))
		_switches[key].select(1 if on else 0)
	_quality.select(Settings.get_int(&"video", &"quality_tier"))
	_language.select(_language_index())
	_syncing = false


func _language_index() -> int:
	var locale: String = Settings.get_string(&"interface", &"locale")
	if locale.is_empty():
		locale = TranslationServer.get_locale()
	for index: int in LOCALES.size():
		if locale.begins_with(LOCALES[index]):
			return index
	return 0


func _rest() -> Vector2:
	var view: Vector2 = size if size != Vector2.ZERO else get_viewport_rect().size
	var tall: float = _list.get_combined_minimum_size().y
	return Vector2(LEFT, maxf((view.y - tall) * 0.5, 24.0)).round()


func _after_close() -> void:
	visible = false
	_submit_line.reset()
	closed.emit()


func _write(section: StringName, key: StringName, value: Variant) -> void:
	if _syncing:
		return
	_writing = true
	Settings.set_value(section, key, value)
	_writing = false


func _on_slider_changed(value: float, section: StringName, key: StringName) -> void:
	_write(section, key, value)


func _on_switch_selected(index: int, section: StringName, key: StringName) -> void:
	_write(section, key, index == 1)


func _on_quality_selected(index: int) -> void:
	_write(&"video", &"quality_tier", index)


func _on_language_selected(index: int) -> void:
	_write(&"interface", &"locale", LOCALES[index])


func _on_reset_chosen() -> void:
	Settings.reset_to_defaults()
	_sync_from_settings()


func _on_settings_changed(_changed_section: StringName, _changed_key: StringName) -> void:
	if not _syncing and not _writing:
		_sync_from_settings()
