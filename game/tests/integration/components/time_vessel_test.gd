extends GdUnitTestSuite
## Tests for TimeVessel: building the state from the archetype, registering with the stage
## ledger and applying ages to the ChromaDriver.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _stage: StageRoot


func before_test() -> void:
	_stage = auto_free(PropFactory.stage())


func test_state_is_built_from_the_archetype() -> void:
	var vessel: TimeVessel = _add_prop("Cabinet", &"fallen_cabinet")
	assert_object(vessel.archetype).is_same(Database.archetype(&"fallen_cabinet"))
	assert_int(vessel.state.kind).is_equal(ObjectClass.Kind.BREAKABLE)
	assert_int(vessel.state.age_ms).is_equal(22 * YEAR)
	assert_object(vessel.state.lifeline).is_same(vessel.archetype.lifeline)
	assert_bool(vessel.state.locked).is_false()


func test_vessel_registers_under_its_prop_path() -> void:
	var vessel: TimeVessel = _add_prop("Cabinet", &"fallen_cabinet")
	assert_str(vessel.state.id).is_equal("Cabinet")
	assert_object(_stage.ledger.get_state(&"Cabinet")).is_same(vessel.state)


func test_nested_props_get_unique_ids() -> void:
	var shelf: Node3D = Node3D.new()
	shelf.name = "Shelf"
	_stage.add_child(shelf)
	var first: TemporalProp = PropFactory.prop("Cake", &"birthday_cake")
	var second: TemporalProp = PropFactory.prop("Cake", &"birthday_cake")
	shelf.add_child(first)
	_stage.add_child(second)
	add_child(_stage)
	assert_str(PropFactory.vessel_of(first).state.id).is_equal("Shelf/Cake")
	assert_str(PropFactory.vessel_of(second).state.id).is_equal("Cake")
	assert_int(_stage.ledger.states().size()).is_equal(2)


func test_vessels_in_the_scene_are_in_the_entry_snapshot() -> void:
	var cabinet: TemporalProp = PropFactory.prop("Cabinet", &"fallen_cabinet")
	var cake: TemporalProp = PropFactory.prop("Cake", &"birthday_cake")
	_stage.add_child(cabinet)
	_stage.add_child(cake)
	add_child(_stage)
	_stage.ledger.transfer(&"Cabinet", &"Cake", DAY)
	_stage.reset_room()
	assert_int(PropFactory.vessel_of(cake).state.age_ms).is_equal(2 * HOUR)
	assert_int(PropFactory.vessel_of(cabinet).state.age_ms).is_equal(22 * YEAR)


func test_initial_age_overrides_the_default() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake", "3d")
	assert_int(vessel.state.age_ms).is_equal(3 * DAY)


func test_bad_initial_age_falls_back_to_the_default() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake", "three days")
	assert_int(vessel.state.age_ms).is_equal(2 * HOUR)


func test_initial_age_beyond_the_lifeline_is_cut() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake", "40d")
	assert_int(vessel.state.age_ms).is_equal(12 * DAY)


func test_unknown_archetype_leaves_the_vessel_empty() -> void:
	var vessel: TimeVessel = _add_prop("Thing", &"no_such_archetype")
	assert_object(vessel.state).is_null()
	assert_object(vessel.archetype).is_null()
	assert_array(_stage.ledger.states()).is_empty()
	assert_str(vessel.display_name()).is_equal("no_such_archetype")
	assert_that(vessel.dominant_color()).is_equal(Color.WHITE)


func test_vessel_outside_a_stage_works_without_a_ledger() -> void:
	var prop: TemporalProp = auto_free(PropFactory.prop("Loose", &"birthday_cake"))
	add_child(prop)
	var vessel: TimeVessel = PropFactory.vessel_of(prop)
	assert_int(vessel.state.age_ms).is_equal(2 * HOUR)
	assert_str(vessel.state.id).is_empty()


func test_first_age_is_applied_to_the_chroma_driver() -> void:
	var vessel: TimeVessel = _add_prop("Cabinet", &"fallen_cabinet")
	var mesh: MeshInstance3D = PropFactory.mesh_of(vessel.get_parent())
	assert_float(_chroma_of(mesh)).is_equal_approx(vessel.state.chroma(), 1e-6)
	assert_float(vessel.state.chroma()).is_greater(0.5)


func test_age_changes_are_applied_and_announced() -> void:
	var cabinet: TimeVessel = _add_prop("Cabinet", &"fallen_cabinet")
	var cake: TimeVessel = _add_prop("Cake", &"birthday_cake")
	var applied: Array = []
	cake.age_applied.connect(
		func(age_ms: int, level: float, phase: StringName) -> void:
			applied.append([age_ms, level, phase])
	)
	var before_chroma: float = _chroma_of(PropFactory.mesh_of(cake.get_parent()))
	_stage.ledger.transfer(&"Cabinet", &"Cake", 2 * DAY)
	assert_array(applied).is_equal([[2 * DAY + 2 * HOUR, cake.state.level(), &"cracked"]])
	var after_chroma: float = _chroma_of(PropFactory.mesh_of(cake.get_parent()))
	assert_float(after_chroma).is_greater(before_chroma)
	assert_float(after_chroma).is_equal_approx(cake.state.chroma(), 1e-6)
	assert_float(_chroma_of(PropFactory.mesh_of(cabinet.get_parent()))).is_equal_approx(
		cabinet.state.chroma(), 1e-6
	)


func test_leaving_the_tree_unregisters_and_coming_back_registers() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake")
	var prop: Node = vessel.get_parent()
	_stage.remove_child(prop)
	assert_bool(_stage.ledger.has_state(&"Cake")).is_false()
	_stage.add_child(prop)
	assert_object(_stage.ledger.get_state(&"Cake")).is_same(vessel.state)


func test_carried_prop_moves_its_age_to_the_next_room() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake")
	var other: StageRoot = auto_free(PropFactory.stage(&"edu_01"))
	other.name = "Other"
	add_child(other)
	vessel.get_parent().reparent(other)
	assert_bool(_stage.ledger.has_state(&"Cake")).is_false()
	assert_object(other.ledger.get_state(&"Cake")).is_same(vessel.state)
	assert_int(other.ledger.total_ms()).is_equal(2 * HOUR)


## Adds a prop to the stage and the stage to the tree (once), and returns its vessel.
func _add_prop(prop_name: String, archetype_id: StringName, initial_age: String = "") -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype_id, initial_age)
	_stage.add_child(prop)
	if not _stage.is_inside_tree():
		add_child(_stage)
	return PropFactory.vessel_of(prop)


func _chroma_of(mesh: MeshInstance3D) -> float:
	return mesh.get_instance_shader_parameter(&"chroma")
