class_name ChromaDriver
extends Node
## Pushes a prop's time level into its look: the saturation of every [GeometryInstance3D]
## under the prop root (this node's parent), the colour-flow effect during a transfer and the
## grey, ashy look of an object struck off the register.
##
## Values go into the per-instance uniforms of [code]chroma_object.gdshader[/code]
## ([code]chroma[/code], [code]chroma_next[/code], [code]flow_amount[/code],
## [code]flow_color[/code], [code]flow_plane[/code], [code]struck[/code]), so props share one
## material and still batch: no method here duplicates or replaces a material. Geometry whose
## material lacks a uniform simply ignores it.
## [br][br]
## During a flow the front sweeps across the object again and again along the flow
## direction (towards the port when giving, away from it when receiving); behind the front the
## object shows its newest level, ahead of it the level the sweep started from, so colour
## visibly drains into the port or seeps out of it as the level changes.

## Highest saturation accepted by [method set_chroma] (the shader's range).
const MAX_CHROMA: float = 1.5
## [code]flow_plane[/code] when no transfer runs: the wipe front is far away, so the whole
## object shows [code]chroma[/code].
const IDLE_FLOW_PLANE: Vector4 = Vector4(0.0, 1.0, 0.0, -100000.0)
## Distance the wipe front is kept behind the object when a flow begins, in metres. Larger
## than any prop, so the front never splits the object's saturation until it sweeps.
const FLOW_FRONT_CLEARANCE: float = 50.0
## Seconds one sweep of the front across the object takes.
const SWEEP_SECONDS: float = 1.1
## Distance the front starts before and ends after the object, in metres (covers the
## shader's softness and wobble).
const SWEEP_MARGIN: float = 0.12
## Seconds the struck-off look takes to come or go.
const STRUCK_SECONDS: float = 0.8

const _CHROMA: StringName = &"chroma"
const _CHROMA_NEXT: StringName = &"chroma_next"
const _FLOW_AMOUNT: StringName = &"flow_amount"
const _FLOW_COLOR: StringName = &"flow_color"
const _FLOW_PLANE: StringName = &"flow_plane"
const _STRUCK: StringName = &"struck"

var _chroma_now: float = 0.0
var _chroma_ahead: float = 0.0
var _flowing: bool = false
var _direction: Vector3 = Vector3.UP
var _span: Vector2 = Vector2.ZERO
var _sweep: float = 0.0
var _struck: float = 0.0
var _struck_target: float = 0.0


func _ready() -> void:
	set_process(_flowing or _struck != _struck_target)


## Sets the saturation, clamped to 0..[constant MAX_CHROMA], on every geometry instance under
## the prop root. During a flow the new level appears behind the sweeping front.
func set_chroma(value: float) -> void:
	_chroma_now = clampf(value, 0.0, MAX_CHROMA)
	if _flowing:
		_set_parameter(_CHROMA_NEXT, _chroma_now)
	else:
		_chroma_ahead = _chroma_now
		_set_parameter(_CHROMA, _chroma_now)
		_set_parameter(_CHROMA_NEXT, _chroma_now)


## Starts the colour-flow effect. [param outgoing] is true on the side giving time; the flow
## then travels from the middle of the object (the centre of its geometry) towards its port
## at [param port_world], otherwise from the port into the object. [param color] tints the
## effect (the giving object's colour). The amount starts at 0; raise it with
## [method set_flow_amount].
func begin_flow(outgoing: bool, port_world: Vector3, color: Color) -> void:
	var bounds: AABB = _world_bounds()
	var centre: Vector3 = bounds.get_center()
	_direction = flow_direction(outgoing, centre, port_world)
	_span = extent_along(bounds, _direction)
	_sweep = 0.0
	_flowing = true
	_chroma_ahead = _chroma_now
	var front: float = centre.dot(_direction) - FLOW_FRONT_CLEARANCE
	_set_parameter(_FLOW_COLOR, color)
	_set_parameter(_FLOW_PLANE, Vector4(_direction.x, _direction.y, _direction.z, front))
	_set_parameter(_FLOW_AMOUNT, 0.0)
	_set_parameter(_CHROMA, _chroma_ahead)
	_set_parameter(_CHROMA_NEXT, _chroma_now)
	set_process(true)


## Sets the strength of the colour-flow effect, clamped to 0..1.
func set_flow_amount(amount: float) -> void:
	_set_parameter(_FLOW_AMOUNT, clampf(amount, 0.0, 1.0))


