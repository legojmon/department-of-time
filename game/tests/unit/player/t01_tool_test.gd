# gdlint:disable=max-public-methods
extends GdUnitTestSuite
## Tests for the T-01's rules without a player or physics: selection, swap and clear, which
## objects can be coupled, the notices it shows, and starting, holding and stopping a
## transfer by calling update_transfer directly. Stages and props are built in code.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FRAME: float = 1.0 / 60.0
## Moved in the first second at the edu_01 rate (12 h/s): 0.8 s worth after the 0.4 s ramp.
const FIRST_SECOND_MS: int = 34_560_000

var _stage: StageRoot
var _tool: T01Tool
var _cabinet: TimeVessel
var _cake: TimeVessel
var _clock: TimeVessel
var _couplings: Array = []
var _notices: PackedStringArray = []
var _events: Array = []


func before_test() -> void:
	_couplings.clear()
	_notices.clear()
	_events.clear()
	_stage = auto_free(PropFactory.stage(&"edu_01"))
	_cabinet = _add_prop(_stage, "Cabinet", &"fallen_cabinet")
	_cake = _add_prop(_stage, "Cake", &"birthday_cake")
	_clock = _add_prop(_stage, "Clock", &"wall_clock")
	add_child(_stage)
	_tool = T01Tool.new()
	_tool.name = "T01Tool"
	_stage.add_child(_tool)
	# Driven by hand: the tool must not poll the transfer action on its own.
	_tool.set_physics_process(false)
	Events.coupling_changed.connect(_on_coupling)
	Events.notice.connect(_on_notice)
	Events.transfer_started.connect(_on_started)
	Events.transfer_stopped.connect(_on_stopped)


func after_test() -> void:
	Events.coupling_changed.disconnect(_on_coupling)
	Events.notice.disconnect(_on_notice)
	Events.transfer_started.disconnect(_on_started)
	Events.transfer_stopped.disconnect(_on_stopped)


func test_selecting_sets_each_side() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	assert_object(_tool.past_target).is_same(_cabinet)
	assert_object(_tool.future_target).is_same(_cake)
	assert_array(_couplings).is_equal([[_cabinet, null], [_cabinet, _cake]])


func test_selecting_the_same_target_again_clears_it() -> void:
	_tool.select_past(_cabinet)
	_tool.select_past(_cabinet)
	assert_object(_tool.past_target).is_null()
	assert_array(_couplings).is_equal([[_cabinet, null], [null, null]])


func test_selecting_the_other_sides_target_moves_it() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_tool.select_future(_cabinet)
	assert_object(_tool.past_target).is_null()
	assert_object(_tool.future_target).is_same(_cabinet)
	_tool.select_past(_cabinet)
	assert_object(_tool.past_target).is_same(_cabinet)
	assert_object(_tool.future_target).is_null()


func test_swap_exchanges_the_sides() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_tool.swap()
	assert_object(_tool.past_target).is_same(_cake)
	assert_object(_tool.future_target).is_same(_cabinet)
	assert_array(_couplings.back()).is_equal([_cake, _cabinet])


func test_swap_and_clear_without_targets_do_nothing() -> void:
	_tool.swap()
	_tool.clear()
	assert_array(_couplings).is_empty()


func test_clear_command_is_used_only_when_there_is_something_to_clear() -> void:
	assert_bool(_tool.handle_command(PlayerInput.Command.CLEAR)).is_false()
	_tool.select_future(_cake)
	assert_bool(_tool.handle_command(PlayerInput.Command.CLEAR)).is_true()
	assert_bool(_tool.has_targets()).is_false()
	assert_bool(_tool.handle_command(PlayerInput.Command.CLEAR)).is_false()


func test_commands_are_ignored_while_input_is_disabled() -> void:
	_tool.select_past(_cabinet)
	_tool.input_enabled = false
	assert_bool(_tool.handle_command(PlayerInput.Command.CLEAR)).is_false()
	assert_bool(_tool.handle_command(PlayerInput.Command.SWAP)).is_false()
	assert_object(_tool.past_target).is_same(_cabinet)


