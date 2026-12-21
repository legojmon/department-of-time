class_name PlaytestProp
extends TemporalProp
## A registered object of the play-test room, built in code as docs/tech/CONTRACTS.md
## section 5 lays out a prop: the root ([TemporalProp]) holds a [TimeVessel], a
## [ChromaDriver], a [code]Port[/code] marker with a brass fitting, and a [code]Visual[/code]
## node that holds the meshes and the collider on the interactable layer, so the aim ray
## finds the object and the player cannot walk through it.
##
## Call [method setup] before the prop enters the tree; subclasses build their meshes in
## [method _build_visual] and show the age in [method TemporalProp._apply_age].

## Everything that moves with the object's pose (meshes and collider).
var visual: Node3D

var _port_marker: Marker3D


## Builds the components for [param archetype] starting at [param age] ("" for the
## archetype's default), with the port at [param port_position] in the prop's space.
func setup(archetype: StringName, age: String, port_position: Vector3) -> void:
	var time_vessel: TimeVessel = TimeVessel.new()
	time_vessel.name = "TimeVessel"
	time_vessel.archetype_id = archetype
	time_vessel.initial_age = age
	time_vessel.port = ^"../Visual/Port"
	add_child(time_vessel)
	var chroma: ChromaDriver = ChromaDriver.new()
	chroma.name = "ChromaDriver"
	add_child(chroma)
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	_port_marker = Marker3D.new()
	_port_marker.name = "Port"
	_port_marker.position = port_position
	visual.add_child(_port_marker)
	_build_visual()
	_add_port_fitting()


## The port marker (where arcs attach).
func port_marker() -> Marker3D:
	return _port_marker


## Override: add meshes and colliders under [member visual].
func _build_visual() -> void:
	pass


## The brass port every registered object carries: a short collar with a dark socket.
func _add_port_fitting() -> void:
	var brass: ShaderMaterial = PlaytestKit.prop_material(Color(0.78, 0.6, 0.3), 0.32, 0.9)
	var collar: MeshInstance3D = PlaytestKit.cylinder(
		_port_marker, "Collar", Vector3.ZERO, 0.035, 0.03, brass, PlaytestKit.NO_COLLISION, 20
	)
	collar.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var socket: MeshInstance3D = PlaytestKit.cylinder(
		_port_marker,
		"Socket",
		Vector3(0.0, 0.0, 0.006),
		0.018,
		0.025,
		PlaytestKit.plain_material(Color(0.03, 0.03, 0.03), 0.4),
		PlaytestKit.NO_COLLISION,
		16
	)
	socket.rotation = Vector3(PI * 0.5, 0.0, 0.0)


## Eases [param current] towards [param target] at [param rate] per second (frame-rate
## independent).
static func approach(current: float, target: float, rate: float, delta: float) -> float:
	return lerpf(current, target, 1.0 - exp(-rate * delta))
