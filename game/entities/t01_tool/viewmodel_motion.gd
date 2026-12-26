class_name ViewmodelMotion
extends Node3D
## Holds the T-01 in first person and gives it weight. It instances an art rig from a
## [PackedScene] slot ([member viewmodel_scene], or the player's, or the primitive fallback),
## drives it through the rig API ([T01RigLink]) and moves it with springs from
## [PlayerFeel]: it lags behind the view when the view turns, bobs with the walk, trails on
## a jump and takes the landing, kicks when a target latches (away from the emitter that
## fired), recoils when a transfer starts and trembles while time flows, pulls in near
## walls and sinks out of view while a menu is open, the controls are off or the game is
## paused.
##
## What a rig scene must be: a [Node3D] whose root transform is the rest pose in eye space
## (-Z forward, +X right, +Y up, origin at the eye), with the methods and markers listed in
## [T01RigLink]. Its meshes are put on the view model render layer (3) without shadows.
## [member rig_offset] moves a rig that was authored somewhere else.
##
## Effects that start at the muzzle must not use the rig's own markers: a view model is
## usually drawn with its own field of view, so a marker is not where the muzzle appears on
## screen. [method muzzle_anchor] returns a node kept at the matching point in the world's
## projection every frame; attach arcs there.
##
## Placed under the [T01Tool] (itself at the eye camera's origin). Everything runs per
## rendered frame with physics interpolation off, and a kick is applied in the frame of
## the press that caused it.

## Render layer bit of the view model (layer 3).
const LAYER: int = 1 << 2
## The primitive stand-in used when no rig is given.
const FALLBACK_SCENE_PATH: String = "res://entities/t01_tool/fallback/t01_fallback_rig.tscn"
## Share of the latch kick played when a command was refused: the dry click.
const REFUSED_KICK: float = 0.25

## The rig to show. Null takes [member PlayerController.viewmodel_scene], then the fallback.
@export var viewmodel_scene: PackedScene
## Extra placement applied before the rig's own root transform.
@export var rig_offset: Transform3D = Transform3D.IDENTITY
## Put every mesh of the rig on the view model layer and turn its shadows off.
@export var enforce_view_layer: bool = true
## Strength of the fill light that keeps the tool readable in dark rooms (it lights the
## view model layer only).
@export_range(0.0, 2.0, 0.01) var fill_energy: float = 0.24

## Tunables. Taken from the player when there is one.
var feel: PlayerFeel
## The link that drives the current rig.
var link: T01RigLink
## Optional: told when a latch or a transfer start first shows in the pose.
var latency: InputLatencyProbe
## The hand's tremble this frame (age), added to the tool: metres in camera space and degrees.
var tremor_position: Vector3 = Vector3.ZERO
var tremor_rotation_degrees: Vector3 = Vector3.ZERO

var _tool: T01Tool
var _player: PlayerController
var _camera: Camera3D
var _mount: Node3D
var _rig: Node3D
var _fill: OmniLight3D
var _anchors: Array[Node3D] = []
var _rig_fov: float = 0.0
var _last_look: Vector2 = Vector2.ZERO
var _sway: ViewSpring = ViewSpring.new()
var _kick_position: ViewSpring = ViewSpring.new()
var _kick_rotation: ViewSpring = ViewSpring.new()
var _air: ViewSpring = ViewSpring.new()
var _lower: ViewSpring = ViewSpring.new()
var _tuck: ViewSpring = ViewSpring.new()
## Every spring, listed once so the per-frame loop allocates nothing.
var _springs: Array[ViewSpring] = [_sway, _kick_position, _kick_rotation, _air, _lower, _tuck]
var _clock: float = 0.0
var _latch_shown: bool = true
var _transfer_shown: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_tool = get_parent() as T01Tool
	_player = _find_ancestor_player()
	_camera = _find_ancestor_camera()
	if feel == null:
		feel = _player.feel_or_default() if _player != null else PlayerFeel.new()
	_mount = Node3D.new()
	_mount.name = "Mount"
	add_child(_mount)
	for side_name: String in ["MuzzleAnchor_Past", "MuzzleAnchor_Future"]:
		var anchor: Node3D = Node3D.new()
		anchor.name = side_name
		add_child(anchor)
		_anchors.append(anchor)
	_add_fill_light()
	var scene: PackedScene = viewmodel_scene
	if scene == null and _player != null:
		scene = _player.viewmodel_scene
	set_rig_scene(scene)
	if _tool != null:
		_tool.feedback.latch.connect(_on_latch)
		_tool.feedback.unlatch.connect(_on_unlatch)
		_tool.feedback.refused.connect(_on_refused)
		_tool.feedback.transfer_started.connect(_on_transfer_started)
	if _player != null:
		_player.landed.connect(_on_landed)
	snap_to_rest()


