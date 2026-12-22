class_name PauseMenu
extends Control
## The pause screen: the room blurs and dims behind a small paper slip, "근무 중단", that
## names the room on hold and offers 근무 재개 / 교육실 처음부터 / 환경설정 / 조퇴 (doc 20 §4)
## as lines of the same kind of form as the title. A seal is struck on the chosen line before
## the choice is carried out.
## [br][br]
## The App shell connects [signal resume_requested] and [signal quit_to_title_requested] and
## resumes on the pause key itself; while the settings form is open, the pause key closes
## that form instead. 교육실 처음부터 (P34) asks through [signal restart_stage_requested]; the
## line is ruled out while nothing is connected to that signal when the slip is shown, so it
## never offers something that would not happen.

## The player chose 근무 재개.
signal resume_requested
## The player chose 교육실 처음부터 (P34): put the stage back in its entry state, with the
## objects that were carried out or struck off, and resume.
signal restart_stage_requested
## The player chose 조퇴.
signal quit_to_title_requested

## Lines of the slip, in order.
enum Item { RESUME, RESTART, SETTINGS, QUIT }

## Seconds between the seal and the choice being carried out.
const CHOICE_DELAY_S: float = 0.22
## Width of the slip.
const SLIP_WIDTH: float = 560.0
const ITEM_KEYS: Array[String] = [
	"menu.pause.resume", "menu.pause.restart", "menu.pause.settings", "menu.pause.quit"
]

var _dim: ColorRect
var _slip_holder: Control
var _slip: BureauPanel
var _place: Label
var _rows: Array[FormRow] = []
var _settings: SettingsMenu
var _busy: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	UiText.ensure_translations()
	if theme == null:
		theme = UiStyle.theme()
	_dim = UiBuild.dimmer(0.56, 3.0)
	add_child(_dim)
	_build_slip()
	_settings = SettingsMenu.new()
	_settings.closed.connect(_on_settings_closed)
	add_child(_settings)
	show_place(_current_place())
	resized.connect(_layout)
	_slip.resized.connect(_layout)
	_layout()
	_rows[Item.RESUME].grab_focus()
	_dim.modulate.a = 0.0
	UiMotion.fade(_dim, 1.0, UiStyle.MOTION_BASE)
	UiMotion.slide_in(_slip, Vector2(0.0, 28.0), UiStyle.MOTION_SLOW)


## Shows [param place] (already translated, for example "B1 · 제1교육실") under the heading;
## empty hides the line.
func show_place(place: String) -> void:
	_place.text = place
	_place.visible = not place.is_empty()


## The slip line for [param item].
func row(item: Item) -> FormRow:
	return _rows[int(item)]


## Chooses [param item] as if the player had.
func choose(item: Item) -> void:
	_rows[int(item)].choose()


## The settings form the slip opens.
func settings_menu() -> SettingsMenu:
	return _settings


func _build_slip() -> void:
	_slip_holder = Control.new()
	_slip_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slip_holder)
	_slip = BureauPanel.new()
	_slip.surface = BureauPanel.Surface.PAPER
	_slip.grain_seed = 63.0
	_slip.shadow_px = 30.0
	_slip.band_px = 10.0
	_slip.padding = Vector4(40.0, 40.0, 40.0, 30.0)
	_slip.custom_minimum_size = Vector2(SLIP_WIDTH, 0.0)
	_slip_holder.add_child(_slip)
	var column: VBoxContainer = UiBuild.vbox(0)
	_slip.add_child(column)
	var header: HBoxContainer = UiBuild.hbox(12)
	header.add_child(UiBuild.label("menu.pause.heading", &"PrintTitleLabel"))
	header.add_child(UiBuild.spacer())
	var sub: Label = UiBuild.label("menu.pause.sub", &"PrintTrackedLabel")
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(sub)
	column.add_child(header)
	_place = UiBuild.value_label("", &"PrintCaptionLabel")
	column.add_child(_place)
	column.add_child(_gap(14.0))
	column.add_child(UiBuild.rule(UiStyle.PRINT, 2.0))
	for index: int in ITEM_KEYS.size():
		var line: FormRow = FormRow.new()
		line.number = "%02d" % (index + 1)
		line.text_key = ITEM_KEYS[index]
		line.chosen.connect(_on_row_chosen.bind(index as Item))
		column.add_child(line)
		_rows.append(line)
	_rows[Item.RESTART].note = tr("menu.pause.restart_note")
	_rows[Item.RESTART].disabled = restart_stage_requested.get_connections().is_empty()
	column.add_child(_gap(14.0))
	var note: Label = UiBuild.label("menu.pause.note", &"PrintCaptionLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)
	column.add_child(_gap(16.0))
	column.add_child(_hints())
	var count: int = _rows.size()
	for index: int in count:
		var line: FormRow = _rows[index]
		line.focus_neighbor_top = line.get_path_to(_rows[posmod(index - 1, count)])
		line.focus_neighbor_bottom = line.get_path_to(_rows[posmod(index + 1, count)])


func _hints() -> Control:
	var hints: HBoxContainer = UiBuild.hbox(10)
	var keys: Array[String] = ["↑↓", "Enter", "Esc"]
	var texts: Array[String] = [
		"menu.title.hint_select", "menu.title.hint_approve", "menu.pause.resume"
	]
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
		if index < keys.size() - 1:
			hints.add_child(_gap(0.0, 12.0))
	return hints


func _gap(height: float, width: float = 0.0) -> Control:
	var gap: Control = Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(width, height)
	return gap


func _layout() -> void:
	var view: Vector2 = size if size != Vector2.ZERO else get_viewport_rect().size
	var slip_size: Vector2 = _slip.size
	_slip_holder.position = ((view - slip_size) * 0.5).round()


func _current_place() -> String:
	var stage: StageRoot = Stages.current()
	if stage == null:
		return ""
	var stage_def: StageDef = stage.definition()
	if stage_def == null:
		return ""
	var parts: PackedStringArray = []
	if not stage_def.floor_label.is_empty():
		parts.append(stage_def.floor_label)
	if not stage_def.department_key.is_empty():
		parts.append(tr(stage_def.department_key))
	if not stage_def.title_key.is_empty():
		parts.append(tr(stage_def.title_key))
	return " · ".join(parts)


func _on_row_chosen(item: Item) -> void:
	if _busy:
		return
	_busy = true
	for line: FormRow in _rows:
		line.set_locked(true)
	get_tree().create_timer(CHOICE_DELAY_S).timeout.connect(_carry_out.bind(item))


func _carry_out(item: Item) -> void:
	match item:
		Item.RESUME:
			resume_requested.emit()
		Item.RESTART:
			restart_stage_requested.emit()
		Item.SETTINGS:
			_settings.open()
		Item.QUIT:
			quit_to_title_requested.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _rows.is_empty():
		_rows[Item.RESTART].note = tr("menu.pause.restart_note")


func _on_settings_closed() -> void:
	_busy = false
	for line: FormRow in _rows:
		line.set_locked(false)
	_rows[Item.SETTINGS].reset()
	_rows[Item.SETTINGS].grab_focus()
