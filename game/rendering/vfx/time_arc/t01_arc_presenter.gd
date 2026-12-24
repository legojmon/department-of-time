class_name T01ArcPresenter
extends Node
## Draws the T-01's two arcs of time from what the tool does: a shot of the past (blue) or
## future (orange) emitter whips an arc to the port it selected and lets it go a moment later
## (a miss flicks a short arc at the wall); while F moves time both arcs hold their ports,
## charged and pulsing, so the player sees time run from one object through the tool into the
## other. The crystal tips spit sparks as long as an arc holds ([ToolSpew]).

## Seconds a selection arc stays latched before it lets go.
const SELECT_HOLD_S: float = 0.32
## Seconds a missed shot shows.
const MISS_HOLD_S: float = 0.08

## Brightness of the arcs' reflection on the floor and its height, for rooms with one flat,
## waxed floor (see [member TimeArc.floor_reflection]). 0 draws none.
var floor_reflection: float = 0.0:
	set = set_floor_reflection
var floor_height: float = 0.0

var _tool: T01Tool
var _arcs: Array[TimeArc] = []
## Per side: where the arc ends, kept on the port of the vessel or on the wall it missed at.
var _ends: Array[Node3D] = []
var _spew: ToolSpew
## Per side: seconds the selection arc still holds, and where it points when it is no port.
var _hold_left: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _miss_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _miss: Array[bool] = [false, false]
var _was_transferring: bool = false


## Starts drawing the arcs of [param tool].
func bind(tool: T01Tool) -> void:
	_tool = tool
	var muzzles: Array[Node3D] = []
	var vents: Array[Node3D] = []
	for side: int in 2:
		var new_arc: TimeArc = TimeArc.new()
		new_arc.name = "PastArc" if side == T01Tool.SIDE_PAST else "FutureArc"
		new_arc.arc_seed = 11 + side * 6
		new_arc.floor_reflection = floor_reflection
		new_arc.floor_height = floor_height
		add_child(new_arc)
		_arcs.append(new_arc)
		var end: Node3D = Node3D.new()
		end.name = "%sEnd" % new_arc.name
		end.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(end)
		_ends.append(end)
		muzzles.append(_origin(side))
	_spew = ToolSpew.new()
	_spew.name = "Spew"
	add_child(_spew)
	_spew.set_markers(muzzles, vents)
	_tool.beam_fired.connect(_on_beam_fired)


## The arc of [param side] (for tests and captures).
func arc(side: int) -> TimeArc:
	return _arcs[side]


## True while the arc of [param side] whips out, holds or carries time (not letting go).
func is_holding(side: int) -> bool:
	return _arcs[side].is_attached()


## Where the arc of [param side] ends, in world space.
func end_point(side: int) -> Vector3:
	return _ends[side].global_position


func set_floor_reflection(amount: float) -> void:
	floor_reflection = amount
	for arc_node: TimeArc in _arcs:
		arc_node.floor_reflection = amount
		arc_node.floor_height = floor_height


func _process(delta: float) -> void:
	if _tool == null:
		return
	var transferring: bool = _tool.is_transferring()
	for side: int in 2:
		var arc_node: TimeArc = _arcs[side]
		_hold_left[side] = maxf(_hold_left[side] - delta, 0.0)
		# Employee-borne (P33) has one arc: the wearer's side runs through the cable, not the air.
		var vessel: TimeVessel = _tool.target(side)
		var has_vessel: bool = vessel != null and is_instance_valid(vessel)
		if has_vessel and transferring:
			_miss[side] = false
		_ends[side].global_position = (
			vessel.port_global_position() if has_vessel and not _miss[side] else _miss_point[side]
		)
		var hold: bool = _hold_left[side] > 0.0 or (transferring and has_vessel)
		if hold and not arc_node.is_attached():
			arc_node.attach(_origin(side), _ends[side], side)
		elif not hold and arc_node.is_attached():
			arc_node.release()
			_miss[side] = false
		arc_node.set_transferring(transferring and has_vessel)
		_spew.set_active(arc_node.is_attached(), side)
	if transferring and not _was_transferring:
		_spew.burst()
	_was_transferring = transferring


func _on_beam_fired(rewind: bool, hit_position: Vector3, vessel: TimeVessel) -> void:
	var side: int = T01Tool.SIDE_PAST if rewind else T01Tool.SIDE_FUTURE
	_miss[side] = vessel == null
	_miss_point[side] = hit_position
	_hold_left[side] = MISS_HOLD_S if vessel == null else SELECT_HOLD_S
	_ends[side].global_position = (
		vessel.port_global_position() if vessel != null else hit_position
	)
	# A shot while the last arc still holds is a new whip, not the old arc moved over.
	_arcs[side].cut()
	_arcs[side].attach(_origin(side), _ends[side], side)


func _origin(side: int) -> Node3D:
	var muzzle: Node3D = _tool.muzzle(side)
	return muzzle if muzzle != null else _tool
