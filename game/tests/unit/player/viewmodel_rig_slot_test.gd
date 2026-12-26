extends GdUnitTestSuite
## Tests for the scene slot of ViewmodelMotion without a player: the fallback when it is
## empty, any rig scene put in it (layers, offset, swapping at run time, a scene that is
## not a rig), and the markers and muzzle anchors it exposes for the time arc. The motion
## is stepped by hand with a fixed step.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FakeRig := preload("res://tests/integration/player/fixtures/fake_t01_rig.gd")
const STEP: float = 1.0 / 240.0
const FRAME: float = 1.0 / 60.0

var _stage: StageRoot
var _tool: T01Tool
var _view: ViewmodelMotion
var _cabinet: TimeVessel
var _cake: TimeVessel


func before_test() -> void:
	_stage = auto_free(PropFactory.stage(&"edu_01"))
	_cabinet = _add_prop("Cabinet", &"fallen_cabinet")
	_cake = _add_prop("Cake", &"birthday_cake")
	add_child(_stage)


func test_match_projection_keeps_the_pixel() -> void:
	var drawn: Vector3 = Vector3(0.12, -0.08, -0.5)
	var matched: Vector3 = ViewmodelMotion.match_projection(drawn, 50.0, 70.0)
	# Same depth, and the same place on screen: x / (-z tan(fov / 2)) is the screen position.
	assert_float(matched.z).is_equal(drawn.z)
	var on_screen_drawn: Vector2 = Vector2(drawn.x, drawn.y) / (-drawn.z * tan(deg_to_rad(25.0)))
	var on_screen: Vector2 = Vector2(matched.x, matched.y) / (-matched.z * tan(deg_to_rad(35.0)))
	assert_vector(on_screen).is_equal_approx(on_screen_drawn, Vector2.ONE * 1e-6)
	# A narrower drawing field of view puts the muzzle further out in the world's.
	assert_float(matched.x).is_greater(drawn.x)


func test_match_projection_passes_through_without_an_override() -> void:
	var point: Vector3 = Vector3(0.1, 0.2, -0.3)
	assert_vector(ViewmodelMotion.match_projection(point, 0.0, 70.0)).is_equal(point)
	assert_vector(ViewmodelMotion.match_projection(point, 70.0, 70.0)).is_equal_approx(
		point, Vector3.ONE * 1e-6
	)
	assert_vector(ViewmodelMotion.match_projection(point, 50.0, 0.0)).is_equal(point)


func test_a_shader_materials_field_of_view_is_read_and_its_switch_is_honoured() -> void:
	var shader: Shader = Shader.new()
	shader.code = (
		"shader_type spatial;\nuniform bool viewmodel = true;\n"
		+ "uniform float fov_override = 52.0;\nvoid fragment() { ALBEDO = vec3(0.5); }\n"
	)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"fov_override", 52.0)
	var mesh: MeshInstance3D = auto_free(MeshInstance3D.new())
	mesh.mesh = BoxMesh.new()
	mesh.set_surface_override_material(0, material)
	# No switch set: the override counts (a shader without the uniform reads the same way).
	assert_float(ViewmodelMotion.find_fov_override(mesh)).is_equal(52.0)
	material.set_shader_parameter(&"viewmodel", true)
	assert_float(ViewmodelMotion.find_fov_override(mesh)).is_equal(52.0)
	# Switched to the world projection (a mirror copy): no override to match.
	material.set_shader_parameter(&"viewmodel", false)
	assert_float(ViewmodelMotion.find_fov_override(mesh)).is_equal(0.0)


