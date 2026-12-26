extends GdUnitTestSuite
## Unit tests for the wearer's line of the exchange meter (P33, "직원 부담",
## docs/design/20-ui-typography.md §3): with one target chosen the wearer takes the empty
## side, on a whole line of ninety years whose printed stretch is not lit, with the age in
## years and an end stop that warns near ninety.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HUD_SCENE: String = "res://ui/hud/hud.tscn"
const HINT_FILE: String = "user://test_ui_wearer_hints.cfg"
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const PRINT_AGE: int = 31 * YEAR

var _cabinet: VesselReading
var _cake: VesselReading
var _wearer: VesselReading


func before_test() -> void:
	_cabinet = VesselReading.from_state(
		Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR), "cabinet"
	)
	_cake = VesselReading.from_state(
		Fixtures.vessel(&"cake", 12 * DAY, 2 * DAY, ObjectClass.Kind.CONSUMABLE), "cake"
	)
	_wearer = _wearer_reading(51 * YEAR)


func after_test() -> void:
	if FileAccess.file_exists(HINT_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HINT_FILE))


func test_reading_knows_a_person_and_the_printed_age() -> void:
	assert_bool(_wearer.is_person()).is_true()
	assert_bool(_cabinet.is_person()).is_false()
	assert_int(_wearer.floor_ms()).is_equal(PRINT_AGE)
	assert_int(_wearer.age_years()).is_equal(51)
	assert_int(_wearer_reading(51 * YEAR + 364 * DAY).age_years()).is_equal(51)
	assert_bool(_wearer.is_struck_off()).is_false()
	assert_str(UiFormat.years_old(51)).contains("51")


func test_wearer_takes_the_side_nobody_chose() -> void:
	var model: ExchangeMeterModel = ExchangeMeterModel.new()
	model.set_wearer(_wearer)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.HIDDEN)
	assert_int(model.burden_role()).is_equal(UiStyle.Role.NEUTRAL)
	# Rewinding the cabinet: the wearer receives its years.
	model.set_coupling(_cabinet, null)
	assert_int(model.burden_role()).is_equal(UiStyle.Role.FUTURE)
	assert_object(model.past_side()).is_same(_cabinet)
	assert_object(model.future_side()).is_same(_wearer)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.READY)
	assert_int(model.max_transfer_ms()).is_equal(22 * YEAR)
	assert_int(model.future_preview_ms()).is_equal(73 * YEAR)
	# Ageing the cake: the wearer pays, down to the printed age and no further.
	model.set_coupling(null, _cake)
	assert_int(model.burden_role()).is_equal(UiStyle.Role.PAST)
	assert_object(model.past_side()).is_same(_wearer)
	assert_int(model.max_transfer_ms()).is_equal(10 * DAY)
	# Two chosen targets leave the wearer out.
	model.set_coupling(_cabinet, _cake)
	assert_int(model.burden_role()).is_equal(UiStyle.Role.NEUTRAL)
	assert_object(model.future_side()).is_same(_cake)


func test_without_a_wearer_one_side_still_waits() -> void:
	var model: ExchangeMeterModel = ExchangeMeterModel.new()
	model.set_coupling(_cabinet, null)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.INCOMPLETE)
	assert_object(model.future_side()).is_null()
	model.set_wearer(_wearer)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.READY)
	model.set_wearer(null)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.INCOMPLETE)


func test_burden_levels_are_shares_of_each_whole_line() -> void:
	var model: ExchangeMeterModel = ExchangeMeterModel.new()
	model.set_wearer(_wearer)
	model.set_coupling(_cabinet, null)
	assert_float(model.level(UiStyle.Role.PAST)).is_equal_approx(22.0 / 40.0, 0.0001)
	assert_float(model.level(UiStyle.Role.FUTURE)).is_equal_approx(51.0 / 90.0, 0.0001)
	assert_bool(model.windows_hold()).is_true()
	model.begin_transfer()
	assert_int(model.past_origin_ms).is_equal(22 * YEAR)
	assert_int(model.future_origin_ms).is_equal(51 * YEAR)


func test_wearer_at_the_printed_age_cannot_pay() -> void:
	var model: ExchangeMeterModel = ExchangeMeterModel.new()
	model.set_wearer(_wearer_reading(PRINT_AGE))
	model.set_coupling(null, _cake)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.BLOCKED)
	assert_int(model.check()).is_equal(ExchangeCheck.Reason.PAST_EMPTY)
	var meter: ExchangeMeter = auto_free(ExchangeMeter.new())
	add_child(meter)
	meter.set_wearer(_wearer_reading(PRINT_AGE))
	meter.set_coupling(null, _cake)
	assert_str(meter.middle_text()).is_equal(tr(UiFormat.CHECK_WEARER_PRINTED_KEY))


