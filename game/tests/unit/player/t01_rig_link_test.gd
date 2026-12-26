extends GdUnitTestSuite
## Tests for T01RigLink: it drives any node that has the rig API, tells it only what
## changed, finds the markers, lists what a rig lacks and survives a rig that was freed.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FakeRig := preload("res://tests/integration/player/fixtures/fake_t01_rig.gd")
const FRAME: float = 1.0 / 60.0

var _stage: StageRoot
var _tool: T01Tool
var _cabinet: TimeVessel
var _cake: TimeVessel
var _rig: FakeRig
var _link: T01RigLink


func before_test() -> void:
	_stage = auto_free(PropFactory.stage(&"edu_01"))
	_cabinet = _add_prop("Cabinet", &"fallen_cabinet")
	_cake = _add_prop("Cake", &"birthday_cake")
	add_child(_stage)
	_tool = T01Tool.new()
	_stage.add_child(_tool)
	_tool.set_physics_process(false)
	_rig = FakeRig.new()
	_stage.add_child(_rig)
	_link = T01RigLink.new(_rig)


func test_a_complete_rig_lacks_nothing() -> void:
	assert_bool(_link.is_valid()).is_true()
	assert_array(Array(_link.missing())).is_empty()


func test_the_api_is_the_six_methods_and_four_markers_of_the_contract() -> void:
	(
		assert_array(T01RigLink.METHODS)
		. contains_exactly(
			[
				&"set_level",
				&"set_needle",
				&"set_tip_glow",
				&"set_transfer_active",
				&"play_latch",
				&"play_recoil",
			]
		)
	)
	assert_array(T01RigLink.MARKERS).contains_exactly(
		["Muzzle_Past", "Muzzle_Future", "Vent_L", "Vent_R"]
	)


func test_an_idle_tool_shows_empty_levels_dark_tips_and_a_still_needle() -> void:
	_link.sync(_tool)
	assert_array(_rig.last(&"set_level", 0)).is_equal([0, 0.0])
	assert_array(_rig.last(&"set_level", 1)).is_equal([1, 0.0])
	assert_array(_rig.last(&"set_tip_glow", 0)).is_equal([0, 0.0])
	assert_array(_rig.last(&"set_tip_glow", 1)).is_equal([1, 0.0])
	assert_array(_rig.last(&"set_needle")).is_equal([0.0])
	assert_array(_rig.last(&"set_transfer_active")).is_equal([false])


func test_a_target_shows_its_level_and_lights_its_tip() -> void:
	_tool.select_past(_cabinet)
	_link.sync(_tool)
	var level: Array = _rig.last(&"set_level", T01Tool.SIDE_PAST)
	assert_float(level[1]).is_equal_approx(_cabinet.state.level(), 1e-6)
	assert_array(_rig.last(&"set_tip_glow", T01Tool.SIDE_PAST)).is_equal([0, 1.0])
	assert_array(_rig.last(&"set_tip_glow", T01Tool.SIDE_FUTURE)).is_equal([1, 0.0])


func test_only_changes_are_sent() -> void:
	_tool.select_past(_cabinet)
	_link.sync(_tool)
	var sent: int = _rig.calls.size()
	for _frame: int in 10:
		_link.sync(_tool)
	assert_int(_rig.calls.size()).is_equal(sent)
	_tool.select_future(_cake)
	_link.sync(_tool)
	# The future side's level and glow, nothing else.
	assert_int(_rig.calls.size()).is_equal(sent + 2)