func _process(delta: float) -> void:
	advance(delta)
	_report_latency()


## Moves the tool on by [param delta] seconds: springs, pose, the rig's state and the muzzle
## anchors. Called once per rendered frame; tests and captures call it with a fixed step.
func advance(delta: float) -> void:
	var step: float = clampf(delta, 0.0, 0.1)
	_clock += step
	_update_springs(step)
	_pose()
	if link != null and _tool != null:
		link.sync(_tool)
	_update_anchors()


## Replaces the rig with an instance of [param scene] (null: the fallback). Returns the new
## rig's root.
func set_rig_scene(scene: PackedScene) -> Node3D:
	if _rig != null:
		_mount.remove_child(_rig)
		_rig.queue_free()
		_rig = null
	var new_rig: Node3D = scene.instantiate() as Node3D if scene != null else null
	if scene != null and new_rig == null:
		Log.warn(&"player", "viewmodel_scene root is not a Node3D; using the fallback rig")
	if new_rig == null:
		new_rig = (load(FALLBACK_SCENE_PATH) as PackedScene).instantiate() as Node3D
	new_rig.transform = rig_offset * new_rig.transform
	new_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mount.add_child(new_rig)
	_rig = new_rig
	link = T01RigLink.new(new_rig)
	var missing: PackedStringArray = link.missing()
	if not missing.is_empty():
		Log.warn(&"player", "view model rig lacks: %s" % ", ".join(missing))
	if enforce_view_layer:
		apply_view_layer(new_rig)
	_rig_fov = find_fov_override(new_rig)
	_update_anchors()
	return new_rig


## The rig being shown.
func rig() -> Node3D:
	return _rig


## A node that sits where the muzzle of [param side] (0 past, 1 future) appears on screen,
## expressed in the world's projection: the place to start an arc. Never null; it rests at
## the eye when the rig has no muzzle marker.
func muzzle_anchor(side: int) -> Node3D:
	return _anchors[clampi(side, 0, 1)]


## The rig's own muzzle marker of [param side], or null. Its position is in the view
## model's projection; see [method muzzle_anchor].
func muzzle_marker(side: int) -> Node3D:
	return link.muzzle(side) if link != null else null


## The rig's vent marker (0 left, 1 right), or null.
func vent_marker(index: int) -> Node3D:
	if link == null:
		return null
	return link.marker(T01RigLink.VENT_LEFT if index == 0 else T01RigLink.VENT_RIGHT)


## Brings the tool to rest at once (no raise or settle): cut-scene cuts and captures.
func snap_to_rest() -> void:
	var lowered: float = 1.0 if _wants_lowered() else 0.0
	_lower.snap(Vector3(lowered, 0.0, 0.0))
	for spring: ViewSpring in [_sway, _kick_position, _kick_rotation, _air, _tuck]:
		spring.snap()
	if _player != null:
		_last_look = _player.look_angles()
	_pose()
	_update_anchors()


## 0 when the tool is up, 1 when it is fully lowered.
func lowered_amount() -> float:
	return clampf(_lower.value.x, 0.0, 1.0)


## The pose added to the rig's rest pose this frame (for tests and effects).
func dynamic_transform() -> Transform3D:
	return _mount.transform


