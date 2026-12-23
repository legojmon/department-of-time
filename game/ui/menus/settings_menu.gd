class_name SettingsMenu
extends Control
## The settings request form: one form on a clipboard over the blurred screen with four sections
## (화면, 소리, 조작, 표시). Every field writes to the [code]Settings[/code] autoload as soon
## as it changes, so the effect shows at once (quality emits [code]quality_changed[/code]
## through Settings, the UI scale and language apply live). Closing submits the form: the
## settings are saved to disk and [signal closed] follows.
## [br][br]
## Esc, the pause key or the submit button close it; up and down move between fields, left
## and right adjust the field with focus.

## Emitted after the form has closed and the settings are saved.
signal closed

## Width of the sheet.
const SHEET_WIDTH: float = 1080.0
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
var _board: Control
var _sheet: DutyBoard
var _quality: TickChoice
var _language: TickChoice
var _sliders: Dictionary[StringName, GaugeSlider] = {}
var _switches: Dictionary[StringName, TickChoice] = {}
var _focus_chain: Array[Control] = []
var _reset_button: Button
var _submit_button: Button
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


func _process(delta: float) -> void:
	if not _open:
		return
	var view: Vector2 = size.max(Vector2.ONE)
	var target: Vector2 = ((get_local_mouse_position() / view - Vector2(0.5, 0.5)) * 2.0).clamp(
		-Vector2.ONE, Vector2.ONE
	)
	_sheet.lean = _sheet.lean.lerp(target, 1.0 - exp(-delta * 3.0))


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
	var rest: Vector2 = _board_rest()
	_board.position = rest + Vector2(0.0, 36.0)
	_board.modulate.a = 0.0
	_dim.modulate.a = 0.0
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_dim, ^"modulate:a", 1.0, UiStyle.MOTION_BASE)
	_motion.tween_property(_board, ^"modulate:a", 1.0, UiStyle.MOTION_FAST)
	_motion.tween_property(_board, ^"position", rest, UiStyle.MOTION_SLOW)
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
	_motion.tween_property(_board, ^"modulate:a", 0.0, UiStyle.MOTION_BASE)
	_motion.tween_property(
		_board, ^"position", _board_rest() + Vector2(0.0, 24.0), UiStyle.MOTION_BASE
	)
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
	_dim = DutyBoard.backdrop()
	add_child(_dim)
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	_sheet = DutyBoard.new()
	_sheet.grain_seed = 31.0
	_sheet.padding = Vector4(60.0, 66.0, 60.0, 40.0)
	_sheet.custom_minimum_size = Vector2(SHEET_WIDTH, 0.0)
	_board.add_child(_sheet)
	var column: VBoxContainer = UiBuild.vbox(0)
	_sheet.add_child(column)
	column.add_child(_build_header())
	var heavy: HairRule = UiBuild.rule(UiStyle.PRINT, 2.0)
	column.add_child(heavy)
	column.add_child(_gap(26.0))
	var sections: HBoxContainer = UiBuild.hbox(64)
	column.add_child(sections)
	var left: VBoxContainer = UiBuild.vbox(30)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_child(left)
	var right: VBoxContainer = UiBuild.vbox(30)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_child(right)
	_build_video(left)
	_build_controls(left)
	_build_audio(right)
	_build_interface(right)
	column.add_child(_gap(34.0))
	column.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
	column.add_child(_gap(18.0))
	column.add_child(_build_footer())
	var seal: BureauSeal = BureauSeal.new()
	seal.seal_size = 220.0
	seal.ink_color = Color(UiStyle.PRINT, 0.06)
	seal.rotation = deg_to_rad(9.0)
	seal.position = Vector2(SHEET_WIDTH - 300.0, 18.0)
	_board.add_child(seal)


func _build_header() -> Control:
	var header: HBoxContainer = UiBuild.hbox(16)
	var names: VBoxContainer = UiBuild.vbox(2)
	names.add_child(UiBuild.label("menu.settings.heading", &"PrintTitleLabel"))
	names.add_child(UiBuild.label("menu.settings.sub", &"PrintTrackedLabel"))
	header.add_child(names)
	header.add_child(UiBuild.spacer())
	var number: Label = UiBuild.label("menu.settings.form_no", &"PrintCaptionLabel")
	number.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(number)
	var holder: VBoxContainer = UiBuild.vbox(0)
	holder.add_child(header)
	holder.add_child(_gap(14.0))
	return holder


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
	_language = TickChoice.new()
	_language.set_options(LANGUAGE_KEYS)
	_language.selected.connect(_on_language_selected)
	_field(section, "menu.settings.language", _language)


func _build_footer() -> Control:
	var footer: HBoxContainer = UiBuild.hbox(10)
	var keys: Array[String] = ["←→", "Esc"]
	var texts: Array[String] = ["menu.settings.hint_adjust", "menu.settings.hint_close"]
	for index: int in keys.size():
		var cap: KeyCap = KeyCap.new()
		cap.label = keys[index]
		cap.tint = UiStyle.PRINT
		cap.fill = Color(UiStyle.PRINT, 0.05)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		footer.add_child(cap)
		var text: Label = UiBuild.label(texts[index], &"PrintCaptionLabel")
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		footer.add_child(text)
		if index == 0:
			footer.add_child(_gap(0.0, 14.0))
	footer.add_child(UiBuild.spacer())
	_reset_button = _button("menu.settings.reset")
	_reset_button.pressed.connect(_on_reset_pressed)
	footer.add_child(_reset_button)
	_submit_button = _button("menu.settings.submit")
	_submit_button.pressed.connect(close)
	footer.add_child(_submit_button)
	return footer


func _section(parent: VBoxContainer, title_key: String) -> VBoxContainer:
	var section: VBoxContainer = UiBuild.vbox(10)
	parent.add_child(section)
	var title: Label = UiBuild.label(title_key, &"PrintTrackedLabel")
	section.add_child(title)
	section.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
	return section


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


func _button(text_key: String) -> Button:
	var button: Button = Button.new()
	button.text = text_key
	button.theme_type_variation = &"PrintButton"
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_entered.connect(button.grab_focus)
	return button


func _gap(height: float, width: float = 0.0) -> Control:
	var gap: Control = Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(width, height)
	return gap


func _link_focus() -> void:
	_focus_chain.append(_reset_button)
	_focus_chain.append(_submit_button)
	var count: int = _focus_chain.size()
	for index: int in count:
		var field: Control = _focus_chain[index]
		var previous: Control = _focus_chain[posmod(index - 1, count)]
		var next: Control = _focus_chain[posmod(index + 1, count)]
		field.focus_neighbor_top = field.get_path_to(previous)
		field.focus_neighbor_bottom = field.get_path_to(next)
		field.focus_previous = field.get_path_to(previous)
		field.focus_next = field.get_path_to(next)
	_reset_button.focus_neighbor_right = _reset_button.get_path_to(_submit_button)
	_submit_button.focus_neighbor_left = _submit_button.get_path_to(_reset_button)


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


func _board_rest() -> Vector2:
	var view: Vector2 = size if size != Vector2.ZERO else get_viewport_rect().size
	var sheet_size: Vector2 = _sheet.get_combined_minimum_size()
	return ((view - sheet_size) * 0.5).round()


func _after_close() -> void:
	visible = false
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


func _on_reset_pressed() -> void:
	Settings.reset_to_defaults()
	_sync_from_settings()


func _on_settings_changed(_changed_section: StringName, _changed_key: StringName) -> void:
	if not _syncing and not _writing:
		_sync_from_settings()
