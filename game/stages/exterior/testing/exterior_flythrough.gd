class_name ExteriorFlythrough
extends Node3D
## Moves a camera along a smooth path through an exterior environment. Run with Godot's
## movie writer to get an image sequence:
## [codeblock]
## godot --path game --write-movie C:/out/frame.png --fixed-fps 30 --resolution 1280x720 \
##       res://tests/visual/scenes/exterior_surface_flythrough.tscn
## [/codeblock]
## The scene quits by itself when the path ends.

@export var environment_scene: PackedScene
## Camera positions along the path.
@export var eyes: PackedVector3Array = PackedVector3Array()
## What the camera looks at, one point per eye.
@export var targets: PackedVector3Array = PackedVector3Array()
@export var seconds: float = 10.0
@export_range(20.0, 110.0, 0.1) var fov: float = 68.0
@export var setup: Dictionary = {}
@export var quit_at_end: bool = true

var _camera: Camera3D
var _time: float = 0.0
var _environment: Node3D


func _ready() -> void:
	_environment = environment_scene.instantiate() as Node3D
	for property: String in setup:
		_environment.set(property, setup[property])
	add_child(_environment)
	_camera = Camera3D.new()
	_camera.fov = fov
	_camera.near = 0.08
	_camera.far = 6000.0
	add_child(_camera)
	_camera.make_current()
	_place(0.0)


func _process(delta: float) -> void:
	_time += delta
	_place(clampf(_time / maxf(seconds, 0.01), 0.0, 1.0))
	if _time >= seconds and quit_at_end:
		get_tree().quit()


## Position on the path at [param t] in 0..1 (Catmull-Rom through the eyes).
func eye_at(t: float) -> Vector3:
	return _sample(eyes, t)


func _place(t: float) -> void:
	if eyes.size() < 2 or targets.size() != eyes.size():
		return
	var eased: float = t * t * (3.0 - 2.0 * t) * 0.3 + t * 0.7
	_camera.look_at_from_position(_sample(eyes, eased), _sample(targets, eased), Vector3.UP)


func _sample(points: PackedVector3Array, t: float) -> Vector3:
	var last: int = points.size() - 1
	var scaled: float = clampf(t, 0.0, 1.0) * last
	var index: int = mini(floori(scaled), last - 1)
	var local: float = scaled - index
	var p0: Vector3 = points[maxi(index - 1, 0)]
	var p1: Vector3 = points[index]
	var p2: Vector3 = points[index + 1]
	var p3: Vector3 = points[mini(index + 2, last)]
	return p1.cubic_interpolate(p2, p0, p3, local)
