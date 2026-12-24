extends GdUnitTestSuite
## Tests for T01ArtRig: value clamping, side mapping, needle maths, and the rig scene itself
## (instance uniforms on the level strips and crystals, render layers, authored motions).

const RIG_SCENE: String = "res://entities/t01_tool/art/t01_art_rig.tscn"
const STEP: float = 1.0 / 60.0

var _rig: T01ArtRig


func before_test() -> void:
	var packed: PackedScene = load(RIG_SCENE) as PackedScene
	_rig = packed.instantiate() as T01ArtRig
	add_child(_rig)


func after_test() -> void:
	_rig.free()


func _part(part_name: String) -> Node3D:
	return _rig.find_child(part_name, true, false) as Node3D


func _instance_float(part_name: String, parameter: StringName) -> float:
	var mesh: MeshInstance3D = _part(part_name) as MeshInstance3D
	var value: float = mesh.get_instance_shader_parameter(parameter)
	return value


func test_side_index_maps_zero_to_past_and_the_rest_to_future() -> void:
	assert_int(T01ArtRig.side_index(0)).is_equal(T01ArtRig.Side.PAST)
	assert_int(T01ArtRig.side_index(1)).is_equal(T01ArtRig.Side.FUTURE)
	assert_int(T01ArtRig.side_index(7)).is_equal(T01ArtRig.Side.FUTURE)
	assert_int(T01ArtRig.side_index(-1)).is_equal(T01ArtRig.Side.FUTURE)


func test_side_colours_are_the_style_bible_blue_and_orange() -> void:
	assert_str(T01ArtRig.SIDE_COLORS[T01ArtRig.Side.PAST].to_html(false)).is_equal("67baff")
	assert_str(T01ArtRig.SIDE_COLORS[T01ArtRig.Side.FUTURE].to_html(false)).is_equal("ffa659")


func test_clamp_unit_handles_out_of_range_and_nan() -> void:
	assert_float(T01ArtRig.clamp_unit(-0.5)).is_equal(0.0)
	assert_float(T01ArtRig.clamp_unit(1.5)).is_equal(1.0)
	assert_float(T01ArtRig.clamp_unit(0.37)).is_equal(0.37)
	assert_float(T01ArtRig.clamp_unit(NAN)).is_equal(0.0)


func test_needle_angle_spans_the_printed_scale() -> void:
	assert_float(T01ArtRig.needle_angle(0.0)).is_equal_approx(-T01ArtRig.NEEDLE_SWEEP, 0.000001)
	assert_float(T01ArtRig.needle_angle(0.5)).is_equal_approx(0.0, 0.000001)
	assert_float(T01ArtRig.needle_angle(1.0)).is_equal_approx(T01ArtRig.NEEDLE_SWEEP, 0.000001)
	assert_float(T01ArtRig.needle_angle(9.0)).is_equal_approx(
		T01ArtRig.needle_angle(1.04), 0.000001
	)
	assert_float(T01ArtRig.needle_angle(0.3)).is_less(T01ArtRig.needle_angle(0.31))


func test_needle_jitter_stays_inside_its_amplitude() -> void:
	for i: int in 400:
		var jitter: float = T01ArtRig.needle_jitter(i * 0.013)
		assert_float(absf(jitter)).is_less_equal(T01ArtRig.NEEDLE_JITTER + 0.000001)


func test_set_level_clamps_and_reaches_the_strip_shader() -> void:
	_rig.set_level(T01ArtRig.Side.PAST, 0.6)
	_rig.set_level(T01ArtRig.Side.FUTURE, 1.7)
	assert_float(_rig.level(T01ArtRig.Side.PAST)).is_equal_approx(0.6, 0.000001)
	assert_float(_rig.level(T01ArtRig.Side.FUTURE)).is_equal(1.0)
	assert_float(_instance_float("Barcode_Past", &"fill")).is_equal_approx(0.6, 0.000001)
	assert_float(_instance_float("Barcode_Future", &"fill")).is_equal(1.0)
	_rig.set_level(T01ArtRig.Side.PAST, -3.0)
	assert_float(_instance_float("Barcode_Past", &"fill")).is_equal(0.0)


