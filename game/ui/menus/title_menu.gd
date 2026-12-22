class_name TitleMenu
extends Control
## The start screen (doc 20 §4). A live 3D scene fills the background slot, muted and
## darkened towards the left; until one is set, a still procedural room tone stands in.
## On the left the bureau's name in official type, the narrow English line and its seal;
## below, the menu is one duty approval form whose lines are 출근 / 이어서 근무 / 환경설정 /
## 퇴근. Choosing a line strikes a seal in its cell, and the choice is carried out once the
## seal has landed.
## [br][br]
## The App shell connects [signal start_requested] and [signal quit_requested];
## [signal continue_requested] falls back to [signal start_requested] while nothing listens.

## The player chose 출근.
signal start_requested
## The player chose 이어서 근무 (only offered when save slot 0 exists).
signal continue_requested
## The player chose 퇴근.
signal quit_requested

## Lines of the form, in order.
enum Item { START, CONTINUE, SETTINGS, QUIT }

## Seconds between the seal and the choice being carried out.
const CHOICE_DELAY_S: float = 0.26
## How many times the protagonist has started a first day, today included.
const FIRST_SHIFT_COUNT: int = 1848
## Save slot that 이어서 근무 continues.
const CONTINUE_SLOT: int = 0
## Width of the approval form.
const FORM_WIDTH: float = 600.0
## Left edge of the title block and the form.
const LEFT: float = 132.0
const ITEM_KEYS: Array[String] = [
	"menu.title.start", "menu.title.continue", "menu.title.settings", "menu.title.quit"
]

## A scene to show in the background slot (for example the lobby); empty uses the still
## room tone.
@export var background_scene: PackedScene

var _slot: SubViewport
var _slot_view: SubViewportContainer
var _backdrop: ColorRect
var _mute: ColorRect
var _shade: TextureRect
var _rows: Array[FormRow] = []
var _settings: SettingsMenu
var _busy: bool = false
var _shift_count: int = FIRST_SHIFT_COUNT


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	UiText.ensure_translations()
	if theme == null:
		theme = UiStyle.theme()
	_build_background()
	_build_title()
	_build_form()
	_settings = SettingsMenu.new()
	_settings.closed.connect(_on_settings_closed)
	add_child(_settings)
	if background_scene != null:
		set_background(background_scene.instantiate())
	focus_first()
	resized.connect(_layout)
	_layout()


## Puts [param scene] (a 3D scene with its own camera) in the background slot, replacing
## whatever was there.
func set_background(scene: Node) -> void:
	for child: Node in _slot.get_children():
		_slot.remove_child(child)
		child.queue_free()
	_slot.add_child(scene)
	_slot_view.visible = true
	_mute.visible = true
	_backdrop.visible = false


## The viewport behind the menu that the background scene renders in.
func background_viewport() -> SubViewport:
	return _slot


## Gives the focus to the first line that can be chosen.
func focus_first() -> void:
	for line: FormRow in _rows:
		if not line.disabled:
			line.grab_focus()
			return


## The form line for [param item].
func row(item: Item) -> FormRow:
	return _rows[int(item)]


## Chooses [param item] as if the player had: the seal is struck and, after it lands, the
## matching signal is emitted (or the settings form opens).
func choose(item: Item) -> void:
	_rows[int(item)].choose()


## Lifts every seal and returns the focus to the form (after a choice was not followed
## through, for example the game failed to start).
func reset() -> void:
	_busy = false
	for line: FormRow in _rows:
		line.reset()
		line.set_locked(false)
	focus_first()


## Sets how many first days there have been, today included. It rises by one each time the
## wearer dies of age and a new employee is assigned (P37): 1,848 becomes 1,849.
func set_shift_count(count: int) -> void:
	_shift_count = maxi(count, 1)
	if not _rows.is_empty():
		_write_note()


## The number on the 이어서 근무 line ([method set_shift_count]).
func shift_count() -> int:
	return _shift_count


## The settings form the title opens.
func settings_menu() -> SettingsMenu:
	return _settings


func _build_background() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop_material: ShaderMaterial = ShaderMaterial.new()
	backdrop_material.shader = load("res://ui/shaders/backdrop.gdshader") as Shader
	_backdrop.material = backdrop_material
	add_child(_backdrop)
	_slot_view = SubViewportContainer.new()
	_slot_view.name = "BackgroundSlot"
	_slot_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slot_view.stretch = true
	_slot_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_view.visible = false
	add_child(_slot_view)
	_slot = SubViewport.new()
	_slot.own_world_3d = true
	_slot.handle_input_locally = false
	_slot.audio_listener_enable_3d = false
	_slot_view.add_child(_slot)
	_mute = UiBuild.dimmer(0.34, 0.8)
	_mute.visible = false
	add_child(_mute)
	_shade = TextureRect.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(UiStyle.INK, 0.86))
	gradient.set_color(1, Color(UiStyle.INK, 0.0))
	gradient.add_point(0.32, Color(UiStyle.INK, 0.62))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.5)
	texture.fill_to = Vector2(0.72, 0.5)
	texture.width = 256
	texture.height = 4
	_shade.texture = texture
	add_child(_shade)


func _build_title() -> void:
	var block: HBoxContainer = UiBuild.hbox(30)
	block.name = "TitleBlock"
	block.position = Vector2(LEFT, 120.0)
	add_child(block)
	var words: VBoxContainer = UiBuild.vbox(4)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	block.add_child(words)
	var heading: Label = UiBuild.label("menu.title.heading", &"DisplayLabel")
	heading.add_theme_font_size_override(&"font_size", 92)
	words.add_child(heading)
	var english: Label = UiBuild.label("menu.title.subtitle", &"TrackedLabel")
	english.add_theme_font_size_override(&"font_size", UiStyle.SIZE_BODY)
	words.add_child(english)
	var seal: BureauSeal = BureauSeal.new()
	seal.seal_size = 148.0
	seal.ink_color = Color(UiStyle.STAMP_RED, 0.9)
	seal.ink_seed = 5.0
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.rotation = deg_to_rad(-7.0)
	block.add_child(seal)


