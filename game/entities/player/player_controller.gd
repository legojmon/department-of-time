class_name PlayerController
extends CharacterBody3D
## The new employee in first person: walks, sprints on Shift, jumps on Space with a tight
## arc (about a metre, falling faster than rising), walks up steps of up to 0.3 m, looks with
## the mouse and carries the T-01 (docs/design/12, CONTRACTS.md section 6, DECISIONS C20 and
## C25). Every number that shapes the feel is in [member feel] ([PlayerFeel]).
##
## Scene layout (physics interpolation mode in brackets, architecture.md section 9.2):
## [codeblock]
## Player (CharacterBody3D) [inherit = On]     moves on the physics tick, origin at the feet
## ├── CollisionShape3D (cylinder r 0.35, h 1.8)
## ├── Carrier (ItemCarrier)                   the one-item tool hook
## └── Head (Node3D) [Off]                     yaw, applied the moment the mouse moves
##     ├── Camera3D [Inherit]                  pitch; bob, landing dip and kicks on top
##     │   ├── InteractionProbe                the 12 m aim ray
##     │   └── T01Tool > ViewmodelMotion       the tool's rules and its first-person rig
##     ├── HookAnchor (Marker3D)               where a carried item hangs
##     └── Body (PlayerBody)                   what mirrors see, plus a shadow proxy
## [/codeblock]
##
## Input latency. Mouse look is applied in [method Node._input] from
## [member InputEventMouseMotion.screen_relative], the moment each event arrives, with
## [member Input.use_accumulated_input] off; it never waits for a physics tick. Presses
## (select, swap, clear, jump, transfer, interact) are read from their events, so one that
## starts and ends between two ticks is not lost, and selecting or starting a transfer
## answers in the same frame. The body moves on the physics tick and is drawn interpolated;
## the head inherits that position but its rotation is never interpolated, so interpolation
## adds nothing to the look. [member latency] measures press to first visible answer.
##
## Jump rules live in [JumpModel]: a late jump still works 120 ms after walking off an edge
## and a press up to 120 ms before landing jumps on landing. Steering in the air is about a
## third of the ground's, and speed in the air never exceeds the speed at take-off, so
## hopping gains nothing. The app owns the mouse mode; this node never sets it.

## A foot came down: [param foot] alternates 0 and 1, [param speed] is the horizontal speed
## in m/s and [param surface] the floor collider's [code]surface[/code] metadata (or &"").
signal footstep(foot: int, speed: float, surface: StringName)
## The player took off on a jump.
signal jumped
## The player landed after falling at [param fall_speed] m/s.
signal landed(fall_speed: float)
## The hint action was pressed (H): look for yesterday's note.
signal hint_requested
## Progress of holding reset_room, 0..1; 0 again when released.
signal reset_hold_changed(progress: float)
## The item on the tool hook changed; null when it is empty.
signal held_item_changed(item: Node3D)

## Group every player is in.
const GROUP: StringName = &"player"
## Physics layer bits (CONTRACTS.md section 2).
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 1 << 1
const LAYER_INTERACTABLE: int = 1 << 2
const LAYER_PROPS_DYNAMIC: int = 1 << 3
## Render layer bit of the body that only mirrors see (layer 4).
const RENDER_LAYER_BODY: int = 1 << 3
## Seconds reset_room must be held.
const RESET_HOLD_S: float = 1.0
## Reach of the hands, in metres.
const INTERACT_RANGE_M: float = 2.0
## Optional settings (section, key) that scale the camera kick and field-of-view punch, and
## the head bob and landing dip. A float 0..1 or a bool; absent means full strength.
const SETTING_SCREEN_SHAKE: Array[StringName] = [&"accessibility", &"screen_shake"]
const SETTING_VIEW_BOB: Array[StringName] = [&"accessibility", &"view_bob"]