func test_each_side_keeps_its_own_colour() -> void:
	var past: MeshInstance3D = _part("Barcode_Past") as MeshInstance3D
	var future: MeshInstance3D = _part("Tip_Future") as MeshInstance3D
	var past_colour: Color = past.get_instance_shader_parameter(&"lit_color")
	var future_colour: Color = future.get_instance_shader_parameter(&"glow_color")
	assert_bool(past_colour.is_equal_approx(T01ArtRig.SIDE_COLORS[0])).is_true()
	assert_bool(future_colour.is_equal_approx(T01ArtRig.SIDE_COLORS[1])).is_true()


func test_set_tip_glow_clamps_and_reaches_the_crystal_shader() -> void:
	_rig.set_tip_glow(T01ArtRig.Side.FUTURE, 0.4)
	_rig.set_tip_glow(T01ArtRig.Side.PAST, 5.0)
	assert_float(_rig.tip_glow(T01ArtRig.Side.FUTURE)).is_equal_approx(0.4, 0.000001)
	assert_float(_instance_float("Tip_Future", &"glow")).is_equal_approx(0.4, 0.000001)
	assert_float(_instance_float("Tip_Past", &"glow")).is_equal(1.0)


func test_needle_lags_then_settles_on_the_target() -> void:
	_rig.set_needle(1.0)
	_rig._process(STEP)
	assert_float(_rig.needle_value()).is_between(0.001, 0.5)
	for _i: int in 300:
		_rig._process(STEP)
	assert_float(_rig.needle_value()).is_equal_approx(1.0, 0.001)
	var needle: Node3D = _part("Dial_Needle")
	assert_float(needle.rotation.z).is_equal_approx(-T01ArtRig.NEEDLE_SWEEP, 0.002)


func test_set_needle_clamps_the_target() -> void:
	_rig.set_needle(4.0)
	for _i: int in 400:
		_rig._process(STEP)
	assert_float(_rig.needle_value()).is_equal_approx(1.0, 0.001)


func test_transfer_spins_the_rotor_and_loads_the_strips() -> void:
	var rotor: Node3D = _part("Rotor")
	var start_angle: float = rotor.rotation.z
	_rig._process(0.2)
	assert_float(rotor.rotation.z).is_equal(start_angle)
	_rig.set_transfer_active(true)
	assert_bool(_rig.is_transfer_active()).is_true()
	_rig._process(0.2)
	assert_float(rotor.rotation.z).is_not_equal(start_angle)
	assert_float(_instance_float("Barcode_Past", &"load")).is_equal(1.0)
	_rig.set_transfer_active(false)
	assert_float(_instance_float("Barcode_Future", &"load")).is_equal(0.0)


func test_markers_are_exposed_and_point_outwards() -> void:
	var past: Node3D = _rig.muzzle(T01ArtRig.Side.PAST)
	var future: Node3D = _rig.muzzle(T01ArtRig.Side.FUTURE)
	assert_str(past.name).is_equal("Muzzle_Past")
	assert_str(future.name).is_equal("Muzzle_Future")
	# Both rods point along the rig's forward axis; the future rod is the upper one.
	assert_bool((-past.global_basis.z).is_equal_approx(Vector3.FORWARD)).is_true()
	assert_float(future.global_position.y).is_greater(past.global_position.y)
	var left: Node3D = _rig.vent(T01ArtRig.Vent.LEFT)
	var right: Node3D = _rig.vent(T01ArtRig.Vent.RIGHT)
	assert_bool((-left.global_basis.z).is_equal_approx(Vector3.LEFT)).is_true()
	assert_bool((-right.global_basis.z).is_equal_approx(Vector3.RIGHT)).is_true()
	assert_str(_rig.wrist_port().name).is_equal("WristPort")


