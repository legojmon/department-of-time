extends GdUnitTestSuite
## What the player shows of themselves: the first-person rig from the scene slot, driven
## and moved by the player (sway behind a turn, walk bob, the jump and the landing, the pull
## near a wall, lowering under a menu), muzzle anchors that sit where the drawn muzzle
## appears on screen, the kick that never moves the aim, and the body the mirrors see: two
## copies on their render layers, each holding a world T-01 that shows the same state.
## View model motion is stepped by hand, so nothing depends on the frame rate.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const FakeRig := preload("res://tests/integration/player/fixtures/fake_t01_rig.gd")
const STEP: float = 1.0 / 240.0

var _stage: StageRoot
var _player: PlayerController
var _cabinet: TimeVessel
var _cake: TimeVessel


func before_test() -> void:
	_stage = auto_free(PlayerRoom.stage())
	_cabinet = PlayerRoom.add_prop(_stage, "Cabinet", &"fallen_cabinet", Vector3(-1.2, 1.0, -4.0))
	_cake = PlayerRoom.add_prop(_stage, "Cake", &"birthday_cake", Vector3(1.2, 1.0, -4.0))
	add_child(_stage)


func after_test() -> void:
	Input.action_release(&"move_forward")


func test_the_fallback_rig_is_shown_until_art_arrives() -> void:
	await _spawn()
	assert_object(_player.viewmodel().rig()).is_instanceof(T01FallbackRig)
	assert_object(_player.viewmodel_scene).is_null()
	assert_array(Array(_player.viewmodel().link.missing())).is_empty()


func test_the_scene_in_the_players_slot_becomes_the_first_person_rig() -> void:
	await _spawn(FakeRig.packed())
	var rig: FakeRig = _player.viewmodel().rig() as FakeRig
	assert_object(rig).is_not_null()
	assert_int(rig.mesh.layers).is_equal(ViewmodelMotion.LAYER)
	# The first-person rig keeps its own projection: nothing switches it to the world's.
	assert_int(rig.first_person_mode).is_equal(-1)
	# The eye camera draws the view model layer and not the body's.
	assert_int(_player.camera().cull_mask & ViewmodelMotion.LAYER).is_not_equal(0)
	assert_int(_player.camera().cull_mask & PlayerBody.LAYER_BODY).is_equal(0)
	# Driven by the player's tool.
	_aim_and_select(_cabinet, true)
	assert_array(rig.last(&"play_latch")).is_equal([T01Tool.SIDE_PAST])
	_player.viewmodel().advance(STEP)
	assert_float(rig.last(&"set_level", 0)[1]).is_equal_approx(_cabinet.state.level(), 1e-6)
	assert_array(rig.last(&"set_tip_glow", 0)).is_equal([0, 1.0])


func test_muzzle_anchors_sit_where_the_drawn_muzzles_appear_on_screen() -> void:
	await _spawn()
	var view: ViewmodelMotion = _player.viewmodel()
	var camera: Camera3D = _player.camera()
	var drawn_fov: float = ViewmodelMotion.find_fov_override(view.rig())
	assert_float(drawn_fov).is_equal(50.0)
	assert_float(camera.fov).is_equal(70.0)
	view.kick_recoil()
	for _step: int in 12:
		view.advance(STEP)
	var to_eye: Transform3D = camera.global_transform.affine_inverse()
	for side: int in 2:
		var marker: Vector3 = to_eye * view.muzzle_marker(side).global_position
		var anchor: Vector3 = to_eye * _player.t01().muzzle(side).global_position
		var drawn_at: Vector2 = Vector2(marker.x, marker.y) / (-marker.z * tan(deg_to_rad(25.0)))
		var world_at: Vector2 = Vector2(anchor.x, anchor.y) / (-anchor.z * tan(deg_to_rad(35.0)))
		assert_vector(world_at).is_equal_approx(drawn_at, Vector2.ONE * 1e-4)
		assert_float(anchor.z).is_equal_approx(marker.z, 1e-4)
		# In the lower right of the view, ahead of the eye.
		assert_float(drawn_at.y).is_less(0.0)
		assert_float(anchor.z).is_less(-0.3)
	var past: Vector3 = to_eye * _player.t01().muzzle(T01Tool.SIDE_PAST).global_position
	var future: Vector3 = to_eye * _player.t01().muzzle(T01Tool.SIDE_FUTURE).global_position
	assert_float(past.x).is_less(future.x)


