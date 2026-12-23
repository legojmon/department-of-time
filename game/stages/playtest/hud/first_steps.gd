class_name FirstSteps
extends Control
## Teaches a newcomer one thing at a time, by waiting until it has been done: walk, jump,
## point at something that holds time. From there the label and the slip explain themselves.
## The last line, how to put the room back, comes after the first transfer.

enum Step { WALK, JUMP, POINT, QUIET, UNDO, OVER }

const WALKED_M: float = 2.2
const GIVE_UP_S: float = 14.0
const UNDO_S: float = 8.0

var _player: PlayerController
var _step: Step = Step.WALK
var _from: Vector3 = Vector3.INF
var _age: float = 0.0
var _alpha: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.transfer_stopped.connect(_on_transfer_stopped)
	Events.coupling_changed.connect(_on_coupling_changed)


func bind(player: PlayerController) -> void:
	_player = player


## Ends the lesson (rooms after the first one).
func skip() -> void:
	_step = Step.OVER


func step() -> Step:
	return _step


func _process(delta: float) -> void:
	if _player == null or _step == Step.OVER:
		visible = false
		return
	_age += delta
	if _from == Vector3.INF:
		_from = _player.global_position
	match _step:
		Step.WALK:
			if _player.global_position.distance_to(_from) > WALKED_M:
				_go(Step.JUMP)
		Step.JUMP:
			if _player.velocity.y > 1.0 or _age > GIVE_UP_S:
				_go(Step.POINT)
		Step.POINT:
			if _player.probe().focused_vessel != null:
				_go(Step.QUIET)
		Step.UNDO:
			if _age > UNDO_S:
				_go(Step.OVER)
	_alpha = move_toward(_alpha, 0.0 if _step == Step.QUIET else 1.0, delta * 4.0)
	modulate.a = _alpha
	queue_redraw()


func _draw() -> void:
	match _step:
		Step.WALK:
			_row(["W", "A", "S", "D"], tr("lesson.walk"))
		Step.JUMP:
			_row(["Space"], tr("lesson.jump"), ["Shift"], tr("lesson.run"))
		Step.POINT:
			_row([], tr("lesson.point"))
		Step.UNDO:
			_row(["R"], tr("lesson.undo"))


## Keys and what they do, centred on this control's origin.
func _row(
	keys: PackedStringArray, text: String, more: PackedStringArray = [], more_text: String = ""
) -> void:
	var width: float = _measure(keys, text)
	if not more.is_empty():
		width += 44.0 + _measure(more, more_text)
	var x: float = _part(-width * 0.5, keys, text)
	if not more.is_empty():
		_part(x + 44.0, more, more_text)


func _part(from: float, keys: PackedStringArray, text: String) -> float:
	var x: float = from
	for label: String in keys:
		x += SlipPrint.key(self, Vector2(x, 0.0), label, SlipPrint.LIGHT) + 5.0
	x += 8.0 if not keys.is_empty() else 0.0
	return x + SlipPrint.over_picture(self, SlipPrint.body, Vector2(x, 8.0), text, 24)


static func _measure(keys: PackedStringArray, text: String) -> float:
	var width: float = 8.0 if not keys.is_empty() else 0.0
	for label: String in keys:
		var letters: float = (
			SlipPrint.body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		)
		width += maxf(30.0, letters + 18.0) + 5.0
	return width + SlipPrint.body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x


func _go(next: Step) -> void:
	_step = next
	_age = 0.0
	_alpha = 0.0


func _on_coupling_changed(_past: Node, _future: Node) -> void:
	if _step < Step.QUIET:
		_go(Step.QUIET)


func _on_transfer_stopped(moved_ms: int, _reason: int) -> void:
	if moved_ms > 0 and _step < Step.UNDO:
		_go(Step.UNDO)
