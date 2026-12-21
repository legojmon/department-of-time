class_name T01ArcPresenter
extends Node
## Draws the T-01's two arcs of time from what the tool does: a shot of the past (blue) or
## future (orange) emitter whips an arc to the port it selected and lets it go a moment later
## (a miss flicks a short arc at the wall); while F moves time both arcs hold their ports,
## charged and pulsing, so the player sees time run from one object through the tool into the
## other.

const PAST_COLOR: Color = Color("67BAFF")
const FUTURE_COLOR: Color = Color("FFA659")
## Seconds a selection arc stays latched before it lets go.
const SELECT_HOLD_S: float = 0.32
## Seconds a missed shot shows.
const MISS_HOLD_S: float = 0.08

var _tool: T01Tool
var _arcs: Array[TimeArc] = []
## Per side: seconds the selection arc still holds, and where it points when it is no port.
var _hold_left: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _miss_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _miss: Array[bool] = [false, false]


## Starts drawing the arcs of [param tool].
func bind(tool: T01Tool) -> void:
	_tool = tool
	for side: int in 2:
		var new_arc: TimeArc = TimeArc.new()
		new_arc.name = "PastArc" if side == T01Tool.SIDE_PAST else "FutureArc"
		new_arc.color = PAST_COLOR if side == T01Tool.SIDE_PAST else FUTURE_COLOR
		add_child(new_arc)
		_arcs.append(new_arc)
	_tool.beam_fired.connect(_on_beam_fired)


## The arc of [param side] (for tests and captures).
func arc(side: int) -> TimeArc:
	return _arcs[side]


func _process(delta: float) -> void:
	if _tool == null:
		return
	var transferring: bool = _tool.is_transferring()
	for side: int in 2:
		var arc_node: TimeArc = _arcs[side]
		arc_node.origin = _tool.muzzle(side)
		if arc_node.origin == null:
			arc_node.origin = _tool
		_hold_left[side] = maxf(_hold_left[side] - delta, 0.0)
		# Employee-borne (P33) has one arc: the wearer's side runs through the cable, not the air.
		var vessel: TimeVessel = _tool.target(side)
		var to_port: bool = vessel != null and is_instance_valid(vessel) and not _miss[side]
		if to_port:
			arc_node.target_point = vessel.port_global_position()
		else:
			arc_node.target_point = _miss_point[side]
		var hold: bool = _hold_left[side] > 0.0 or (transferring and vessel != null)
		if hold and not arc_node.is_holding():
			if transferring:
				_miss[side] = false
				arc_node.latch(vessel.port_global_position())
		elif not hold and arc_node.is_holding():
			arc_node.release()
			_miss[side] = false
		arc_node.set_transferring(transferring and vessel != null)


func _on_beam_fired(rewind: bool, hit_position: Vector3, vessel: TimeVessel) -> void:
	var side: int = T01Tool.SIDE_PAST if rewind else T01Tool.SIDE_FUTURE
	var arc_node: TimeArc = _arcs[side]
	arc_node.origin = _tool.muzzle(side)
	_miss[side] = vessel == null
	_miss_point[side] = hit_position
	_hold_left[side] = MISS_HOLD_S if vessel == null else SELECT_HOLD_S
	arc_node.latch(vessel.port_global_position() if vessel != null else hit_position)
