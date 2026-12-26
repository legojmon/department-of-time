class_name PauseMenu
extends Control
## The pause screen: the room goes out of focus behind a short list on the tube, 근무 재개 /
## 교육실 처음부터 / 환경설정 / 조퇴, under the name of the room on hold.
## [br][br]
## The App shell connects [signal resume_requested] and [signal quit_to_title_requested] and
## resumes on the pause key itself; while the settings are open, the pause key closes those
## instead. 교육실 처음부터 (P34) asks through [signal restart_stage_requested] and is faint
## while nothing listens to that signal, so it never offers what would not happen.

## The player chose 근무 재개.
signal resume_requested
## The player chose 교육실 처음부터.
signal restart_stage_requested
## The player chose 조퇴.
signal quit_to_title_requested

## Lines of the list, in order.
enum Item { RESUME, RESTART, SETTINGS, QUIT }

## Seconds between choosing and the choice being carried out.
const CHOICE_DELAY_S: float = 0.22
const LEFT: float = 124.0
const LIST_WIDTH: float = 620.0
const ITEM_KEYS: Array[String] = [
	"menu.pause.resume", "menu.pause.restart", "menu.pause.settings", "menu.pause.quit"
]
## What each line does, in plain words.
const NOTE_KEYS: Array[String] = [
	"menu.pause.resume_note",
	"menu.pause.restart_note",
	"menu.title.settings_note",
	"menu.pause.quit_note"
]

var _dim: ColorRect
var _tube: CanvasGroup
var _list: VBoxContainer
var _place: ScreenHeading
var _rows: Array[MenuLine] = []
var _settings: SettingsMenu
var _busy: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	UiText.ensure_translations()
	if theme == null:
		theme = UiStyle.theme()
	_dim = MenuBackdrop.make()
	add_child(_dim)
	_build_list()
	_settings = SettingsMenu.new()
	_settings.closed.connect(_on_settings_closed)
	add_child(_settings)
	show_place(_current_place())
	resized.connect(_lay_out)
	_list.minimum_size_changed.connect(_lay_out)
	_lay_out()
	_rows[Item.RESUME].grab_focus()
	_dim.modulate.a = 0.0
	UiMotion.fade(_dim, 1.0, UiStyle.MOTION_BASE)
	_tube.scale.y = 0.02
	_tube.position.y = _middle()
	var open: Tween = create_tween().set_parallel()
	open.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	open.tween_property(_tube, ^"scale:y", 1.0, UiStyle.MOTION_BASE)
	open.tween_property(_tube, ^"position:y", 0.0, UiStyle.MOTION_BASE)


## Shows [param place] (already translated, for example "B1 · 제1교육실") over the heading;
## empty hides the line.
func show_place(place: String) -> void:
	_place.text_key = place
	_place.visible = not place.is_empty()


## The line for [param item].
func row(item: Item) -> MenuLine:
	return _rows[int(item)]


## Chooses [param item] as if the player had.
func choose(item: Item) -> void:
	_rows[int(item)].choose()


## The settings the pause screen opens.
func settings_menu() -> SettingsMenu:
	return _settings


func _build_list() -> void:
	_tube = ScreenInk.tube()
	add_child(_tube)
	_list = UiBuild.vbox(4)
	_list.custom_minimum_size = Vector2(LIST_WIDTH, 0.0)
	_tube.add_child(_list)
	_place = ScreenHeading.new()
	_place.type_size = 22
	_place.ink = ScreenInk.DIM
	_list.add_child(_place)
	var heading: ScreenHeading = ScreenHeading.new()
	heading.text_key = "menu.pause.heading"
	heading.type_size = 72
	_list.add_child(heading)
	var gap: Control = Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(0.0, 26.0)
	_list.add_child(gap)
	for index: int in ITEM_KEYS.size():
		var line: MenuLine = MenuLine.new()
		line.text_key = ITEM_KEYS[index]
		line.note = NOTE_KEYS[index]
		line.chosen.connect(_on_row_chosen.bind(index as Item))
		_list.add_child(line)
		_rows.append(line)
	_rows[Item.RESTART].disabled = restart_stage_requested.get_connections().is_empty()
	var count: int = _rows.size()
	_rows[0].focus_neighbor_top = _rows[0].get_path_to(_rows[count - 1])
	_rows[count - 1].focus_neighbor_bottom = _rows[count - 1].get_path_to(_rows[0])


func _middle() -> float:
	return (size.y if size.y > 0.0 else get_viewport_rect().size.y) * 0.5


func _lay_out() -> void:
	var tall: float = _list.get_combined_minimum_size().y
	_list.position = Vector2(LEFT, roundf(_middle() - tall * 0.5))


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
	for line: MenuLine in _rows:
		line.set_locked(true)
	get_tree().create_timer(CHOICE_DELAY_S).timeout.connect(_carry_out.bind(item))


func _carry_out(item: Item) -> void:
	match item:
		Item.RESUME:
			resume_requested.emit()
		Item.RESTART:
			restart_stage_requested.emit()
		Item.SETTINGS:
			_list.visible = false
			_settings.open()
		Item.QUIT:
			quit_to_title_requested.emit()


func _on_settings_closed() -> void:
	_list.visible = true
	_busy = false
	for line: MenuLine in _rows:
		line.set_locked(false)
	_rows[Item.SETTINGS].reset()
	_rows[Item.SETTINGS].grab_focus()
