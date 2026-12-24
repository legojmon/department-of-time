class_name Sight
extends Control
## The middle of the picture. A dot, with a short stack of bars on either side: the left stack
## is the side that gives time, the right one the side that takes it. Empty stacks are faint,
## a chosen side is lit in its colour, and while time runs the bars climb. Under it stands
## what E or G would do, the amount being moved, and why it stopped.

const BARS: int = 5
const BAR: Vector2 = Vector2(9.0, 3.0)
const STEP: float = 5.0

var focus: bool = false
var key: String = ""
var verb: String = ""
## How far R has been held, 0 to 1.
var resetting: float = 0.0

var _tool: T01Tool
var _tube: CanvasGroup
var _amount: Node2D
var _spread: float = 0.0
var _clock: float = 0.0
var _moved_ms: int = 0
var _reason: String = ""
var _reason_left: float = 0.0
var _amount_show: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tube = ScreenInk.tube()
	add_child(_tube)
	_amount = Node2D.new()
	_amount.draw.connect(_draw_amount)
	_tube.add_child(_amount)
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(func(moved: int) -> void: _moved_ms = moved)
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
	var moving: bool = _tool != null and _tool.is_transferring()
	_amount_show = move_toward(_amount_show, 1.0 if moving else 0.0, delta * 7.0)
	_tube.visible = _amount_show > 0.0
	_tube.scale = Vector2(1.0, maxf(smoothstep(0.0, 1.0, _amount_show), 0.02))
	_tube.position = Vector2(0.0, 118.0)
	_amount.queue_redraw()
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


## The amount under way, with the bars walking from the giving side to the taking one.
func _draw_amount() -> void:
	var text: String = TimeUnits.format_amount(_moved_ms)
	var half: float = maxf(ScreenInk.width(ScreenInk.figures, text, 40) * 0.5 + 30.0, 170.0)
	_amount.draw_rect(Rect2(-half, -40.0, half * 2.0, 82.0), ScreenInk.GROUND)
	ScreenInk.line(
		_amount,
		ScreenInk.figures,
		Vector2(0.0, 6.0),
		text,
		40,
		ScreenInk.LIGHT,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	var strip: PackedFloat32Array = BarcodePattern.layout(half * 2.0, 1848)
	for index: int in range(0, strip.size(), 2):
		var x: float = fposmod(strip[index] + _clock * 150.0, half * 2.0)
		var tint: Color = UiStyle.PAST.lerp(UiStyle.FUTURE, x / (half * 2.0))
		var wide: float = minf(strip[index + 1], half * 2.0 - x)
		_amount.draw_rect(Rect2(-half + x, 24.0, wide, 18.0), tint)


func _on_started(_past: Node, _future: Node) -> void:
	_moved_ms = 0
	_reason_left = 0.0


func _on_stopped(moved_ms: int, reason: int) -> void:
	_moved_ms = moved_ms
	var reason_key: String = UiFormat.stop_key(reason).replace("hud.stop.", "slip.stop.")
	if reason_key != "slip.stop.released":
		_reason = tr(reason_key)
		_reason_left = 3.0


func _on_coupling_changed(_past: Node, _future: Node) -> void:
	_reason_left = 0.0
