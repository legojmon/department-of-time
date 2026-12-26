extends GdUnitTestSuite
## Tests for the rendering extension of ChromaDriver: the sweeping flow front, the struck-off
## look, and that no method duplicates or replaces a material.

const CHROMA_OBJECT: Shader = preload("res://rendering/shaders/chroma_object.gdshader")
const PORT_SCENE: PackedScene = preload("res://entities/components/port_fitting.tscn")

var _prop: Node3D
var _driver: ChromaDriver
var _body: MeshInstance3D
var _material: ShaderMaterial
var _surface_material: StandardMaterial3D
var _port: PortFitting


func before_test() -> void:
	_prop = auto_free(Node3D.new())
	_prop.position = Vector3(1.0, 0.0, 0.0)
	_driver = ChromaDriver.new()
	_prop.add_child(_driver)
	_material = ShaderMaterial.new()
	_material.shader = CHROMA_OBJECT
	_body = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.0, 2.0, 1.0)
	_surface_material = StandardMaterial3D.new()
	box.material = _surface_material
	_body.mesh = box
	_body.material_override = _material
	_prop.add_child(_body)
	_port = PORT_SCENE.instantiate() as PortFitting
	_prop.add_child(_port)
	add_child(_prop)


func test_flow_direction_points_to_the_port_when_giving() -> void:
	var out: Vector3 = ChromaDriver.flow_direction(true, Vector3.ZERO, Vector3(0, 0, 2))
	var inward: Vector3 = ChromaDriver.flow_direction(false, Vector3.ZERO, Vector3(0, 0, 2))
	assert_vector(out).is_equal_approx(Vector3(0, 0, 1), Vector3.ONE * 1e-6)
	assert_vector(inward).is_equal_approx(Vector3(0, 0, -1), Vector3.ONE * 1e-6)
	assert_vector(ChromaDriver.flow_direction(true, Vector3.ONE, Vector3.ONE)).is_equal(Vector3.UP)


func test_extent_along_projects_the_box() -> void:
	var box: AABB = AABB(Vector3(-1, 0, -0.5), Vector3(2, 2, 1))
	assert_vector(ChromaDriver.extent_along(box, Vector3.UP)).is_equal_approx(
		Vector2(0, 2), Vector2.ONE * 1e-6
	)
	assert_vector(ChromaDriver.extent_along(box, Vector3.LEFT)).is_equal_approx(
		Vector2(-1, 1), Vector2.ONE * 1e-6
	)


func test_sweep_front_runs_from_before_to_after_the_object() -> void:
	var span: Vector2 = Vector2(2.0, 4.0)
	assert_float(ChromaDriver.sweep_front(span, 0.0, 0.1)).is_equal_approx(1.9, 1e-6)
	assert_float(ChromaDriver.sweep_front(span, 1.0, 0.1)).is_equal_approx(4.1, 1e-6)
	assert_float(ChromaDriver.sweep_front(span, 0.5, 0.1)).is_equal_approx(3.0, 1e-6)
	assert_float(ChromaDriver.sweep_front(span, 0.25, 0.1)).is_less(
		ChromaDriver.sweep_front(span, 0.5, 0.1)
	)


func test_level_changes_during_a_flow_land_behind_the_front() -> void:
	_driver.set_chroma(1.0)
	_driver.begin_flow(true, Vector3(1, 1, 3), Color.RED)
	_driver.set_chroma(0.6)
	assert_float(_param(&"chroma")).is_equal_approx(1.0, 1e-6)
	assert_float(_param(&"chroma_next")).is_equal_approx(0.6, 1e-6)
	_driver.end_flow()
	assert_float(_param(&"chroma")).is_equal_approx(0.6, 1e-6)
	assert_float(_param(&"chroma_next")).is_equal_approx(0.6, 1e-6)
	assert_bool(_driver.is_flowing()).is_false()


func test_the_front_sweeps_across_the_object_while_processing() -> void:
	_driver.begin_flow(true, Vector3(1, 0, 3), Color.RED)
	var parked: Vector4 = _param(&"flow_plane")
	_driver._process(ChromaDriver.SWEEP_SECONDS * 0.5)
	var mid: Vector4 = _param(&"flow_plane")
	assert_vector(Vector3(mid.x, mid.y, mid.z)).is_equal_approx(
		Vector3(0, 0, 1), Vector3.ONE * 1e-5
	)
	assert_float(mid.w).is_greater(parked.w)
	# Box 1 m deep around z = 0 (plus the port fitting in front): the middle is near z = 0.
	assert_float(mid.w).is_between(-0.6, 0.6)


func test_struck_off_fades_in_and_out_through_an_instance_uniform() -> void:
	_driver.set_struck_off(true)
	assert_bool(_driver.is_struck_off()).is_true()
	_driver._process(ChromaDriver.STRUCK_SECONDS * 2.0)
	assert_float(_param(&"struck")).is_equal_approx(1.0, 1e-6)
	_driver.set_struck_off(false)
	_driver._process(ChromaDriver.STRUCK_SECONDS * 0.5)
	assert_float(_param(&"struck")).is_between(0.01, 0.99)
	_driver._process(ChromaDriver.STRUCK_SECONDS)
	assert_float(_param(&"struck")).is_equal_approx(0.0, 1e-6)


func test_no_method_replaces_or_duplicates_a_material() -> void:
	var surface_before: Material = _body.mesh.surface_get_material(0)
	_driver.set_chroma(0.4)
	_driver.begin_flow(false, Vector3(1, 0, 3), Color.BLUE)
	_driver.set_flow_amount(0.5)
	_driver._process(0.3)
	_driver.set_struck_off(true)
	_driver._process(1.0)
	_driver.end_flow()
	assert_object(_body.material_override).is_same(_material)
	assert_object(_body.mesh.surface_get_material(0)).is_same(surface_before)
	assert_object(_body.get_surface_override_material(0)).is_null()
	var port_lens: MeshInstance3D = _port.get_node(^"Lens") as MeshInstance3D
	assert_object(port_lens.material_override).is_same(
		load("res://rendering/materials/pilot_lens.tres")
	)


func test_struck_off_darkens_the_port_lens() -> void:
	_port.show_level(1.0, 1.0, Color.RED)
	var lens: MeshInstance3D = _port.get_node(^"Lens") as MeshInstance3D
	assert_float(lens.get_instance_shader_parameter(&"lens_energy")).is_greater(1.0)
	_driver.set_struck_off(true)
	await await_millis(int(PortFitting.STRUCK_SECONDS * 1000.0) + 200)
	assert_float(lens.get_instance_shader_parameter(&"lens_energy")).is_equal_approx(0.0, 1e-4)


func _param(parameter: StringName) -> Variant:
	return _body.get_instance_shader_parameter(parameter)