func test_the_fallback_rig_is_shown_when_the_slot_is_empty() -> void:
	_make(null)
	assert_object(_view.rig()).is_instanceof(T01FallbackRig)
	assert_array(Array(_view.link.missing())).is_empty()
	assert_float(ViewmodelMotion.find_fov_override(_view.rig())).is_equal(
		T01Materials.VIEW_FOV_DEGREES
	)
	var meshes: Array[Node] = _view.rig().find_children("*", "GeometryInstance3D", true, false)
	assert_int(meshes.size()).is_greater(3)
	for found: Node in meshes:
		var geometry: GeometryInstance3D = found as GeometryInstance3D
		assert_int(geometry.layers).is_equal(ViewmodelMotion.LAYER)
		assert_int(geometry.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_the_scene_in_the_slot_is_instanced_and_put_on_the_view_layer() -> void:
	var rig: FakeRig = _make_fake()
	assert_array(Array(_view.link.missing())).is_empty()
	assert_int(rig.mesh.layers).is_equal(ViewmodelMotion.LAYER)
	assert_int(rig.mesh.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_int(ViewmodelMotion.LAYER).is_equal(4)
	assert_float(ViewmodelMotion.find_fov_override(rig)).is_equal(0.0)


func test_a_rig_can_keep_its_own_layers() -> void:
	_tool = _new_tool()
	_view = ViewmodelMotion.new()
	_view.name = "ViewmodelMotion"
	_view.viewmodel_scene = FakeRig.packed()
	_view.enforce_view_layer = false
	_tool.add_child(_view)
	var rig: FakeRig = _view.rig() as FakeRig
	assert_int(rig.mesh.layers).is_equal(1)


func test_rig_offset_moves_a_rig_authored_elsewhere() -> void:
	_tool = _new_tool()
	_view = ViewmodelMotion.new()
	_view.name = "ViewmodelMotion"
	_view.viewmodel_scene = FakeRig.packed()
	_view.rig_offset = Transform3D(Basis.IDENTITY, Vector3(0.1, -0.2, -0.3))
	_tool.add_child(_view)
	assert_vector(_view.rig().position).is_equal_approx(
		Vector3(0.1, -0.2, -0.3), Vector3.ONE * 1e-6
	)


func test_the_rig_can_be_swapped_at_run_time() -> void:
	_make(null)
	var first: Node3D = _view.rig()
	var second: Node3D = _view.set_rig_scene(FakeRig.packed())
	assert_object(_view.rig()).is_same(second)
	assert_bool(first.is_queued_for_deletion()).is_true()
	assert_object(_view.link.rig).is_same(second)
	assert_object(_view.set_rig_scene(null)).is_instanceof(T01FallbackRig)


func test_a_scene_that_is_not_a_rig_still_shows() -> void:
	var bare: Node3D = Node3D.new()
	var scene: PackedScene = PackedScene.new()
	scene.pack(bare)
	bare.free()
	_make(scene)
	assert_int(_view.link.missing().size()).is_equal(10)
	_tool.select_past(_cabinet)
	_advance(0.2)
	assert_vector(_view.muzzle_anchor(0).position).is_equal(Vector3.ZERO)
	assert_object(_view.muzzle_marker(0)).is_null()
	assert_object(_view.vent_marker(0)).is_null()


func test_muzzle_anchors_sit_on_the_muzzles_and_move_with_the_tool() -> void:
	_make_fake()
	# No camera above this tool and no field-of-view override: the anchors are the markers.
	assert_vector(_view.muzzle_anchor(0).position).is_equal_approx(
		FakeRig.MUZZLE_PAST_AT, Vector3.ONE * 1e-6
	)
	assert_vector(_view.muzzle_anchor(1).position).is_equal_approx(
		FakeRig.MUZZLE_FUTURE_AT, Vector3.ONE * 1e-6
	)
	assert_object(_view.muzzle_marker(1).get_parent()).is_same(_view.rig())
	assert_object(_tool.muzzle(0)).is_same(_view.muzzle_anchor(0))
	assert_object(_tool.muzzle(1)).is_same(_view.muzzle_anchor(1))
	_view.kick_recoil()
	_advance(0.03)
	var moved: Vector3 = _view.muzzle_anchor(0).position - FakeRig.MUZZLE_PAST_AT
	# The muzzle goes up with the recoil.
	assert_float(moved.y).is_greater(0.003)
	assert_vector(_view.muzzle_anchor(0).position).is_equal_approx(
		_view.dynamic_transform() * FakeRig.MUZZLE_PAST_AT, Vector3.ONE * 1e-6
	)


func test_vent_markers_are_exposed() -> void:
	_make_fake()
	assert_vector(_view.vent_marker(0).position).is_equal(FakeRig.VENT_LEFT_AT)
	assert_vector(_view.vent_marker(1).position).is_equal(FakeRig.VENT_RIGHT_AT)


func test_a_tool_without_a_view_model_has_no_muzzle() -> void:
	_tool = _new_tool()
	assert_object(_tool.muzzle(0)).is_null()


func _new_tool() -> T01Tool:
	var tool: T01Tool = T01Tool.new()
	tool.name = "T01Tool"
	_stage.add_child(tool)
	tool.set_physics_process(false)
	return tool


## Builds a tool with a view model showing [param scene], stepped by hand.
func _make(scene: PackedScene) -> void:
	_tool = _new_tool()
	_view = ViewmodelMotion.new()
	_view.name = "ViewmodelMotion"
	_view.viewmodel_scene = scene
	_tool.add_child(_view)
	_view.set_process(false)


func _make_fake() -> FakeRig:
	_make(FakeRig.packed())
	return _view.rig() as FakeRig


func _advance(seconds: float) -> void:
	for _step: int in ceili(seconds / STEP):
		_view.advance(STEP)


func _add_prop(prop_name: String, archetype: StringName) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype)
	_stage.add_child(prop)
	return PropFactory.vessel_of(prop)
