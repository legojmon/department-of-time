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
		PlayerInput.Command.JUMP,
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


func test_unregistered_objects_cannot_be_selected() -> void:
	_cake.state.registered = false
	_tool.select_future(_cake)
	assert_object(_tool.future_target).is_null()
	assert_array(Array(_notices)).is_equal(["t01.notice.not_registered"])


func test_a_target_that_leaves_the_register_is_let_go() -> void:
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
	_cake.state.age_ms = _cake.state.lifeline.life_ms
	# Under the destruction rules (DECISIONS P30) a cake at the end of its lifeline is
	# struck off, which is checked before the full future; without them it is only full.
	var at_the_end: String = "t01.notice.future_full"
	if T01Tool.is_struck_off(_cake.state):
		at_the_end = T01Tool.notice_key(T01Tool.REASON_STRUCK_OFF)
	assert_str(_tool.refusal_key()).is_equal(at_the_end)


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
