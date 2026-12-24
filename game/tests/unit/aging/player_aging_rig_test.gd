extends GdUnitTestSuite
## Tests for PlayerAgingRig on the real model: the age reaches every mesh as blend shape
## weights and material parameters, ages are clamped, and a rapid age-up ends on its target.

const RIG_SCENE: PackedScene = preload("res://entities/player/aging/player_aging_rig.tscn")

var _rig: PlayerAgingRig


func before_test() -> void:
	_rig = auto_free(RIG_SCENE.instantiate())
	add_child(_rig)


func test_the_rig_starts_at_the_print_age_with_every_shape_at_rest() -> void:
	assert_float(_rig.age_years).is_equal(AgingShapeCurve.PRINT_AGE)
	var meshes: Array[MeshInstance3D] = _meshes()
	assert_int(meshes.size()).is_equal(8)
	for mesh: MeshInstance3D in meshes:
		for morph: StringName in AgingShapeCurve.MORPH_NAMES:
			var shape: int = mesh.find_blend_shape_by_name(morph)
			assert_bool(shape >= 0).is_true()
			assert_float(mesh.get_blend_shape_value(shape)).is_equal_approx(0.0, 1e-6)


func test_a_stored_age_sets_its_shape_on_every_mesh() -> void:
	_rig.set_age_years(70.0)
	for mesh: MeshInstance3D in _meshes():
		for morph: StringName in AgingShapeCurve.MORPH_NAMES:
			var expected: float = 1.0 if morph == &"age_70" else 0.0
			var shape: int = mesh.find_blend_shape_by_name(morph)
			assert_float(mesh.get_blend_shape_value(shape)).is_equal_approx(expected, 1e-5)


func test_an_age_between_stored_ages_blends_its_neighbours() -> void:
	_rig.set_age_years(65.0)
	var body: MeshInstance3D = _mesh(&"body")
	var expected: PackedFloat32Array = AgingShapeCurve.morph_weights(65.0)
	for index: int in AgingShapeCurve.MORPH_NAMES.size():
		var shape: int = body.find_blend_shape_by_name(AgingShapeCurve.MORPH_NAMES[index])
		assert_float(body.get_blend_shape_value(shape)).is_equal_approx(expected[index], 1e-5)
	assert_float(expected[2]).is_equal_approx(0.5625, 1e-5)


func test_ages_are_clamped_and_changes_are_announced_once() -> void:
	var seen: Array[float] = []
	_rig.age_changed.connect(func(years: float) -> void: seen.append(years))
	_rig.set_age_years(300.0)
	assert_float(_rig.age_years).is_equal(AgingShapeCurve.OLDEST_AGE)
	_rig.set_age_years(95.0)
	_rig.age_years = 12.0
	assert_float(_rig.age_years).is_equal(AgingShapeCurve.PRINT_AGE)
	assert_array(seen).is_equal([AgingShapeCurve.OLDEST_AGE, AgingShapeCurve.PRINT_AGE])


func test_skin_and_hair_materials_follow_the_age() -> void:
	_rig.set_age_years(70.0)
	var skin: ShaderMaterial = _mesh(&"body").get_surface_override_material(0) as ShaderMaterial
	var hair: ShaderMaterial = _mesh(&"hair").get_surface_override_material(0) as ShaderMaterial
	assert_object(skin).is_not_null()
	assert_object(hair).is_not_null()
	var age: float = skin.get_shader_parameter(&"age")
	var weights: Vector3 = skin.get_shader_parameter(&"skin_weights")
	var grey: float = hair.get_shader_parameter(&"grey")
	var thin: float = hair.get_shader_parameter(&"thin")
	var recede: float = hair.get_shader_parameter(&"recede")
	assert_float(age).is_equal_approx(AgingShapeCurve.age_fraction(70.0), 1e-6)
	assert_vector(weights).is_equal_approx(AgingShapeCurve.skin_weights(70.0), Vector3.ONE * 1e-6)
	assert_float(grey).is_equal_approx(AgingShapeCurve.hair_grey(70.0), 1e-6)
	assert_float(thin).is_equal_approx(AgingShapeCurve.hair_thin(70.0), 1e-6)
	assert_float(recede).is_equal_approx(AgingShapeCurve.hair_recede(70.0), 1e-6)
	for parameter: StringName in [&"albedo_young", &"albedo_mid", &"albedo_old", &"normal_old"]:
		assert_object(skin.get_shader_parameter(parameter)).is_not_null()
	assert_object(hair.get_shader_parameter(&"age_mask")).is_not_null()


