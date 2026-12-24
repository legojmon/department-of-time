class_name ExteriorWalk
extends Node3D
## Walkable test scene: an exterior environment plus the test body at one of its spawn markers.

@export var environment_scene: PackedScene
@export var spawn: StringName = &"BureauSteps"
@export var flying: bool = false

var _environment: Node3D
var _body: ExteriorFlyCamera


func _ready() -> void:
	_environment = environment_scene.instantiate() as Node3D
	add_child(_environment)
	_body = ExteriorFlyCamera.new()
	_body.flying = flying
	add_child(_body)
	var surface: ExteriorSurface = _environment as ExteriorSurface
	if surface != null and surface.rain() != null:
		# The walker parts the rain.
		surface.rain().wake_source = _body.camera()
	if _environment.has_method(&"spawn_transform"):
		var where: Transform3D = _environment.call(&"spawn_transform", spawn)
		_body.global_transform = where


## The instanced environment.
func environment() -> Node3D:
	return _environment


## The test body.
func body() -> ExteriorFlyCamera:
	return _body
