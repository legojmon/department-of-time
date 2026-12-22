class_name PlaytestHud
extends CanvasLayer
## The play-test room's own heads-up display (the full bureau HUD lives on the UI branch):
## a crosshair that shows what the aim ray found, the coupling with both targets' times,
## the amount moved while F is held, notices, the objective, the reset hold, the frame rate
## and a controls card (F1). Built in code; [method bind] connects it to the player.

const PAST_COLOR: Color = Color("67BAFF")
const FUTURE_COLOR: Color = Color("FFA659")
const PAPER: Color = Color(0.92, 0.91, 0.87)
const INK_DIM: Color = Color(0.62, 0.62, 0.6)
## What a newcomer needs; it goes away after the first transfer.
const BASICS_TEXT: String = (
	"WASD 이동   Shift 달리기   Space 점프\n" + "좌클릭  시간을 내놓을 물건\n" + "우클릭  시간을 받을 물건\n" + "F 길게  시간 이체"
)
## The whole list, on F1.
const CONTROLS_TEXT: String = (
	BASICS_TEXT
	+ "   Q  대상 바꾸기\n"
	+ "R 길게  방 되돌리기   Esc  마우스 풀기\n"
	+ "F3  그래픽 품질   F1  닫기\n"
	+ "시험용  PgUp / PgDn 나이 ±10년   Home / End 키 ±5 cm"
)

## Shows "click to start" while the mouse is free (off for scripted runs).
var show_capture_hint: bool = true

var _player: PlayerController
var _stage: StageRoot
var _crosshair: Control
var _focus_label: Label
var _past_label: Label
var _future_label: Label
var _moved_label: Label
var _notice_label: Label
var _objective_label: Label
var _reset_bar: ProgressBar
var _fps_label: Label
var _controls: Label
var _capture_hint: Label
var _controls_fade: Tween
var _extra_label: Label
var _notice_left: float = 0.0
var _moved_ms: int = 0


func _ready() -> void:
	layer = 10
	var body: Font = load("res://ui/fonts/body.tres") as Font
	var mono: Font = load("res://ui/fonts/gauge.tres") as Font
	var root: Control = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_crosshair = _Crosshair.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	root.add_child(_crosshair)
	_focus_label = _label(root, body, 22, PAPER, Control.PRESET_CENTER)
	_place(_focus_label, Vector2(-300, 34), Vector2(600, 60))
	_focus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_past_label = _label(root, mono, 22, PAST_COLOR, Control.PRESET_BOTTOM_RIGHT)
	_place(_past_label, Vector2(-1020, -170), Vector2(990, 40))
	_past_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_future_label = _label(root, mono, 22, FUTURE_COLOR, Control.PRESET_BOTTOM_RIGHT)
	_place(_future_label, Vector2(-1020, -130), Vector2(990, 40))
	_future_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_moved_label = _label(root, mono, 30, PAPER, Control.PRESET_BOTTOM_RIGHT)
	_place(_moved_label, Vector2(-720, -86), Vector2(690, 50))
	_moved_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notice_label = _label(root, body, 28, PAPER, Control.PRESET_CENTER_BOTTOM)
	_place(_notice_label, Vector2(-600, -230), Vector2(1200, 50))
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective_label = _label(root, body, 24, PAPER, Control.PRESET_TOP_LEFT)
	_place(_objective_label, Vector2(40, 36), Vector2(900, 90))
	_extra_label = _label(root, mono, 20, INK_DIM, Control.PRESET_TOP_LEFT)
	_place(_extra_label, Vector2(40, 150), Vector2(900, 120))
	_fps_label = _label(root, mono, 18, INK_DIM, Control.PRESET_TOP_RIGHT)
	_place(_fps_label, Vector2(-240, 30), Vector2(200, 30))
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_controls = _label(root, body, 20, PAPER, Control.PRESET_BOTTOM_LEFT)
	_place(_controls, Vector2(40, -262), Vector2(720, 232))
	_controls.text = BASICS_TEXT
	_controls.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_capture_hint = _label(root, body, 30, PAPER, Control.PRESET_CENTER)
	_place(_capture_hint, Vector2(-500, -120), Vector2(1000, 60))
	_capture_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_capture_hint.text = "클릭하면 시작합니다"
	_reset_bar = ProgressBar.new()
	_reset_bar.set_anchors_preset(Control.PRESET_CENTER)
	_place(_reset_bar, Vector2(-120, 90), Vector2(240, 8))
	_reset_bar.show_percentage = false
	_reset_bar.max_value = 1.0
	_reset_bar.visible = false
	root.add_child(_reset_bar)
	Events.notice.connect(_on_notice)
	Events.transfer_progress.connect(_on_transfer_progress)
	Events.transfer_started.connect(_on_transfer_started)