## Movement, jump, camera and view model tunables. Null uses the defaults.
@export var feel: PlayerFeel
## The T-01 art rig shown in first person (see [ViewmodelMotion] for what a rig must be).
## Null shows the primitive fallback.
@export var viewmodel_scene: PackedScene
## Replaces the placeholder body the mirrors see (a rigged character later). Instanced twice:
## once on the body render layer, once as a shadow-only proxy.
@export var body_scene: PackedScene
## The world-space T-01 the mirror body holds: a rig without the view model projection.
## Null uses the primitive fallback.
@export var body_tool_scene: PackedScene

## Phase of the walk cycle in radians; a footstep every PI. Read-only outside this class.
var bob_phase: float = 0.0
## How much of the walk bob applies, 0 standing to 1 walking (more when sprinting).
var bob_weight: float = 0.0
## 0 walking to 1 sprinting, smoothed.
var sprint_weight: float = 0.0
## Press to first visible answer, in frames (debug overlay on F4, see [InputLatencyOverlay]).
var latency: InputLatencyProbe = InputLatencyProbe.new()
## Forward tip of the head from the wearer's age, in degrees (positive looks down), added to
## the view's pitch (C27, docs/design/46-senescence.md).
var head_pitch_bias_degrees: float = 0.0

var _yaw: float = 0.0
var _pitch: float = 0.0
var _controls_enabled: bool = true
var _menu_open: bool = false
var _sensitivity: float = 0.12
var _invert_y: bool = false
var _player_input: PlayerInput = PlayerInput.new()
var _jump: JumpModel = JumpModel.new()
var _camera_feel: CameraFeel
var _base_fov: float = 70.0
var _stride: float = 0.0
var _foot: int = 0
var _was_on_floor: bool = true
var _fall_speed: float = 0.0
## Fastest the player may steer to in the air: the speed at take-off, at least a walk.
var _air_speed_cap: float = 0.0
## World height the eye is drawn at while a step is being smoothed out.
var _view_height: float = 0.0
var _smoothing_step: bool = false
var _reset_held_s: float = 0.0
var _reset_done: bool = false
var _horizontal_speed: float = 0.0
var _takeoff_height: float = 0.0
var _takeoff_unseen: bool = false
var _accumulated_input_before: bool = true
var _overlay: InputLatencyOverlay

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _probe: InteractionProbe = $Head/Camera3D/InteractionProbe
@onready var _tool: T01Tool = $Head/Camera3D/T01Tool
@onready var _viewmodel: ViewmodelMotion = $Head/Camera3D/T01Tool/ViewmodelMotion
@onready var _carrier: ItemCarrier = $Carrier
@onready var _body: PlayerBody = $Head/Body


func _init() -> void:
	add_to_group(GROUP)


func _enter_tree() -> void:
	_accumulated_input_before = Input.use_accumulated_input
	if feel_or_default().unmerged_mouse_events:
		Input.use_accumulated_input = false


func _exit_tree() -> void:
	Input.use_accumulated_input = _accumulated_input_before
	if is_instance_valid(_overlay):
		_overlay.queue_free()


func _ready() -> void:
	for problem: String in feel_or_default().validate():
		Log.warn(&"player", "PlayerFeel: %s" % problem)
	_jump.configure(feel, Engine.physics_ticks_per_second)
	_camera_feel = CameraFeel.new(feel)
	_base_fov = _camera.fov
	_head.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_head.position = Vector3(0.0, feel.eye_height, 0.0)
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD | LAYER_INTERACTABLE | LAYER_PROPS_DYNAMIC
	floor_snap_length = feel.max_step_height + 0.05
	floor_constant_speed = true
	_air_speed_cap = feel.walk_speed
	_camera.cull_mask = _camera.cull_mask & ~RENDER_LAYER_BODY
	_yaw = _head.rotation.y
	_pitch = _camera.rotation.x
	_body.build(body_scene, body_tool_scene, _tool, feel.eye_height)
	_carrier.held_item_changed.connect(_on_held_item_changed)
	_tool.pulse_interval = feel.transfer_pulse_interval
	_tool.feedback.latch.connect(_on_tool_latch)
	_tool.feedback.transfer_started.connect(_on_tool_transfer_started)
	latency.enabled = OS.is_debug_build()
	_viewmodel.latency = latency
	if latency.enabled:
		_overlay = InputLatencyOverlay.attach(get_tree(), latency)
	_read_settings()
	Settings.changed.connect(_on_settings_changed)


