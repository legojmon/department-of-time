class_name BadgePanel
extends Control
## The work order clipped to the wrist (doc 20 §3, "왼쪽 위 사원증"): the floor in large
## industrial numerals, the department and zone, and the one thing to do now with a tick
## box. It sits slightly turned, like a slip on a strap, and five seconds after it last
## changed it fades back so the room shows through.
##
## [method show_order] fills it; [method set_objective_done] ticks the current line and,
## after a beat, brings in the next one; when none is left it shows the "완료" stamp.

## Seconds the badge stays fully visible after it changes.
const AWAKE_S: float = 5.0
## Opacity once it has faded back.
const RESTING_ALPHA: float = 0.42
## Width of the slip.
const WIDTH: float = 380.0
## Turn of the slip, in degrees.
const TILT_DEGREES: float = -1.2
## Delay between ticking an objective and showing the next.
const NEXT_DELAY_S: float = 1.1

var _objectives: Array[Dictionary] = []
var _current_id: StringName = &""
var _awake_left: float = 0.0
var _fade: Tween

var _floor: Label
var _department: Label
var _zone: Label
var _tick: TickBox
var _objective: Label
var _objective_row: HBoxContainer
var _stamp: InkStamp


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_build()
	rotation = deg_to_rad(TILT_DEGREES)


func _process(delta: float) -> void:
	_awake_left -= delta
	if _awake_left <= 0.0:
		set_process(false)
		_fade_to(RESTING_ALPHA, UiStyle.MOTION_SLOW * 2.0)


## Shows a new work order: [param floor_label] ("B1"), translation keys of the department
## and zone, and the objectives (id, text_key, done) in order.
func show_order(
	floor_label: String, department_key: String, zone_key: String, objectives: Array[Dictionary]
) -> void:
	_floor.text = floor_label
	_department.text = department_key
	_zone.text = zone_key
	_objectives = objectives.duplicate(true)
	_show_current(false)
	wake()


## Marks objective [param objective_id] done or not.
func set_objective_done(objective_id: StringName, done: bool) -> void:
	var found: bool = false
	for objective: Dictionary in _objectives:
		if objective["id"] == objective_id:
			objective["done"] = done
			found = true
	if not found:
		return
	wake()
	if objective_id == _current_id and done:
		_tick.ticked = true
		_objective.modulate.a = 0.55
		get_tree().create_timer(NEXT_DELAY_S, false).timeout.connect(_show_current.bind(true))
	else:
		_show_current(false)


## Brings the badge fully back for [constant AWAKE_S] seconds.
func wake() -> void:
	_awake_left = AWAKE_S
	set_process(true)
	_fade_to(1.0, UiStyle.MOTION_FAST)


## Id of the objective on the badge now, or &"" when all are done.
func current_objective_id() -> StringName:
	return _current_id


func _show_current(animate: bool) -> void:
	var next: Dictionary = {}
	for objective: Dictionary in _objectives:
		if not objective["done"]:
			next = objective
			break
	if next.is_empty():
		_current_id = &""
		_tick.set_ticked_now(not _objectives.is_empty())
		_objective.text = "hud.badge.all_done" if not _objectives.is_empty() else ""
		_objective.modulate.a = 1.0
		if not _objectives.is_empty() and not _stamp.visible:
			_stamp.strike()
		return
	_stamp.visible = false
	_current_id = next["id"]
	_tick.set_ticked_now(false)
	_objective.text = next["text_key"]
	_objective.modulate.a = 0.0 if animate else 1.0
	if animate:
		UiMotion.fade(_objective, 1.0, UiStyle.MOTION_SLOW)


func _fade_to(alpha: float, duration: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = UiMotion.fade(self, alpha, duration)


func _build() -> void:
	var panel: BureauPanel = BureauPanel.new()
	panel.surface = BureauPanel.Surface.PAPER
	panel.band_px = 26.0
	panel.grain_seed = 4.0
	panel.shadow_px = 16.0
	panel.padding = Vector4(16.0, 4.0, 16.0, 12.0)
	panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(panel)
	var column: VBoxContainer = UiBuild.vbox(6)
	panel.add_child(column)
	var band: HBoxContainer = UiBuild.hbox(8)
	band.custom_minimum_size = Vector2(0.0, 22.0)
	column.add_child(band)
	var order: Label = UiBuild.label("hud.badge.order", &"TrackedLabel")
	UiBuild.tint(order, UiStyle.PAPER)
	band.add_child(order)
	band.add_child(UiBuild.spacer())
	var mark: Label = UiBuild.value_label("T-01", &"TrackedLabel")
	UiBuild.tint(mark, Color(UiStyle.PAPER, 0.7))
	band.add_child(mark)
	column.add_child(_build_header())
	column.add_child(UiBuild.rule(UiStyle.PRINT_RULE))
	_objective_row = UiBuild.hbox(8)
	column.add_child(_objective_row)
	_tick = TickBox.new()
	_objective_row.add_child(_tick)
	_objective = UiBuild.label("", &"PrintLabel")
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_objective_row.add_child(_objective)
	_stamp = InkStamp.new()
	_stamp.text = "hud.badge.done"
	_stamp.shape = InkStamp.Shape.DOUBLE_RING
	_stamp.stamp_size = Vector2(64.0, 64.0)
	_stamp.font_size = UiStyle.SIZE_BODY
	_stamp.tilt_degrees = -12.0
	_stamp.visible = false
	_stamp.position = Vector2(WIDTH - 84.0, 30.0)
	add_child(_stamp)


func _build_header() -> Control:
	var header: HBoxContainer = UiBuild.hbox(14)
	_floor = UiBuild.value_label("", &"NumeralTitleLabel")
	UiBuild.tint(_floor, UiStyle.PRINT)
	_floor.custom_minimum_size = Vector2(54.0, 0.0)
	header.add_child(_floor)
	var divider: ColorRect = UiBuild.rule(UiStyle.PRINT_RULE)
	divider.custom_minimum_size = Vector2(1.0, 40.0)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(divider)
	var names: VBoxContainer = UiBuild.vbox(0)
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(names)
	_department = UiBuild.label("", &"PrintTrackedLabel")
	names.add_child(_department)
	_zone = UiBuild.label("", &"PrintOfficialLabel")
	names.add_child(_zone)
	return header
