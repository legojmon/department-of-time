extends GdUnitTestSuite
## Tests for objects struck off the register (DECISIONS P30): the T-01 refuses them with
## their own notice, lets them go when they are struck while coupled, and ends a transfer
## quietly when that happens under a held key. The tests use a state that says it is
## struck off, so they hold with and without the destruction rules in ExchangeCheck.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FRAME: float = 1.0 / 60.0

var _stage: StageRoot
var _tool: T01Tool
var _cabinet: TimeVessel
var _cake: TimeVessel
var _clock: TimeVessel
var _feedback: Array = []
var _notices: PackedStringArray = []
var _events: Array = []


## A vessel state that is struck off whatever its age.
class StruckState:
	extends VesselState

	func is_struck_off() -> bool:
		return true


func before_test() -> void:
	_feedback.clear()
	_notices.clear()
	_events.clear()
	_stage = auto_free(PropFactory.stage(&"edu_01"))
	_cabinet = _add_prop("Cabinet", &"fallen_cabinet")
	_cake = _add_prop("Cake", &"birthday_cake")
	_clock = _add_prop("Clock", &"wall_clock")
	add_child(_stage)
	_tool = T01Tool.new()
	_tool.name = "T01Tool"
	_stage.add_child(_tool)
	# Driven by hand: the tool must not poll the transfer action on its own.
	_tool.set_physics_process(false)
	_tool.feedback.latch.connect(
		func(side: int, strength: float) -> void: _feedback.append(["latch", side, strength])
	)
	_tool.feedback.unlatch.connect(func(side: int) -> void: _feedback.append(["unlatch", side]))
	_tool.feedback.refused.connect(
		func(strength: float) -> void: _feedback.append(["refused", strength])
	)
	_tool.feedback.transfer_started.connect(
		func(strength: float) -> void: _feedback.append(["started", strength])
	)
	_tool.feedback.transfer_pulse.connect(
		func(strength: float) -> void: _feedback.append(["pulse", strength])
	)
	_tool.feedback.transfer_stopped.connect(
		func(reason: int, strength: float) -> void: _feedback.append(["stopped", reason, strength])
	)
	Events.notice.connect(_on_notice)
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(_on_progress)
	Events.transfer_stopped.connect(_on_stopped)


func after_test() -> void:
	Events.notice.disconnect(_on_notice)
	Events.transfer_started.disconnect(_on_started)
	Events.transfer_progress.disconnect(_on_progress)
	Events.transfer_stopped.disconnect(_on_stopped)


func test_the_struck_off_reason_has_its_own_notice() -> void:
	assert_str(T01Tool.notice_key(T01Tool.REASON_STRUCK_OFF)).is_equal(
		T01Tool.STRUCK_OFF_FALLBACK_KEY
	)
	assert_str(T01Tool.STRUCK_OFF_FALLBACK_KEY).is_equal("exchange.reason.struck_off")
	assert_str(T01Tool.notice_key(ExchangeCheck.Reason.OK)).is_empty()
	assert_str(T01Tool.notice_key(999)).is_empty()


func test_the_struck_off_numbers_match_the_rules_when_they_have_them() -> void:
	# Enums are dictionaries at run time, so this also compiles against rules without P30.
	var reasons: Dictionary = ExchangeCheck.Reason
	if reasons.has("STRUCK_OFF"):
		assert_int(reasons["STRUCK_OFF"]).is_equal(T01Tool.REASON_STRUCK_OFF)
	var stops: Dictionary = TransferSession.Stop
	if stops.has("STRUCK_OFF"):
		assert_int(stops["STRUCK_OFF"]).is_equal(T01Tool.STOP_STRUCK_OFF)
	# Whatever the rules, the numbers do not collide with a reason this build knows.
	for key: String in reasons:
		if key != "STRUCK_OFF":
			assert_int(reasons[key]).is_not_equal(T01Tool.REASON_STRUCK_OFF)
	for key: String in stops:
		if key != "STRUCK_OFF":
			assert_int(stops[key]).is_not_equal(T01Tool.STOP_STRUCK_OFF)


func test_is_struck_off_reads_the_state() -> void:
	assert_bool(T01Tool.is_struck_off(null)).is_false()
	assert_bool(T01Tool.is_struck_off(_cabinet.state)).is_false()
	_strike(_cabinet)
	assert_bool(T01Tool.is_struck_off(_cabinet.state)).is_true()