func _input(event: InputEvent) -> void:
	# Look first and at once: nothing between the mouse and the camera but this call.
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_handle_look(motion)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	if _handle_command_event(event):
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_move(delta)
	_update_stride()
	_update_reset_hold(delta)


func _process(delta: float) -> void:
	_update_view(delta)
	_body.set_aim_pitch(_pitch)


## The tunables, creating the defaults when [member feel] is empty.
func feel_or_default() -> PlayerFeel:
	if feel == null:
		feel = PlayerFeel.new()
	return feel


## Turns walking, looking and the tool on or off (cut-scenes, menus that stop the player).
## Disabled, the player coasts to a stop, the transfer is released and the tool is lowered.
func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	_player_input.reset()
	_jump.cancel_press()
	_apply_tool_input()
	if not enabled:
		_reset_held_s = 0.0
		reset_hold_changed.emit(0.0)


## True unless [method set_controls_enabled] turned the controls off.
func controls_enabled() -> bool:
	return _controls_enabled


## Tells the player a menu or panel (the badge, Tab) is over the view: the tool is lowered
## and ignores input; walking and looking go on, because the world does not stop.
func set_menu_open(open: bool) -> void:
	_menu_open = open
	_apply_tool_input()


## True when the tool should be lowered: controls off, a menu open or the game paused.
func is_view_lowered() -> bool:
	return not _controls_enabled or _menu_open or (is_inside_tree() and get_tree().paused)


## The eye camera.
func camera() -> Camera3D:
	return _camera


## The T-01 in the player's hand.
func t01() -> T01Tool:
	return _tool


## The node that holds and moves the T-01's first-person rig.
func viewmodel() -> ViewmodelMotion:
	return _viewmodel


## The aim ray.
func probe() -> InteractionProbe:
	return _probe


## The item on the tool hook, or null.
func held_item() -> Node3D:
	return _carrier.held_item()


## Upward speed in m/s (negative while falling).
func vertical_speed() -> float:
	return velocity.y


## Yaw and pitch of the view in degrees.
func look_angles() -> Vector2:
	return Vector2(rad_to_deg(_yaw), rad_to_deg(_pitch))


## Points the view at [param yaw_degrees] (0 looks along -Z) and [param pitch_degrees]
## (positive looks up), clamped to the pitch limit. Takes effect at once.
func set_look(yaw_degrees: float, pitch_degrees: float) -> void:
	var limit: float = deg_to_rad(feel_or_default().pitch_limit_degrees)
	_yaw = wrapf(deg_to_rad(yaw_degrees), -PI, PI)
	_pitch = clampf(deg_to_rad(pitch_degrees), -limit, limit)
	_apply_view_rotation()


## Applies a look change in degrees (x = yaw to the right, y = pitch down).
func add_look(delta_degrees: Vector2) -> void:
	set_look(rad_to_deg(_yaw) - delta_degrees.x, rad_to_deg(_pitch) - delta_degrees.y)


## Scales the camera kick and the field-of-view punch: 0 turns them off (accessibility).
## The Settings entry [constant SETTING_SCREEN_SHAKE] calls this when it exists.
func set_screen_shake(scale_by: float) -> void:
	_camera_feel.shake_scale = clampf(scale_by, 0.0, 1.0)


## Scales the head bob and the landing dip: 0 turns them off.
func set_view_bob(scale_by: float) -> void:
	_camera_feel.bob_scale = clampf(scale_by, 0.0, 1.0)


## The field of view the camera returns to after a punch, in degrees.
func set_base_fov(degrees: float) -> void:
	_base_fov = degrees
	_camera.fov = _base_fov + _camera_feel.fov_offset()