func _build_form() -> void:
	var form: BureauPanel = BureauPanel.new()
	form.name = "Form"
	form.surface = BureauPanel.Surface.PAPER
	form.grain_seed = 47.0
	form.shadow_px = 30.0
	form.padding = Vector4(40.0, 34.0, 40.0, 28.0)
	form.custom_minimum_size = Vector2(FORM_WIDTH, 0.0)
	form.position = Vector2(LEFT, 400.0)
	add_child(form)
	var column: VBoxContainer = UiBuild.vbox(0)
	form.add_child(column)
	var header: HBoxContainer = UiBuild.hbox(12)
	var names: VBoxContainer = UiBuild.vbox(2)
	names.add_child(UiBuild.label("menu.title.form", &"PrintHeadingLabel"))
	names.add_child(UiBuild.label("menu.title.form_sub", &"PrintTrackedLabel"))
	header.add_child(names)
	header.add_child(UiBuild.spacer())
	var number: Label = UiBuild.label("menu.title.form_no", &"PrintCaptionLabel")
	number.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(number)
	column.add_child(header)
	column.add_child(_gap(12.0))
	column.add_child(UiBuild.rule(UiStyle.PRINT, 2.0))
	column.add_child(_column_heads())
	column.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
	for index: int in ITEM_KEYS.size():
		var line: FormRow = FormRow.new()
		line.number = "%02d" % (index + 1)
		line.text_key = ITEM_KEYS[index]
		line.chosen.connect(_on_row_chosen.bind(index as Item))
		column.add_child(line)
		_rows.append(line)
	_write_note()
	_rows[Item.CONTINUE].disabled = not SaveGame.has_slot(CONTINUE_SLOT)
	column.add_child(_gap(20.0))
	column.add_child(_hints())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _rows.is_empty():
		_write_note()


func _write_note() -> void:
	var count: String = UiFormat.thousands(_shift_count)
	_rows[Item.CONTINUE].note = tr("menu.title.first_shift").format({"count": count})


func _column_heads() -> Control:
	var heads: HBoxContainer = UiBuild.hbox(18)
	heads.custom_minimum_size = Vector2(0.0, 30.0)
	var spacer: Control = _gap(0.0, 40.0)
	heads.add_child(spacer)
	var item: Label = UiBuild.label("menu.title.column_item", &"PrintTrackedLabel")
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heads.add_child(item)
	var sign_head: Label = UiBuild.label("menu.title.column_sign", &"PrintTrackedLabel")
	sign_head.custom_minimum_size = Vector2(FormRow.CELL_SIZE.x, 0.0)
	sign_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heads.add_child(sign_head)
	return heads


func _hints() -> Control:
	var hints: HBoxContainer = UiBuild.hbox(10)
	var keys: Array[String] = ["↑↓", "Enter"]
	var texts: Array[String] = ["menu.title.hint_select", "menu.title.hint_approve"]
	for index: int in keys.size():
		var cap: KeyCap = KeyCap.new()
		cap.label = keys[index]
		cap.tint = UiStyle.PRINT
		cap.fill = Color(UiStyle.PRINT, 0.05)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hints.add_child(cap)
		var text: Label = UiBuild.label(texts[index], &"PrintCaptionLabel")
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hints.add_child(text)
		if index == 0:
			hints.add_child(_gap(0.0, 12.0))
	hints.add_child(UiBuild.spacer())
	# The form's filing code, printed in the same bars the T-01 measures in.
	var mark: BarcodeMark = BarcodeMark.new()
	mark.name = "FilingMark"
	mark.code_seed = FIRST_SHIFT_COUNT
	mark.bars_size = Vector2(148.0, 22.0)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hints.add_child(mark)
	return hints


func _gap(height: float, width: float = 0.0) -> Control:
	var gap: Control = Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(width, height)
	return gap


func _layout() -> void:
	# The title block and form keep to the left third, centred vertically together.
	var view: Vector2 = size if size != Vector2.ZERO else get_viewport_rect().size
	var block: Control = get_node(^"TitleBlock") as Control
	var form: Control = get_node(^"Form") as Control
	var block_height: float = block.get_combined_minimum_size().y
	var form_height: float = form.get_combined_minimum_size().y
	var total: float = block_height + 48.0 + form_height
	var top: float = maxf((view.y - total) * 0.5, 48.0)
	block.position = Vector2(LEFT, top).round()
	form.position = Vector2(LEFT, top + block_height + 48.0).round()


func _on_row_chosen(item: Item) -> void:
	if _busy:
		return
	_busy = true
	for line: FormRow in _rows:
		line.set_locked(true)
	get_tree().create_timer(CHOICE_DELAY_S).timeout.connect(_carry_out.bind(item))


func _carry_out(item: Item) -> void:
	match item:
		Item.START:
			start_requested.emit()
		Item.CONTINUE:
			if continue_requested.get_connections().is_empty():
				start_requested.emit()
			else:
				continue_requested.emit()
		Item.SETTINGS:
			_settings.open()
		Item.QUIT:
			quit_requested.emit()


func _on_settings_closed() -> void:
	_busy = false
	for line: FormRow in _rows:
		line.set_locked(false)
	_rows[Item.SETTINGS].reset()
	_rows[Item.SETTINGS].grab_focus()
