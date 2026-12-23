class_name TitleMenu
extends Control
## The start screen (doc 20 §4). A live 3D scene fills the background slot ([TitleScene], the
## frozen street); until one is set, a still procedural room tone stands in. On the left the
## bureau's name in official type and the narrow English line; below, on a clipboard, one duty
## approval form whose lines are 출근 / 이어서 근무 / 환경설정 / 퇴근. Choosing a line strikes
## a seal in its cell, and the choice is carried out once the seal has landed.
## [br][br]
## 출근 does one thing more: as the seal lands, time runs in the street for
## [constant RUN_S], and the screen cuts to black before the game is asked for.
## [br][br]
## The street answers: each line of the form moves something in it while it is looked at, and
## the things in view ([TitleSpot]) can be pointed at, clicked, or reached with the keyboard
## (right from the form, then left and right).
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
## Seconds the rain falls after 출근, starting as the seal lands.
const RUN_S: float = 0.62
## How many times the protagonist has started a first day, today included.
const FIRST_SHIFT_COUNT: int = 1848
## Save slot that 이어서 근무 continues.
const CONTINUE_SLOT: int = 0
## Width of the approval form.
const FORM_WIDTH: float = 580.0
## Space between the lettering and the form; the clipboard's head stands in it.
const FORM_GAP: float = 92.0
## Left edge of the title block and the form.
const LEFT: float = 124.0
## Pixels of the 3D picture for each pixel of the window, by quality tier.
const RENDER_SCALES: Array[float] = [0.67, 1.0, 1.0]
const RENDER_MSAA: Array[Viewport.MSAA] = [
	Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X
]
## Shift of the lettering against the picture as the pointer moves, in interface pixels.
const LETTER_SHIFT: Vector2 = Vector2(-3.0, -2.0)
const ITEM_KEYS: Array[String] = [
	"menu.title.start", "menu.title.continue", "menu.title.settings", "menu.title.quit"
]

## What each line does, in plain words; 이어서 근무 carries the count of first days instead.
const NOTE_KEYS: Array[String] = [
	"menu.title.start_note", "", "menu.title.settings_note", "menu.title.quit_note"
]
## Names of the things that can be touched, for screen readers, by [enum TitleScene.Spot].
const SPOT_KEYS: Array[String] = [
	"menu.title.spot_lamp",
	"menu.title.spot_sheet",
	"menu.title.spot_sign",
	"menu.title.spot_water",
	"menu.title.spot_person",
	"menu.title.spot_rain",
	"menu.title.spot_clock",
]

## The scene shown in the background slot; empty uses the still room tone.
@export var background_scene: PackedScene

var _slot: SubViewport
var _slot_view: TextureRect
var _scene: TitleScene
var _backdrop: ColorRect
var _cut: ColorRect
var _form: DutyBoard
var _heading: Control
var _heading_rest: Vector2 = Vector2.ZERO
var _lean: Vector2 = Vector2.ZERO
var _rows: Array[FormRow] = []
var _settings: SettingsMenu
var _busy: bool = false
var _spots: Array[TitleSpot] = []
var _welcomed: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	UiText.ensure_translations()
	if theme == null:
		theme = UiStyle.theme()
	_build_background()
	_build_spots()
	_build_title()
	_build_form()
	_link_focus()
	_settings = SettingsMenu.new()
	_settings.closed.connect(_on_settings_closed)
	add_child(_settings)
	_cut = ColorRect.new()
	_cut.name = "Cut"
	_cut.color = Color.BLACK
	_cut.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cut.visible = false
	add_child(_cut)
	if background_scene != null:
		set_background(background_scene.instantiate())
	focus_first()
	_welcomed = true
	resized.connect(_layout)
	get_viewport().size_changed.connect(_size_slot)
	Events.quality_changed.connect(_on_quality_changed)
	_layout()


