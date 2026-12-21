extends GdUnitTestSuite
## Adversarial tests of the time-exchange rules as the components apply them
## (docs/tech/CONTRACTS.md §5, docs/design/30-stage-edu-01.md §4): the room's total must be
## the same after a reset as before it, whatever happened to the props in between (moved
## inside the room, carried in after entry, renamed, remitted, mid-transfer), and a
## TransferDriver must only ever move the time of the two vessels it was given.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FRAME: float = 1.0 / 60.0
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _stage: StageRoot
var _props: Node3D
var _cabinet: TimeVessel
var _cake: TimeVessel


func before_test() -> void:
	_stage = auto_free(PropFactory.stage())
	_props = Node3D.new()
	_props.name = "Props"
	_stage.add_child(_props)
	_cabinet = _add_prop(_props, "Cabinet", &"fallen_cabinet")
	_cake = _add_prop(_props, "Cake", &"birthday_cake")
	add_child(_stage)


func test_reset_after_moving_a_prop_inside_the_room_conserves_time() -> void:
	var total: int = _stage.ledger.total_ms()
	var shelf: Node3D = Node3D.new()
	shelf.name = "Shelf"
	_stage.add_child(shelf)
	assert_int(_transfer(_cabinet, _cake, 2 * DAY)).is_equal(2 * DAY)
	_cake.get_parent().reparent(shelf)
	assert_object(_stage.ledger.get_state(_cake.state.id)).is_same(_cake.state)
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	_stage.reset_room()
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)


func test_reset_returns_a_prop_carried_in_after_entry_to_its_arrival_age() -> void:
	var other: StageRoot = auto_free(PropFactory.stage())
	other.name = "Corridor"
	var clock: TimeVessel = _add_prop(other, "Clock", &"wall_clock")
	add_child(other)
	clock.get_parent().reparent(_props)
	var total: int = _stage.ledger.total_ms()
	assert_int(total).is_equal(22 * YEAR + 2 * HOUR + 6 * HOUR)
	assert_int(_transfer(_cabinet, clock, 5 * HOUR)).is_equal(5 * HOUR)
	assert_int(_transfer(clock, _cake, 11 * HOUR)).is_equal(11 * HOUR)
	_stage.reset_room()
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_int(clock.state.age_ms).is_equal(6 * HOUR)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)


func test_reset_returns_a_prop_spawned_after_entry_to_its_first_age() -> void:
	var clock: TimeVessel = _add_prop(_props, "Clock", &"wall_clock")
	var total: int = _stage.ledger.total_ms()
	assert_int(_transfer(clock, _cake, 6 * HOUR)).is_equal(6 * HOUR)
	_stage.reset_room()
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_int(clock.state.age_ms).is_equal(6 * HOUR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)


func test_a_renamed_prop_and_a_newcomer_on_its_old_path_stay_apart() -> void:
	_cake.get_parent().name = "EatenCake"
	var second: TimeVessel = _add_prop(_props, "Cake", &"birthday_cake", "1d")
	assert_object(second.state).is_not_same(_cake.state)
	assert_object(_stage.ledger.get_state(second.state.id)).is_same(second.state)
	assert_object(_stage.ledger.get_state(_cake.state.id)).is_same(_cake.state)
	var driver: TransferDriver = TransferDriver.new(_cabinet, second)
	assert_bool(driver.is_running()).is_true()
	for _frame: int in 30:
		driver.step(FRAME)
	driver.release()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	assert_int(second.state.age_ms).is_equal(DAY + driver.session.moved_ms)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - driver.session.moved_ms)


func test_reset_in_the_middle_of_a_transfer_conserves() -> void:
	var total: int = _stage.ledger.total_ms()
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	for _frame: int in 90:
		driver.step(FRAME)
	_stage.reset_room()
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	var moved_before_reset: int = driver.session.moved_ms
	for _frame: int in 30:
		driver.step(FRAME)
	driver.release()
	var moved_after_reset: int = driver.session.moved_ms - moved_before_reset
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + moved_after_reset)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - moved_after_reset)


func test_reset_after_remit_brings_the_room_back() -> void:
	var entry: Dictionary = _stage.ledger.snapshot()
	_transfer(_cabinet, _cake, 3 * DAY)
	assert_int(_stage.remit()).is_equal(22 * YEAR + 2 * HOUR)
	_stage.reset_room()
	assert_dict(_stage.ledger.snapshot()).is_equal(entry)


func test_two_drivers_feeding_one_vessel_in_the_same_frame_conserve() -> void:
	var clock: TimeVessel = _add_prop(_props, "Clock", &"wall_clock")
	var total: int = _stage.ledger.total_ms()
	var from_cabinet: TransferDriver = TransferDriver.new(_cabinet, _cake)
	var from_clock: TransferDriver = TransferDriver.new(clock, _cake)
	var frames: int = 0
	var mismatches: int = 0
	while (from_cabinet.is_running() or from_clock.is_running()) and frames < 3000:
		from_cabinet.step(FRAME)
		from_clock.step(FRAME)
		frames += 1
		if _stage.ledger.total_ms() != total:
			mismatches += 1
	assert_int(mismatches).is_equal(0)
	assert_int(_cake.state.age_ms).is_equal(12 * DAY)
	assert_int(clock.state.age_ms).is_equal(6 * HOUR - from_clock.session.moved_ms)
	assert_int(from_cabinet.session.moved_ms + from_clock.session.moved_ms).is_equal(
		12 * DAY - 2 * HOUR
	)


## Adds a prop to [param parent] and returns its vessel.
func _add_prop(
	parent: Node, prop_name: String, archetype_id: StringName, initial_age: String = ""
) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype_id, initial_age)
	parent.add_child(prop)
	return PropFactory.vessel_of(prop)


## Moves up to [param request_ms] from [param past] to [param future] through the stage's
## ledger and returns what moved.
func _transfer(past: TimeVessel, future: TimeVessel, request_ms: int) -> int:
	return _stage.ledger.transfer(past.state.id, future.state.id, request_ms)