func test_meter_draws_the_wearer_on_a_whole_line() -> void:
	var meter: ExchangeMeter = auto_free(ExchangeMeter.new())
	add_child(meter)
	meter.set_wearer(_wearer)
	meter.set_coupling(_cabinet, null)
	var line: LifelineBar = meter.side_bar(UiStyle.Role.FUTURE)
	line.size = Vector2(740.0, 56.0)
	assert_object(line.lifeline).is_same(_wearer.lifeline())
	assert_bool(line.has_window()).is_false()
	assert_bool(meter.side_bar(UiStyle.Role.PAST).has_window()).is_false()
	assert_int(line.floor_ms).is_equal(PRINT_AGE)
	assert_bool(line.show_scale).is_true()
	assert_str(meter.middle_text()).contains(tr("hud.meter.burden"))
	# Only the lived years are lit: 20 of 90, not 51 of 90.
	var bars: int = BarcodePattern.bar_count(line.barcode_bars())
	var lit: float = float(line.lit_bars()) / float(bars)
	assert_float(lit).is_between(0.15, 0.3)
	# With a second target the wearer leaves and the line is an ordinary one again.
	meter.set_coupling(_cabinet, _cake)
	assert_object(line.lifeline).is_same(_cake.lifeline())
	assert_int(line.floor_ms).is_equal(-1)
	assert_bool(line.show_scale).is_false()
	assert_bool(line.has_window()).is_true()


func test_end_stop_warns_in_the_last_ten_years() -> void:
	var bar: LifelineBar = auto_free(LifelineBar.new())
	add_child(bar)
	var line: Lifeline = Fixtures.lifeline(90 * YEAR)
	bar.show_state(line, 79 * YEAR)
	bar.snap()
	assert_bool(bar.is_near_end()).is_false()
	bar.warn_near_end = true
	assert_bool(bar.is_near_end()).is_false()
	bar.show_state(line, 81 * YEAR)
	bar.snap()
	assert_bool(bar.is_near_end()).is_true()


func test_hud_shows_the_wearer_it_is_told_of() -> void:
	var hud: Hud = _hud()
	var cabinet: TimeVessel = _vessel_node(_cabinet.state)
	var wearer: TimeVessel = _vessel_node(_wearer.state)
	hud.set_wearer(wearer)
	Events.coupling_changed.emit(cabinet, null)
	var model: ExchangeMeterModel = hud.meter().model()
	assert_int(model.burden_role()).is_equal(UiStyle.Role.FUTURE)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.READY)
	hud.set_wearer(null)
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.INCOMPLETE)


func test_hud_learns_the_wearer_from_a_transfer() -> void:
	var hud: Hud = _hud()
	var cabinet: TimeVessel = _vessel_node(_cabinet.state)
	var wearer: TimeVessel = _vessel_node(_wearer.state)
	Events.coupling_changed.emit(cabinet, null)
	var model: ExchangeMeterModel = hud.meter().model()
	assert_int(model.status(0.0)).is_equal(ExchangeMeterModel.Status.INCOMPLETE)
	# The tool fills the empty side with the wearer's own port when F goes down.
	Events.transfer_started.emit(cabinet, wearer)
	assert_int(model.burden_role()).is_equal(UiStyle.Role.FUTURE)
	assert_bool(model.is_transferring()).is_true()
	# The cabinet stays the only chosen target: the wearer was not chosen, it pays.
	assert_object(model.future).is_null()
	assert_bool(model.future_side().is_person()).is_true()
	Events.transfer_stopped.emit(YEAR, TransferSession.Stop.RELEASED)
	assert_int(model.burden_role()).is_equal(UiStyle.Role.FUTURE)


func _hud() -> Hud:
	var hud: Hud = (load(HUD_SCENE) as PackedScene).instantiate() as Hud
	hud.hint_ledger_path = HINT_FILE
	add_child(hud)
	auto_free(hud)
	return hud


## A vessel node outside any stage that carries [param state]: enough for the HUD, which
## only reads it.
func _vessel_node(state: VesselState) -> TimeVessel:
	var vessel: StandInVessel = auto_free(StandInVessel.new())
	vessel.state = state
	return vessel


func _wearer_reading(age_ms: int) -> VesselReading:
	var state: VesselState = Fixtures.vessel(&"wearer", 90 * YEAR, age_ms, ObjectClass.Kind.PERSON)
	state.locked = false
	state.rewind_floor_ms = PRINT_AGE
	return VesselReading.from_state(state, "wearer")


## A TimeVessel that is never added to the tree, so it neither looks up an archetype nor
## registers with a ledger.
class StandInVessel:
	extends TimeVessel

	func display_name() -> String:
		return String(state.id)