func test_the_tool_stays_behind_a_turn_and_catches_up() -> void:
	await _spawn(FakeRig.packed())
	var view: ViewmodelMotion = _player.viewmodel()
	var feel: PlayerFeel = _player.feel
	_player.set_look(0.0, 0.0)
	view.snap_to_rest()
	# A turn of ten degrees to the left in one frame.
	_player.set_look(10.0, 0.0)
	view.advance(STEP)
	var yaw: float = rad_to_deg(view.dynamic_transform().basis.get_euler().y)
	# Still to the right of where the view now points, by a share of the turn.
	assert_float(yaw).is_between(-10.0 * feel.sway_lag, -10.0 * feel.sway_lag * 0.8)
	_advance(1.5)
	assert_bool(view.dynamic_transform().is_equal_approx(Transform3D.IDENTITY)).is_true()
	# A whip of the mouse cannot swing it further than the limit.
	_player.set_look(170.0, 0.0)
	view.advance(STEP)
	yaw = rad_to_deg(view.dynamic_transform().basis.get_euler().y)
	assert_float(absf(yaw)).is_less_equal(feel.sway_max_degrees + 0.01)


func test_the_tool_bobs_with_the_walk() -> void:
	await _spawn(FakeRig.packed())
	var view: ViewmodelMotion = _player.viewmodel()
	var feel: PlayerFeel = _player.feel
	# The player's own frame update is off; the walk cycle is set by hand.
	_player.set_process(false)
	_player.bob_weight = 1.0
	_player.bob_phase = PI * 0.5
	view.advance(STEP)
	# The wrist is where the roll of the step turns the tool about, so it only slides.
	var wrist: Vector3 = feel.viewmodel_pivot
	var right_foot: Vector3 = view.dynamic_transform() * wrist
	var right_roll: float = view.dynamic_transform().basis.get_euler().z
	_player.bob_phase = PI * 1.5
	view.advance(STEP)
	var left_foot: Vector3 = view.dynamic_transform() * wrist
	assert_float(right_foot.x - left_foot.x).is_equal_approx(feel.viewmodel_bob.x * 2.0, 0.0005)
	assert_float(rad_to_deg(right_roll)).is_equal_approx(feel.viewmodel_bob_roll_degrees, 0.02)
	_player.bob_weight = 0.0
	view.advance(STEP)
	assert_bool(view.dynamic_transform().is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_the_tool_trails_a_jump_and_takes_the_landing() -> void:
	await _spawn(FakeRig.packed())
	var view: ViewmodelMotion = _player.viewmodel()
	var landings: Array[float] = []
	_player.landed.connect(func(fall_speed: float) -> void: landings.append(fall_speed))
	_player.run_command(PlayerInput.Command.JUMP)
	await _physics_frames(4)
	assert_float(_player.vertical_speed()).is_greater(3.0)
	_advance(0.15)
	# Rising: the tool hangs low.
	var rising: float = view.dynamic_transform().origin.y
	assert_float(rising).is_between(-_player.feel.air_trail_max - 0.001, -0.005)
	for _tick: int in 120:
		await _physics_frames(1)
		if not landings.is_empty():
			break
	assert_int(landings.size()).is_equal(1)
	view.snap_to_rest()
	_player.landed.emit(landings[0])
	var lowest: float = 0.0
	for _step: int in 120:
		view.advance(STEP)
		lowest = minf(lowest, view.dynamic_transform().origin.y)
	# The landing shoves it down, then it settles.
	assert_float(lowest).is_less(-0.015)
	_advance(1.5)
	assert_float(view.dynamic_transform().origin.y).is_equal_approx(0.0, 0.0005)


func test_the_tool_pulls_in_near_a_wall() -> void:
	PlayerRoom.add_box(_stage, "Wall", Vector3(0.0, 1.5, -0.7), Vector3(4.0, 3.0, 0.4))
	await _spawn(FakeRig.packed())
	var view: ViewmodelMotion = _player.viewmodel()
	_player.set_look(0.0, 0.0)
	await _physics_frames(2)
	# The wall face is half a metre ahead of the feet; the eye is over them.
	assert_float(_player.probe().hit_distance()).is_equal_approx(0.5, 0.02)
	assert_float(_player.feel.tuck_distance).is_greater(0.5)
	_advance(1.0)
	var tucked: Vector3 = view.dynamic_transform().origin
	assert_float(tucked.z).is_greater(0.01)
	# Facing the open room it comes back out.
	_player.set_look(180.0, 0.0)
	await _physics_frames(2)
	view.snap_to_rest()
	_advance(1.0)
	assert_float(view.dynamic_transform().origin.z).is_equal_approx(0.0, 0.001)


func test_a_menu_lowers_the_tool_and_closing_it_raises_it() -> void:
	await _spawn(FakeRig.packed())
	var view: ViewmodelMotion = _player.viewmodel()
	_player.set_menu_open(true)
	_advance(3.0)
	assert_float(view.lowered_amount()).is_equal_approx(1.0, 0.005)
	assert_bool(view.rig().visible).is_false()
	_player.set_menu_open(false)
	_advance(3.0)
	assert_float(view.lowered_amount()).is_equal_approx(0.0, 0.005)
	assert_bool(view.rig().visible).is_true()
	_player.set_controls_enabled(false)
	_advance(3.0)
	assert_float(view.lowered_amount()).is_equal_approx(1.0, 0.005)
	_player.set_controls_enabled(true)


func test_a_kick_turns_the_camera_but_not_the_aim() -> void:
	await _spawn()
	_player.set_process(false)
	PlayerRoom.aim_at(_player, (_cabinet.get_parent() as Node3D).global_position)
	_player.probe().refresh()
	var aim_before: Vector3 = -_player.probe().global_transform.basis.z
	var camera_before: Vector3 = -_player.camera().global_transform.basis.z
	var base_fov: float = _player.camera().fov
	_player.run_command(PlayerInput.Command.SELECT_PAST)
	assert_object(_player.t01().past_target).is_same(_cabinet)
	_player.set_process(true)
	var widest: float = 0.0
	var furthest: float = 0.0
	for _frame: int in 6:
		await get_tree().process_frame
		widest = maxf(widest, _player.camera().fov - base_fov)
		var camera_now: Vector3 = -_player.camera().global_transform.basis.z
		furthest = maxf(furthest, rad_to_deg(camera_now.angle_to(camera_before)))
		var aim_now: Vector3 = -_player.probe().global_transform.basis.z
		assert_vector(aim_now).is_equal_approx(aim_before, Vector3.ONE * 1e-5)
	# The latch showed on the camera, within its limits.
	assert_float(widest).is_less_equal(PlayerFeel.MAX_FOV_PUNCH_DEGREES)
	assert_float(furthest).is_less(1.0)


func test_screen_shake_off_stills_the_camera_but_not_the_tool() -> void:
	await _spawn(FakeRig.packed())
	_player.camera_feel().shake_scale = 0.0
	var base_fov: float = _player.camera().fov
	PlayerRoom.aim_at(_player, (_cabinet.get_parent() as Node3D).global_position)
	var rotation_before: Vector3 = _player.camera().rotation
	_player.run_command(PlayerInput.Command.SELECT_PAST)
	_player.viewmodel().advance(STEP)
	for _frame: int in 4:
		await get_tree().process_frame
		assert_float(_player.camera().fov).is_equal(base_fov)
		assert_vector(_player.camera().rotation).is_equal_approx(
			rotation_before, Vector3.ONE * 1e-6
		)
	(
		assert_bool(_player.viewmodel().dynamic_transform().is_equal_approx(Transform3D.IDENTITY))
		. is_false()
	)


func test_the_body_is_on_its_layers_and_holds_a_world_tool() -> void:
	await _spawn()
	var body: PlayerBody = _player.get_node(^"Head/Body") as PlayerBody
	var visible_meshes: Array[Node] = body.visible_body().find_children(
		"*", "GeometryInstance3D", true, false
	)
	var shadow_meshes: Array[Node] = body.shadow_body().find_children(
		"*", "GeometryInstance3D", true, false
	)
	assert_int(visible_meshes.size()).is_greater(2)
	assert_int(shadow_meshes.size()).is_equal(visible_meshes.size())
	for found: Node in visible_meshes:
		var geometry: GeometryInstance3D = found as GeometryInstance3D
		assert_int(geometry.layers).is_equal(PlayerBody.LAYER_BODY)
		assert_int(geometry.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for found: Node in shadow_meshes:
		var geometry: GeometryInstance3D = found as GeometryInstance3D
		assert_int(geometry.layers).is_equal(PlayerBody.LAYER_SHADOW_PROXY)
		assert_int(geometry.cast_shadow).is_equal(
			GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		)
	assert_int(PlayerBody.LAYER_BODY).is_equal(1 << 3)
	assert_int(PlayerBody.LAYER_SHADOW_PROXY).is_equal(1 << 4)
	# The feet are on the floor under the eye.
	assert_float(body.visible_body().global_position.y).is_equal_approx(0.0, 0.01)
	# Each copy holds the world rig (drawn with the camera's own projection).
	assert_int(body.tool_links().size()).is_equal(2)
	for link: T01RigLink in body.tool_links():
		assert_object(link.rig).is_instanceof(T01FallbackRig)
		assert_float(ViewmodelMotion.find_fov_override(link.rig)).is_equal(0.0)
		assert_array(Array(link.missing())).is_empty()


func test_the_mirror_tool_shows_what_the_hand_shows() -> void:
	await _spawn(null, null, FakeRig.packed())
	var body: PlayerBody = _player.get_node(^"Head/Body") as PlayerBody
	assert_int(body.tool_links().size()).is_equal(2)
	_aim_and_select(_cabinet, true)
	_aim_and_select(_cake, false)
	# The tool is driven by hand from here, so time moves only when this test says so.
	_player.t01().set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	var sent_at_rest: int = (body.tool_links()[0].rig as FakeRig).count(&"set_level")
	_player.t01().press_transfer()
	for _tick: int in 20:
		_player.t01().update_transfer(1.0 / 60.0, true)
	await get_tree().process_frame
	await get_tree().process_frame
	for link: T01RigLink in body.tool_links():
		var rig: FakeRig = link.rig as FakeRig
		assert_object(rig).is_not_null()
		assert_int(rig.count(&"play_latch")).is_equal(2)
		assert_int(rig.count(&"play_recoil")).is_equal(1)
		assert_float(rig.last(&"set_level", 0)[1]).is_equal_approx(_cabinet.state.level(), 1e-6)
		assert_float(rig.last(&"set_level", 1)[1]).is_equal_approx(_cake.state.level(), 1e-6)
		assert_array(rig.last(&"set_tip_glow", 1)).is_equal([1, 1.0])
		assert_array(rig.last(&"set_transfer_active")).is_equal([true])
		# The levels moved with the flow, and the mirror was told.
		assert_int(rig.count(&"set_level")).is_greater(sent_at_rest)
		# World copies keep their own layers: the body's, not the view model's.
		assert_int(rig.mesh.layers & ViewmodelMotion.LAYER).is_equal(0)
		# A rig that can switch projection was told it is seen from outside.
		assert_int(rig.first_person_mode).is_equal(0)


func test_the_arm_follows_the_views_pitch() -> void:
	await _spawn()
	var body: PlayerBody = _player.get_node(^"Head/Body") as PlayerBody
	_player.set_look(0.0, 40.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var pivot: Node3D = body.visible_body().find_child(BodyPlaceholder.AIM_PIVOT, true, false)
	assert_float(rad_to_deg(pivot.rotation.x)).is_equal_approx(
		40.0 * PlayerBody.ARM_PITCH_SHARE, 0.5
	)


func test_a_body_scene_replaces_the_placeholder() -> void:
	var root: Node3D = Node3D.new()
	root.name = "Rigged"
	var torso: MeshInstance3D = MeshInstance3D.new()
	torso.name = "Torso"
	torso.mesh = BoxMesh.new()
	root.add_child(torso)
	torso.owner = root
	var pivot: Node3D = Node3D.new()
	pivot.name = BodyPlaceholder.AIM_PIVOT
	root.add_child(pivot)
	pivot.owner = root
	var socket: Node3D = Node3D.new()
	socket.name = BodyPlaceholder.TOOL_SOCKET
	pivot.add_child(socket)
	socket.owner = root
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	await _spawn(null, scene)
	var body: PlayerBody = _player.get_node(^"Head/Body") as PlayerBody
	for copy: Node3D in [body.visible_body(), body.shadow_body()]:
		var mesh: MeshInstance3D = copy.get_node(^"Torso") as MeshInstance3D
		assert_object(mesh).is_not_null()
		var held: Node = copy.find_child(BodyPlaceholder.TOOL_SOCKET, true, false).get_child(0)
		assert_object(held).is_instanceof(T01FallbackRig)
	var seen: MeshInstance3D = body.visible_body().get_node(^"Torso") as MeshInstance3D
	var shadow: MeshInstance3D = body.shadow_body().get_node(^"Torso") as MeshInstance3D
	assert_int(seen.layers).is_equal(PlayerBody.LAYER_BODY)
	assert_int(shadow.layers).is_equal(PlayerBody.LAYER_SHADOW_PROXY)


## Spawns the player with the given scenes in its slots (null: the defaults).
func _spawn(
	view_scene: PackedScene = null, body_scene: PackedScene = null, tool_scene: PackedScene = null
) -> void:
	_player = PlayerRoom.PLAYER_SCENE.instantiate() as PlayerController
	_player.viewmodel_scene = view_scene
	_player.body_scene = body_scene
	_player.body_tool_scene = tool_scene
	_stage.add_child(_player)
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	# The view model is stepped by hand in these tests.
	_player.viewmodel().set_process(false)
	await _physics_frames(4)
	_player.viewmodel().snap_to_rest()


func _aim_and_select(vessel: TimeVessel, past: bool) -> void:
	PlayerRoom.aim_at(_player, (vessel.get_parent() as Node3D).global_position)
	_player.run_command(
		PlayerInput.Command.SELECT_PAST if past else PlayerInput.Command.SELECT_FUTURE
	)
	assert_object(_player.t01().target(0 if past else 1)).is_same(vessel)


func _advance(seconds: float) -> void:
	for _step: int in ceili(seconds / STEP):
		_player.viewmodel().advance(STEP)


func _physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame
