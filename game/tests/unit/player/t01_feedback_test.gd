extends GdUnitTestSuite
## Tests for what the T-01 announces and when: the hit-feel hooks on T01Feedback (latch,
## unlatch, refused, transfer start, pulse and stop, with their strengths) and a transfer
## that starts in the call of the press. Struck-off objects are in t01_struck_off_test.gd.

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


func test_a_fresh_target_latches_at_full_strength_on_its_side() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	assert_array(_feedback).is_equal(
		[["latch", T01Tool.SIDE_PAST, 1.0], ["latch", T01Tool.SIDE_FUTURE, 1.0]]
	)


func test_selecting_a_target_again_unlatches_it() -> void:
	_tool.select_future(_cake)
	_tool.select_future(_cake)
	assert_array(_feedback).is_equal(
		[["latch", T01Tool.SIDE_FUTURE, 1.0], ["unlatch", T01Tool.SIDE_FUTURE]]
	)


func test_a_target_that_changes_sides_relatches_softer() -> void:
	_tool.select_past(_cabinet)
	_feedback.clear()
	_tool.select_future(_cabinet)
	(
		assert_array(_feedback)
		. is_equal(
			[
				["unlatch", T01Tool.SIDE_PAST],
				["latch", T01Tool.SIDE_FUTURE, T01Tool.RELATCH_STRENGTH],
			]
		)
	)
	assert_float(T01Tool.RELATCH_STRENGTH).is_less(1.0)


func test_swap_relatches_both_sides() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_feedback.clear()
	_tool.swap()
	(
		assert_array(_feedback)
		. is_equal(
			[
				["latch", T01Tool.SIDE_PAST, T01Tool.RELATCH_STRENGTH],
				["latch", T01Tool.SIDE_FUTURE, T01Tool.RELATCH_STRENGTH],
			]
		)
	)


func test_swap_with_one_target_moves_the_latch() -> void:
	_tool.select_past(_cabinet)
	_feedback.clear()
	_tool.swap()
	assert_array(_feedback).is_equal(
		[["unlatch", T01Tool.SIDE_PAST], ["latch", T01Tool.SIDE_FUTURE, T01Tool.RELATCH_STRENGTH]]
	)


func test_clear_unlatches_what_was_held() -> void:
	_tool.select_future(_cake)
	_feedback.clear()
	_tool.clear()
	assert_array(_feedback).is_equal([["unlatch", T01Tool.SIDE_FUTURE]])
	_feedback.clear()
	_tool.clear()
	assert_array(_feedback).is_empty()


func test_a_refused_selection_clicks_dry() -> void:
	_cabinet.state.locked = true
	_tool.select_past(_cabinet)
	assert_array(_feedback).is_equal([["refused", 1.0]])


func test_firing_at_nothing_clicks_dry() -> void:
	_tool.fire(true)
	assert_array(_feedback).is_equal([["refused", 1.0]])


func test_a_press_starts_the_transfer_in_the_same_call() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_feedback.clear()
	_tool.press_transfer()
	# Before any physics tick: the session runs and everyone was told.
	assert_bool(_tool.is_transferring()).is_true()
	assert_array(_feedback).is_equal([["started", 1.0]])
	assert_array(_events).is_equal([["started", _cabinet, _cake]])
	assert_int(_tool.moved_ms()).is_equal(0)
	# The first tick moves the first time; the press is not started twice.
	_tool.update_transfer(FRAME, true)
	assert_int(_tool.moved_ms()).is_greater(0)
	assert_int(_count("started")).is_equal(1)


func test_the_transfer_command_presses_and_the_release_command_waits_for_the_tick() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	assert_bool(_tool.handle_command(PlayerInput.Command.TRANSFER_PRESS)).is_true()
	assert_bool(_tool.is_transferring()).is_true()
	assert_bool(_tool.handle_command(PlayerInput.Command.TRANSFER_RELEASE)).is_true()
	assert_bool(_tool.is_transferring()).is_true()
	_tool.update_transfer(FRAME, false)
	assert_bool(_tool.is_transferring()).is_false()


func test_a_press_that_cannot_transfer_says_why_once() -> void:
	_tool.select_past(_cabinet)
	_feedback.clear()
	_tool.press_transfer()
	assert_bool(_tool.is_transferring()).is_false()
	assert_array(Array(_notices)).is_equal(["t01.notice.missing"])
	assert_array(_feedback).is_equal([["refused", 1.0]])
	# Still held on the following ticks: no second notice.
	for _frame: int in 5:
		_tool.update_transfer(FRAME, true)
	assert_array(Array(_notices)).is_equal(["t01.notice.missing"])
	assert_int(_count("refused")).is_equal(1)


func test_a_press_is_ignored_while_input_is_disabled() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_tool.input_enabled = false
	_tool.press_transfer()
	assert_bool(_tool.handle_command(PlayerInput.Command.TRANSFER_PRESS)).is_false()
	assert_bool(_tool.is_transferring()).is_false()
	assert_array(_events).is_empty()


func test_pulses_repeat_while_time_flows_and_follow_the_rate() -> void:
	_tool.pulse_interval = 0.12
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_feedback.clear()
	for _frame: int in 60:
		_tool.update_transfer(FRAME, true)
	var strengths: Array[float] = []
	for entry: Array in _feedback:
		if entry[0] == "pulse":
			strengths.append(entry[1])
	# One second holds 0.8 s of full-rate flow after the 0.4 s ramp: six pulses of 0.12 s.
	assert_int(strengths.size()).is_equal(6)
	assert_float(strengths[0]).is_less(1.0)
	assert_float(strengths[0]).is_greater(0.0)
	assert_float(strengths.back()).is_equal(1.0)
	for index: int in range(1, strengths.size()):
		assert_float(strengths[index]).is_greater_equal(strengths[index - 1])


func test_letting_go_stops_softly() -> void:
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_tool.update_transfer(FRAME, true)
	_feedback.clear()
	_tool.update_transfer(FRAME, false)
	assert_array(_feedback).is_equal(
		[["stopped", TransferSession.Stop.RELEASED, T01Tool.RELEASE_STRENGTH]]
	)
	assert_float(T01Tool.RELEASE_STRENGTH).is_less(1.0)


func test_a_bound_stops_hard_and_says_why() -> void:
	# One hour left to give: at twelve hours a second the past runs dry within the ramp.
	_cabinet.state.age_ms = TimeUnits.MS_PER_HOUR
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	_feedback.clear()
	for _frame: int in 60:
		_tool.update_transfer(FRAME, true)
	assert_bool(_tool.is_transferring()).is_false()
	assert_int(_cabinet.state.age_ms).is_equal(0)
	assert_array(_feedback.back()).is_equal(["stopped", TransferSession.Stop.PAST_EMPTY, 1.0])
	assert_array(Array(_notices)).is_equal(["t01.notice.past_empty"])
	assert_int(_count("stopped")).is_equal(1)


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
