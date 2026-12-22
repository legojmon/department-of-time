class_name PapersScreen
extends Control
## The clipboard behind the badge (Tab, doc 20 §5): one sheet of paper under a brass clip
## with four tabs along its top edge (지시 / 서류 / 기억 / 실적). The room behind dims and
## blurs. Pages are built from a read-only [PapersModel] each time they show.
##
## Keys while open: 1-4 or ←/→ or the mouse wheel turn pages; Tab, Esc close.

## Emitted after the screen has closed.
signal closed

## Size of the sheet.
const SHEET_SIZE: Vector2 = Vector2(1000.0, 660.0)
## Translation keys of the tabs, in [enum PapersModel.Tab] order.
const TAB_KEYS: PackedStringArray = [
	"hud.papers.orders", "hud.papers.documents", "hud.papers.memories", "hud.papers.record"
]

var _model: PapersModel
var _tab: PapersModel.Tab = PapersModel.Tab.ORDERS
var _open: bool = false
var _dim: ColorRect
var _board: Control
var _sheet: BureauPanel
var _page_holder: MarginContainer
var _tabs: Array[BureauPanel] = []
var _motion: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed(&"badge") or event.is_action_pressed(&"pause"):
		close()
		get_viewport().set_input_as_handled()
		return
	var turn: int = _turn_for(event)
	if turn != 0:
		show_tab(posmod(int(_tab) + turn, TAB_KEYS.size()) as PapersModel.Tab)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key: InputEventKey = event
		var index: int = key.physical_keycode - KEY_1
		if index >= 0 and index < TAB_KEYS.size():
			show_tab(index as PapersModel.Tab)
			get_viewport().set_input_as_handled()


## Shows data from [param model].
func set_model(model: PapersModel) -> void:
	if _model != null and _model.changed.is_connected(_on_model_changed):
		_model.changed.disconnect(_on_model_changed)
	_model = model
	_model.changed.connect(_on_model_changed)


## Opens the clipboard on [param tab].
func open(tab: PapersModel.Tab = _tab) -> void:
	_open = true
	visible = true
	show_tab(tab)
	if _motion != null and _motion.is_valid():
		_motion.kill()
	_dim.modulate.a = 0.0
	_board.modulate.a = 0.0
	var rest: Vector2 = _board_rest()
	_board.position = rest + Vector2(0.0, 40.0)
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_dim, ^"modulate:a", 1.0, UiStyle.MOTION_BASE)
	_motion.tween_property(_board, ^"modulate:a", 1.0, UiStyle.MOTION_FAST)
	_motion.tween_property(_board, ^"position", rest, UiStyle.MOTION_SLOW)


## Closes the clipboard.
func close() -> void:
	if not _open:
		return
	_open = false
	if _motion != null and _motion.is_valid():
		_motion.kill()
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_motion.tween_property(_dim, ^"modulate:a", 0.0, UiStyle.MOTION_BASE)
	_motion.tween_property(_board, ^"modulate:a", 0.0, UiStyle.MOTION_BASE)
	_motion.tween_property(
		_board, ^"position", _board_rest() + Vector2(0.0, 30.0), UiStyle.MOTION_BASE
	)
	_motion.chain().tween_callback(_after_close)


## True while open.
func is_open() -> bool:
	return _open


## Turns to [param tab].
func show_tab(tab: PapersModel.Tab) -> void:
	_tab = tab
	for index: int in _tabs.size():
		var active: bool = index == int(tab)
		var paper_tab: BureauPanel = _tabs[index]
		paper_tab.modulate = Color.WHITE if active else Color(0.72, 0.72, 0.7, 1.0)
		paper_tab.position.y = 0.0 if active else 6.0
	_rebuild_page()


## Tab on top.
func current_tab() -> PapersModel.Tab:
	return _tab


func _rebuild_page() -> void:
	for child: Node in _page_holder.get_children():
		_page_holder.remove_child(child)
		child.queue_free()
	if _model == null:
		return
	var page: Control
	match _tab:
		PapersModel.Tab.ORDERS:
			page = PapersPages.orders(_model)
		PapersModel.Tab.DOCUMENTS:
			page = PapersPages.documents(_model)
		PapersModel.Tab.MEMORIES:
			page = PapersPages.memories(_model)
		_:
			page = PapersPages.record(_model)
	_page_holder.add_child(page)