## Ends the colour-flow effect; the whole object shows the current level.
func end_flow() -> void:
	_flowing = false
	_chroma_ahead = _chroma_now
	_set_parameter(_FLOW_AMOUNT, 0.0)
	_set_parameter(_FLOW_PLANE, IDLE_FLOW_PLANE)
	_set_parameter(_CHROMA, _chroma_now)
	_set_parameter(_CHROMA_NEXT, _chroma_now)
	set_process(_struck != _struck_target)


## Struck off the register (true): over [constant STRUCK_SECONDS] the colour drains to grey and
## the surface turns dry and ashy, and the port's pilot lens goes dark. False restores it.
## Nothing here listens to the vessel; the caller connects the struck-off signal.
func set_struck_off(struck: bool) -> void:
	_struck_target = 1.0 if struck else 0.0
	for fitting: PortFitting in _port_fittings():
		fitting.set_struck_off(struck)
	set_process(true)


## True while struck off (or fading into it).
func is_struck_off() -> bool:
	return _struck_target > 0.5


## The current saturation level.
func chroma() -> float:
	return _chroma_now


## True between [method begin_flow] and [method end_flow].
func is_flowing() -> bool:
	return _flowing


func _process(delta: float) -> void:
	if _struck != _struck_target:
		_struck = move_toward(_struck, _struck_target, delta / STRUCK_SECONDS)
		_set_parameter(_STRUCK, smoothstep(0.0, 1.0, _struck))
	if _flowing:
		_sweep += delta / SWEEP_SECONDS
		if _sweep >= 1.0:
			_sweep = fposmod(_sweep, 1.0)
			_chroma_ahead = _chroma_now
			_set_parameter(_CHROMA, _chroma_ahead)
		var w: float = sweep_front(_span, _sweep, SWEEP_MARGIN)
		_set_parameter(_FLOW_PLANE, Vector4(_direction.x, _direction.y, _direction.z, w))
	elif _struck == _struck_target:
		set_process(false)


## Unit direction the colour travels: from the object centre towards the port when giving
## ([param outgoing]), from the port into the object otherwise; straight up when the two
## coincide.
static func flow_direction(outgoing: bool, centre: Vector3, port_world: Vector3) -> Vector3:
	var direction: Vector3 = port_world - centre if outgoing else centre - port_world
	return direction.normalized() if not direction.is_zero_approx() else Vector3.UP


## Smallest and largest projection (x, y) of the corners of [param box] onto [param direction].
static func extent_along(box: AABB, direction: Vector3) -> Vector2:
	var lo: float = INF
	var hi: float = -INF
	for i: int in 8:
		var d: float = box.get_endpoint(i).dot(direction)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	return Vector2(lo, hi)


## Plane offset of the front at sweep phase [param phase] (0..1) across [param span], starting
## [param margin] before it and ending [param margin] after it. Eased so the front slows at
## both ends like a liquid.
static func sweep_front(span: Vector2, phase: float, margin: float) -> float:
	var t: float = smoothstep(0.0, 1.0, clampf(phase, 0.0, 1.0))
	return lerpf(span.x - margin, span.y + margin, t)


func _set_parameter(parameter: StringName, value: Variant) -> void:
	for geometry: GeometryInstance3D in _geometry():
		geometry.set_instance_shader_parameter(parameter, value)


func _geometry() -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	var prop_root: Node = get_parent()
	if prop_root == null:
		return out
	for found: Node in prop_root.find_children("*", "GeometryInstance3D", true, false):
		out.append(found as GeometryInstance3D)
	return out


func _port_fittings() -> Array[PortFitting]:
	var out: Array[PortFitting] = []
	var prop_root: Node = get_parent()
	if prop_root == null:
		return out
	for found: Node in prop_root.find_children("*", "Node3D", true, false):
		if found is PortFitting:
			out.append(found as PortFitting)
	return out


func _world_bounds() -> AABB:
	var box: AABB = AABB(_prop_origin(), Vector3.ZERO)
	var first: bool = true
	for geometry: GeometryInstance3D in _geometry():
		if not geometry.is_inside_tree() or geometry is Label3D:
			continue
		var world: AABB = geometry.global_transform * geometry.get_aabb()
		box = world if first else box.merge(world)
		first = false
	return box


func _prop_origin() -> Vector3:
	var prop_root: Node3D = get_parent() as Node3D
	if prop_root == null or not prop_root.is_inside_tree():
		return Vector3.ZERO
	return prop_root.global_position
