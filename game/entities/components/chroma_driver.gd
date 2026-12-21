class_name ChromaDriver
extends Node
## Pushes a prop's time level into its look: the saturation of every [GeometryInstance3D]
## under the prop root (this node's parent) and the colour-flow effect during a transfer.
##
## Values go into the per-instance uniforms of [code]chroma_object.gdshader[/code]
## ([code]chroma[/code], [code]flow_amount[/code], [code]flow_color[/code],
## [code]flow_plane[/code]), so props share one material and still batch. This is the
## minimal driver: the rendering module extends it (wipe front, particles) behind the same
## methods. Geometry whose material lacks a uniform simply ignores it.

## Highest saturation accepted by [method set_chroma] (the shader's range).
const MAX_CHROMA: float = 1.5
## [code]flow_plane[/code] when no transfer runs: the wipe front is far away, so the whole
## object shows [code]chroma[/code].
const IDLE_FLOW_PLANE: Vector4 = Vector4(0.0, 1.0, 0.0, -100000.0)
## Distance the wipe front is kept behind the object while a flow runs, in metres. Larger
## than any prop, so the front never splits the object's saturation.
const FLOW_FRONT_CLEARANCE: float = 50.0

const _CHROMA: StringName = &"chroma"
const _FLOW_AMOUNT: StringName = &"flow_amount"
const _FLOW_COLOR: StringName = &"flow_color"
const _FLOW_PLANE: StringName = &"flow_plane"


## Sets the saturation, clamped to 0..[constant MAX_CHROMA], on every geometry instance under
## the prop root.
func set_chroma(value: float) -> void:
	_set_parameter(_CHROMA, clampf(value, 0.0, MAX_CHROMA))


## Starts the colour-flow effect. [param outgoing] is true on the side giving time; the flow
## then travels from the object towards its port at [param port_world], otherwise from the
## port into the object. [param color] tints the effect (the giving object's colour). The
## amount starts at 0; raise it with [method set_flow_amount].
func begin_flow(outgoing: bool, port_world: Vector3, color: Color) -> void:
	var centre: Vector3 = _prop_origin()
	var direction: Vector3 = port_world - centre if outgoing else centre - port_world
	direction = direction.normalized() if not direction.is_zero_approx() else Vector3.UP
	var front: float = centre.dot(direction) - FLOW_FRONT_CLEARANCE
	_set_parameter(_FLOW_COLOR, color)
	_set_parameter(_FLOW_PLANE, Vector4(direction.x, direction.y, direction.z, front))
	_set_parameter(_FLOW_AMOUNT, 0.0)


## Sets the strength of the colour-flow effect, clamped to 0..1.
func set_flow_amount(amount: float) -> void:
	_set_parameter(_FLOW_AMOUNT, clampf(amount, 0.0, 1.0))


## Ends the colour-flow effect.
func end_flow() -> void:
	_set_parameter(_FLOW_AMOUNT, 0.0)
	_set_parameter(_FLOW_PLANE, IDLE_FLOW_PLANE)


func _set_parameter(parameter: StringName, value: Variant) -> void:
	var prop_root: Node = get_parent()
	if prop_root == null:
		return
	for found: Node in prop_root.find_children("*", "GeometryInstance3D", true, false):
		(found as GeometryInstance3D).set_instance_shader_parameter(parameter, value)


func _prop_origin() -> Vector3:
	var prop_root: Node3D = get_parent() as Node3D
	if prop_root == null or not prop_root.is_inside_tree():
		return Vector3.ZERO
	return prop_root.global_position