## Moves the player to [param target] (feet position and facing) without interpolating
## across the jump.
func teleport(target: Transform3D) -> void:
	global_position = target.origin
	velocity = Vector3.ZERO
	var forward: Vector3 = -target.basis.z
	set_look(rad_to_deg(atan2(-forward.x, -forward.z)), rad_to_deg(_pitch))
	_smoothing_step = false
	_was_on_floor = true
	_fall_speed = 0.0
	_takeoff_unseen = false
	_jump.reset()
	_camera_feel.reset()
	reset_physics_interpolation()


## Handles one input event: mouse look and the commands. Returns true when the event was
## used. The engine delivers look through [method Node._input] and everything else through
## [method Node._unhandled_input]; this is the same handling for tests and replays.
func handle_input_event(event: InputEvent) -> bool:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		return _handle_look(motion)
	return _handle_command_event(event)


## Runs one command from [PlayerInput] now. Returns true when it was used: the clear command
## is only used when the T-01 has targets, so Esc can still open the pause menu.
func run_command(command: PlayerInput.Command) -> bool:
	if command == PlayerInput.Command.NONE or not _controls_enabled:
		return false
	if PlayerInput.is_tool_command(command):
		if _menu_open:
			return false
		_mark_tool_press(command)
		return _tool.handle_command(command)
	var used: bool = true
	match command:
		PlayerInput.Command.JUMP:
			latency.press(InputLatencyProbe.Channel.JUMP)
			_jump.press()
		PlayerInput.Command.INTERACT:
			_interact()
		PlayerInput.Command.DROP:
			used = _carrier.drop()
		PlayerInput.Command.HINT:
			hint_requested.emit()
		_:
			used = false
	return used


func _handle_look(motion: InputEventMouseMotion) -> bool:
	if not _controls_enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	latency.press(InputLatencyProbe.Channel.LOOK)
	add_look(PlayerInput.look_delta(motion.screen_relative, _sensitivity, _invert_y))
	latency.respond(InputLatencyProbe.Channel.LOOK)
	return true


func _handle_command_event(event: InputEvent) -> bool:
	return run_command(_player_input.command_for(event))


func _mark_tool_press(command: PlayerInput.Command) -> void:
	match command:
		PlayerInput.Command.SELECT_PAST, PlayerInput.Command.SELECT_FUTURE:
			latency.press(InputLatencyProbe.Channel.SELECT)
		PlayerInput.Command.TRANSFER_PRESS:
			latency.press(InputLatencyProbe.Channel.TRANSFER)


