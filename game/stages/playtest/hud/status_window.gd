class_name StatusWindow
extends Node2D
## The status of one thing that holds time, shown beside the thing itself: its name, how long
## it has been around, where that stands on its life, and what each mouse button would do to
## it next. Chosen for a transfer, its head turns blue (gives time) or orange (takes time) and
## the rest folds away. The window comes on like a tube: a bright line that opens.

enum Role { LOOKED_AT, GIVES, TAKES }

const WIDTH: float = 384.0
const PAD: float = 18.0
const FULL_HEIGHT: float = 226.0
const SMALL_HEIGHT: float = 146.0
const HEAD: float = 38.0
## Seconds the tube takes to come on and to go out.
const ON_S: float = 0.17
const OFF_S: float = 0.09

## Whom the window is about; null switches it off.
var vessel: TimeVessel
var role: Role = Role.LOOKED_AT
## Whether each mouse button has something to do here now.
var offers_out: bool = false
var offers_in: bool = false
## Whether the choices are listed (the thing is being aimed at).
var open: bool = false
## Time this thing has gained or lost in the transfer now running or just over.
var change_ms: int = 0
## A line under the bar instead of the choices.
var remark: String = ""

var _tube: CanvasGroup
var _face: Node2D
var _look: ShaderMaterial
var _power: float = 0.0
var _height: float = FULL_HEIGHT
var _shown: TimeVessel
var _shown_role: Role = Role.LOOKED_AT
var _jolt: float = 0.0


func _ready() -> void:
	_tube = ScreenInk.tube()
	_look = _tube.material as ShaderMaterial
	add_child(_tube)
	_face = Node2D.new()
	_face.draw.connect(_draw_face)
	_tube.add_child(_face)
	visible = false


## Size of the window now.
func extent() -> Vector2:
	return Vector2(WIDTH, _height)


## How far the tube has come on, 0 to 1.
func power() -> float:
	return _power


## Lights the picture up for a moment, like a relay closing.
func jolt(strength: float = 1.0) -> void:
	_jolt = maxf(_jolt, strength)


## Moves the window's state on by [param delta] seconds.
func advance(delta: float) -> void:
	var there: bool = vessel != null and is_instance_valid(vessel) and vessel.state != null
	if there and (vessel != _shown or role != _shown_role):
		if vessel != _shown:
			_power = 0.0
		_shown = vessel
		_shown_role = role
		jolt(0.6)
	_power = move_toward(_power, 1.0 if there else 0.0, delta / (ON_S if there else OFF_S))
	_jolt = move_toward(_jolt, 0.0, delta * 4.5)
	visible = _power > 0.0 and _shown != null and is_instance_valid(_shown)
	if not visible:
		_shown = null
		return
	var goal: float = SMALL_HEIGHT
	if open:
		goal = FULL_HEIGHT
	elif remark != "":
		goal = SMALL_HEIGHT + 32.0
	if _shown.is_struck_off():
		goal = 104.0
	_height = lerpf(goal, _height, exp(-delta * 22.0)) if _power > 0.05 else goal
	# First a line grows across, then it opens.
	var across: float = smoothstep(0.0, 0.45, _power)
	var opened: float = smoothstep(0.35, 1.0, _power)
	_tube.scale = Vector2(maxf(across, 0.02), maxf(opened, 0.02))
	_tube.position = extent() * (Vector2.ONE - _tube.scale) * 0.5
	_look.set_shader_parameter(&"flash", 1.0 - smoothstep(0.4, 1.0, _power))
	_look.set_shader_parameter(
		&"tear", clampf(_jolt + (0.5 if _shown.is_struck_off() else 0.0), 0.0, 1.0)
	)
	_face.queue_redraw()


func _ink() -> Color:
	match _shown_role:
		Role.GIVES:
			return UiStyle.PAST
		Role.TAKES:
			return UiStyle.FUTURE
	return ScreenInk.LIGHT