## Kicks the tool as a latch on [param side] does, scaled by [param strength].
func kick_latch(side: int, strength: float = 1.0) -> void:
	var away: float = -1.0 if side == T01Tool.SIDE_PAST else 1.0
	var turn: Vector3 = feel.latch_kick_rotation_degrees * (PI / 180.0)
	_kick_position.frequency_hz = feel.kick_return_hz
	_kick_rotation.frequency_hz = feel.kick_return_hz
	_kick_position.kick_to_peak(Vector3(0.0, 0.0, feel.latch_kick_back) * strength)
	_kick_rotation.kick_to_peak(Vector3(turn.x, turn.y * away, turn.z * away) * strength)


## Kicks the tool as the start of a transfer does.
func kick_recoil(strength: float = 1.0) -> void:
	_kick_position.frequency_hz = feel.kick_return_hz
	_kick_rotation.frequency_hz = feel.kick_return_hz
	_kick_position.kick_to_peak(Vector3(0.0, 0.0, feel.recoil_kick_back) * strength)
	_kick_rotation.kick_to_peak(
		Vector3(deg_to_rad(feel.recoil_kick_pitch_degrees), 0.0, 0.0) * strength
	)


## Every [GeometryInstance3D] under [param root] goes on the view model layer, shadows off.
static func apply_view_layer(root: Node) -> void:
	var nodes: Array[Node] = root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		nodes.append(root)
	for found: Node in nodes:
		var geometry: GeometryInstance3D = found as GeometryInstance3D
		geometry.layers = LAYER
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The field of view, in degrees, that the meshes under [param root] are drawn with when
## their materials override it ([member BaseMaterial3D.use_fov_override], or a shader
## uniform named [code]fov_override[/code], unless a bool uniform [code]viewmodel[/code]
## next to it is off); 0 when none does.
static func find_fov_override(root: Node) -> float:
	var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.append(root)
	for found: Node in nodes:
		var instance: MeshInstance3D = found as MeshInstance3D
		var candidates: Array[Material] = [instance.material_override]
		for surface: int in instance.get_surface_override_material_count():
			candidates.append(instance.get_active_material(surface))
		for material: Material in candidates:
			var fov: float = _material_fov(material)
			if fov > 0.0:
				return fov
	return 0.0


## Where a point at [param eye_space] drawn with a vertical field of view of
## [param drawn_fov] degrees appears, as a point in eye space of a camera with
## [param camera_fov] degrees: same depth, sideways and up scaled to hit the same pixel.
static func match_projection(eye_space: Vector3, drawn_fov: float, camera_fov: float) -> Vector3:
	if drawn_fov <= 0.0 or camera_fov <= 0.0:
		return eye_space
	var scale_by: float = tan(deg_to_rad(camera_fov) * 0.5) / tan(deg_to_rad(drawn_fov) * 0.5)
	return Vector3(eye_space.x * scale_by, eye_space.y * scale_by, eye_space.z)


static func _material_fov(material: Material) -> float:
	var base: BaseMaterial3D = material as BaseMaterial3D
	if base != null:
		return base.fov_override if base.use_fov_override else 0.0
	var shader: ShaderMaterial = material as ShaderMaterial
	if shader != null:
		# A shader may carry a switch for the override, as BaseMaterial3D does.
		var enabled: Variant = shader.get_shader_parameter(&"viewmodel")
		if enabled is bool:
			var on: bool = enabled
			if not on:
				return 0.0
		var value: Variant = shader.get_shader_parameter(&"fov_override")
		if value is float:
			var degrees: float = value
			return degrees
	return 0.0


