extends GdUnitTestSuite
## Employee-borne transfers (docs/DECISIONS.md P33): with one target the T-01 trades with the
## wearer's own vessel. The wearer is a person that starts unlocked, at the print age of 31
## with the floor there, and dies of age at 90; the room total includes the wearer and R
## gives the wearer's years back. Stages and props are built in code, the tool is stepped by
## hand at the year-scale rate of the playtest_wearer room (4 years a second).

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FRAME: float = 1.0 / 60.0
const YEAR: int = TimeUnits.MS_PER_YEAR

var _stage: StageRoot
var _tool: T01Tool
var _shutter: TimeVessel
var _wearer: WearerVessel
var _notices: PackedStringArray = []


func before_test() -> void:
	_notices.clear()
	_stage = auto_free(PropFactory.stage(&"playtest_wearer"))
	var prop: TemporalProp = PropFactory.prop("Shutter", &"seized_shutter")
	_stage.add_child(prop)
	_shutter = PropFactory.vessel_of(prop)
	var body: Node3D = Node3D.new()
	body.name = "Player"
	_stage.add_child(body)
	_wearer = WearerVessel.new()
	_wearer.name = "Wearer"
	body.add_child(_wearer)
	add_child(_stage)
	_tool = T01Tool.new()
	_tool.name = "T01Tool"
	_stage.add_child(_tool)
	_tool.set_physics_process(false)
	_tool.wearer = _wearer
	Events.notice.connect(_on_notice)


func after_test() -> void:
	Events.notice.disconnect(_on_notice)


func test_the_wearer_is_an_unlocked_person_at_the_print_age() -> void:
	var state: VesselState = _wearer.state
	assert_int(state.kind).is_equal(ObjectClass.Kind.PERSON)
	assert_bool(state.locked).is_false()
	assert_int(state.age_ms).is_equal(31 * YEAR)
	assert_int(state.rewind_floor_ms).is_equal(31 * YEAR)
	assert_int(state.lifeline.life_ms).is_equal(90 * YEAR)
	assert_bool(_stage.ledger.has_state(state.id)).is_true()


func test_one_target_couples_the_wearer_on_the_other_side() -> void:
	assert_object(_tool.coupled(T01Tool.SIDE_PAST)).is_null()
	_tool.select_past(_shutter)
	assert_bool(_tool.is_self_payment()).is_true()
	assert_object(_tool.coupled(T01Tool.SIDE_PAST)).is_same(_shutter)
	assert_object(_tool.coupled(T01Tool.SIDE_FUTURE)).is_same(_wearer)
	_tool.swap()
	assert_object(_tool.coupled(T01Tool.SIDE_PAST)).is_same(_wearer)
	assert_object(_tool.coupled(T01Tool.SIDE_FUTURE)).is_same(_shutter)


func test_without_a_wearer_one_target_still_needs_both() -> void:
	_tool.wearer = null
	_tool.select_past(_shutter)
	assert_bool(_tool.is_self_payment()).is_false()
	assert_str(_tool.refusal_key()).is_equal("t01.notice.missing")


func test_rewinding_an_object_ages_the_wearer_by_the_same_amount() -> void:
	var total: int = _stage.ledger.total_ms()
	var shutter_age: int = _shutter.state.age_ms
	_tool.select_past(_shutter)
	for _frame: int in 120:
		_tool.update_transfer(FRAME, true)
	_tool.update_transfer(FRAME, false)
	var aged: int = _wearer.state.age_ms - 31 * YEAR
	assert_int(aged).is_greater(0)
	assert_int(shutter_age - _shutter.state.age_ms).is_equal(aged)
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_float(_wearer.carried_years()).is_equal_approx(float(aged) / YEAR, 0.0001)


func test_at_the_print_age_the_wearer_cannot_pay() -> void:
	_tool.select_future(_shutter)
	assert_str(_tool.refusal_key()).is_equal(T01Tool.NOTICE_WEARER_PRINTED)
	_tool.update_transfer(FRAME, true)
	assert_bool(_tool.is_transferring()).is_false()
	assert_int(_wearer.state.age_ms).is_equal(31 * YEAR)
	assert_array(Array(_notices)).contains([T01Tool.NOTICE_WEARER_PRINTED])


func test_paying_back_stops_at_the_print_age() -> void:
	_tool.select_past(_shutter)
	for _frame: int in 90:
		_tool.update_transfer(FRAME, true)
	_tool.update_transfer(FRAME, false)
	_tool.swap()
	for _frame: int in 600:
		_tool.update_transfer(FRAME, true)
	assert_int(_wearer.state.age_ms).is_equal(31 * YEAR)
	assert_bool(_tool.is_transferring()).is_false()


func test_reset_gives_the_wearer_the_years_back() -> void:
	_tool.select_past(_shutter)
	for _frame: int in 120:
		_tool.update_transfer(FRAME, true)
	_tool.update_transfer(FRAME, false)
	assert_float(_wearer.age_years()).is_greater(31.5)
	_stage.reset_room()
	assert_int(_wearer.state.age_ms).is_equal(31 * YEAR)
	assert_int(_shutter.state.age_ms).is_equal(36 * YEAR)


func test_two_targets_leave_the_wearer_out() -> void:
	var other: TemporalProp = PropFactory.prop("Second", &"seized_shutter", "20y")
	_stage.add_child(other)
	_tool.select_past(_shutter)
	_tool.select_future(PropFactory.vessel_of(other))
	assert_bool(_tool.is_self_payment()).is_false()
	for _frame: int in 30:
		_tool.update_transfer(FRAME, true)
	assert_int(_wearer.state.age_ms).is_equal(31 * YEAR)


func _on_notice(key: String, _shown_for: float) -> void:
	_notices.append(key)