func test_two_rigs_do_not_share_their_age() -> void:
	var other: PlayerAgingRig = auto_free(RIG_SCENE.instantiate())
	add_child(other)
	other.set_age_years(90.0)
	var skin: ShaderMaterial = _mesh(&"body").get_surface_override_material(0) as ShaderMaterial
	var age: float = skin.get_shader_parameter(&"age")
	assert_float(age).is_equal_approx(0.0, 1e-6)
	assert_float(_rig.age_years).is_equal(AgingShapeCurve.PRINT_AGE)


func test_the_stoop_follows_the_age() -> void:
	var pose: AgingPoseModifier = _pose()
	assert_object(pose).is_not_null()
	assert_float(pose.stoop).is_equal(0.0)
	_rig.set_age_years(90.0)
	assert_float(pose.stoop).is_equal(1.0)
	assert_float(pose.tremble).is_equal(0.0)


func test_lived_years_colour_the_skin_and_leave_the_clothes_grey() -> void:
	for mesh: MeshInstance3D in _meshes():
		var grey: float = mesh.get_instance_shader_parameter(&"chroma")
		assert_float(grey).is_equal(0.0)
	_rig.set_chroma(4.0)
	assert_float(_rig.chroma).is_equal(1.5)
	_rig.set_age_years(70.0)
	var lived: float = 1.5 * AgingShapeCurve.lived_chroma(70.0)
	assert_float(lived).is_greater(0.0)
	for mesh: MeshInstance3D in _meshes():
		var value: float = mesh.get_instance_shader_parameter(&"chroma")
		var alive: bool = mesh.name in [&"body", &"eyes", &"teeth"]
		assert_float(value).is_equal_approx(lived if alive else 0.0, 1e-5)
	_rig.set_garment_chroma(0.5)
	var suit: float = _mesh(&"suit").get_instance_shader_parameter(&"chroma")
	assert_float(suit).is_equal_approx(0.5, 1e-5)


func test_a_rapid_age_up_ends_on_its_target_and_says_so() -> void:
	var finished: Array[float] = []
	_rig.rapid_age_finished.connect(func(years: float) -> void: finished.append(years))
	_rig.play_rapid_age(40.0, 80.0, 0.15)
	assert_bool(_rig.is_rapid_aging()).is_true()
	assert_float(_rig.age_years).is_equal(40.0)
	assert_float(_rig.get_rapid_progress()).is_equal(0.0)
	await await_signal_on(_rig, "rapid_age_finished", [80.0], 5000)
	assert_bool(_rig.is_rapid_aging()).is_false()
	assert_float(_rig.age_years).is_equal(80.0)
	assert_float(_rig.get_rapid_progress()).is_equal(1.0)
	assert_float(_pose().tremble).is_equal(0.0)
	assert_array(finished).is_equal([80.0])


func test_a_rapid_age_up_without_time_jumps_and_one_can_be_stopped() -> void:
	var finished: Array[float] = []
	_rig.rapid_age_finished.connect(func(years: float) -> void: finished.append(years))
	_rig.play_rapid_age(31.0, 500.0, 0.0)
	assert_float(_rig.age_years).is_equal(AgingShapeCurve.OLDEST_AGE)
	assert_bool(_rig.is_rapid_aging()).is_false()
	_rig.play_rapid_age(50.0, 60.0, 30.0)
	_rig.stop_rapid_age()
	assert_bool(_rig.is_rapid_aging()).is_false()
	assert_float(_rig.age_years).is_equal(50.0)
	_rig.stop_rapid_age()
	assert_array(finished).is_equal([AgingShapeCurve.OLDEST_AGE, 50.0])


func test_the_closeup_camera_faces_the_face_from_the_front() -> void:
	var face: Vector3 = _rig.get_face_position()
	assert_bool(face.y > 1.5 and face.y < 1.7 and face.z > 0.05).is_true()
	var view: Transform3D = _rig.get_closeup_transform(1.2, 0.0, 0.0, 0.0)
	assert_vector(view.origin).is_equal_approx(face + Vector3(0.0, 0.0, 1.2), Vector3.ONE * 1e-4)
	assert_vector(-view.basis.z).is_equal_approx(Vector3(0.0, 0.0, -1.0), Vector3.ONE * 1e-4)
	var turned: Transform3D = _rig.get_closeup_transform(1.2, 30.0, 0.0, 0.0)
	assert_bool(turned.origin.x > 0.5).is_true()
	assert_float(turned.origin.distance_to(face)).is_equal_approx(1.2, 1e-4)


func _meshes() -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in _rig.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node as MeshInstance3D)
	return meshes


func _mesh(part: StringName) -> MeshInstance3D:
	for mesh: MeshInstance3D in _meshes():
		if mesh.name == part:
			return mesh
	return null


func _pose() -> AgingPoseModifier:
	for node: Node in _rig.find_children("*", "SkeletonModifier3D", true, false):
		return node as AgingPoseModifier
	return null
