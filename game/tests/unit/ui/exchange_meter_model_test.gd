extends GdUnitTestSuite
## Unit tests for ExchangeMeterModel: what the meter shows for each coupling and transfer
## state (docs/design/20-ui-typography.md §3).

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _model: ExchangeMeterModel
var _cabinet: VesselReading
var _cake: VesselReading


func before_test() -> void:
	_model = ExchangeMeterModel.new()
	var cabinet: VesselState = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	var cake: VesselState = Fixtures.vessel(
		&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE
	)
	_cabinet = VesselReading.from_state(cabinet, "cabinet")
	_cake = VesselReading.from_state(cake, "cake")


func test_hidden_without_a_coupling() -> void:
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.HIDDEN)
	assert_int(_model.max_transfer_ms()).is_equal(0)
	assert_int(_model.shown_amount_ms(0.0)).is_equal(0)


func test_incomplete_with_one_side() -> void:
	_model.set_coupling(_cabinet, null)
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.INCOMPLETE)
	_model.set_coupling(null, _cake)
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.INCOMPLETE)


func test_ready_pair_previews_the_largest_transfer() -> void:
	_model.set_coupling(_cabinet, _cake)
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.READY)
	var most: int = _model.max_transfer_ms()
	assert_int(most).is_equal(ExchangeCheck.max_transfer_ms(_cabinet.state, _cake.state))
	assert_int(most).is_greater(0)
	assert_int(_model.past_preview_ms()).is_equal(_cabinet.age_ms() - most)
	assert_int(_model.future_preview_ms()).is_equal(_cake.age_ms() + most)
	assert_int(_model.shown_amount_ms(0.0)).is_equal(0)


func test_blocked_pair() -> void:
	_model.set_coupling(_cabinet, _cabinet)
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.BLOCKED)
	assert_int(_model.check()).is_equal(ExchangeCheck.Reason.SAME_OBJECT)


func test_transfer_then_stop_holds_the_result() -> void:
	_model.set_coupling(_cabinet, _cake)
	_model.begin_transfer()
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.TRANSFERRING)
	assert_int(_model.past_origin_ms).is_equal(_cabinet.age_ms())
	assert_int(_model.future_origin_ms).is_equal(_cake.age_ms())
	_model.progress(DAY)
	assert_int(_model.shown_amount_ms(0.0)).is_equal(DAY)
	_model.stop(2 * DAY, TransferSession.Stop.RELEASED, 10.0)
	assert_bool(_model.is_transferring()).is_false()
	assert_int(_model.status(10.5)).is_equal(ExchangeMeterModel.Status.STOPPED)
	assert_int(_model.shown_amount_ms(10.5)).is_equal(2 * DAY)
	assert_int(_model.stop_reason).is_equal(TransferSession.Stop.RELEASED)
	var after_hold: float = 10.0 + ExchangeMeterModel.STOP_HOLD_S + 0.01
	assert_int(_model.status(after_hold)).is_equal(ExchangeMeterModel.Status.READY)
	assert_int(_model.shown_amount_ms(after_hold)).is_equal(0)


func test_new_coupling_ends_a_shown_result() -> void:
	_model.set_coupling(_cabinet, _cake)
	_model.begin_transfer()
	_model.stop(DAY, TransferSession.Stop.RELEASED, 1.0)
	_model.set_coupling(_cake, _cabinet)
	assert_int(_model.status(1.1)).is_not_equal(ExchangeMeterModel.Status.STOPPED)
	assert_int(_model.moved_ms).is_equal(0)
	assert_int(_model.past_origin_ms).is_equal(-1)


func test_freed_vessel_node_hides_its_side() -> void:
	var node: Node = Node.new()
	var reading: VesselReading = VesselReading.from_state(_cake.state, "cake")
	reading.node = node
	_model.set_coupling(null, reading)
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.INCOMPLETE)
	node.free()
	assert_int(_model.status(0.0)).is_equal(ExchangeMeterModel.Status.HIDDEN)


