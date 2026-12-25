class_name Sight
extends Control
## The middle of the picture. A dot, with a short stack of bars on either side: the left stack
## is the side that gives time, the right one the side that takes it. Empty stacks are faint,
## a chosen side is lit in its colour, and while time runs the bars climb. Under it stands
## what E or G would do, and why a transfer stopped.

const BARS: int = 5
const BAR: Vector2 = Vector2(9.0, 3.0)
const STEP: float = 5.0

var focus: bool = false
var key: String = ""
var verb: String = ""
## How far R has been held, 0 to 1.
var resetting: float = 0.0

var _tool: T01Tool
var _spread: float = 0.0
var _clock: float = 0.0
var _reason: String = ""
var _reason_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.transfer_started.connect(_on_started)
	Events.transfer_stopped.connect(_on_stopped)
	Events.coupling_changed.connect(_on_coupling_changed)


func bind(tool: T01Tool) -> void:
	_tool = tool


## Says what [param new_key] would do to what is aimed at.
func offer(new_key: String, new_verb: String) -> void:
	key = new_key
	verb = new_verb


func _process(delta: float) -> void:
	_clock += delta
	_reason_left = maxf(_reason_left - delta, 0.0)
	_spread = lerpf(1.0 if focus else 0.0, _spread, exp(-delta * 18.0))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-4.0, -4.0, 8.0, 8.0), Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(Rect2(-2.0, -2.0, 4.0, 4.0), ScreenInk.LIGHT)
	if _tool != null and not _tool.stowed:
		_draw_stack(true, _tool.past_target != null)
		_draw_stack(false, _tool.future_target != null)
	if resetting > 0.0:
		_draw_resetting()
		return
	var row: float = 64.0
	if key != "":
		ScreenInk.prompt(self, Vector2(0.0, row), key, verb)
		row += 54.0
	_draw_transfer_hint(row)


## One side's bars. Chosen, they stand closed up beside the dot; aimed, they open a little.
func _draw_stack(out: bool, chosen: bool) -> void:
	var toward: float = -1.0 if out else 1.0
	var gap: float = 15.0 + 5.0 * _spread
	var tint: Color = UiStyle.PAST if out else UiStyle.FUTURE
	var moving: bool = _tool.is_transferring()
	var top: float = -(BARS * STEP - 2.0) * 0.5
	for index: int in BARS:
		var ink: Color = Color(ScreenInk.LIGHT, 0.28 + 0.3 * _spread)
		if chosen:
			ink = tint
			if moving:
				# The giving side runs down, the taking side climbs.
				var along: float = fposmod(_clock * 1.7 + index / float(BARS) * toward, 1.0)
				ink.a = lerpf(1.0, 0.18, along)
		elif focus:
			ink = Color(tint, 0.62)
		var left: float = gap if toward > 0.0 else -gap - BAR.x
		var bar: Rect2 = Rect2(Vector2(left, top + index * STEP), BAR)
		draw_rect(bar.grow(1.5), Color(0.0, 0.0, 0.0, 0.42 * ink.a))
		draw_rect(bar, ink)


## What the transfer waits for: the other side, or F.
func _draw_transfer_hint(row: float) -> void:
	if _tool == null or _tool.is_transferring():
		return
	if _reason_left > 0.0:
		_words(row, _reason)
		return
	var past: bool = _tool.past_target != null
	var future: bool = _tool.future_target != null
	if not past and not future:
		return
	if (past and future) or _tool.is_self_payment():
		ScreenInk.prompt(self, Vector2(0.0, row), "F", tr("slip.hold"))
	elif past:
		ScreenInk.prompt(self, Vector2(0.0, row), ">", tr("status.choose_in"))
	else:
		ScreenInk.prompt(self, Vector2(0.0, row), "<", tr("status.choose_out"))


func _draw_resetting() -> void:
	var strip: Rect2 = Rect2(-120.0, 50.0, 240.0, 16.0)
	draw_rect(strip.grow(6.0), Color(ScreenInk.GROUND, 0.8))
	ScreenInk.bars(self, strip, resetting, 1848)
	_words(104.0, tr("hud.resetting"))


func _words(row: float, text: String) -> void:
	ScreenInk.prompt(self, Vector2(0.0, row), "", text)


func _on_started(_past: Node, _future: Node) -> void:
	_reason_left = 0.0


func _on_stopped(_moved_ms: int, reason: int) -> void:
	var reason_key: String = UiFormat.stop_key(reason).replace("hud.stop.", "slip.stop.")
	if reason_key != "slip.stop.released":
		_reason = tr(reason_key)
		_reason_left = 3.0


func _on_coupling_changed(_past: Node, _future: Node) -> void:
	_reason_left = 0.0