func _draw_face() -> void:
	if _shown == null or not is_instance_valid(_shown) or _shown.state == null:
		return
	var state: VesselState = _shown.state
	var right: float = WIDTH - PAD
	_face.draw_rect(Rect2(0.0, 0.0, WIDTH, _height), ScreenInk.GROUND)
	_face.draw_rect(Rect2(0.0, 0.0, WIDTH, HEAD), _ink())
	ScreenInk.line(
		_face, ScreenInk.bold, Vector2(PAD, 27.0), _shown.display_name(), 23, ScreenInk.CUT
	)
	if _shown_role != Role.LOOKED_AT:
		var side: String = tr("status.gives" if _shown_role == Role.GIVES else "status.takes")
		ScreenInk.line(
			_face,
			ScreenInk.bold,
			Vector2(right, 26.0),
			side,
			18,
			ScreenInk.CUT,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
	if _shown.is_struck_off():
		ScreenInk.line(_face, ScreenInk.plain, Vector2(PAD, 77.0), tr("tag.void"), 20)
		return
	ScreenInk.line(
		_face,
		ScreenInk.figures,
		Vector2(PAD, 83.0),
		TimeUnits.format_amount(state.age_ms),
		34,
		ScreenInk.LIGHT
	)
	if change_ms != 0:
		ScreenInk.line(
			_face,
			ScreenInk.figures,
			Vector2(right, 82.0),
			TimeUnits.format_amount(change_ms, true),
			20,
			_ink(),
			HORIZONTAL_ALIGNMENT_RIGHT
		)
	else:
		ScreenInk.line(
			_face,
			ScreenInk.plain,
			Vector2(right, 82.0),
			_state_text(state),
			19,
			ScreenInk.DIM,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
	_draw_life(state)
	if open and _height > FULL_HEIGHT - 24.0:
		_draw_choices(state)
	elif remark != "":
		ScreenInk.line(_face, ScreenInk.plain, Vector2(PAD, 161.0), remark, 19, _ink())


## The whole life of the thing as a bar code, lit as far as it has lived; the moments that
## change it are cut through the bars.
func _draw_life(state: VesselState) -> void:
	var area: Rect2 = Rect2(PAD, 100.0, WIDTH - PAD * 2.0, 24.0)
	var life: float = float(state.lifeline.life_ms)
	var level: float = clampf(state.age_ms / life, 0.0, 1.0)
	ScreenInk.bars(_face, area, level, absi(hash(state.id)), _ink())
	for event: LifelineEvent in state.lifeline.events:
		var x: float = area.position.x + clampf(event.at_ms / life, 0.0, 1.0) * area.size.x
		_face.draw_rect(Rect2(x - 4.0, area.position.y - 1.0, 8.0, 26.0), ScreenInk.GROUND)
		_face.draw_rect(Rect2(x - 1.5, area.position.y - 5.0, 3.0, 34.0), ScreenInk.LIGHT)
	var here: float = area.position.x + level * area.size.x
	_face.draw_rect(Rect2(here - 1.5, area.position.y - 5.0, 3.0, 34.0), _ink())


## What each button would lead to, next to the button itself.
func _draw_choices(state: VesselState) -> void:
	var out_text: String = tr("tag.cannot_give")
	if state.rewindable_ms() > 0:
		out_text = _event_text(state, state.lifeline.event_at(state.age_ms), true)
	var in_text: String = tr("tag.cannot_take")
	if state.headroom_ms() > 0:
		in_text = _event_text(state, _event_after(state), false)
	var row: float = 159.0
	for out: bool in [true, false]:
		var offered: bool = offers_out if out else offers_in
		var ink: Color = Color(UiStyle.PAST if out else UiStyle.FUTURE, 1.0 if offered else 0.4)
		ScreenInk.mouse(_face, Vector2(PAD, row), out, ink)
		ScreenInk.line(
			_face,
			ScreenInk.plain,
			Vector2(PAD + 38.0, row + 7.0),
			out_text if out else in_text,
			19,
			Color(ScreenInk.LIGHT, 0.95 if offered else 0.4)
		)
		row += 40.0


func _state_text(state: VesselState) -> String:
	var event: LifelineEvent = state.lifeline.event_at(state.age_ms)
	return "" if event == null or event.label_key.is_empty() else tr(event.label_key)


## "2일 빼면 '넘어짐' 전" or, with no event that way, just "시간 빼기".
static func _event_text(state: VesselState, event: LifelineEvent, out: bool) -> String:
	if event == null or event.label_key.is_empty():
		return TranslationServer.translate("tag.take_out" if out else "tag.put_in")
	var gap: int = state.age_ms - event.at_ms if out else event.at_ms - state.age_ms
	if out and gap > state.rewindable_ms():
		return TranslationServer.translate("tag.take_out")
	var pattern: String = TranslationServer.translate("tag.before" if out else "tag.after")
	var words: Dictionary = {
		"amount": TimeUnits.format_amount(maxi(gap, 1)),
		"event": TranslationServer.translate(event.label_key),
	}
	return pattern.format(words)


static func _event_after(state: VesselState) -> LifelineEvent:
	var next: LifelineEvent = null
	for event: LifelineEvent in state.lifeline.events:
		if event.at_ms > state.age_ms and (next == null or event.at_ms < next.at_ms):
			next = event
	return next