func test_coupled_pair_shares_one_window_sized_to_what_it_can_move() -> void:
	_model.set_coupling(_cabinet, _cake)
	var most: int = _model.max_transfer_ms()
	assert_int(_model.window_span_ms).is_greater(most)
	assert_int(_model.window_span_ms).is_less(most * 2)
	# Both ends of the largest transfer fit on each line.
	assert_int(_model.past_window_start_ms).is_less(_model.past_preview_ms())
	assert_int(_cabinet.age_ms()).is_less(_model.past_window_start_ms + _model.window_span_ms)
	assert_int(_model.future_window_start_ms).is_less(_cake.age_ms())
	assert_int(_model.future_preview_ms()).is_less(
		_model.future_window_start_ms + _model.window_span_ms
	)
	assert_bool(_model.windows_hold()).is_true()


func test_levels_move_the_same_distance_in_opposite_directions() -> void:
	_model.set_coupling(_cabinet, _cake)
	var past_before: float = _model.level(UiStyle.Role.PAST)
	var future_before: float = _model.level(UiStyle.Role.FUTURE)
	assert_float(past_before).is_greater(future_before)
	_model.begin_transfer()
	_cabinet.state.age_ms -= 2 * DAY
	_cake.state.age_ms += 2 * DAY
	_model.progress(2 * DAY)
	var past_moved: float = past_before - _model.level(UiStyle.Role.PAST)
	var future_moved: float = _model.level(UiStyle.Role.FUTURE) - future_before
	assert_float(past_moved).is_greater(0.0)
	assert_float(past_moved).is_equal_approx(future_moved, 0.000001)
	assert_bool(_model.windows_hold()).is_true()


func test_window_stays_put_through_a_transfer_and_refits_for_a_new_pair() -> void:
	_model.set_coupling(_cabinet, _cake)
	var span: int = _model.window_span_ms
	var past_start: int = _model.past_window_start_ms
	_model.begin_transfer()
	_cabinet.state.age_ms -= DAY
	_cake.state.age_ms += DAY
	_model.stop(DAY, TransferSession.Stop.RELEASED, 1.0)
	_model.set_coupling(_cabinet, _cake)
	assert_int(_model.window_span_ms).is_equal(span)
	assert_int(_model.past_window_start_ms).is_equal(past_start)
	_model.set_coupling(_cake, _cabinet)
	assert_int(_model.window_span_ms).is_not_equal(span)


func test_window_no_longer_holds_after_an_age_leaves_it() -> void:
	_model.set_coupling(_cabinet, _cake)
	_cabinet.state.age_ms = 2 * YEAR
	assert_bool(_model.windows_hold()).is_false()
	_model.refit_windows()
	assert_bool(_model.windows_hold()).is_true()


func test_lone_side_shows_its_whole_line() -> void:
	_model.set_coupling(null, _cake)
	assert_int(_model.window_span_ms).is_equal(12 * DAY)
	assert_int(_model.future_window_start_ms).is_equal(0)
	assert_float(_model.level(UiStyle.Role.FUTURE)).is_equal_approx(
		float(2 * HOUR) / float(12 * DAY), 0.000001
	)
	assert_float(_model.level(UiStyle.Role.PAST)).is_equal(0.0)


func test_blocked_pair_shows_the_stretch_around_each_age() -> void:
	var empty: VesselState = Fixtures.vessel(&"new", 40 * YEAR, 0)
	_model.set_coupling(VesselReading.from_state(empty, "new"), _cake)
	assert_int(_model.max_transfer_ms()).is_equal(0)
	assert_int(_model.window_span_ms).is_equal(12 * DAY)
	assert_int(_model.past_window_start_ms).is_equal(0)
	assert_bool(_model.windows_hold()).is_true()


func test_no_window_without_a_coupling() -> void:
	_model.set_coupling(_cabinet, _cake)
	_model.set_coupling(null, null)
	assert_int(_model.window_span_ms).is_equal(0)
	assert_float(_model.level(UiStyle.Role.PAST)).is_equal(0.0)
	assert_bool(_model.windows_hold()).is_true()


func test_centred_start_keeps_the_window_inside_the_line() -> void:
	assert_int(ExchangeMeterModel.centred_start(50, 100, 20)).is_equal(40)
	assert_int(ExchangeMeterModel.centred_start(5, 100, 20)).is_equal(0)
	assert_int(ExchangeMeterModel.centred_start(98, 100, 20)).is_equal(80)
	assert_int(ExchangeMeterModel.centred_start(5, 10, 20)).is_equal(0)
