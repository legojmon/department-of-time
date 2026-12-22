extends GdUnitTestSuite
## The hero T-01 art rig (res://entities/t01_tool/art, built by the art track) in the
## player's slots: the rig API is complete, the muzzle anchors follow its own projection and
## the mirror copies leave first person. The cases pass without checking anything while the
## art scene is not in the project, so this suite is safe on every branch and starts
## guarding the hand-over the moment the art is merged.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const ART_RIG_PATH: String = "res://entities/t01_tool/art/t01_art_rig.tscn"

var _stage: StageRoot
var _player: PlayerController
var _art: PackedScene


func before_test() -> void:
	_art = load(ART_RIG_PATH) as PackedScene if ResourceLoader.exists(ART_RIG_PATH) else null
	if _art == null:
		return
	_stage = auto_free(PlayerRoom.stage())
	add_child(_stage)
	_player = PlayerRoom.PLAYER_SCENE.instantiate() as PlayerController
	_player.viewmodel_scene = _art
	_player.body_tool_scene = _art
	_stage.add_child(_player)
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await get_tree().physics_frame
	await get_tree().process_frame


func test_the_art_rig_has_the_whole_rig_api() -> void:
	if _art == null:
		return
	var link: T01RigLink = _player.viewmodel().link
	assert_array(Array(link.missing())).is_empty()
	for side: int in 2:
		assert_object(_player.viewmodel().muzzle_marker(side)).is_not_null()
		assert_object(_player.viewmodel().vent_marker(side)).is_not_null()


func test_the_muzzle_anchors_follow_the_art_rigs_own_field_of_view() -> void:
	if _art == null:
		return
	var view: ViewmodelMotion = _player.viewmodel()
	var drawn_fov: float = ViewmodelMotion.find_fov_override(view.rig())
	assert_float(drawn_fov).is_greater(0.0)
	view.snap_to_rest()
	view.advance(1.0 / 60.0)
	var camera: Camera3D = _player.camera()
	for side: int in 2:
		var marker: Vector3 = camera.to_local(view.muzzle_marker(side).global_position)
		var anchor: Vector3 = camera.to_local(view.muzzle_anchor(side).global_position)
		var expected: Vector3 = ViewmodelMotion.match_projection(marker, drawn_fov, camera.fov)
		assert_vector(anchor).is_equal_approx(expected, Vector3.ONE * 1e-4)


func test_the_mirror_copies_of_the_art_rig_leave_first_person() -> void:
	if _art == null:
		return
	var body: PlayerBody = _player.get_node(^"Head/Body") as PlayerBody
	assert_int(body.tool_links().size()).is_equal(2)
	for link: T01RigLink in body.tool_links():
		assert_bool(link.rig.get(&"first_person")).is_false()
		assert_float(ViewmodelMotion.find_fov_override(link.rig)).is_equal(0.0)
		for found: Node in link.rig.find_children("*", "GeometryInstance3D", true, false):
			var geometry: GeometryInstance3D = found as GeometryInstance3D
			assert_int(geometry.layers & ViewmodelMotion.LAYER).is_equal(0)
	# The hand's rig keeps its view model projection.
	assert_bool(_player.viewmodel().rig().get(&"first_person")).is_true()