func _process(delta: float) -> void:
	# The eye follows the pointer a little: paper, board and street shift by their depth.
	var view: Vector2 = size.max(Vector2.ONE)
	var target: Vector2 = ((get_local_mouse_position() / view - Vector2(0.5, 0.5)) * 2.0).clamp(
		-Vector2.ONE, Vector2.ONE
	)
	_lean = _lean.lerp(target, 1.0 - exp(-delta * 3.0))
	_form.lean = _lean
	_heading.position = _heading_rest + (_lean * LETTER_SHIFT).round()
	if _scene != null:
		_scene.pointer = target
		_place_spots()


## Touching the street itself: drops give way to the pointer, wet ground keeps a ring.
func _gui_input(event: InputEvent) -> void:
	if _scene == null or _busy:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_scene.tap(_in_scene(button.position))


func _input(event: InputEvent) -> void:
	if _scene == null or _settings.is_open():
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		var here: Vector2 = get_local_mouse_position()
		if not _form.get_rect().has_point(here):
			_scene.brush(_in_scene(here), motion.velocity / maxf(size.y, 1.0))
	elif event.is_pressed():
		_scene.stir()


## Puts [param scene] (a 3D scene with its own camera) in the background slot, replacing
## whatever was there.
func set_background(scene: Node) -> void:
	for child: Node in _slot.get_children():
		_slot.remove_child(child)
		child.queue_free()
	_scene = scene as TitleScene
	_slot.add_child(scene)
	_slot_view.visible = true
	_backdrop.visible = false
	_size_slot()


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


## The spot over [param thing] in the street.
func spot(thing: TitleScene.Spot) -> TitleSpot:
	return _spots[int(thing)]


## Chooses [param item] as if the player had: the seal is struck and, after it lands, the
## matching signal is emitted (or the settings form opens).
func choose(item: Item) -> void:
	_rows[int(item)].choose()


## Lifts every seal and returns the focus to the form (after a choice was not followed
## through, for example the game failed to start).
func reset() -> void:
	_busy = false
	_cut.visible = false
	for line: FormRow in _rows:
		line.reset()
		line.set_locked(false)
	_set_spots_active(true)
	focus_first()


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
	_slot = SubViewport.new()
	_slot.own_world_3d = true
	_slot.handle_input_locally = false
	_slot.audio_listener_enable_3d = false
	_slot.positional_shadow_atlas_size = 0
	add_child(_slot)
	# Not a SubViewportContainer: that one renders at the interface's 1080 lines whatever the
	# window has. Here the picture gets the window's own pixels (see _size_slot).
	_slot_view = TextureRect.new()
	_slot_view.name = "BackgroundSlot"
	_slot_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slot_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_slot_view.stretch_mode = TextureRect.STRETCH_SCALE
	_slot_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_view.texture = _slot.get_texture()
	var frame: ShaderMaterial = ShaderMaterial.new()
	frame.shader = load("res://ui/menus/board/title_frame.gdshader") as Shader
	_slot_view.material = frame
	_slot_view.visible = false
	add_child(_slot_view)


## Renders the picture at the window's own resolution, scaled by the quality tier.
func _size_slot() -> void:
	var stretch: Vector2 = get_viewport().get_stretch_transform().get_scale()
	var pixels: Vector2i = Vector2i((size * stretch).round()).max(Vector2i(2, 2))
	var tier: int = clampi(Settings.get_int(&"video", &"quality_tier"), 0, 2)
	_slot.size = pixels
	_slot.scaling_3d_scale = RENDER_SCALES[tier]
	_slot.msaa_3d = RENDER_MSAA[tier]


func _on_quality_changed(_tier: int) -> void:
	_size_slot()


func _build_spots() -> void:
	for thing: int in SPOT_KEYS.size():
		var touch: TitleSpot = TitleSpot.new()
		touch.name = "Spot%d" % thing
		touch.accessibility_name = SPOT_KEYS[thing]
		touch.attended.connect(_on_spot_attended.bind(thing as TitleScene.Spot))
		touch.used.connect(_on_spot_used.bind(thing as TitleScene.Spot))
		add_child(touch)
		_spots.append(touch)
	# Ground and drops are met by the pointer directly; these two only take the focus.
	for thing: TitleScene.Spot in [TitleScene.Spot.WATER, TitleScene.Spot.RAIN]:
		_spots[int(thing)].mouse_filter = Control.MOUSE_FILTER_IGNORE


## Up and down stay on the form; right leaves it for the street, where left and right go from
## thing to thing and lead back.
func _link_focus() -> void:
	var count: int = _rows.size()
	_rows[0].focus_neighbor_top = _rows[0].get_path_to(_rows[count - 1])
	_rows[count - 1].focus_neighbor_bottom = _rows[count - 1].get_path_to(_rows[0])
	for index: int in count:
		_rows[index].focus_neighbor_right = _rows[index].get_path_to(_spots[0])
		_rows[index].focus_neighbor_left = _rows[index].get_path_to(_spots[_spots.size() - 1])
		_rows[index].focus_entered.connect(_on_row_attended.bind(index as Item, true))
		_rows[index].focus_exited.connect(_on_row_attended.bind(index as Item, false))
	for index: int in _spots.size():
		var touch: TitleSpot = _spots[index]
		var before: Control = _rows[0]
		if index > 0:
			before = _spots[index - 1]
		var after: Control = _rows[0]
		if index + 1 < _spots.size():
			after = _spots[index + 1]
		touch.focus_neighbor_left = touch.get_path_to(before)
		touch.focus_neighbor_top = touch.focus_neighbor_left
		touch.focus_previous = touch.focus_neighbor_left
		touch.focus_neighbor_right = touch.get_path_to(after)
		touch.focus_neighbor_bottom = touch.focus_neighbor_right
		touch.focus_next = touch.focus_neighbor_right
	_rows[count - 1].focus_next = _rows[count - 1].get_path_to(_spots[0])
	_rows[0].focus_previous = _rows[0].get_path_to(_spots[_spots.size() - 1])


func _place_spots() -> void:
	for thing: int in _spots.size():
		var part: Rect2 = _scene.spot_rect(thing as TitleScene.Spot)
		var area: Rect2 = Rect2(part.position * size, part.size * size)
		if not area.is_equal_approx(_spots[thing].get_rect()):
			_spots[thing].position = area.position
			_spots[thing].size = area.size


func _set_spots_active(active: bool) -> void:
	for touch: TitleSpot in _spots:
		touch.set_active(active)
	for thing: TitleScene.Spot in [TitleScene.Spot.WATER, TitleScene.Spot.RAIN]:
		_spots[int(thing)].mouse_filter = Control.MOUSE_FILTER_IGNORE


## A point of the menu in pixels of the picture.
func _in_scene(point: Vector2) -> Vector2:
	return point / size.max(Vector2.ONE) * Vector2(_slot.size)


func _on_spot_attended(here: bool, thing: TitleScene.Spot) -> void:
	if _scene != null:
		_scene.attend(thing, here)


func _on_spot_used(thing: TitleScene.Spot) -> void:
	if _scene != null:
		_scene.use(thing)


## Each line has its counterpart in the street: the rain slips for 출근, the clock strains to
## go on for 이어서 근무, the lamp is tried for 환경설정, the stop sign swings for 퇴근.
func _on_row_attended(item: Item, here: bool) -> void:
	# The first line has the focus when the title opens; nobody has touched anything yet.
	if _scene == null or not _welcomed:
		return
	_scene.stir()
	match item:
		Item.START:
			if here:
				_scene.slip()
		Item.CONTINUE:
			if here:
				_scene.parts().strain_clock()
		Item.SETTINGS:
			_scene.parts().hold_lamp(here)
		Item.QUIT:
			if here:
				_scene.parts().push_sign(0.8)


func _build_title() -> void:
	var words: VBoxContainer = UiBuild.vbox(6)
	words.name = "TitleBlock"
	words.position = Vector2(LEFT, 120.0)
	add_child(words)
	_heading = words
	var heading: Label = UiBuild.label("menu.title.heading", &"DisplayLabel")
	heading.add_theme_font_size_override(&"font_size", 96)
	words.add_child(heading)
	var english: Label = UiBuild.label("menu.title.subtitle", &"TrackedLabel")
	english.add_theme_font_size_override(&"font_size", UiStyle.SIZE_BODY)
	UiBuild.tint(english, Color(UiStyle.PAPER, 0.62))
	words.add_child(english)


func _build_form() -> void:
	var form: DutyBoard = DutyBoard.new()
	form.name = "Form"
	form.grain_seed = 47.0
	form.padding = Vector4(38.0, 62.0, 38.0, 28.0)
	form.custom_minimum_size = Vector2(FORM_WIDTH, 0.0)
	form.position = Vector2(LEFT, 400.0)
	add_child(form)
	_form = form
	var column: VBoxContainer = UiBuild.vbox(0)
	form.add_child(column)
	var header: HBoxContainer = UiBuild.hbox(12)
	var names: VBoxContainer = UiBuild.vbox(2)
	names.add_child(UiBuild.label("menu.title.form", &"PrintHeadingLabel"))
	names.add_child(DutyBoard.small_print("menu.title.form_sub", &"PrintTrackedLabel"))
	header.add_child(names)
	header.add_child(UiBuild.spacer())
	var number: Label = DutyBoard.small_print("menu.title.form_no", &"PrintCaptionLabel")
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
		line.note = NOTE_KEYS[index]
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
	var count: String = UiFormat.thousands(FIRST_SHIFT_COUNT)
	_rows[Item.CONTINUE].note = tr("menu.title.first_shift").format({"count": count})


func _column_heads() -> Control:
	var heads: HBoxContainer = UiBuild.hbox(18)
	heads.custom_minimum_size = Vector2(0.0, 30.0)
	var spacer: Control = _gap(0.0, 40.0)
	heads.add_child(spacer)
	var item: Label = DutyBoard.small_print("menu.title.column_item", &"PrintTrackedLabel")
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heads.add_child(item)
	var sign_head: Label = DutyBoard.small_print("menu.title.column_sign", &"PrintTrackedLabel")
	sign_head.custom_minimum_size = Vector2(FormRow.CELL_SIZE.x, 0.0)
	sign_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heads.add_child(sign_head)
	return heads


func _hints() -> Control:
	var hints: HBoxContainer = UiBuild.hbox(10)
	var keys: KeyNote = KeyNote.new()
	keys.setup(
		["↑↓", "Enter", "→"],
		["menu.title.hint_select", "menu.title.hint_approve", "menu.title.hint_street"]
	)
	hints.add_child(keys)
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
	var total: float = block_height + FORM_GAP + form_height
	var top: float = maxf((view.y - total) * 0.5, 48.0)
	_heading_rest = Vector2(LEFT, top).round()
	block.position = _heading_rest
	form.position = Vector2(LEFT, top + block_height + FORM_GAP).round()
	_size_slot()


func _on_row_chosen(item: Item) -> void:
	if _busy:
		return
	_busy = true
	for line: FormRow in _rows:
		line.set_locked(true)
	_set_spots_active(false)
	if item == Item.START and _scene != null:
		get_tree().create_timer(UiStyle.MOTION_STAMP).timeout.connect(_scene.run_time.bind(RUN_S))
		_scene.time_ran.connect(_cut_to_game, CONNECT_ONE_SHOT)
		return
	get_tree().create_timer(CHOICE_DELAY_S).timeout.connect(_carry_out.bind(item))


## The rain has stopped again: black, then the game.
func _cut_to_game() -> void:
	_cut.visible = true
	_carry_out(Item.START)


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
			_put_away(true)
			_settings.open()
		Item.QUIT:
			quit_requested.emit()


## Takes the title and its form off the picture while another form lies on it.
func _put_away(away: bool) -> void:
	var fade: Tween = create_tween().set_parallel()
	for part: Control in [_form, _heading]:
		fade.tween_property(part, ^"modulate:a", 0.0 if away else 1.0, UiStyle.MOTION_BASE)


func _on_settings_closed() -> void:
	_put_away(false)
	_busy = false
	for line: FormRow in _rows:
		line.set_locked(false)
	_set_spots_active(true)
	_rows[Item.SETTINGS].reset()
	_rows[Item.SETTINGS].grab_focus()
