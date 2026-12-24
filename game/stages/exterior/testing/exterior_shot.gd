class_name ExteriorShot
extends Node3D
## A fixed camera on one of the exterior environments, for captures and visual review.
##
## Instances [member environment_scene], applies [member setup] to its root (property name to
## value) and looks from [member eye] to [member target]. Used by the scenes under
## [code]res://tests/visual/scenes/exterior_*.tscn[/code] with the capture harness.

@export var environment_scene: PackedScene
@export var eye: Vector3 = Vector3(0.0, 1.65, 0.0)
@export var target: Vector3 = Vector3(0.0, 1.65, -10.0)
@export_range(20.0, 110.0, 0.1) var fov: float = 70.0
## Properties set on the environment's root before it enters the tree.
@export var setup: Dictionary = {}

var _environment: Node3D
var _camera: Camera3D


func _ready() -> void:
	if environment_scene != null:
		_environment = environment_scene.instantiate() as Node3D
		for property: String in setup:
			_environment.set(property, setup[property])
		add_child(_environment)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = fov
	_camera.near = 0.08
	_camera.far = 6000.0
	add_child(_camera)
	_camera.look_at_from_position(eye, target, Vector3.UP)
	_camera.make_current()


## The instanced environment (an [ExteriorSurface] or [ExteriorShaft]).
func environment() -> Node3D:
	return _environment


## The shot's camera.
func camera() -> Camera3D:
	return _camera