func _on_model_changed(tab: PapersModel.Tab) -> void:
	if _open and tab == _tab:
		_rebuild_page()


func _after_close() -> void:
	visible = false
	closed.emit()


func _board_rest() -> Vector2:
	var view: Vector2 = size if size != Vector2.ZERO else get_viewport_rect().size
	return ((view - SHEET_SIZE) * 0.5 + Vector2(0.0, 24.0)).round()


func _turn_for(event: InputEvent) -> int:
	if event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"move_right"):
		return 1
	if event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"move_left"):
		return -1
	if event is InputEventMouseButton and event.is_pressed():
		var button: InputEventMouseButton = event
		if button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			return 1
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			return -1
	return 0


func _build() -> void:
	_dim = UiBuild.dimmer()
	add_child(_dim)
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.size = SHEET_SIZE
	add_child(_board)
	_build_tabs()
	_sheet = BureauPanel.new()
	_sheet.surface = BureauPanel.Surface.PAPER
	_sheet.grain_seed = 11.0
	_sheet.shadow_px = 28.0
	_sheet.padding = Vector4(56.0, 52.0, 56.0, 40.0)
	_sheet.size = SHEET_SIZE
	_sheet.custom_minimum_size = SHEET_SIZE
	_board.add_child(_sheet)
	var column: VBoxContainer = UiBuild.vbox(0)
	_sheet.add_child(column)
	_page_holder = MarginContainer.new()
	_page_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_page_holder)
	column.add_child(_build_footer())
	var seal: BureauSeal = BureauSeal.new()
	seal.seal_size = 300.0
	seal.ink_color = Color(UiStyle.PRINT, 0.07)
	seal.position = SHEET_SIZE - Vector2(380.0, 400.0)
	seal.rotation = deg_to_rad(-8.0)
	_board.add_child(seal)
	var clip: ClipboardClip = ClipboardClip.new()
	clip.position = Vector2(SHEET_SIZE.x * 0.5 - ClipboardClip.CLIP_SIZE.x * 0.5, -26.0)
	_board.add_child(clip)


func _build_tabs() -> void:
	# Two tabs either side of the clip in the middle of the top edge.
	var tab_x: PackedFloat32Array = [28.0, 168.0, SHEET_SIZE.x - 308.0, SHEET_SIZE.x - 168.0]
	for index: int in TAB_KEYS.size():
		var paper_tab: BureauPanel = BureauPanel.new()
		paper_tab.surface = BureauPanel.Surface.PAPER
		paper_tab.grain_seed = 20.0 + float(index)
		paper_tab.shadow_px = 8.0
		paper_tab.padding = Vector4(16.0, 6.0, 16.0, 14.0)
		paper_tab.custom_minimum_size = Vector2(132.0, 0.0)
		var row: HBoxContainer = UiBuild.hbox(8)
		paper_tab.add_child(row)
		row.add_child(UiBuild.value_label(str(index + 1), &"PrintGaugeSmallLabel"))
		row.add_child(UiBuild.label(TAB_KEYS[index], &"PrintLeadLabel"))
		var holder: Control = Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.position = Vector2(tab_x[index], -42.0)
		holder.add_child(paper_tab)
		_board.add_child(holder)
		_tabs.append(paper_tab)


func _build_footer() -> Control:
	var footer: HBoxContainer = UiBuild.hbox(10)
	footer.add_child(UiBuild.spacer())
	var keys: Array[String] = ["1-4", "Tab"]
	var texts: Array[String] = ["hud.papers.switch", "hud.papers.close"]
	for index: int in keys.size():
		var cap: KeyCap = KeyCap.new()
		cap.label = keys[index]
		cap.tint = UiStyle.PRINT
		cap.fill = Color(UiStyle.PRINT, 0.05)
		footer.add_child(cap)
		var text: Label = UiBuild.label(texts[index], &"PrintCaptionLabel")
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		footer.add_child(text)
	return footer
