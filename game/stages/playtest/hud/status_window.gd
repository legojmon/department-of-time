class_name StatusWindow
extends GlassScreen
## The status of one thing that holds time, on a small tube beside the thing itself: its name,
## how long it has been around in figures as large as the screen carries, and its whole life as
## a bar code that beats once a second. Aimed at, it also says what each mouse button would do
## next. Chosen for a transfer, the tube burns blue (gives time) or orange (takes time).

enum Role { LOOKED_AT, GIVES, TAKES }

## Below this an amount is only "a moment".
const A_MOMENT_MS: int = 60000
const WIDTH: float = 432.0
const PAD: float = 30.0
const HEIGHT: float = 216.0
const NOTE_HEIGHT: float = 252.0
const CHOICES_HEIGHT: float = 92.0
const VOID_HEIGHT: float = 128.0
## Seconds the tube takes to come on and to go out.
const ON_S: float = 0.24
const OFF_S: float = 0.10
const BIG: int = 98
const SMALL: int = 46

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
## Whether time is running through it at this moment.
var running: bool = false
## A line under the bar instead of the choices.
var remark: String = ""

var _shown: TimeVessel
var _shown_role: Role = Role.LOOKED_AT
var _jolt: float = 0.0
var _clock: float = 0.0
var _shake: float = 0.0


func _ready() -> void:
	super()
	extent = Vector2(WIDTH, HEIGHT)
	power = 0.0
	page.draw.connect(_draw_page)
	visible = false


## Lets the lines slip for a moment, like a relay closing.
func jolt(strength: float = 1.0) -> void:
	_jolt = maxf(_jolt, strength)


## Moves the window's state on by [param delta] seconds.
func advance(delta: float) -> void:
	_clock += delta
	var there: bool = vessel != null and is_instance_valid(vessel) and vessel.state != null
	if there and (vessel != _shown or role != _shown_role):
		if vessel != _shown:
			power = 0.0
		_shown = vessel
		_shown_role = role
		jolt(0.6)
	power = move_toward(power, 1.0 if there else 0.0, delta / (ON_S if there else OFF_S))
	_jolt = move_toward(_jolt, 0.0, delta * 4.5)
	_shake = lerpf(1.0 if running else 0.0, _shake, exp(-delta * 9.0))
	visible = power > 0.0 and _shown != null and is_instance_valid(_shown)
	if not visible:
		_shown = null
		refresh()
		return
	var goal: float = HEIGHT
	if _shown.is_struck_off():
		goal = VOID_HEIGHT
	else:
		if _has_note():
			goal = NOTE_HEIGHT
		if open:
			goal += CHOICES_HEIGHT
	extent.y = lerpf(goal, extent.y, exp(-delta * 20.0)) if power > 0.05 else goal
	hue = _ink()
	tear = clampf(_jolt + (0.5 if _shown.is_struck_off() else 0.0), 0.0, 1.0)
	refresh()


func _ink() -> Color:
	match _shown_role:
		Role.GIVES:
			return UiStyle.PAST
		Role.TAKES:
			return UiStyle.FUTURE
	return ScreenInk.LIGHT


func _draw_page() -> void:
	if _shown == null or not is_instance_valid(_shown) or _shown.state == null:
		return
	var state: VesselState = _shown.state
	var ink: Color = _ink()
	var right: float = WIDTH - PAD
	ScreenInk.line(page, ScreenInk.bold, Vector2(PAD, 50.0), _shown.display_name(), 28, ink)
	if _shown_role != Role.LOOKED_AT:
		var side: String = tr("status.gives" if _shown_role == Role.GIVES else "status.takes")
		ScreenInk.line(
			page,
			ScreenInk.bold,
			Vector2(right, 49.0),
			side,
			22,
			Color(ink, 0.85),
			HORIZONTAL_ALIGNMENT_RIGHT
		)
	if _shown.is_struck_off():
		ScreenInk.line(page, ScreenInk.plain, Vector2(PAD, 94.0), tr("tag.void"), 25, ink)
		return
	ScreenInk.amount(page, Vector2(PAD - 3.0, 138.0), state.age_ms, BIG, SMALL, ink)
	_draw_life(state, ink)
	if extent.y < NOTE_HEIGHT - 14.0:
		return
	if open and extent.y > (NOTE_HEIGHT if _has_note() else HEIGHT) + CHOICES_HEIGHT - 20.0:
		_draw_choices(state)
	if not _has_note():
		return
	if remark != "":
		ScreenInk.line(page, ScreenInk.bold, Vector2(PAD, 228.0), remark, 22, ink)
	else:
		ScreenInk.line(page, ScreenInk.bold, Vector2(PAD, 228.0), _state_text(state), 23, ink)
	if change_ms != 0:
		ScreenInk.line(
			page,
			ScreenInk.bold,
			Vector2(right, 230.0),
			TimeUnits.format_amount(change_ms, true),
			30,
			ink,
			HORIZONTAL_ALIGNMENT_RIGHT
		)


