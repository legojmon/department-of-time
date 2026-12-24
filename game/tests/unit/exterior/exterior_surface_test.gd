extends GdUnitTestSuite
## Tests for the frozen street (ExteriorSurface): the kit loads, the scene builds within its
## budgets, the spawn markers exist, and the scene API clamps what it is given.

const SCENE: String = "res://stages/exterior/surface/exterior_surface.tscn"

var _surface: ExteriorSurface


func before() -> void:
	var packed: PackedScene = load(SCENE)
	_surface = packed.instantiate() as ExteriorSurface
	add_child(_surface)


func after() -> void:
	_surface.free()


func test_kit_files_load_and_hold_the_pieces_the_street_needs() -> void:
	var kit: ExteriorKit = ExteriorKit.new()
	for path: String in ExteriorSurface.KIT_FILES:
		assert_bool(kit.load_file(path)).is_true()
	for piece: StringName in [
		&"bureau_portal",
		&"bld_station",
		&"lamppost",
		&"traffic_light",
		&"city_bus",
		&"tram",
		&"fig_salaryman",
		&"fig_mother_child",
		&"fig_umbrella_man",
		&"pigeon_a",
		&"port_fitting",
	]:
		assert_object(kit.mesh(piece)).is_not_null()
	assert_object(kit.shape(&"bureau_portal_col")).is_not_null()
	assert_object(kit.mesh(&"fig_salaryman_lod1")).is_not_null()
	assert_int(kit.triangle_count(&"fig_salaryman_lod1")).is_less(
		kit.triangle_count(&"fig_salaryman")
	)


func test_spawn_markers_exist_and_stand_on_the_walkable_street() -> void:
	var names: Array[StringName] = _surface.spawn_names()
	for wanted: StringName in [&"BureauSteps", &"Crossing", &"EastEnd", &"WestEnd"]:
		assert_bool(names.has(wanted)).is_true()
		var at: Vector3 = _surface.spawn_transform(wanted).origin
		assert_float(at.x).is_between(SurfacePlan.WALK_WEST, SurfacePlan.WALK_EAST)
		assert_float(at.y).is_between(0.0, 4.0)
	assert_vector(_surface.spawn_transform(&"no_such_marker").origin).is_equal(
		_surface.spawn_transform(&"BureauSteps").origin
	)


func test_walkable_street_is_at_least_160_metres_long() -> void:
	assert_float(SurfacePlan.WALK_EAST - SurfacePlan.WALK_WEST).is_greater_equal(160.0)


func test_crowd_and_traffic_fill_the_crossing() -> void:
	var stats: Dictionary[StringName, int] = _surface.stats()
	assert_int(stats[&"figures_on_crossing"]).is_greater_equal(30)
	assert_int(stats[&"figures"]).is_greater_equal(stats[&"figures_on_crossing"])
	assert_int(stats[&"vehicles"]).is_greater_equal(10)


func test_instancing_stays_under_the_budgets() -> void:
	var stats: Dictionary[StringName, int] = _surface.stats()
	assert_int(stats[&"draw_nodes"]).is_less_equal(ExteriorSurface.MAX_DRAW_NODES)
	assert_int(stats[&"triangles"]).is_less_equal(ExteriorSurface.MAX_TRIANGLES)
	assert_int(stats[&"skyline_boxes"]).is_less_equal(SurfaceSkyline.MAX_BOXES)
	assert_int(stats[&"raindrops"]).is_less_equal(
		roundi((FrozenRain.NEAR_COUNT + FrozenRain.FAR_COUNT) * FrozenRain.MAX_DENSITY)
	)


func test_rain_density_is_clamped_and_scales_the_drops() -> void:
	_surface.set_rain_density(1.0)
	var normal: int = _surface.stats()[&"raindrops"]
	assert_int(normal).is_greater_equal(20000)
	_surface.set_rain_density(0.5)
	assert_int(_surface.stats()[&"raindrops"]).is_less(normal)
	_surface.set_rain_density(-3.0)
	assert_float(_surface.get_rain_density()).is_equal(0.0)
	assert_int(_surface.stats()[&"raindrops"]).is_equal(0)
	_surface.set_rain_density(99.0)
	assert_float(_surface.get_rain_density()).is_equal(FrozenRain.MAX_DENSITY)
	_surface.set_rain_density(1.0)


func test_colour_hint_is_off_by_default_and_can_be_toggled() -> void:
	assert_bool(_surface.is_colour_hint_enabled()).is_false()
	var port: MeshInstance3D = _surface.get_node("World/RegisteredPort") as MeshInstance3D
	assert_object(port).is_not_null()
	_surface.set_colour_hint_enabled(true)
	assert_bool(_surface.is_colour_hint_enabled()).is_true()
	assert_bool(_has_tinted_surface(port)).is_true()
	_surface.set_colour_hint_enabled(false)
	assert_bool(_has_tinted_surface(port)).is_false()


func test_rain_does_not_fall_under_roofs() -> void:
	# Open road at the crossing; the Bureau's recess is covered.
	assert_float(_surface.shelter_height_at(0.0, 6.0)).is_less(0.5)
	var bureau: Vector3 = SurfacePlan.BUREAU_ORIGIN
	assert_float(_surface.shelter_height_at(bureau.x, bureau.z - 5.0)).is_greater(3.0)


func test_street_has_ground_to_stand_on() -> void:
	var body: StaticBody3D = _surface.get_node("Collision") as StaticBody3D
	assert_object(body).is_not_null()
	assert_int(body.get_child_count()).is_greater(50)


func _has_tinted_surface(port: MeshInstance3D) -> bool:
	for surface: int in port.mesh.get_surface_count():
		var material: ShaderMaterial = port.get_surface_override_material(surface)
		if material == null:
			continue
		var value: Variant = material.get_shader_parameter(&"tint")
		if value is not Vector3:
			continue
		var tint: Vector3 = value
		if not tint.is_equal_approx(Vector3.ONE):
			return true
	return false
