class_name PlaytestHints
extends Node
## Offers a room's hints one at a time, only to a player who is stuck: after
## [constant FIRST_S] seconds without progress, then every [constant NEXT_S]. Progress is a
## target chosen that was not chosen before, or an objective that changed.

const FIRST_S: float = 60.0
const NEXT_S: float = 45.0
const SHOW_S: float = 7.0

var _hud: PlaytestHud
var _lines: PackedStringArray = []
var _next: int = 0
var _left: float = FIRST_S
var _seen: Dictionary[int, bool] = {}


func bind(hud: PlaytestHud, lines: PackedStringArray) -> void:
	_hud = hud
	_lines = lines
	Events.coupling_changed.connect(_on_coupling_changed)
	Events.objective_changed.connect(_on_objective_changed)


func _process(delta: float) -> void:
	if _hud == null or _next >= _lines.size() or get_tree().paused:
		return
	_left -= delta
	if _left > 0.0:
		return
	_hud.show_notice(_lines[_next], SHOW_S)
	_next += 1
	_left = NEXT_S


func _on_coupling_changed(past: Node, future: Node) -> void:
	for target: Node in [past, future]:
		if target == null or _seen.has(target.get_instance_id()):
			continue
		_seen[target.get_instance_id()] = true
		_left = maxf(_left, FIRST_S)


func _on_objective_changed(_stage_id: StringName, _id: StringName, done: bool) -> void:
	if done:
		_next = _lines.size()