## The whole life of the thing as a bar code, lit as far as it has lived. A beat runs along
## the lit part every second; while time flows the bars around the present jump. The moments
## that change the thing stand below as notches.
func _draw_life(state: VesselState, ink: Color) -> void:
	var area: Rect2 = Rect2(PAD, 158.0, WIDTH - PAD * 2.0, 34.0)
	var life: float = float(state.lifeline.life_ms)
	var here: float = clampf(state.age_ms / life, 0.0, 1.0) * area.size.x
	var beat: float = fposmod(_clock, 1.0) * (area.size.x + 80.0) - 40.0
	var strip: PackedFloat32Array = BarcodePattern.layout(area.size.x, absi(hash(state.id)))
	for index: int in range(0, strip.size(), 2):
		var x: float = strip[index]
		var lit: bool = x + strip[index + 1] * 0.5 <= here
		var tall: float = 20.0
		if lit:
			tall += 12.0 * exp(-pow((x - beat) / 15.0, 2.0))
		var near: float = exp(-absf(x - here) / 46.0) * _shake
		tall += 15.0 * near * sin(_clock * 37.0 + x * 1.7) * sin(_clock * 23.0 + x * 0.6)
		page.draw_rect(
			Rect2(area.position.x + x, area.end.y - tall, strip[index + 1], tall),
			ink if lit else Color(ink, 0.17)
		)
	for event: LifelineEvent in state.lifeline.events:
		var at: float = area.position.x + clampf(event.at_ms / life, 0.0, 1.0) * area.size.x
		page.draw_rect(Rect2(at - 1.5, area.end.y + 4.0, 3.0, 7.0), Color(ink, 0.9))
	var now: float = area.position.x + here
	page.draw_rect(Rect2(now - 1.5, area.position.y - 6.0, 3.0, area.size.y + 6.0), Color.WHITE)


## What each button would lead to, next to the button itself.
func _draw_choices(state: VesselState) -> void:
	var out_text: String = tr("tag.cannot_give")
	if state.rewindable_ms() > 0:
		out_text = _event_text(state, state.lifeline.event_at(state.age_ms), true)
	var in_text: String = tr("tag.cannot_take")
	if state.headroom_ms() > 0:
		in_text = _event_text(state, _event_after(state), false)
	var row: float = extent.y - CHOICES_HEIGHT + 8.0
	for out: bool in [true, false]:
		var offered: bool = offers_out if out else offers_in
		var ink: Color = Color(UiStyle.PAST if out else UiStyle.FUTURE, 1.0 if offered else 0.35)
		ScreenInk.mouse(page, Vector2(PAD, row), out, ink)
		ScreenInk.line(
			page,
			ScreenInk.bold,
			Vector2(PAD + 38.0, row + 8.0),
			out_text if out else in_text,
			22,
			ink
		)
		row += 40.0


## Whether the line under the bar has something to say.
func _has_note() -> bool:
	return remark != "" or change_ms != 0 or _state_text(_shown.state) != ""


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
	# Right at the edge of an event an amount would read "0.0초".
	var amount: String = TimeUnits.format_amount(gap)
	if gap < A_MOMENT_MS:
		amount = TranslationServer.translate("tag.a_moment")
	var words: Dictionary = {
		"amount": amount,
		"event": TranslationServer.translate(event.label_key),
	}
	return pattern.format(words)


static func _event_after(state: VesselState) -> LifelineEvent:
	var next: LifelineEvent = null
	for event: LifelineEvent in state.lifeline.events:
		if event.at_ms > state.age_ms and (next == null or event.at_ms < next.at_ms):
			next = event
	return next
