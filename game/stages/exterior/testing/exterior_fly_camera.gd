class_name ExteriorFlyCamera
extends CharacterBody3D
## First-person test body for walking the exterior scenes. Testing only: the game's player
## lives in [code]entities/player[/code].
##
## WASD to move, mouse to look, Shift to run, Space to jump, F to toggle between walking
## (gravity and collision) and flying, Esc to release the mouse.

const _EYE_HEIGHT: float = 1.65
const _WALK_SPEED: float = 3.2
const _RUN_SPEED: float = 7.5
const _FLY_SPEED: float = 14.0
const _JUMP_SPEED: float = 4.6
const _GRAVITY: float = 12.0
const _SENSITIVITY: float = 0.0022

## Start in flying mode.
@export var flying: bool = false
## Capture the mouse on start (off for automated runs).
@export var capture_mouse: bool = true

var _camera: Camera3D
var _pitch: float = 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = 0.9
	add_child(collider)
	_camera = Camera3D.new()
	_camera.position.y = _EYE_HEIGHT
	_camera.fov = 75.0
	_camera.near = 0.08
	_camera.far = 6000.0
	add_child(_camera)
	_camera.make_current()
	if capture_mouse and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-motion.relative.x * _SENSITIVITY)
		_pitch = clampf(_pitch - motion.relative.y * _SENSITIVITY, -1.5, 1.5)
		_camera.rotation.x = _pitch
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_F:
			flying = not flying
		elif key.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	var input: Vector2 = Input.get_vector(
		&"move_left", &"move_right", &"move_forward", &"move_back"
	)
	step(input, Input.is_action_pressed(&"sprint"), Input.is_action_just_pressed(&"jump"), delta)


## Advances the body by one physics step with the given input (x right, y back), so tests
## can walk it without real key presses.
func step(input: Vector2, running: bool, jump: bool, delta: float) -> void:
	if flying:
		var wish: Vector3 = _camera.global_basis * Vector3(input.x, 0.0, input.y)
		global_position += wish * _FLY_SPEED * (2.5 if running else 1.0) * delta
		velocity = Vector3.ZERO
		return
	var speed: float = _RUN_SPEED if running else _WALK_SPEED
	var flat: Vector3 = global_basis * Vector3(input.x, 0.0, input.y) * speed
	velocity.x = flat.x
	velocity.z = flat.z
	if is_on_floor():
		velocity.y = _JUMP_SPEED if jump else 0.0
	else:
		velocity.y -= _GRAVITY * delta
	move_and_slide()


## The body's camera.
func camera() -> Camera3D:
	return _camera