## Connects the display to [param player] in [param stage].
func bind(player: PlayerController, stage: StageRoot) -> void:
	_player = player
	_stage = stage
	_player.reset_hold_changed.connect(_on_reset_hold)


## Shows the full controls list, or hides it.
func toggle_controls() -> void:
	if _controls_fade != null:
		_controls_fade.kill()
	var full: bool = _controls.visible and _controls.text == CONTROLS_TEXT
	_controls.text = CONTROLS_TEXT
	_controls.modulate.a = 1.0
	_controls.visible = not full


## Hides the newcomer's card (rooms after the first one).
func hide_basics() -> void:
	_controls.visible = false


## Extra lines under the objective (the age readout and debug values).
func set_extra_text(text: String) -> void:
	_extra_label.text = text


func _process(delta: float) -> void:
	_fps_label.text = "%d fps" % Engine.get_frames_per_second()
	# The test readouts belong to the full F1 card, not to play.
	_extra_label.visible = _controls.visible and _controls.text == CONTROLS_TEXT
	_fps_label.visible = _extra_label.visible
	_capture_hint.visible = (show_capture_hint and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	if _notice_left > 0.0:
		_notice_left -= delta
		_notice_label.modulate.a = clampf(_notice_left / 0.4, 0.0, 1.0)
	if _player == null:
		return
	_update_focus()
	_update_coupling()
	_update_objective()


func _update_focus() -> void:
	var vessel: TimeVessel = _player.probe().focused_vessel
	var crosshair: _Crosshair = _crosshair as _Crosshair
	if vessel == null or vessel.state == null:
		_focus_label.text = _next_step()
		crosshair.focus = 0.0
		return
	crosshair.focus = 1.0
	var state: VesselState = vessel.state
	var lines: String = "%s   %s" % [vessel.display_name(), TimeUnits.format_amount(state.age_ms)]
	var event: LifelineEvent = state.lifeline.event_at(state.age_ms)
	if vessel.is_struck_off():
		lines += "\n말소됨"
	elif event != null and not event.label_key.is_empty():
		lines += "\n" + tr(event.label_key)
	if tool_side_open():
		lines += "\n좌클릭 과거 (내놓기)     우클릭 미래 (받기)"
	_focus_label.text = lines


## True while at least one side of the T-01 has no target.
func tool_side_open() -> bool:
	var tool: T01Tool = _player.t01()
	return tool.past_target == null or tool.future_target == null


## What to press once both ends are chosen and nothing has moved yet.
func _next_step() -> String:
	var tool: T01Tool = _player.t01()
	if tool_side_open() or tool.is_transferring() or _moved_ms > 0:
		return ""
	return "F를 길게 눌러 시간 이체"


func _update_coupling() -> void:
	var tool: T01Tool = _player.t01()
	# With one target the wearer is the other side (P33): show what F would take from them.
	var self_paying: bool = tool.is_self_payment()
	var past: TimeVessel = tool.coupled(T01Tool.SIDE_PAST) if self_paying else tool.past_target
	var future: TimeVessel = (
		tool.coupled(T01Tool.SIDE_FUTURE) if self_paying else tool.future_target
	)
	_past_label.text = _side_text("과거", past, true)
	_future_label.text = _side_text("미래", future, false)
	if self_paying:
		var mine: Label = _past_label if tool.past_target == null else _future_label
		mine.text = "[직원 부담]  " + mine.text
	if tool.is_transferring():
		_moved_label.text = "이체 중  %s" % TimeUnits.format_amount(_moved_ms)
	elif _moved_ms > 0:
		_moved_label.text = "이체 %s" % TimeUnits.format_amount(_moved_ms)
	else:
		_moved_label.text = ""


func _side_text(title: String, vessel: TimeVessel, past: bool) -> String:
	if vessel == null or vessel.state == null:
		return "%s  —" % title
	var state: VesselState = vessel.state
	var room: int = state.rewindable_ms() if past else state.headroom_ms()
	return (
		"%s  %s  %s   (%s %s)"
		% [
			title,
			vessel.display_name(),
			TimeUnits.format_amount(state.age_ms),
			"되감기 가능" if past else "더 받을 수 있음",
			TimeUnits.format_amount(room),
		]
	)


func _update_objective() -> void:
	if _stage == null:
		return
	var definition: StageDef = _stage.definition()
	if definition == null:
		return
	# Each objective shows once the one before it is done.
	var lines: String = "%s · %s" % [definition.floor_label, tr(definition.title_key)]
	for objective: ObjectiveDef in definition.objectives:
		var done: bool = _stage.is_objective_done(objective.id)
		lines += "\n%s  %s" % ["[완료]" if done else "[진행]", tr(objective.text_key)]
		if not done:
			break
	_objective_label.text = lines


func _on_notice(text_key: String, seconds: float) -> void:
	show_notice(tr(text_key), seconds)


## Shows [param text] in the notice line for [param seconds].
func show_notice(text: String, seconds: float) -> void:
	_notice_label.text = text
	_notice_left = seconds
	_notice_label.modulate.a = 1.0


func _on_transfer_started(_past: Node, _future: Node) -> void:
	_moved_ms = 0
	if _controls.visible and _controls.text == BASICS_TEXT:
		_controls_fade = create_tween()
		_controls_fade.tween_property(_controls, ^"modulate:a", 0.0, 1.2)
		_controls_fade.tween_callback(hide_basics)


func _on_transfer_progress(moved_ms: int) -> void:
	_moved_ms = moved_ms


func _on_reset_hold(progress: float) -> void:
	_reset_bar.visible = progress > 0.0
	_reset_bar.value = progress


## Places [param control] at [param at] from its anchor point with [param extent].
static func _place(control: Control, at: Vector2, extent: Vector2) -> void:
	control.offset_left = at.x
	control.offset_top = at.y
	control.offset_right = at.x + extent.x
	control.offset_bottom = at.y + extent.y


func _label(parent: Control, font: Font, size: int, color: Color, preset: int) -> Label:
	var label: Label = Label.new()
	label.set_anchors_preset(preset as Control.LayoutPreset)
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override(&"shadow_offset_x", 1)
	label.add_theme_constant_override(&"shadow_offset_y", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


## A thin ring with a centre dot; it closes in when the aim finds a registered object.
class _Crosshair:
	extends Control

	var focus: float = 0.0:
		set(value):
			focus = value
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var radius: float = lerpf(13.0, 9.0, focus)
		var colour: Color = Color(1, 1, 1, lerpf(0.55, 0.95, focus))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, colour, 1.6, true)
		draw_circle(Vector2.ZERO, 1.8, colour)
		if focus > 0.5:
			draw_line(Vector2(-radius - 7, 0), Vector2(-radius - 2, 0), PAST_COLOR, 2.0)
			draw_line(Vector2(radius + 2, 0), Vector2(radius + 7, 0), FUTURE_COLOR, 2.0)