func test_struck_off_objects_are_refused_with_their_own_notice() -> void:
	_strike(_cake)
	assert_int(T01Tool.selection_reason(_cake)).is_equal(T01Tool.REASON_STRUCK_OFF)
	_tool.select_future(_cake)
	assert_object(_tool.future_target).is_null()
	assert_array(Array(_notices)).is_equal(["exchange.reason.struck_off"])
	assert_array(_feedback).is_equal([["refused", 1.0]])


func test_not_registered_is_reported_before_struck_off_and_locked_after() -> void:
	_strike(_cake)
	_cake.state.locked = true
	assert_int(T01Tool.selection_reason(_cake)).is_equal(T01Tool.REASON_STRUCK_OFF)
	_cake.state.registered = false
	assert_int(T01Tool.selection_reason(_cake)).is_equal(ExchangeCheck.Reason.NOT_REGISTERED)
	assert_int(T01Tool.selection_reason(null)).is_equal(ExchangeCheck.Reason.MISSING)
	assert_int(T01Tool.selection_reason(_cabinet)).is_equal(ExchangeCheck.Reason.OK)


func test_a_target_struck_off_while_coupled_is_let_go() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_feedback.clear()
	_strike(_cake)
	_tool.update_transfer(FRAME, false)
	assert_object(_tool.future_target).is_null()
	assert_object(_tool.past_target).is_same(_cabinet)
	assert_array(_feedback).is_equal([["unlatch", T01Tool.SIDE_FUTURE]])


func test_a_target_struck_off_under_a_held_key_ends_the_transfer_quietly() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	for _frame: int in 3:
		_tool.update_transfer(FRAME, true)
	assert_bool(_tool.is_transferring()).is_true()
	_strike(_cake)
	for _frame: int in 5:
		_tool.update_transfer(FRAME, true)
	assert_bool(_tool.is_transferring()).is_false()
	assert_object(_tool.future_target).is_null()
	# The key is still down: the tool neither restarts nor complains about a missing target.
	assert_array(Array(_notices)).is_empty()
	assert_int(_count("started")).is_equal(1)
	assert_int(_count("stopped")).is_equal(1)
	# A new press says what is missing.
	_tool.update_transfer(FRAME, false)
	_tool.update_transfer(FRAME, true)
	assert_array(Array(_notices)).is_equal(["t01.notice.missing"])


func test_a_struck_off_stop_is_left_to_the_driver_to_announce() -> void:
	# The tool shows a notice for every bound but this one (the driver announces it).
	assert_int(T01Tool.STOP_STRUCK_OFF).is_not_equal(TransferSession.Stop.RELEASED)
	assert_int(T01Tool.STOP_STRUCK_OFF).is_not_equal(TransferSession.Stop.PAST_EMPTY)
	assert_int(T01Tool.STOP_STRUCK_OFF).is_not_equal(TransferSession.Stop.FUTURE_FULL)


func test_the_struck_off_notice_is_translated_where_the_rules_table_exists() -> void:
	if not FileAccess.file_exists("res://loc/rules.csv"):
		return
	var file: FileAccess = FileAccess.open("res://loc/rules.csv", FileAccess.READ)
	var found: bool = false
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() >= 3 and row[0] == T01Tool.notice_key(T01Tool.REASON_STRUCK_OFF):
			found = not row[1].is_empty() and not row[2].is_empty()
	assert_bool(found).is_true()


## Replaces the state of [param vessel] with one that is struck off.
static func _strike(vessel: TimeVessel) -> void:
	var old: VesselState = vessel.state
	var struck: StruckState = StruckState.new(old.id, old.kind, old.lifeline, old.age_ms)
	vessel.state = struck


func _add_prop(prop_name: String, archetype: StringName) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype)
	_stage.add_child(prop)
	return PropFactory.vessel_of(prop)


## How many feedback entries of [param kind] were recorded.
func _count(kind: String) -> int:
	var total: int = 0
	for entry: Array in _feedback:
		if entry[0] == kind:
			total += 1
	return total


func _on_notice(text_key: String, _seconds: float) -> void:
	_notices.append(text_key)


func _on_started(past: TimeVessel, future: TimeVessel) -> void:
	_events.append(["started", past, future])


func _on_progress(moved_ms: int) -> void:
	_events.append(["progress", moved_ms])


func _on_stopped(moved_ms: int, reason: int) -> void:
	_events.append(["stopped", moved_ms, reason])