func test_a_running_transfer_moves_the_needle_and_the_levels() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_link.sync(_tool)
	var past_before: float = _rig.last(&"set_level", 0)[1]
	var future_before: float = _rig.last(&"set_level", 1)[1]
	for _frame: int in 30:
		_tool.update_transfer(FRAME, true)
		_link.sync(_tool)
	assert_array(_rig.last(&"set_transfer_active")).is_equal([true])
	assert_float(_rig.last(&"set_needle")[0]).is_equal_approx(1.0, 1e-4)
	assert_float(_rig.last(&"set_level", 0)[1]).is_less(past_before)
	assert_float(_rig.last(&"set_level", 1)[1]).is_greater(future_before)
	assert_int(_rig.count(&"set_transfer_active")).is_equal(2)
	_tool.update_transfer(FRAME, false)
	_link.sync(_tool)
	assert_array(_rig.last(&"set_transfer_active")).is_equal([false])
	assert_array(_rig.last(&"set_needle")).is_equal([0.0])


func test_latch_and_recoil_are_passed_on() -> void:
	_link.latch(T01Tool.SIDE_FUTURE)
	_link.recoil()
	assert_array(_rig.calls).is_equal([[&"play_latch", 1], [&"play_recoil"]])


func test_markers_are_found_by_name() -> void:
	assert_vector(_link.muzzle(T01Tool.SIDE_PAST).position).is_equal(FakeRig.MUZZLE_PAST_AT)
	assert_vector(_link.muzzle(T01Tool.SIDE_FUTURE).position).is_equal(FakeRig.MUZZLE_FUTURE_AT)
	assert_vector(_link.marker(T01RigLink.VENT_LEFT).position).is_equal(FakeRig.VENT_LEFT_AT)
	assert_vector(_link.marker(T01RigLink.VENT_RIGHT).position).is_equal(FakeRig.VENT_RIGHT_AT)
	assert_object(_link.marker("NoSuchMarker")).is_null()


func test_a_bare_node_lacks_everything_and_is_left_alone() -> void:
	var bare: Node3D = auto_free(Node3D.new())
	var vent: Marker3D = Marker3D.new()
	vent.name = T01RigLink.VENT_LEFT
	bare.add_child(vent)
	var link: T01RigLink = T01RigLink.new(bare)
	var missing: PackedStringArray = link.missing()
	assert_int(missing.size()).is_equal(T01RigLink.METHODS.size() + T01RigLink.MARKERS.size() - 1)
	assert_bool(missing.has("set_level()")).is_true()
	assert_bool(missing.has("Muzzle_Past")).is_true()
	assert_bool(missing.has("Vent_L")).is_false()
	# Driving it does nothing and does not fail.
	_tool.select_past(_cabinet)
	link.sync(_tool)
	link.latch(0)
	link.recoil()
	assert_object(link.muzzle(0)).is_null()
	assert_object(link.marker(T01RigLink.VENT_LEFT)).is_same(vent)


func test_a_freed_rig_is_skipped() -> void:
	_rig.free()
	assert_bool(_link.is_valid()).is_false()
	_link.sync(_tool)
	_link.latch(0)
	_link.recoil()
	assert_object(_link.muzzle(0)).is_null()


func test_no_rig_at_all_is_skipped() -> void:
	var link: T01RigLink = T01RigLink.new(null)
	assert_bool(link.is_valid()).is_false()
	link.sync(_tool)
	link.latch(1)
	assert_int(link.missing().size()).is_equal(
		T01RigLink.METHODS.size() + T01RigLink.MARKERS.size()
	)


func test_the_fallback_rigs_have_the_whole_api() -> void:
	for path: String in [ViewmodelMotion.FALLBACK_SCENE_PATH, PlayerBody.FALLBACK_TOOL_SCENE_PATH]:
		var rig: Node3D = auto_free((load(path) as PackedScene).instantiate())
		var link: T01RigLink = T01RigLink.new(rig)
		assert_array(Array(link.missing())).override_failure_message(path).is_empty()
		# Past on the left, future on the right, both ahead of the grip.
		assert_float(link.muzzle(0).position.x).is_less(link.muzzle(1).position.x)
		assert_float(link.muzzle(0).position.z).is_less(-0.2)


func _add_prop(prop_name: String, archetype: StringName) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype)
	_stage.add_child(prop)
	return PropFactory.vessel_of(prop)
