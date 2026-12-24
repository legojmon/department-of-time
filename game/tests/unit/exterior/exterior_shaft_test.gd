extends GdUnitTestSuite
## Tests for the shaft (ExteriorShaft): the kit loads, the scene builds within its budgets,
## the spawn markers stand on the bridge, and the reservoir level is clamped.

const SCENE: String = "res://stages/exterior/shaft/exterior_shaft.tscn"

var _shaft: ExteriorShaft


func before() -> void:
	var packed: PackedScene = load(SCENE)
	_shaft = packed.instantiate() as ExteriorShaft
	add_child(_shaft)


func after() -> void:
	_shaft.free()


func test_kit_files_load_and_hold_the_pieces_the_shaft_needs() -> void:
	var kit: ExteriorKit = ExteriorKit.new()
	for path: String in ExteriorShaft.KIT_FILES:
		assert_bool(kit.load_file(path)).is_true()
	for piece: StringName in [
		&"ring_beam",
		&"floor_ledge",
		&"pier",
		&"pipe_bundle_a",
		&"cable_tray",
		&"lift_mast",
		&"lift_car",
		&"lift_counterweight",
		&"bridge",
		&"landing",
		&"signal_lamp",
		&"roof_cap",
	]:
		assert_object(kit.mesh(piece)).is_not_null()
	for level: int in range(1, ShaftPlan.LEVELS + 1):
		assert_object(kit.mesh(StringName("numeral_b%d" % level))).is_not_null()
	assert_object(kit.shape(&"bridge_col")).is_not_null()
	assert_object(kit.shape(&"landing_col")).is_not_null()


func test_shaft_is_as_large_as_promised() -> void:
	assert_float(ShaftPlan.HALF_X * 2.0).is_greater_equal(60.0)
	assert_float(ShaftPlan.TOP - ShaftPlan.RESERVOIR_HIGH).is_greater_equal(250.0)
	assert_int(ShaftPlan.LEVELS).is_equal(8)
	assert_float(ShaftPlan.BRIDGE_LENGTH).is_equal_approx(40.0, 0.5)
	assert_float(ShaftPlan.level_top(1)).is_equal(ShaftPlan.TOP)
	assert_float(ShaftPlan.level_top(8) - ShaftPlan.LEVEL_HEIGHT).is_equal(ShaftPlan.BOTTOM)


func test_spawn_markers_stand_on_the_bridge() -> void:
	var names: Array[StringName] = _shaft.spawn_names()
	for wanted: StringName in [&"BridgeNorth", &"BridgeMiddle", &"BridgeSouth"]:
		assert_bool(names.has(wanted)).is_true()
		var at: Vector3 = _shaft.spawn_transform(wanted).origin
		assert_float(absf(at.x)).is_less(ShaftPlan.BRIDGE_WIDTH * 0.5)
		assert_float(absf(at.z)).is_less(ShaftPlan.HALF_Z)
		assert_float(at.y).is_between(0.0, 0.5)
	assert_vector(_shaft.spawn_transform(&"no_such_marker").origin).is_equal(
		_shaft.spawn_transform(&"BridgeNorth").origin
	)


func test_reservoir_level_is_clamped_and_moves_the_surface() -> void:
	_shaft.set_reservoir_level(0.0)
	var low: float = _shaft.reservoir_height()
	assert_float(low).is_equal(ShaftPlan.RESERVOIR_LOW)
	_shaft.set_reservoir_level(1.0)
	assert_float(_shaft.reservoir_height()).is_equal(ShaftPlan.RESERVOIR_HIGH)
	var surface: Node3D = _shaft.get_node("Reservoir") as Node3D
	assert_float(surface.position.y).is_equal(ShaftPlan.RESERVOIR_HIGH)
	_shaft.set_reservoir_level(7.5)
	assert_float(_shaft.get_reservoir_level()).is_equal(1.0)
	_shaft.set_reservoir_level(-2.0)
	assert_float(_shaft.get_reservoir_level()).is_equal(0.0)
	assert_float(surface.position.y).is_equal(low)
	_shaft.set_reservoir_level(0.5)


func test_reservoir_stays_below_the_lowest_level() -> void:
	assert_float(ShaftPlan.reservoir_height(1.0)).is_less(ShaftPlan.BOTTOM + 6.0)
	assert_float(ShaftPlan.reservoir_height(0.0)).is_greater(ShaftPlan.BASIN_FLOOR)


func test_instancing_stays_under_the_budgets() -> void:
	var stats: Dictionary[StringName, int] = _shaft.stats()
	assert_int(stats[&"draw_nodes"]).is_less_equal(ExteriorShaft.MAX_DRAW_NODES)
	assert_int(stats[&"triangles"]).is_less_equal(ExteriorShaft.MAX_TRIANGLES)
	assert_int(stats[&"dust"]).is_less_equal(ExteriorShaft.MAX_DUST)
	assert_int(stats[&"instances"]).is_greater(2000)


func test_bridge_has_a_deck_and_guards_on_both_sides() -> void:
	var body: StaticBody3D = _shaft.get_node("Collision") as StaticBody3D
	assert_object(body).is_not_null()
	var left: bool = false
	var right: bool = false
	for child: Node in body.get_children():
		var shape: CollisionShape3D = child as CollisionShape3D
		var box: BoxShape3D = shape.shape as BoxShape3D
		if box == null or box.size.z < ShaftPlan.BRIDGE_LENGTH - 8.0:
			continue
		left = left or shape.position.x < -ShaftPlan.BRIDGE_WIDTH * 0.5
		right = right or shape.position.x > ShaftPlan.BRIDGE_WIDTH * 0.5
	assert_bool(left and right).is_true()


func test_lifts_move_their_counterweights_the_other_way() -> void:
	var car: Node3D = _shaft.get_node("World/lift_car_0") as Node3D
	var weight: Node3D = _shaft.get_node("World/lift_counterweight_0") as Node3D
	assert_object(car).is_not_null()
	assert_object(weight).is_not_null()
	var car_before: float = car.position.y
	var weight_before: float = weight.position.y
	_shaft._process(8.0)
	var moved: float = car.position.y - car_before
	assert_float(absf(moved)).is_greater(0.5)
	assert_float(weight.position.y - weight_before).is_equal_approx(-moved, 0.001)
