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