func _update_springs(step: float) -> void:
	_sway.frequency_hz = feel.sway_spring_hz
	_sway.damping_ratio = feel.sway_spring_damping
	_kick_position.frequency_hz = feel.kick_return_hz
	_kick_position.damping_ratio = feel.kick_return_damping
	_kick_rotation.frequency_hz = feel.kick_return_hz
	_kick_rotation.damping_ratio = feel.kick_return_damping
	_air.frequency_hz = feel.air_spring_hz
	_air.damping_ratio = feel.air_spring_damping
	_lower.frequency_hz = feel.lower_spring_hz
	_lower.damping_ratio = feel.lower_spring_damping
	_tuck.frequency_hz = feel.lower_spring_hz * 2.0
	if _player != null:
		# The view turned: the tool stays behind by a share of the turn, then catches up.
		var look: Vector2 = _player.look_angles()
		var turned: Vector2 = Vector2(
			wrapf(look.x - _last_look.x, -180.0, 180.0), look.y - _last_look.y
		)
		_last_look = look
		var lag: Vector3 = _sway.value + Vector3(turned.x, turned.y, 0.0) * feel.sway_lag
		_sway.value = lag.limit_length(feel.sway_max_degrees)
		var rising: float = _player.vertical_speed() if not _player.is_on_floor() else 0.0
		_air.target = Vector3(
			0.0, clampf(-rising * feel.air_trail, -feel.air_trail_max, feel.air_trail_max), 0.0
		)
		var distance: float = _player.probe().hit_distance()
		var tuck: float = clampf((feel.tuck_distance - distance) / (feel.tuck_distance * 0.6), 0, 1)
		_tuck.target = Vector3(tuck, 0.0, 0.0)
	_lower.target = Vector3(1.0 if _wants_lowered() else 0.0, 0.0, 0.0)
	for spring: ViewSpring in _springs:
		spring.step(step)


func _pose() -> void:
	var offset: Vector3 = Vector3.ZERO
	var turn: Vector3 = Vector3.ZERO
	# Sway: yaw lag > 0 means the view turned left and the tool is still to the right.
	var lag: Vector3 = _sway.value
	offset += Vector3(lag.x, -lag.y, 0.0) * feel.sway_slide
	var sway: Basis = Basis.from_euler(
		Vector3(-deg_to_rad(lag.y), -deg_to_rad(lag.x), deg_to_rad(lag.x) * 0.4)
	)
	if _player != null:
		var walk: float = _player.bob_weight
		var phase: float = _player.bob_phase
		offset += (
			Vector3(sin(phase) * feel.viewmodel_bob.x, cos(phase * 2.0) * feel.viewmodel_bob.y, 0)
			* walk
		)
		turn.z += sin(phase) * deg_to_rad(feel.viewmodel_bob_roll_degrees) * walk
		var sprint: float = smoothstep(0.0, 1.0, _player.sprint_weight)
		offset += feel.sprint_offset * sprint
		turn += feel.sprint_rotation_degrees * (PI / 180.0) * sprint
	# Jump and landing: the tool trails the vertical motion and tips with it.
	offset.y += _air.value.y
	turn.x += _air.value.y * 1.5
	# Latch and recoil kicks: +Z is back towards the shoulder.
	offset += _kick_position.value
	turn += _kick_rotation.value
	if _tool != null and _tool.is_transferring():
		var flow: float = _tool.flow_rate()
		var tremble: Vector3 = Vector3(
			sin(_clock * 53.0) + 0.5 * sin(_clock * 97.0 + 1.3),
			sin(_clock * 61.0 + 0.7) + 0.5 * sin(_clock * 89.0),
			0.0
		)
		offset += tremble * feel.jitter_position * flow
		offset.z += feel.transfer_brace_back * flow
		turn.x -= deg_to_rad(feel.transfer_brace_pitch_degrees) * flow
		turn.z += sin(_clock * 47.0) * deg_to_rad(feel.jitter_rotation_degrees) * flow
	var tuck: float = smoothstep(0.0, 1.0, clampf(_tuck.value.x, 0.0, 1.0))
	offset += feel.tuck_offset * tuck
	turn += feel.tuck_rotation_degrees * (PI / 180.0) * tuck
	var lowered: float = smoothstep(0.0, 1.0, lowered_amount())
	offset += feel.lowered_offset * lowered
	turn += feel.lowered_rotation_degrees * (PI / 180.0) * lowered
	offset += tremor_position
	turn += tremor_rotation_degrees * (PI / 180.0)
	# Kicks and leans turn the tool about the wrist; the sway turns it about the eye.
	var lean: Basis = Basis.from_euler(turn)
	var about_wrist: Transform3D = Transform3D(
		lean, feel.viewmodel_pivot - lean * feel.viewmodel_pivot
	)
	_mount.transform = (
		Transform3D(Basis.IDENTITY, offset) * Transform3D(sway, Vector3.ZERO) * about_wrist
	)
	if _rig != null:
		_rig.visible = lowered < 0.995


