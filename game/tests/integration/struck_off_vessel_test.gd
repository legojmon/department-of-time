extends GdUnitTestSuite
## Integration test of destruction (docs/DECISIONS.md P30) through the components: a held
## transfer that turns the birthday cake to dust stops exactly there and says why, the
## cake's TimeVessel announces that it was struck off, remittance leaves it as ash, and R
## returns it to its baseline and announces that too.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FRAME: float = 1.0 / 60.0
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _stage: StageRoot
var _cabinet: TimeVessel
var _cake: TimeVessel
var _struck: Array[bool] = []
var _events: Array = []


## A prop that records whether it was asked to show itself struck off.
class AshProp:
	extends TemporalProp

	var struck: Array[bool] = []

	func _apply_struck_off(is_struck: bool) -> void:
		struck.append(is_struck)


func before_test() -> void:
	_struck.clear()
	_events.clear()
	_stage = auto_free(PropFactory.stage())
	_cabinet = _add_prop("Cabinet", &"fallen_cabinet")
	_cake = _add_prop("Cake", &"birthday_cake")
	add_child(_stage)
	_cake.struck_off_changed.connect(func(struck: bool) -> void: _struck.append(struck))
	Events.transfer_stopped.connect(_on_transfer_stopped)
	Events.notice.connect(_on_notice)


func after_test() -> void:
	Events.transfer_stopped.disconnect(_on_transfer_stopped)
	Events.notice.disconnect(_on_notice)


func test_a_transfer_that_turns_the_cake_to_dust_stops_there() -> void:
	var total: int = _stage.ledger.total_ms()
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	var frames: int = 0
	while driver.is_running() and frames < 3000:
		driver.step(FRAME)
		frames += 1
	assert_int(driver.session.stop).is_equal(TransferSession.Stop.STRUCK_OFF)
	assert_int(driver.session.moved_ms).is_equal(12 * DAY - 2 * HOUR)
	assert_int(_cake.state.age_ms).is_equal(12 * DAY)
	assert_str(_cake.state.phase()).is_equal("dust")
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_bool(_cake.is_struck_off()).is_true()
	assert_array(_struck).is_equal([true])
	(
		assert_array(_events)
		. is_equal(
			[
				["stopped", 12 * DAY - 2 * HOUR, TransferSession.Stop.STRUCK_OFF],
				["notice", TransferDriver.STRUCK_OFF_NOTICE_KEY],
			]
		)
	)


func test_only_a_destroying_transfer_announces_a_strike_off() -> void:
	var clock: TimeVessel = _add_prop("Clock", &"wall_clock")
	# Let go part way: released, nothing destroyed.
	var released: TransferDriver = TransferDriver.new(_cabinet, _cake)
	for _tick: int in 30:
		released.step(FRAME)
	released.release()
	# Fill the clock's dial: full, not destroyed.
	_run_out(TransferDriver.new(_cabinet, clock))
	# Empty the clock: nothing left to give.
	_run_out(TransferDriver.new(clock, _cabinet))
	var reasons: Array = []
	for entry: Array in _events:
		assert_str(entry[0]).override_failure_message(str(entry)).is_equal("stopped")
		reasons.append(entry[2])
	(
		assert_array(reasons)
		. is_equal(
			[
				TransferSession.Stop.RELEASED,
				TransferSession.Stop.FUTURE_FULL,
				TransferSession.Stop.PAST_EMPTY,
			]
		)
	)
	assert_bool(clock.is_struck_off()).is_false()
	assert_array(_struck).is_empty()


func test_a_struck_off_cake_cannot_be_selected_or_coupled() -> void:
	_strike_off_cake()
	var reason: ExchangeCheck.Reason = ExchangeCheck.evaluate_selection(_cake.state)
	assert_int(reason).is_equal(ExchangeCheck.Reason.STRUCK_OFF)
	for driver: TransferDriver in [
		TransferDriver.new(_cabinet, _cake), TransferDriver.new(_cake, _cabinet)
	]:
		assert_bool(driver.is_running()).is_false()
		assert_int(driver.session.stop).is_equal(TransferSession.Stop.STRUCK_OFF)
		assert_int(driver.step(FRAME)).is_equal(0)


func test_remittance_leaves_the_dust_as_ash() -> void:
	_strike_off_cake()
	var total: int = _stage.ledger.total_ms()
	var amount: int = _stage.remit()
	assert_int(amount).is_equal(22 * YEAR - 12 * DAY + 2 * HOUR)
	assert_int(_cake.state.age_ms).is_equal(12 * DAY)
	assert_int(_stage.ledger.total_ms()).is_equal(total)


func test_reset_returns_the_cake_and_announces_it() -> void:
	_strike_off_cake()
	_stage.reset_room()
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	assert_bool(_cake.is_struck_off()).is_false()
	assert_array(_struck).is_equal([true, false])
	assert_int(ExchangeCheck.evaluate(_cabinet.state, _cake.state)).is_equal(
		ExchangeCheck.Reason.OK
	)


func test_a_prop_that_starts_as_dust_is_struck_off_from_the_start() -> void:
	var ash: TimeVessel = _add_prop("Ash", &"birthday_cake", "12d")
	assert_bool(ash.is_struck_off()).is_true()
	assert_int(_stage.remit()).is_equal(22 * YEAR + 2 * HOUR)
	assert_int(ash.state.age_ms).is_equal(12 * DAY)


func test_a_prop_shows_its_entry_state_then_every_change() -> void:
	var prop: AshProp = PropFactory.prop("Bread", &"birthday_cake", "", AshProp) as AshProp
	_stage.add_child(prop)
	assert_array(prop.struck).is_equal([false])
	_stage.ledger.transfer(_cabinet.state.id, prop.vessel.state.id, 20 * DAY)
	_stage.reset_room()
	assert_array(prop.struck).is_equal([false, true, false])


func test_a_prop_that_enters_as_dust_shows_it() -> void:
	var prop: AshProp = PropFactory.prop("Ash", &"birthday_cake", "12d", AshProp) as AshProp
	_stage.add_child(prop)
	assert_array(prop.struck).is_equal([true])


func test_a_vessel_without_an_archetype_is_never_struck_off() -> void:
	var ghost: TimeVessel = _add_prop("Ghost", &"no_such_archetype")
	assert_bool(ghost.is_struck_off()).is_false()


func _strike_off_cake() -> void:
	assert_int(_stage.ledger.transfer(_cabinet.state.id, _cake.state.id, 20 * DAY)).is_equal(
		12 * DAY - 2 * HOUR
	)


## Holds [param driver] at 60 Hz until it stops by itself (at most 3000 ticks).
func _run_out(driver: TransferDriver) -> void:
	var frames: int = 0
	while driver.is_running() and frames < 3000:
		driver.step(FRAME)
		frames += 1
	assert_bool(driver.is_running()).is_false()


func _add_prop(prop_name: String, archetype_id: StringName, initial_age: String = "") -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype_id, initial_age)
	_stage.add_child(prop)
	return PropFactory.vessel_of(prop)


func _on_transfer_stopped(moved_ms: int, reason: int) -> void:
	_events.append(["stopped", moved_ms, reason])


func _on_notice(text_key: String, _seconds: float) -> void:
	_events.append(["notice", text_key])