func _move(delta: float) -> void:
	var input_vector: Vector2 = Vector2.ZERO
	if _controls_enabled:
		input_vector = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		# Presses that never were events (pads read as state, scripted Input.action_press).
		if Input.is_action_just_pressed(&"jump"):
			_jump.press()
	var wish: Vector3 = Basis(Vector3.UP, _yaw) * Vector3(input_vector.x, 0.0, input_vector.y)
	var sprinting: bool = (
		_controls_enabled and Input.is_action_pressed(&"sprint") and input_vector.y < -0.2
	)
	var on_floor: bool = is_on_floor()
	var jump_now: bool = _jump.tick(on_floor)
	var top_speed: float = feel.sprint_speed if sprinting else feel.walk_speed
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if on_floor:
		var target: Vector3 = wish * top_speed
		var speeding_up: bool = target.length() > 0.01 and target.dot(horizontal) >= 0.0
		var rate: float = feel.ground_acceleration if speeding_up else feel.ground_deceleration
		horizontal = horizontal.move_toward(target, rate * delta)
		_air_speed_cap = maxf(horizontal.length(), feel.walk_speed)
	elif wish.length() > 0.01:
		# In the air the player steers, at a share of the ground's grip, and never past the
		# speed they left the ground with. Without input the momentum is kept.
		var air_target: Vector3 = wish * minf(top_speed, _air_speed_cap)
		horizontal = horizontal.move_toward(air_target, feel.air_acceleration() * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if jump_now:
		velocity.y = feel.jump_speed()
		_fall_speed = 0.0
		_takeoff_height = global_position.y
		_takeoff_unseen = true
		jumped.emit()
	# Gravity is applied in two halves around the move, so the body moves with the tick's
	# mean speed and the arc is exact: the apex is the configured height at any tick rate.
	var gravity: float = 0.0
	if on_floor and not jump_now:
		velocity.y = 0.0
	else:
		gravity = feel.rise_gravity() if velocity.y > 0.0 else feel.fall_gravity()
		velocity.y -= gravity * delta * 0.5
		_fall_speed = maxf(_fall_speed, -velocity.y)
	var height_before: float = global_position.y
	var vertical_before: float = velocity.y
	if on_floor and not jump_now:
		StairStepper.step_up(self, horizontal * delta, feel.max_step_height)
	move_and_slide()
	if gravity > 0.0 and not is_on_floor():
		velocity.y = maxf(velocity.y - gravity * delta * 0.5, -feel.terminal_fall_speed)
	if _was_on_floor and not jump_now and not is_on_floor() and velocity.y <= 0.0:
		StairStepper.step_down(self, horizontal * delta, feel.max_step_height)
	var grounded: bool = is_on_floor()
	# A step up or a snap down a step moves the feet much faster than walking a ramp does:
	# the eye follows such jumps smoothly instead.
	# Either side of the tick on the floor is enough: a step up can end the tick before the
	# floor is found again, and a snap down starts it in the air. Jumps and landings come
	# with real vertical speed and keep their crisp motion.
	var stepped: bool = absf(global_position.y - height_before) > 0.05
	var level: bool = absf(vertical_before) < 2.0 and not jump_now
	if stepped and level and (grounded or _was_on_floor):
		_smoothing_step = true
	if grounded and not _was_on_floor:
		_camera_feel.land(_fall_speed)
		landed.emit(_fall_speed)
	if grounded:
		_fall_speed = 0.0
	_was_on_floor = grounded
	sprint_weight = move_toward(sprint_weight, 1.0 if sprinting else 0.0, delta * 4.0)


## Counts the distance walked on the floor and emits a footstep every stride.
func _update_stride() -> void:
	var real: Vector3 = get_real_velocity()
	_horizontal_speed = Vector2(real.x, real.z).length()
	if not is_on_floor():
		return
	var length: float = feel.stride_length * lerpf(1.0, 1.25, sprint_weight)
	_stride += _horizontal_speed * get_physics_process_delta_time()
	if _stride >= length:
		_stride = fmod(_stride, length)
		_foot = 1 - _foot
		footstep.emit(_foot, _horizontal_speed, _floor_surface())


func _update_reset_hold(delta: float) -> void:
	var holding: bool = (
		_controls_enabled and not _menu_open and Input.is_action_pressed(&"reset_room")
	)
	if not holding:
		if _reset_held_s > 0.0:
			_reset_held_s = 0.0
			_reset_done = false
			reset_hold_changed.emit(0.0)
		return
	_reset_held_s += delta
	reset_hold_changed.emit(minf(_reset_held_s / RESET_HOLD_S, 1.0))
	if _reset_held_s >= RESET_HOLD_S and not _reset_done:
		_reset_done = true
		_reset_room()


func _reset_room() -> void:
	_tool.stop_transfer()
	var stage: StageRoot = StageRoot.find(self)
	if stage == null:
		stage = Stages.current()
	if stage != null:
		stage.reset_room()


## Head bob, step smoothing, the landing dip, kicks and the field-of-view punch, per
## rendered frame.
func _update_view(delta: float) -> void:
	var length: float = feel.stride_length * lerpf(1.0, 1.25, sprint_weight)
	var moving: float = 0.0
	if is_on_floor():
		moving = clampf(_horizontal_speed / feel.walk_speed, 0.0, 1.6)
	bob_weight = lerpf(bob_weight, moving, 1.0 - exp(-8.0 * delta))
	var interpolated_stride: float = _stride + _horizontal_speed * delta * 0.5
	bob_phase = (_foot + interpolated_stride / length) * PI
	var drawn_height: float = get_global_transform_interpolated().origin.y
	if _smoothing_step:
		var gap: float = drawn_height - _view_height
		var rate: float = maxf(absf(gap) * feel.step_smoothing, 1.2)
		_view_height = move_toward(_view_height, drawn_height, rate * delta)
		# Done only once the drawn body has reached the physics position too: on the first
		# frame after a step the interpolated body has not moved yet, and stopping there
		# would let the rest of the step through unsmoothed.
		_smoothing_step = not (
			is_equal_approx(_view_height, drawn_height)
			and is_equal_approx(drawn_height, global_position.y)
		)
	else:
		_view_height = drawn_height
	if _takeoff_unseen and drawn_height > _takeoff_height + 0.0005:
		_takeoff_unseen = false
		latency.respond(InputLatencyProbe.Channel.JUMP)
	var step_offset: float = clampf(_view_height - drawn_height, -0.4, 0.4)
	# Lowest at each footfall (phase k * PI), highest mid-stride; one sway per two steps.
	var bob: Vector3 = Vector3(
		sin(bob_phase) * feel.bob_amplitude.x,
		-(1.0 - absf(sin(bob_phase))) * feel.bob_amplitude.y,
		0.0
	)
	_camera_feel.step(delta)
	_camera.position = (
		bob * bob_weight * _camera_feel.bob_scale
		+ Vector3(0.0, step_offset, 0.0)
		+ _camera_feel.position_offset()
	)
	_camera.fov = _base_fov + _camera_feel.fov_offset()
	_apply_view_rotation()


## Yaw on the head, pitch and the kick on the camera.
func _apply_view_rotation() -> void:
	if _head == null:
		return
	var kick: Vector3 = _camera_feel.rotation_offset() if _camera_feel != null else Vector3.ZERO
	_head.rotation = Vector3(0.0, _yaw, 0.0)
	var bias: float = deg_to_rad(head_pitch_bias_degrees)
	_camera.rotation = Vector3(_pitch - bias + kick.x, kick.y, kick.z)


func _interact() -> void:
	_probe.refresh()
	var collider: Node = _probe.focused_collider()
	if collider != null and _probe.hit_distance() <= INTERACT_RANGE_M:
		var item: Node3D = ItemCarrier.carriable_root(collider)
		if item != null and _carrier.carry(item):
			return
	if _probe.focused_interactable != null:
		_probe.focused_interactable.interact(self)


func _floor_surface() -> StringName:
	var collision: KinematicCollision3D = get_last_slide_collision()
	if collision == null:
		return &""
	var collider: Object = collision.get_collider()
	if collider == null or not collider.has_meta(&"surface"):
		return &""
	return StringName(str(collider.get_meta(&"surface")))


func _apply_tool_input() -> void:
	_tool.input_enabled = _controls_enabled and not _menu_open
	if not _tool.input_enabled:
		_tool.stop_transfer()


func _on_held_item_changed(item: Node3D) -> void:
	_probe.held_item = item
	held_item_changed.emit(item)


func _on_tool_latch(side: int, strength: float) -> void:
	_camera_feel.latch(side, strength)


func _on_tool_transfer_started(strength: float) -> void:
	_camera_feel.transfer_start(strength)


func _read_settings() -> void:
	_sensitivity = Settings.get_float(&"input", &"mouse_sensitivity")
	_invert_y = Settings.get_bool(&"input", &"invert_y")
	set_screen_shake(_optional_scale(SETTING_SCREEN_SHAKE))
	set_view_bob(_optional_scale(SETTING_VIEW_BOB))


## Value 0..1 of an optional setting that may be a float or a bool; 1 when it is absent.
func _optional_scale(setting: Array[StringName]) -> float:
	if not Settings.has_setting(setting[0], setting[1]):
		return 1.0
	var value: Variant = Settings.get_value(setting[0], setting[1])
	if value is bool:
		var on: bool = value
		return 1.0 if on else 0.0
	if value is float or value is int:
		var amount: float = value
		return clampf(amount, 0.0, 1.0)
	return 1.0


func _on_settings_changed(section: StringName, _key: StringName) -> void:
	if section == &"input" or section == SETTING_SCREEN_SHAKE[0]:
		_read_settings()
