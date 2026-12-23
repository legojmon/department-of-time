class_name AssetTag
extends Control
## The property label tied to whatever the T-01 is pointed at: its name, how long it has been
## around, and in plain words what taking time out or putting time in would do to it next.
## A string runs from the label's eyelet to the port on the object.

const EXTENT: Vector2 = Vector2(336.0, 222.0)
const LEFT: float = 24.0

var _vessel: TimeVessel
var _knot: Vector2 = Vector2.ZERO
var _show: float = 0.0
var _offer_out: bool = false
var _offer_in: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0


## Shows the label of [param vessel] (null puts it away). [param knot] is the port on screen;
## the two flags say which mouse button still has something to choose.
func tie(vessel: TimeVessel, knot: Vector2, offer_out: bool, offer_in: bool) -> void:
	if vessel != null:
		if vessel != _vessel:
			_show = minf(_show, 0.35)
		_vessel = vessel
		_knot = knot - global_position
		_offer_out = offer_out
		_offer_in = offer_in
	var goal: float = 0.0 if vessel == null else 1.0
	_show = move_toward(_show, goal, get_process_delta_time() * (8.0 if goal > 0.0 else 10.0))
	modulate.a = _show
	visible = _show > 0.0
	queue_redraw()


func _draw() -> void:
	if _vessel == null or not is_instance_valid(_vessel) or _vessel.state == null:
		return
	var state: VesselState = _vessel.state
	var eyelet: Vector2 = Vector2(13.0, EXTENT.y * 0.5)
	_draw_string(eyelet)
	draw_set_transform(Vector2(0.0, (1.0 - _show) * 8.0).round())
	var card: Rect2 = Rect2(Vector2.ZERO, EXTENT)
	SlipPrint.sheet(self, card)
	draw_arc(eyelet, 5.0, 0.0, TAU, 20, SlipPrint.INK, 2.0, true)
	draw_circle(eyelet, 3.6, Color(0.05, 0.05, 0.05))
	var x: float = LEFT + 8.0
	var right: float = EXTENT.x - 20.0
	SlipPrint.line(self, SlipPrint.plain, Vector2(x, 29.0), tr("tag.heading"), 15, SlipPrint.FAINT)
	SlipPrint.line(
		self,
		SlipPrint.gauge,
		Vector2(right, 29.0),
		"%04d" % (absi(hash(state.id)) % 10000),
		15,
		SlipPrint.FAINT,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	draw_line(Vector2(x, 38.0), Vector2(right, 38.0), SlipPrint.INK, 1.5)
	var name_width: float = SlipPrint.line(
		self, SlipPrint.title, Vector2(x, 69.0), _vessel.display_name(), 24, SlipPrint.INK
	)
	if _vessel.is_struck_off():
		# Struck off the register, by hand.
		draw_line(Vector2(x - 4.0, 63.0), Vector2(x + name_width + 6.0, 59.0), SlipPrint.INK, 2.5)
		SlipPrint.line(self, SlipPrint.body, Vector2(x, 104.0), tr("tag.void"), 18, SlipPrint.INK)
		draw_set_transform(Vector2.ZERO)
		return
	SlipPrint.line(
		self,
		SlipPrint.gauge,
		Vector2(right, 97.0),
		TimeUnits.format_amount(state.age_ms),
		22,
		SlipPrint.INK,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	SlipPrint.line(self, SlipPrint.plain, Vector2(x, 96.0), _state_text(state), 18, SlipPrint.FAINT)
	SlipPrint.life(
		self,
		Rect2(x, 110.0, right - x, 20.0),
		state.age_ms / float(state.lifeline.life_ms),
		absi(hash(state.id)),
		SlipPrint.INK,
		SlipPrint.marks_of(state)
	)
	_draw_choices(state, x)
	draw_set_transform(Vector2.ZERO)


## What each button would lead to, next to the button itself.
func _draw_choices(state: VesselState, x: float) -> void:
	var out_text: String = tr("tag.cannot_give")
	if state.rewindable_ms() > 0:
		out_text = _event_text(state, state.lifeline.event_at(state.age_ms), true)
	var in_text: String = tr("tag.cannot_take")
	if state.headroom_ms() > 0:
		in_text = _event_text(state, _event_after(state), false)
	var row: float = 161.0
	for out: bool in [true, false]:
		var ink: Color = SlipPrint.OUT_INK if out else SlipPrint.IN_INK
		var offered: bool = _offer_out if out else _offer_in
		var shade: Color = ink if offered else Color(ink, 0.45)
		SlipPrint.mouse(self, Vector2(x, row), out, Color(SlipPrint.INK, shade.a), shade)
		SlipPrint.line(
			self,
			SlipPrint.body,
			Vector2(x + 31.0, row + 6.0),
			out_text if out else in_text,
			18,
			shade
		)
		row += 37.0


## "2일 빼면 '넘어짐' 전으로" or, with no event that way, just "시간 빼기".
static func _event_text(state: VesselState, event: LifelineEvent, out: bool) -> String:
	if event == null or event.label_key.is_empty():
		return TranslationServer.translate("tag.take_out" if out else "tag.put_in")
	var gap: int = state.age_ms - event.at_ms if out else event.at_ms - state.age_ms
	if out and gap > state.rewindable_ms():
		return TranslationServer.translate("tag.take_out")
	var pattern: String = TranslationServer.translate("tag.before" if out else "tag.after")
	return (
		pattern
		. format(
			{
				"amount": TimeUnits.format_amount(maxi(gap, 1)),
				"event": TranslationServer.translate(event.label_key),
			}
		)
	)


static func _event_after(state: VesselState) -> LifelineEvent:
	var next: LifelineEvent = null
	for event: LifelineEvent in state.lifeline.events:
		if event.at_ms > state.age_ms and (next == null or event.at_ms < next.at_ms):
			next = event
	return next


func _state_text(state: VesselState) -> String:
	var event: LifelineEvent = state.lifeline.event_at(state.age_ms)
	return tr("tag.age") if event == null or event.label_key.is_empty() else tr(event.label_key)


func _draw_string(eyelet: Vector2) -> void:
	var gap: Vector2 = _knot - eyelet
	if gap.length() < 30.0:
		return
	var sag: float = minf(gap.length() * 0.16, 46.0)
	var thread: PackedVector2Array = PackedVector2Array()
	for index: int in 17:
		var along: float = index / 16.0
		thread.append(eyelet + gap * along + Vector2(0.0, 4.0 * along * (1.0 - along) * sag))
	draw_polyline(thread, Color(0.0, 0.0, 0.0, 0.5), 3.5, true)
	draw_polyline(thread, Color(0.78, 0.77, 0.74), 1.5, true)
	draw_circle(_knot, 3.0, Color(0.78, 0.77, 0.74))
