extends GdUnitTestSuite
## Tests for the minimal ChromaDriver: per-instance shader parameters on every geometry
## instance under the prop root.

var _prop: Node3D
var _driver: ChromaDriver
var _body: MeshInstance3D
var _lid: MeshInstance3D
var _label: Label3D


func before_test() -> void:
	_prop = auto_free(Node3D.new())
	_prop.name = "Prop"
	_driver = ChromaDriver.new()
	_prop.add_child(_driver)
	_body = MeshInstance3D.new()
	_body.mesh = BoxMesh.new()
	_prop.add_child(_body)
	var pivot: Node3D = Node3D.new()
	_prop.add_child(pivot)
	_lid = MeshInstance3D.new()
	_lid.mesh = BoxMesh.new()
	pivot.add_child(_lid)
	_label = Label3D.new()
	_prop.add_child(_label)
	add_child(_prop)


func test_set_chroma_reaches_every_geometry_instance() -> void:
	_driver.set_chroma(0.7)
	for geometry: GeometryInstance3D in [_body, _lid, _label]:
		assert_float(_param(geometry, &"chroma")).is_equal_approx(0.7, 1e-6)


func test_set_chroma_is_clamped() -> void:
	_driver.set_chroma(9.0)
	assert_float(_param(_body, &"chroma")).is_equal(ChromaDriver.MAX_CHROMA)
	_driver.set_chroma(-1.0)
	assert_float(_param(_body, &"chroma")).is_equal(0.0)


func test_begin_flow_sets_colour_direction_and_zero_amount() -> void:
	_prop.position = Vector3(1.0, 0.0, 0.0)
	_driver.begin_flow(true, Vector3(1.0, 0.0, 2.0), Color.RED)
	assert_that(_param(_lid, &"flow_color")).is_equal(Color.RED)
	assert_float(_param(_lid, &"flow_amount")).is_equal(0.0)
	var plane: Vector4 = _param(_lid, &"flow_plane")
	assert_vector(Vector3(plane.x, plane.y, plane.z)).is_equal_approx(
		Vector3(0.0, 0.0, 1.0), Vector3.ONE * 1e-6
	)
	# The front stays far behind the object, so the whole prop keeps its own chroma.
	assert_float(plane.w).is_equal_approx(-ChromaDriver.FLOW_FRONT_CLEARANCE, 1e-4)


func test_incoming_flow_points_from_the_port_into_the_object() -> void:
	_driver.begin_flow(false, Vector3(0.0, 0.0, 2.0), Color.BLUE)
	var plane: Vector4 = _param(_body, &"flow_plane")
	assert_vector(Vector3(plane.x, plane.y, plane.z)).is_equal_approx(
		Vector3(0.0, 0.0, -1.0), Vector3.ONE * 1e-6
	)


func test_flow_at_the_origin_points_up() -> void:
	_driver.begin_flow(true, Vector3.ZERO, Color.WHITE)
	var plane: Vector4 = _param(_body, &"flow_plane")
	assert_vector(Vector3(plane.x, plane.y, plane.z)).is_equal(Vector3.UP)


func test_flow_amount_is_clamped() -> void:
	_driver.set_flow_amount(0.25)
	assert_float(_param(_body, &"flow_amount")).is_equal(0.25)
	_driver.set_flow_amount(4.0)
	assert_float(_param(_body, &"flow_amount")).is_equal(1.0)
	_driver.set_flow_amount(-4.0)
	assert_float(_param(_body, &"flow_amount")).is_equal(0.0)


func test_end_flow_restores_the_idle_values() -> void:
	_driver.begin_flow(true, Vector3.FORWARD, Color.RED)
	_driver.set_flow_amount(1.0)
	_driver.end_flow()
	assert_float(_param(_lid, &"flow_amount")).is_equal(0.0)
	assert_that(_param(_lid, &"flow_plane")).is_equal(ChromaDriver.IDLE_FLOW_PLANE)


func test_driver_without_a_parent_does_nothing() -> void:
	var orphan: ChromaDriver = auto_free(ChromaDriver.new())
	orphan.set_chroma(1.0)
	orphan.begin_flow(true, Vector3.ONE, Color.RED)
	orphan.set_flow_amount(1.0)
	orphan.end_flow()
	assert_object(orphan.get_parent()).is_null()


func _param(geometry: GeometryInstance3D, parameter: StringName) -> Variant:
	return geometry.get_instance_shader_parameter(parameter)