func test_non_tool_commands_are_not_used() -> void:
	for command: PlayerInput.Command in [
		PlayerInput.Command.NONE,
		PlayerInput.Command.INTERACT,
		PlayerInput.Command.DROP,
		PlayerInput.Command.HINT,
	]:
		assert_bool(_tool.handle_command(command)).is_false()


func test_fire_without_a_probe_fires_at_nothing() -> void:
	var fired: Array = []
	_tool.beam_fired.connect(
		func(rewind: bool, _at: Vector3, vessel: TimeVessel) -> void: fired.append([rewind, vessel])
	)
	assert_bool(_tool.handle_command(PlayerInput.Command.SELECT_FUTURE)).is_true()
	assert_array(fired).is_equal([[false, null]])
	assert_bool(_tool.has_targets()).is_false()


func test_locked_objects_cannot_be_selected() -> void:
	_cabinet.state.locked = true
	_tool.select_past(_cabinet)
	assert_object(_tool.past_target).is_null()
	assert_array(Array(_notices)).is_equal(["t01.notice.locked"])
	assert_array(_couplings).is_empty()


func test_struck_off_objects_cannot_be_selected() -> void:
	_cake.state.registered = false
	_tool.select_future(_cake)
	assert_object(_tool.future_target).is_null()
	assert_array(Array(_notices)).is_equal(["t01.notice.not_registered"])


func test_a_target_struck_off_while_selected_is_let_go() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_cake.state.registered = false
	_tool.update_transfer(FRAME, false)
	assert_object(_tool.future_target).is_null()
	assert_object(_tool.past_target).is_same(_cabinet)
	assert_array(_couplings.back()).is_equal([_cabinet, null])


func test_a_freed_target_is_let_go() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_cake.get_parent().free()
	_tool.update_transfer(FRAME, false)
	assert_object(_tool.past_target).is_same(_cabinet)
	assert_float(_tool.target_level(false)).is_equal(-1.0)
	assert_int(_couplings.size()).is_equal(3)


func test_refusal_keys_follow_the_exchange_check() -> void:
	assert_str(_tool.refusal_key()).is_equal("t01.notice.missing")
	_tool.select_past(_cabinet)
	assert_str(_tool.refusal_key()).is_equal("t01.notice.missing")
	_tool.select_future(_cake)
	assert_str(_tool.refusal_key()).is_empty()
	_cabinet.state.age_ms = 0
	assert_str(_tool.refusal_key()).is_equal("t01.notice.past_empty")
	_cabinet.state.age_ms = TimeUnits.MS_PER_YEAR
	# A cake at the end of its line has rotted away: struck off (P30) before it is full.
	_cake.state.age_ms = _cake.state.lifeline.life_ms
	assert_str(_tool.refusal_key()).is_equal(ExchangeCheck.STRUCK_OFF_KEY)
	# The wall clock has no destroying event, so a full clock reads as full.
	_tool.select_future(_clock)
	_clock.state.age_ms = _clock.state.lifeline.life_ms
	assert_str(_tool.refusal_key()).is_equal("t01.notice.future_full")


func test_targets_in_two_rooms_cannot_transfer() -> void:
	var other: StageRoot = auto_free(PropFactory.stage(&"edu_01"))
	var far_cake: TimeVessel = _add_prop(other, "FarCake", &"birthday_cake")
	add_child(other)
	_tool.select_past(_cabinet)
	_tool.select_future(far_cake)
	assert_str(_tool.refusal_key()).is_equal("t01.notice.other_room")


func test_every_notice_key_is_translated() -> void:
	var keys: PackedStringArray = []
	for reason: ExchangeCheck.Reason in T01Tool.NOTICE_KEYS:
		keys.append(T01Tool.NOTICE_KEYS[reason])
	keys.append(T01Tool.NOTICE_OTHER_ROOM)
	var rows: Dictionary[String, PackedStringArray] = _csv_rows("res://loc/player.csv")
	for key: String in keys:
		assert_bool(rows.has(key)).override_failure_message("missing " + key).is_true()
		if rows.has(key):
			assert_int(rows[key].size()).is_equal(3)
			assert_str(rows[key][1]).is_not_empty()
			assert_str(rows[key][2]).is_not_empty()


