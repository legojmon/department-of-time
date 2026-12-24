class_name OrderLine
extends Control
## Where you are and the one thing to do, small in the corner. A finished order fills its
## square, stays a moment, and gives way to the next. After a while the line steps back so
## that the room can be looked at; anything new brings it forward again.

const STAY_S: float = 9.0
const REST: float = 0.38
const DONE_S: float = 1.5
const LETTERS_PER_S: float = 46.0

var _stage: StageRoot
var _shown: ObjectiveDef
var _done_for: float = -1.0
var _awake: float = STAY_S
var _written: float = 0.0
var _writing: ObjectiveDef


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(stage: StageRoot) -> void:
	_stage = stage


## Brings the line forward again.
func wake() -> void:
	_awake = STAY_S


func _process(delta: float) -> void:
	if _stage == null or _stage.definition() == null:
		return
	_awake -= delta
	modulate.a = move_toward(modulate.a, 1.0 if _awake > 0.0 else REST, delta * 1.6)
	if _shown == null:
		_shown = _next()
		_done_for = -1.0
	elif _stage.is_objective_done(_shown.id):
		_done_for = maxf(_done_for, 0.0) + delta
		if _done_for < delta * 1.5:
			wake()
		var next: ObjectiveDef = _next()
		if _done_for > DONE_S and next != null:
			_shown = next
			_done_for = -1.0
			wake()
	else:
		_done_for = -1.0
		var first: ObjectiveDef = _next()
		if first != _shown:
			_shown = first  # the room was put back
			wake()
	if _writing != _shown:
		_writing = _shown
		_written = 0.0
	_written += delta * LETTERS_PER_S
	queue_redraw()


func _draw() -> void:
	if _stage == null or _stage.definition() == null or _shown == null:
		return
	var definition: StageDef = _stage.definition()
	var floor_width: float = ScreenInk.width(ScreenInk.bold, definition.floor_label, 19)
	draw_rect(Rect2(-2.0, -2.0, floor_width + 22.0, 32.0), Color(0.0, 0.0, 0.0, 0.4))
	draw_rect(Rect2(0.0, 0.0, floor_width + 18.0, 28.0), ScreenInk.LIGHT)
	ScreenInk.line(
		self, ScreenInk.bold, Vector2(9.0, 21.0), definition.floor_label, 19, ScreenInk.CUT
	)
	ScreenInk.over_picture(
		self,
		ScreenInk.plain,
		Vector2(floor_width + 32.0, 21.0),
		tr(definition.title_key),
		20,
		ScreenInk.DIM
	)
	# The order writes itself out; done, its square fills and it steps back.
	var text: String = tr(_shown.text_key)
	var written: String = text.left(ceili(_written))
	var done: float = clampf(_done_for / 0.18, 0.0, 1.0)
	draw_rect(Rect2(-1.0, 44.0, 22.0, 22.0), Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(Rect2(2.0, 47.0, 16.0, 16.0), ScreenInk.LIGHT, false, 2.0)
	if done > 0.0:
		draw_rect(Rect2(2.0, 47.0 + 16.0 * (1.0 - done), 16.0, 16.0 * done), ScreenInk.LIGHT)
	ScreenInk.over_picture(
		self,
		ScreenInk.bold,
		Vector2(34.0, 64.0),
		written,
		25,
		Color(ScreenInk.LIGHT, lerpf(1.0, 0.55, done))
	)


func _next() -> ObjectiveDef:
	var last: ObjectiveDef = null
	for objective: ObjectiveDef in _stage.definition().objectives:
		last = objective
		if not _stage.is_objective_done(objective.id):
			break
	return last