## Keeps the muzzle anchors where the muzzles appear on screen.
func _update_anchors() -> void:
	for side: int in _anchors.size():
		var marker: Node3D = muzzle_marker(side)
		if marker == null:
			_anchors[side].position = Vector3.ZERO
			continue
		# Everything here hangs rigidly from the camera, so local chains are enough.
		var in_motion: Vector3 = _mount.transform * (_local_to_mount(marker))
		if _camera == null:
			_anchors[side].position = in_motion
			continue
		var to_eye: Transform3D = _camera.global_transform.affine_inverse() * global_transform
		var matched: Vector3 = match_projection(to_eye * in_motion, _rig_fov, _camera.fov)
		_anchors[side].position = to_eye.affine_inverse() * matched


## Position of [param node] (somewhere under the mount) in the mount's space.
func _local_to_mount(node: Node3D) -> Vector3:
	var chain: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != _mount:
		var spatial: Node3D = current as Node3D
		if spatial != null:
			chain = spatial.transform * chain
		current = current.get_parent()
	return chain.origin


## Tells the latency probe which presses this frame's pose answers. A press that changed
## nothing on the tool (the transfer key while time already flows) has no answer to wait
## for and is forgotten, so it cannot stretch the next measurement.
func _report_latency() -> void:
	if latency != null:
		if _latch_shown:
			latency.cancel(InputLatencyProbe.Channel.SELECT)
		else:
			latency.respond(InputLatencyProbe.Channel.SELECT)
		if _transfer_shown:
			latency.cancel(InputLatencyProbe.Channel.TRANSFER)
		else:
			latency.respond(InputLatencyProbe.Channel.TRANSFER)
	_latch_shown = true
	_transfer_shown = true


func _wants_lowered() -> bool:
	if _tool != null and _tool.stowed:
		return true
	if _player != null:
		return _player.is_view_lowered()
	if _tool != null:
		return not _tool.input_enabled or (is_inside_tree() and get_tree().paused)
	return false


func _find_ancestor_player() -> PlayerController:
	var node: Node = get_parent()
	while node != null:
		if node is PlayerController:
			return node as PlayerController
		node = node.get_parent()
	return null


func _find_ancestor_camera() -> Camera3D:
	var node: Node = get_parent()
	while node != null:
		if node is Camera3D:
			return node as Camera3D
		node = node.get_parent()
	return null


func _add_fill_light() -> void:
	_fill = OmniLight3D.new()
	_fill.name = "ViewFill"
	_fill.light_cull_mask = LAYER
	_fill.light_energy = fill_energy
	_fill.light_color = Color(1.0, 0.99, 0.98)
	_fill.omni_range = 2.5
	_fill.omni_attenuation = 1.4
	_fill.shadow_enabled = false
	_fill.light_bake_mode = Light3D.BAKE_DISABLED
	_fill.light_specular = 0.6
	# High on the left and well clear of the tool: a soft key that shades its faces apart.
	_fill.position = Vector3(-0.5, 0.55, -0.15)
	add_child(_fill)


func _on_latch(side: int, strength: float) -> void:
	kick_latch(side, strength)
	if link != null:
		link.latch(side)
	_latch_shown = false


## A tip went dark: the rig shows it with this frame's state.
func _on_unlatch(_side: int) -> void:
	_latch_shown = false


## The dry click is what a refused press looks like, whichever key it was.
func _on_refused(strength: float) -> void:
	kick_latch(T01Tool.SIDE_PAST, REFUSED_KICK * strength)
	kick_latch(T01Tool.SIDE_FUTURE, REFUSED_KICK * strength)
	_latch_shown = false
	_transfer_shown = false


func _on_transfer_started(strength: float) -> void:
	kick_recoil(strength)
	if link != null:
		link.recoil()
	_transfer_shown = false


func _on_landed(fall_speed: float) -> void:
	if fall_speed < feel.landing_min_fall_speed:
		return
	_air.frequency_hz = feel.air_spring_hz
	var shove: float = minf(fall_speed * feel.land_shove, feel.air_trail_max * 1.5)
	_air.kick_to_peak(Vector3(0.0, -shove, 0.0))