func test_holding_transfer_moves_time_and_letting_go_stops_it() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	var total: int = _stage.ledger.total_ms()
	var cabinet_age: int = _cabinet.state.age_ms
	var cake_age: int = _cake.state.age_ms
	var progress: Array = []
	_tool.transfer_progress.connect(func(moved_ms: int) -> void: progress.append(moved_ms))
	for _frame: int in 60:
		_tool.update_transfer(FRAME, true)
	assert_bool(_tool.is_transferring()).is_true()
	assert_float(_tool.flow_rate()).is_equal(1.0)
	var moved: int = _tool.moved_ms()
	assert_int(moved).is_equal(FIRST_SECOND_MS)
	_tool.update_transfer(FRAME, false)
	assert_bool(_tool.is_transferring()).is_false()
	assert_int(_tool.moved_ms()).is_equal(0)
	assert_int(cabinet_age - _cabinet.state.age_ms).is_equal(moved)
	assert_int(_cake.state.age_ms - cake_age).is_equal(moved)
	assert_int(_stage.ledger.total_ms()).is_equal(total)
	assert_int(progress.size()).is_equal(60)
	assert_int(progress.back()).is_equal(moved)
	assert_array(_events).is_equal(
		[["started", _cabinet, _cake], ["stopped", moved, TransferSession.Stop.RELEASED]]
	)


func test_a_refused_transfer_shows_one_notice_per_press() -> void:
	_tool.select_past(_cabinet)
	for _frame: int in 5:
		_tool.update_transfer(FRAME, true)
	assert_array(Array(_notices)).is_equal(["t01.notice.missing"])
	_tool.update_transfer(FRAME, false)
	_tool.update_transfer(FRAME, true)
	assert_array(Array(_notices)).is_equal(["t01.notice.missing", "t01.notice.missing"])
	assert_array(_events).is_empty()


func test_changing_the_coupling_while_held_restarts_the_transfer() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	for _frame: int in 3:
		_tool.update_transfer(FRAME, true)
	_tool.select_future(_clock)
	assert_bool(_tool.is_transferring()).is_false()
	_tool.update_transfer(FRAME, true)
	assert_bool(_tool.is_transferring()).is_true()
	assert_int(_events.size()).is_equal(3)
	assert_array(_events[2]).is_equal(["started", _cabinet, _clock])


func test_a_room_without_a_rate_moves_nothing() -> void:
	var still: StageRoot = auto_free(PropFactory.stage(&"no_such_stage"))
	var a: TimeVessel = _add_prop(still, "A", &"fallen_cabinet")
	var b: TimeVessel = _add_prop(still, "B", &"birthday_cake")
	add_child(still)
	_tool.select_past(a)
	_tool.select_future(b)
	for _frame: int in 3:
		_tool.update_transfer(FRAME, true)
	assert_bool(_tool.is_transferring()).is_false()
	assert_array(_events).is_empty()


func test_stop_transfer_releases_a_running_session() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_tool.update_transfer(FRAME, true)
	_tool.stop_transfer()
	assert_bool(_tool.is_transferring()).is_false()
	assert_int(_tool.moved_ms()).is_equal(0)
	assert_int(_events.back()[2]).is_equal(TransferSession.Stop.RELEASED)


func test_target_levels_follow_the_lifelines() -> void:
	assert_float(_tool.target_level(true)).is_equal(-1.0)
	_tool.select_past(_cabinet)
	assert_float(_tool.target_level(true)).is_equal_approx(22.0 / 40.0, 1e-6)
	assert_float(_tool.target_level(false)).is_equal(-1.0)


static func _add_prop(stage: StageRoot, prop_name: String, archetype: StringName) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype)
	stage.add_child(prop)
	return PropFactory.vessel_of(prop)


static func _csv_rows(path: String) -> Dictionary[String, PackedStringArray]:
	var rows: Dictionary[String, PackedStringArray] = {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return rows
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() > 0 and not row[0].is_empty():
			rows[row[0]] = row
	return rows


func _on_coupling(past: TimeVessel, future: TimeVessel) -> void:
	_couplings.append([past, future])


func _on_notice(text_key: String, _seconds: float) -> void:
	_notices.append(text_key)


func _on_started(past: TimeVessel, future: TimeVessel) -> void:
	_events.append(["started", past, future])


func _on_stopped(moved_ms: int, reason: int) -> void:
	_events.append(["stopped", moved_ms, reason])