func test_first_person_uses_the_viewmodel_layer_and_projection() -> void:
	for node: Node in _rig.find_children("*", "VisualInstance3D", true, false):
		assert_int((node as VisualInstance3D).layers).is_equal(T01ArtRig.VIEWMODEL_LAYER)
	var body: MeshInstance3D = _part("Body") as MeshInstance3D
	var material: BaseMaterial3D = body.get_surface_override_material(0) as BaseMaterial3D
	assert_bool(material.use_fov_override).is_true()
	assert_bool(material.use_z_clip_scale).is_true()
	_rig.viewmodel_fov = 40.0
	assert_float(material.fov_override).is_equal(40.0)
	_rig.first_person = false
	assert_bool(material.use_fov_override).is_false()
	assert_bool(material.use_z_clip_scale).is_false()
	for node: Node in _rig.find_children("*", "VisualInstance3D", true, false):
		assert_int((node as VisualInstance3D).layers).is_equal(T01ArtRig.BODY_LAYER)
	var strip: MeshInstance3D = _part("Barcode_Past") as MeshInstance3D
	var shader: ShaderMaterial = strip.get_surface_override_material(0) as ShaderMaterial
	var viewmodel: bool = shader.get_shader_parameter(&"viewmodel")
	assert_bool(viewmodel).is_false()


func test_shader_materials_always_write_the_clip_position() -> void:
	# A spatial shader that assigns POSITION on one branch only draws nothing on the other:
	# the strips and crystals of a mirror copy (first_person = false) vanished that way.
	for part_name: String in ["Barcode_Past", "Tip_Past"]:
		var mesh: MeshInstance3D = _part(part_name) as MeshInstance3D
		var material: ShaderMaterial = mesh.get_surface_override_material(0) as ShaderMaterial
		assert_str(material.shader.code).contains("POSITION = viewmodel_position(")


func test_dial_face_is_lit_by_its_own_lamp() -> void:
	var face: MeshInstance3D = _part("Dial_Face") as MeshInstance3D
	var material: BaseMaterial3D = face.get_surface_override_material(0) as BaseMaterial3D
	assert_bool(material.emission_enabled).is_true()
	assert_float(material.emission_energy_multiplier).is_between(0.05, 1.0)
	var body: MeshInstance3D = _part("Body") as MeshInstance3D
	var body_material: BaseMaterial3D = body.get_surface_override_material(0) as BaseMaterial3D
	assert_bool(body_material.emission_enabled).is_false()


func test_latch_thrusts_one_rod_and_returns_it() -> void:
	var rod: Node3D = _part("Rod_Past")
	var other: Node3D = _part("Rod_Future")
	var rest: Vector3 = rod.position
	var other_rest: Vector3 = other.position
	_rig.play_latch(T01ArtRig.Side.PAST)
	# Stepped by hand: wall-clock timers make tween tests flaky in headless runs.
	var tween: Tween = _rig._rod_tweens[T01ArtRig.Side.PAST]
	tween.custom_step(0.03)
	assert_float(rod.position.z).is_less(rest.z)
	assert_vector(other.position).is_equal(other_rest)
	tween.custom_step(1.0)
	assert_bool(rod.position.is_equal_approx(rest)).is_true()


func test_recoil_kicks_the_model_back_and_restores_it() -> void:
	var model: Node3D = _rig.get_node(^"Model") as Node3D
	var rod: Node3D = _part("Rod_Future")
	var rest: Transform3D = model.transform
	var rod_rest: Vector3 = rod.position
	_rig.play_recoil()
	_rig._recoil_tween.custom_step(0.03)
	assert_float(model.position.z).is_greater(rest.origin.z)
	_rig._rod_tweens[T01ArtRig.Side.FUTURE].custom_step(0.03)
	assert_float(rod.position.z).is_greater(rod_rest.z)
	_rig._recoil_tween.custom_step(1.0)
	_rig._rod_tweens[T01ArtRig.Side.FUTURE].custom_step(1.0)
	assert_bool(model.transform.is_equal_approx(rest)).is_true()
	assert_bool(rod.position.is_equal_approx(rod_rest)).is_true()
