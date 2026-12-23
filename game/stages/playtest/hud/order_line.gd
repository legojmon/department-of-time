class_name OrderLine
extends Control
## Where you are and the one thing to do, written small in the corner. A finished order gets
## its tick, stays a moment, and gives way to the next. After a while the line steps back so
## that the room can be looked at; anything new brings it forward again.

const STAY_S: float = 9.0
const REST: float = 0.38
const DONE_S: float = 1.5

var _stage: StageRoot
var _shown: ObjectiveDef
var _done_for: float = -1.0
var _awake: float = STAY_S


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
	queue_redraw()


func _draw() -> void:
	if _stage == null or _stage.definition() == null or _shown == null:
		return
	var definition: StageDef = _stage.definition()
	SlipPrint.over_picture(
		self,
		SlipPrint.plain,
		Vector2(0.0, 20.0),
		"%s  %s" % [definition.floor_label, tr(definition.title_key)],
		20,
		HORIZONTAL_ALIGNMENT_LEFT,
		Color(SlipPrint.LIGHT, 0.78)
	)
	var box: Rect2 = Rect2(1.0, 41.0, 18.0, 18.0)
	draw_rect(box.grow(1.5), Color(0.0, 0.0, 0.0, 0.5), false, 4.0)
	draw_rect(box, SlipPrint.LIGHT, false, 1.8)
	SlipPrint.over_picture(self, SlipPrint.title, Vector2(32.0, 59.0), tr(_shown.text_key), 26)
	if _done_for >= 0.0:
		var stroke: float = clampf(_done_for / 0.22, 0.0, 1.0)
		var tick: PackedVector2Array = [Vector2(3, 49), Vector2(9, 57), Vector2(25, 33)]
		var first: float = clampf(stroke * 2.5, 0.0, 1.0)
		var second: float = clampf(stroke * 1.67 - 0.67, 0.0, 1.0)
		draw_line(tick[0], tick[0].lerp(tick[1], first), SlipPrint.LIGHT, 3.5, true)
		if second > 0.0:
			draw_line(tick[1], tick[1].lerp(tick[2], second), SlipPrint.LIGHT, 3.5, true)


func _next() -> ObjectiveDef:
	var last: ObjectiveDef = null
	for objective: ObjectiveDef in _stage.definition().objectives:
		last = objective
		if not _stage.is_objective_done(objective.id):
			break
	return last
