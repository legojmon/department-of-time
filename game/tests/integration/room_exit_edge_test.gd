extends GdUnitTestSuite
## Edge cases of the room exit (docs/DECISIONS.md P28, ADR 0010): a carry-out during a held
## T-01 transfer settles what moved until the departure is confirmed (a deferred call),
## carrying out the receiving object stops the transfer, books closed with dust in the room
## keep the dust (P30), and a carry-out just before the room is unloaded still closes its
## books when the room comes back. The world total over both rooms never changes.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FRAME: float = 1.0 / 60.0
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _office: StageRoot
var _corridor: StageRoot
var _cabinet: TimeVessel
var _cake: TimeVessel
var _clock: TimeVessel
var _notices: Array[String] = []
var _stops: Array = []
var _world_total: int = 0


func before_test() -> void:
	_notices.clear()
	_stops.clear()
	_office = auto_free(PropFactory.stage())
	_office.name = "Office"
	_cabinet = _add_prop(_office, "Cabinet", &"fallen_cabinet")
	_cake = _add_prop(_office, "Cake", &"birthday_cake")
	_clock = _add_prop(_office, "Clock", &"wall_clock")
	_corridor = auto_free(PropFactory.stage())
	_corridor.name = "Corridor"
	_add_prop(_corridor, "Crate", &"fallen_cabinet", "30y")
	add_child(_office)
	add_child(_corridor)
	Events.notice.connect(_on_notice)
	Events.transfer_stopped.connect(_on_transfer_stopped)
	_world_total = _world()


func after_test() -> void:
	Events.notice.disconnect(_on_notice)
	Events.transfer_stopped.disconnect(_on_transfer_stopped)


func test_a_carry_out_during_a_held_transfer_settles_what_moved_until_confirmed() -> void:
	_office.ledger.transfer(_clock.state.id, _cabinet.state.id, HOUR)
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	_hold(driver, 30)
	_clock.get_parent().reparent(_corridor)
	# The transfer goes on before the departure is confirmed; the books close with it.
	_hold(driver, 2)
	var cake_at_frame_end: int = _cake.state.age_ms
	await await_idle_frame()
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	assert_bool(driver.is_running()).is_true()
	_hold(driver, 30)
	driver.release()
	assert_int(_cake.state.age_ms).is_greater(cake_at_frame_end)
	_check_world()
	_office.reset_room()
	assert_int(_cake.state.age_ms).is_equal(cake_at_frame_end)
	var moved_by_frame_end: int = cake_at_frame_end - 2 * HOUR
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR + HOUR - moved_by_frame_end)
	_check_world()


func test_carrying_out_the_future_of_a_held_transfer_stops_it() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	_hold(driver, 30)
	var moved: int = driver.session.moved_ms
	assert_int(moved).is_greater(0)
	_cake.get_parent().reparent(_corridor)
	assert_int(driver.step(FRAME)).is_equal(0)
	assert_bool(driver.is_running()).is_false()
	assert_array(_stops).is_equal([[moved, TransferSession.Stop.INVALID]])
	await await_idle_frame()
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	_office.reset_room()
	_corridor.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - moved)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + moved)
	_check_world()


func test_books_closed_with_dust_in_the_room_keep_it_struck_off() -> void:
	var struck: Array[bool] = []
	_cake.struck_off_changed.connect(func(value: bool) -> void: struck.append(value))
	var ledger: TimeLedger = _office.ledger
	assert_int(ledger.transfer(_cabinet.state.id, _cake.state.id, 20 * DAY)).is_equal(
		12 * DAY - 2 * HOUR
	)
	assert_bool(_cake.is_struck_off()).is_true()
	ledger.transfer(_clock.state.id, _cabinet.state.id, HOUR)
	_clock.get_parent().reparent(_corridor)
	await await_idle_frame()
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	# R returns to the record the carry-out closed (P28), and that record has the cake as
	# dust: the strike-off was settled with the books (P30 lets R undo it only until then).
	_office.reset_room()
	assert_bool(_cake.is_struck_off()).is_true()
	assert_int(_cake.state.age_ms).is_equal(12 * DAY)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 12 * DAY + 2 * HOUR + HOUR)
	assert_array(struck).is_equal([true])
	_check_world()


func test_a_carry_out_just_before_the_room_unloads_still_closes_its_books() -> void:
	_office.ledger.transfer(_cabinet.state.id, _cake.state.id, 2 * DAY)
	var prop: Node = _cake.get_parent()
	prop.reparent(_corridor)
	# The room is unloaded (kept, not freed) in the same frame, before the departure of the
	# cake is confirmed.
	remove_child(_office)
	await await_idle_frame()
	var crate: TimeVessel = PropFactory.vessel_of(_corridor.get_node(^"Crate"))
	_corridor.ledger.transfer(crate.state.id, _cake.state.id, DAY)
	add_child(_office)
	assert_array(_notices).is_equal([StageRoot.CARRY_OUT_NOTICE_KEY])
	prop.reparent(_office)
	await await_idle_frame()
	_office.reset_room()
	_corridor.reset_room()
	# The cake came back with the day it took in the corridor; the cabinet stays settled.
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR + 3 * DAY)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - 2 * DAY)
	_check_world()


func test_unloading_and_reloading_the_room_closes_nothing() -> void:
	_office.ledger.transfer(_cabinet.state.id, _cake.state.id, 2 * DAY)
	remove_child(_office)
	await await_idle_frame()
	add_child(_office)
	await await_idle_frame()
	assert_array(_notices).is_empty()
	_office.reset_room()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	_check_world()


## Steps [param driver] [param ticks] times at 60 Hz, all within the current frame.
func _hold(driver: TransferDriver, ticks: int) -> void:
	for _tick: int in ticks:
		driver.step(FRAME)


## Everything in both rooms (ages and remitted time); no prop is ever between rooms here.
func _world() -> int:
	return _office.ledger.total_ms() + _corridor.ledger.total_ms()


func _check_world() -> void:
	assert_int(_world()).is_equal(_world_total)
	for stage: StageRoot in [_office, _corridor]:
		assert_int(stage.baseline_ms()).is_equal(stage.ledger.total_ms())


func _add_prop(
	parent: Node, prop_name: String, archetype_id: StringName, initial_age: String = ""
) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype_id, initial_age)
	parent.add_child(prop)
	return PropFactory.vessel_of(prop)


func _on_notice(text_key: String, _seconds: float) -> void:
	_notices.append(text_key)


func _on_transfer_stopped(moved_ms: int, reason: int) -> void:
	_stops.append([moved_ms, reason])
