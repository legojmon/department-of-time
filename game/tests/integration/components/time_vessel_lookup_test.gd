extends GdUnitTestSuite
## Tests for TimeVessel accessors and lookups: port, name, colour, sibling driver,
## find_for and the group.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")

var _stage: StageRoot
var _locale_before: String


func before() -> void:
	_locale_before = TranslationServer.get_locale()


func after() -> void:
	TranslationServer.set_locale(_locale_before)


func before_test() -> void:
	_stage = auto_free(PropFactory.stage())


func test_port_position() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake")
	var prop: Node3D = vessel.get_parent() as Node3D
	prop.position = Vector3(2.0, 0.0, -1.0)
	assert_vector(vessel.port_global_position()).is_equal_approx(
		Vector3(2.0, 1.0, -0.5), Vector3.ONE * 1e-5
	)
	vessel.port = NodePath()
	assert_vector(vessel.port_global_position()).is_equal_approx(
		Vector3(2.0, 0.0, -1.0), Vector3.ONE * 1e-5
	)


func test_display_name_is_translated() -> void:
	var vessel: TimeVessel = _add_prop("Cabinet", &"fallen_cabinet")
	TranslationServer.set_locale("ko")
	assert_str(vessel.display_name()).is_equal("넘어진 서류장")
	TranslationServer.set_locale("en")
	assert_str(vessel.display_name()).is_equal("Fallen filing cabinet")


func test_dominant_color_comes_from_the_archetype() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake")
	assert_that(vessel.dominant_color()).is_equal(vessel.archetype.dominant_color)


func test_chroma_driver_is_the_sibling() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake")
	assert_object(vessel.chroma_driver()).is_same(vessel.get_parent().get_node(^"ChromaDriver"))


func test_find_for_walks_up_from_a_collider() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake")
	var collider: Node = PropFactory.collider_of(vessel.get_parent())
	assert_object(TimeVessel.find_for(collider)).is_same(vessel)
	assert_object(TimeVessel.find_for(vessel)).is_same(vessel)
	assert_object(TimeVessel.find_for(vessel.get_parent())).is_same(vessel)


func test_find_for_stops_at_the_stage() -> void:
	_add_prop("Cake", &"birthday_cake")
	var wall: Node3D = Node3D.new()
	_stage.add_child(wall)
	assert_object(TimeVessel.find_for(wall)).is_null()
	assert_object(TimeVessel.find_for(_stage)).is_null()
	assert_object(TimeVessel.find_for(null)).is_null()


func test_vessel_is_in_its_group() -> void:
	var vessel: TimeVessel = _add_prop("Cake", &"birthday_cake")
	assert_bool(vessel.is_in_group(TimeVessel.GROUP)).is_true()
	assert_str(TimeVessel.GROUP).is_equal("time_vessels")


## Adds a prop to the stage and the stage to the tree (once), and returns its vessel.
func _add_prop(prop_name: String, archetype_id: StringName, initial_age: String = "") -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype_id, initial_age)
	_stage.add_child(prop)
	if not _stage.is_inside_tree():
		add_child(_stage)
	return PropFactory.vessel_of(prop)
