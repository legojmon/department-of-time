class_name TransferSlip
extends Control
## The one form a transfer needs: on the left the thing time is taken out of, on the right the
## thing it goes into, and between them the amount. An empty side says which button fills it;
## with nobody on the other side the wearer's own name is on it. It slides up from the bottom
## edge when the first side is chosen and leaves when both are clear.

const EXTENT: Vector2 = Vector2(980.0, 138.0)
const STUB: float = 372.0

var _tool: T01Tool
var _moved_ms: int = 0
var _reason: String = ""
var _reason_left: float = 0.0
var _show: float = 0.0
var _clock: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(func(moved: int) -> void: _moved_ms = moved)
	Events.transfer_stopped.connect(_on_stopped)
	Events.coupling_changed.connect(_on_coupling_changed)


func bind(tool: T01Tool) -> void:
	_tool = tool


## Pixels of the slip above the bottom edge now, so that other lines can make room.
func risen() -> float:
	return _show * (EXTENT.y + 34.0)


## True once this pair has had time moved between it.
func has_moved() -> bool:
	return _moved_ms > 0


func _process(delta: float) -> void:
	if _tool == null:
		return
	var wanted: bool = _tool.past_target != null or _tool.future_target != null
	_show = move_toward(_show, 1.0 if wanted or _reason_left > 0.0 else 0.0, delta * 5.0)
	_reason_left = maxf(_reason_left - delta, 0.0)
	visible = _show > 0.0
	if not visible:
		return
	_clock += delta
	queue_redraw()


func _draw() -> void:
	var eased: float = 1.0 - pow(1.0 - _show, 3.0)
	draw_set_transform(Vector2(0.0, (1.0 - eased) * (EXTENT.y + 40.0)).round())
	SlipPrint.sheet(self, Rect2(Vector2.ZERO, EXTENT), true)
	for border: float in [STUB, EXTENT.x - STUB]:
		var y: float = 12.0
		while y < EXTENT.y - 8.0:
			draw_circle(Vector2(border, y), 1.3, Color(SlipPrint.INK, 0.5))
			y += 7.0
	_draw_stub(true, 24.0)
	_draw_stub(false, EXTENT.x - STUB + 24.0)
	_draw_middle()
	draw_set_transform(Vector2.ZERO)


func _draw_stub(out: bool, x: float) -> void:
	var ink: Color = SlipPrint.OUT_INK if out else SlipPrint.IN_INK
	var right: float = x + STUB - 48.0
	SlipPrint.line(
		self, SlipPrint.body, Vector2(x, 31.0), tr("slip.out" if out else "slip.in"), 18, ink
	)
	draw_line(Vector2(x, 40.0), Vector2(right, 40.0), ink, 1.5)
	var chosen: TimeVessel = _tool.past_target if out else _tool.future_target
	var vessel: TimeVessel = chosen
	if vessel == null and _tool.is_self_payment():
		vessel = _tool.coupled(T01Tool.SIDE_PAST if out else T01Tool.SIDE_FUTURE)
	if vessel == null or vessel.state == null:
		SlipPrint.mouse(self, Vector2(x, 80.0), out, SlipPrint.INK, ink)
		SlipPrint.line(
			self, SlipPrint.body, Vector2(x + 33.0, 87.0), tr("slip.choose"), 20, SlipPrint.INK
		)
		return
	var state: VesselState = vessel.state
	SlipPrint.line(
		self, SlipPrint.title, Vector2(x, 73.0), vessel.display_name(), 24, SlipPrint.INK
	)
	if _moved_ms > 0:
		SlipPrint.line(
			self,
			SlipPrint.gauge,
			Vector2(right, 31.0),
			TimeUnits.format_amount(-_moved_ms if out else _moved_ms, true),
			18,
			ink,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
	SlipPrint.line(
		self,
		SlipPrint.gauge,
		Vector2(right, 73.0),
		TimeUnits.format_amount(state.age_ms),
		22,
		SlipPrint.INK,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	if chosen == null:
		SlipPrint.line(
			self,
			SlipPrint.body,
			Vector2(x, 112.0),
			tr("slip.mine_out" if out else "slip.mine_in"),
			18,
			ink
		)
		return
	SlipPrint.life(
		self,
		Rect2(x, 92.0, right - x, 20.0),
		state.age_ms / float(state.lifeline.life_ms),
		absi(hash(state.id)),
		ink,
		SlipPrint.marks_of(state)
	)


func _draw_middle() -> void:
	var middle: float = EXTENT.x * 0.5
	var moving: bool = _tool.is_transferring()
	var able: bool = (
		_tool.is_self_payment() or (_tool.past_target != null and _tool.future_target != null)
	)
	if moving or _moved_ms > 0:
		SlipPrint.line(
			self,
			SlipPrint.gauge,
			Vector2(middle, 58.0),
			TimeUnits.format_amount(_moved_ms),
			28,
			SlipPrint.INK,
			HORIZONTAL_ALIGNMENT_CENTER
		)
	if moving:
		# The amount walks from the left stub to the right one.
		for index: int in 9:
			var along: float = fposmod(index / 9.0 + _clock * 1.1, 1.0)
			var x: float = lerpf(STUB + 16.0, EXTENT.x - STUB - 16.0, along)
			var tone: Color = SlipPrint.OUT_INK.lerp(SlipPrint.IN_INK, along)
			draw_rect(Rect2(x, 72.0, 3.0 + 4.0 * float(index % 3 == 0), 12.0), tone)
	elif _reason != "" and _reason_left > 0.0:
		_draw_wrapped(tr(_reason), 88.0)
		return
	if not able:
		if _moved_ms == 0:
			_draw_wrapped(tr("slip.need_two"), 66.0)
		return
	var label: String = tr("slip.moving" if moving else "slip.hold")
	var width: float = SlipPrint.body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var start: float = middle - (width + 40.0) * 0.5
	var row: float = 108.0 if moving or _moved_ms > 0 else 72.0
	SlipPrint.key(self, Vector2(start, row), "F", SlipPrint.INK, moving)
	SlipPrint.line(self, SlipPrint.body, Vector2(start + 40.0, row + 6.5), label, 18, SlipPrint.INK)


func _draw_wrapped(text: String, top: float) -> void:
	var y: float = top
	for part: String in text.split("\n"):
		SlipPrint.line(
			self,
			SlipPrint.body,
			Vector2(EXTENT.x * 0.5, y),
			part,
			18,
			SlipPrint.INK,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		y += 25.0


func _on_started(_past: Node, _future: Node) -> void:
	_moved_ms = 0
	_reason = ""


func _on_stopped(moved_ms: int, reason: int) -> void:
	_moved_ms = moved_ms
	_reason = UiFormat.stop_key(reason).replace("hud.stop.", "slip.stop.")
	_reason_left = 3.5 if _reason != "slip.stop.released" else 0.0


func _on_coupling_changed(_past: Node, _future: Node) -> void:
	_moved_ms = 0
	_reason_left = 0.0
