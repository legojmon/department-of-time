extends GdUnitTestSuite
## Scene test for the exported T-01 model (res://entities/t01_tool/art/t01.glb): every node the
## code drives exists with the expected type, and the asset stays inside its budgets.

const MODEL: String = "res://entities/t01_tool/art/t01.glb"
const TRIANGLE_BUDGET: int = 60000
const MATERIAL_BUDGET: int = 6
const MESH_NODES: PackedStringArray = [
	"Body",
	"Cuff",
	"Arm",
	"WristPort",
	"Cables",
	"Glass",
	"Rod_Past",
	"Rod_Future",
	"Tip_Past",
	"Tip_Future",
	"Barcode_Past",
	"Barcode_Future",
	"Dial_Face",
	"Dial_Needle",
	"Dial_Knob",
	"Rotor",
]
const MARKER_NODES: PackedStringArray = ["Muzzle_Past", "Muzzle_Future", "Vent_L", "Vent_R"]

var _model: Node3D


func before_test() -> void:
	var packed: PackedScene = load(MODEL) as PackedScene
	_model = packed.instantiate() as Node3D
	add_child(_model)


func after_test() -> void:
	_model.free()


func _meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


func test_every_driven_node_exists() -> void:
	for node_name: String in MESH_NODES:
		var node: Node = _model.find_child(node_name, true, false)
		assert_object(node).override_failure_message("missing mesh node " + node_name).is_not_null()
		(
			assert_bool(node is MeshInstance3D)
			. override_failure_message(node_name + " is not a mesh")
			. is_true()
		)
	for node_name: String in MARKER_NODES:
		var node: Node = _model.find_child(node_name, true, false)
		assert_object(node).override_failure_message("missing marker " + node_name).is_not_null()
		assert_bool(node is Node3D).is_true()


func test_moving_parts_hang_off_the_body() -> void:
	var body: Node = _model.find_child("Body", true, false)
	for node_name: String in [
		"Rod_Past", "Rod_Future", "Dial_Face", "Dial_Needle", "Dial_Knob", "Rotor", "Vent_L"
	]:
		assert_object(_model.find_child(node_name, true, false).get_parent()).is_same(body)
	assert_str(_model.find_child("Tip_Past", true, false).get_parent().name).is_equal("Rod_Past")
	assert_str(_model.find_child("Muzzle_Future", true, false).get_parent().name).is_equal(
		"Tip_Future"
	)


func test_triangle_budget() -> void:
	var triangles: int = 0
	for mesh_instance: MeshInstance3D in _meshes():
		for surface: int in mesh_instance.mesh.get_surface_count():
			var arrays: Array = mesh_instance.mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			triangles += floori(indices.size() / 3.0)
	assert_int(triangles).is_greater(10000)
	assert_int(triangles).is_less_equal(TRIANGLE_BUDGET)


func test_material_budget_and_names() -> void:
	var names: Dictionary[String, bool] = {}
	for mesh_instance: MeshInstance3D in _meshes():
		for surface: int in mesh_instance.mesh.get_surface_count():
			names[mesh_instance.mesh.surface_get_material(surface).resource_name] = true
	assert_int(names.size()).is_less_equal(MATERIAL_BUDGET)
	for expected: String in [
		"T01_Body", "T01_Arm", "T01_Dial", "T01_Glass", "T01_Barcode", "T01_Crystal"
	]:
		(
			assert_bool(names.has(expected))
			. override_failure_message("no surface uses " + expected)
			. is_true()
		)


func test_level_strips_have_clean_unit_uvs() -> void:
	for node_name: String in ["Barcode_Past", "Barcode_Future"]:
		var strip: MeshInstance3D = _model.find_child(node_name, true, false) as MeshInstance3D
		var arrays: Array = strip.mesh.surface_get_arrays(0)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var bounds: Rect2 = Rect2(uvs[0], Vector2.ZERO)
		for uv: Vector2 in uvs:
			bounds = bounds.expand(uv)
		assert_bool(bounds.position.is_equal_approx(Vector2.ZERO)).is_true()
		assert_bool(bounds.end.is_equal_approx(Vector2.ONE)).is_true()


func test_strips_fill_from_their_outer_ends() -> void:
	# u = 0 sits at the front end of the past strip and at the rear end of the future strip.
	for entry: Array in [["Barcode_Past", -1.0], ["Barcode_Future", 1.0]]:
		var strip_name: String = entry[0]
		var direction: float = entry[1]
		var strip: MeshInstance3D = _model.find_child(strip_name, true, false) as MeshInstance3D
		var arrays: Array = strip.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for index: int in vertices.size():
			if is_zero_approx(uvs[index].x):
				assert_float(vertices[index].z * direction).is_greater(0.0)
