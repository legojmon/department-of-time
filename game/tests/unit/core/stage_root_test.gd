extends GdUnitTestSuite
## Tests for StageRoot: lookup, rate, entry snapshot and reset, objectives, remittance and
## the Events it emits.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _stage: StageRoot
var _cabinet: VesselState
var _cake: VesselState
var _events: Array = []


func before_test() -> void:
	_events.clear()
	_stage = _make_stage(&"edu_01")
	_cabinet = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	_cake = Fixtures.vessel(&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE)
	# Vessels register before the root's _ready, as TimeVessels in a scene do.
	_stage.ledger.register(_cabinet)
	_stage.ledger.register(_cake)
	add_child(_stage)
	Events.stage_reset.connect(_on_stage_reset)
	Events.objective_changed.connect(_on_objective_changed)
	Events.remit_started.connect(_on_remit_started)
	Events.remitted.connect(_on_remitted)
	Events.stage_completed.connect(_on_stage_completed)


func after_test() -> void:
	Events.stage_reset.disconnect(_on_stage_reset)
	Events.objective_changed.disconnect(_on_objective_changed)
	Events.remit_started.disconnect(_on_remit_started)
	Events.remitted.disconnect(_on_remitted)
	Events.stage_completed.disconnect(_on_stage_completed)


func test_stage_root_is_in_its_group() -> void:
	assert_bool(_stage.is_in_group(StageRoot.GROUP)).is_true()
	assert_str(StageRoot.GROUP).is_equal("stage_root")


func test_find_from_self_descendants_and_outside() -> void:
	var prop: Node3D = Node3D.new()
	var deep: Node = Node.new()
	prop.add_child(deep)
	_stage.add_child(prop)
	assert_object(StageRoot.find(_stage)).is_same(_stage)
	assert_object(StageRoot.find(deep)).is_same(_stage)
	assert_object(StageRoot.find(self)).is_null()
	assert_object(StageRoot.find(null)).is_null()


func test_find_returns_the_nearest_stage() -> void:
	var inner: StageRoot = _make_stage(&"inner")
	var child: Node = Node.new()
	inner.add_child(child)
	_stage.add_child(inner)
	assert_object(StageRoot.find(child)).is_same(inner)


func test_definition_and_rate() -> void:
	assert_str(_stage.definition().id).is_equal("edu_01")
	assert_int(_stage.rate_ms_per_s()).is_equal(12 * HOUR)


func test_stage_without_definition_cannot_transfer() -> void:
	var fixture: StageRoot = _make_stage(&"fixture_only")
	add_child(fixture)
	assert_object(fixture.definition()).is_null()
	assert_int(fixture.rate_ms_per_s()).is_equal(0)
	assert_object(fixture.ledger).is_not_null()


func test_each_stage_has_its_own_ledger() -> void:
	assert_object(_make_stage(&"a").ledger).is_not_same(_make_stage(&"a").ledger)


func test_reset_room_returns_to_the_entry_snapshot() -> void:
	var total: int = _stage.ledger.total_ms()
	_stage.ledger.transfer(&"cabinet", &"cake", 2 * DAY)
	_stage.ledger.remit()
	_stage.reset_room()
	assert_int(_cabinet.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.age_ms).is_equal(2 * HOUR)
	assert_int(_stage.ledger.remitted_ms).is_equal(0)
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_array(_events).is_equal([["stage_reset", &"edu_01"]])


func test_reset_of_an_untouched_room_changes_nothing() -> void:
	var saved: Dictionary = _stage.ledger.snapshot()
	_stage.reset_room()
	assert_dict(_stage.ledger.snapshot()).is_equal(saved)


func test_objectives_start_open() -> void:
	assert_bool(_stage.is_objective_done(&"clear_door")).is_false()
	assert_bool(_stage.is_objective_done(&"exit")).is_false()
	assert_bool(_stage.objectives_done()).is_false()


func test_set_objective_announces_changes_only() -> void:
	_stage.set_objective(&"clear_door", true)
	_stage.set_objective(&"clear_door", true)
	_stage.set_objective(&"clear_door", false)
	assert_bool(_stage.is_objective_done(&"clear_door")).is_false()
	(
		assert_array(_events)
		. is_equal(
			[
				["objective_changed", &"edu_01", &"clear_door", true],
				["objective_changed", &"edu_01", &"clear_door", false],
			]
		)
	)


func test_unknown_objective_is_ignored() -> void:
	_stage.set_objective(&"win_the_lottery", true)
	assert_bool(_stage.is_objective_done(&"win_the_lottery")).is_false()
	assert_array(_events).is_empty()


func test_all_objectives_done() -> void:
	_stage.set_objective(&"clear_door", true)
	assert_bool(_stage.objectives_done()).is_false()
	_stage.set_objective(&"exit", true)
	assert_bool(_stage.objectives_done()).is_true()


func test_stage_without_objectives_is_never_done() -> void:
	var fixture: StageRoot = _make_stage(&"fixture_only")
	add_child(fixture)
	assert_bool(fixture.objectives_done()).is_false()


func test_remit_sends_the_room_to_the_bureau_and_announces_it() -> void:
	var total: int = _stage.ledger.total_ms()
	var amount: int = _stage.remit()
	assert_int(amount).is_equal(22 * YEAR + 2 * HOUR)
	assert_int(_cabinet.age_ms).is_equal(0)
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	(
		assert_array(_events)
		. is_equal(
			[
				["remit_started", &"edu_01"],
				["remitted", &"edu_01", amount],
				["stage_completed", &"edu_01"],
			]
		)
	)


func _make_stage(stage_id: StringName) -> StageRoot:
	var stage: StageRoot = auto_free(StageRoot.new())
	stage.name = "Stage_%s" % stage_id
	stage.stage_id = stage_id
	return stage


func _on_stage_reset(stage_id: StringName) -> void:
	_events.append(["stage_reset", stage_id])


func _on_objective_changed(stage_id: StringName, objective_id: StringName, done: bool) -> void:
	_events.append(["objective_changed", stage_id, objective_id, done])


func _on_remit_started(stage_id: StringName) -> void:
	_events.append(["remit_started", stage_id])


func _on_remitted(stage_id: StringName, amount_ms: int) -> void:
	_events.append(["remitted", stage_id, amount_ms])


func _on_stage_completed(stage_id: StringName) -> void:
	_events.append(["stage_completed", stage_id])
