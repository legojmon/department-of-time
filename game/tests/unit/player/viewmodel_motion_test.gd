extends GdUnitTestSuite
## Tests for the motion of ViewmodelMotion without a player: the kicks (direction, size,
## return without overshoot), the brace and tremble while time flows, lowering, and the
## state it passes to the rig. The motion is stepped by hand with a fixed step, so nothing
## depends on the frame rate. The scene slot and the markers are in
## viewmodel_rig_slot_test.gd.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const FakeRig := preload("res://tests/integration/player/fixtures/fake_t01_rig.gd")
const STEP: float = 1.0 / 240.0
const FRAME: float = 1.0 / 60.0

var _stage: StageRoot
var _tool: T01Tool
var _view: ViewmodelMotion
var _cabinet: TimeVessel
var _cake: TimeVessel


func before_test() -> void:
	_stage = auto_free(PropFactory.stage(&"edu_01"))
	_cabinet = _add_prop("Cabinet", &"fallen_cabinet")
	_cake = _add_prop("Cake", &"birthday_cake")
	add_child(_stage)


func test_at_rest_nothing_is_added_to_the_pose() -> void:
	_make_fake()
	_advance(0.5)
	assert_bool(_view.dynamic_transform().is_equal_approx(Transform3D.IDENTITY)).is_true()
	assert_float(_view.lowered_amount()).is_equal(0.0)
	assert_bool(_view.rig().visible).is_true()


func test_a_latch_kicks_away_from_its_emitter() -> void:
	_make_fake()
	_view.kick_latch(T01Tool.SIDE_PAST)
	var past: Vector3 = _largest_turn(0.3)
	_advance(1.5)
	_view.kick_latch(T01Tool.SIDE_FUTURE)
	var future: Vector3 = _largest_turn(0.3)
	var kick: Vector3 = _view.feel.latch_kick_rotation_degrees
	# The muzzle rises on both; the past (left) emitter swings the tool right, the future
	# (right) emitter swings it left. Yaw to the left is positive.
	assert_float(rad_to_deg(past.x)).is_equal_approx(kick.x, 0.05)
	assert_float(rad_to_deg(past.y)).is_equal_approx(-kick.y, 0.05)
	assert_float(rad_to_deg(future.x)).is_equal_approx(kick.x, 0.05)
	assert_float(rad_to_deg(future.y)).is_equal_approx(kick.y, 0.05)


func test_a_latch_returns_to_rest_without_swinging_past_it() -> void:
	_make_fake()
	_view.kick_latch(T01Tool.SIDE_FUTURE)
	var lowest_yaw: float = 0.0
	var lowest_pitch: float = 0.0
	for _step: int in 480:
		_view.advance(STEP)
		var turn: Vector3 = _view.dynamic_transform().basis.get_euler()
		lowest_yaw = minf(lowest_yaw, turn.y)
		lowest_pitch = minf(lowest_pitch, turn.x)
	# Critically damped: out and back, never through.
	assert_float(lowest_yaw).is_greater(-1e-5)
	assert_float(lowest_pitch).is_greater(-1e-5)
	assert_bool(_view.dynamic_transform().is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_strength_scales_the_latch() -> void:
	_make_fake()
	_view.kick_latch(T01Tool.SIDE_PAST, 0.5)
	var half: Vector3 = _largest_turn(0.3)
	assert_float(rad_to_deg(half.x)).is_equal_approx(
		_view.feel.latch_kick_rotation_degrees.x * 0.5, 0.03
	)


func test_recoil_kicks_back_and_up_harder_than_a_latch() -> void:
	_make_fake()
	_view.kick_recoil()
	var turn: Vector3 = _largest_turn(0.3)
	var feel: PlayerFeel = _view.feel
	assert_float(rad_to_deg(turn.x)).is_equal_approx(feel.recoil_kick_pitch_degrees, 0.05)
	assert_float(absf(turn.y)).is_less(1e-5)
	assert_float(feel.recoil_kick_pitch_degrees).is_greater(feel.latch_kick_rotation_degrees.x)
	assert_float(feel.recoil_kick_back).is_greater(feel.latch_kick_back)


func test_the_tool_answers_the_tools_feedback_in_the_same_call() -> void:
	var rig: FakeRig = _make_fake()
	_tool.select_past(_cabinet)
	# No frame has run: the rig was told and the spring already moves.
	assert_array(rig.last(&"play_latch")).is_equal([T01Tool.SIDE_PAST])
	_view.advance(STEP)
	assert_bool(_view.dynamic_transform().is_equal_approx(Transform3D.IDENTITY)).is_false()
	_tool.select_future(_cake)
	_tool.press_transfer()
	assert_int(rig.count(&"play_recoil")).is_equal(1)


func test_a_refused_command_clicks_small_and_straight() -> void:
	_make_fake()
	_tool.fire(true)
	var turn: Vector3 = _largest_turn(0.3)
	var full: float = _view.feel.latch_kick_rotation_degrees.x
	assert_float(absf(turn.y)).is_less(1e-5)
	assert_float(rad_to_deg(turn.x)).is_between(full * 0.2, full * 0.6)


func test_the_tool_braces_and_trembles_while_time_flows() -> void:
	_make_fake()
	_tool.select_past(_cabinet)
	_tool.select_future(_cake)
	for _frame: int in 30:
		_tool.update_transfer(FRAME, true)
	assert_float(_tool.flow_rate()).is_equal(1.0)
	_advance(1.5)
	var feel: PlayerFeel = _view.feel
	var poses: Array[Vector3] = []
	var pitches: Array[float] = []
	for _step: int in 60:
		_view.advance(STEP)
		poses.append(_view.dynamic_transform().origin)
		pitches.append(_view.dynamic_transform().basis.get_euler().x)
	var spread: Vector3 = Vector3.ZERO
	for pose: Vector3 in poses:
		spread = spread.max((pose - poses[0]).abs())
	# It moves, but by a couple of millimetres at most: micro-jitter, not shake.
	assert_float(spread.x).is_between(feel.jitter_position * 0.2, 0.003)
	assert_float(spread.y).is_between(feel.jitter_position * 0.2, 0.003)
	# Braced: muzzle down by the brace pitch (the kick of the start has settled).
	assert_float(rad_to_deg(pitches[0])).is_equal_approx(-feel.transfer_brace_pitch_degrees, 0.05)
	# Letting go: still again.
	_tool.update_transfer(FRAME, false)
	_advance(1.5)
	assert_bool(_view.dynamic_transform().is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_the_tool_sinks_out_of_view_while_input_is_off() -> void:
	_make_fake()
	_tool.input_enabled = false
	_advance(0.1)
	var part_way: float = _view.lowered_amount()
	assert_float(part_way).is_between(0.05, 0.95)
	assert_float(_view.dynamic_transform().origin.y).is_less(0.0)
	_advance(3.0)
	assert_float(_view.lowered_amount()).is_equal_approx(1.0, 0.005)
	assert_bool(_view.rig().visible).is_false()
	_tool.input_enabled = true
	_advance(0.1)
	assert_bool(_view.rig().visible).is_true()
	_advance(3.0)
	assert_float(_view.lowered_amount()).is_equal_approx(0.0, 0.005)


func test_snap_to_rest_skips_the_raise() -> void:
	_make_fake()
	_tool.input_enabled = false
	_view.snap_to_rest()
	assert_float(_view.lowered_amount()).is_equal(1.0)
	_tool.input_enabled = true
	_view.kick_recoil()
	_view.advance(STEP)
	_view.snap_to_rest()
	assert_float(_view.lowered_amount()).is_equal(0.0)
	assert_bool(_view.dynamic_transform().is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_the_rig_is_told_the_state_every_frame_it_changes() -> void:
	var rig: FakeRig = _make_fake()
	_tool.select_past(_cabinet)
	_view.advance(STEP)
	assert_float(rig.last(&"set_level", 0)[1]).is_equal_approx(_cabinet.state.level(), 1e-6)
	assert_array(rig.last(&"set_tip_glow", 0)).is_equal([0, 1.0])
	assert_array(rig.last(&"set_tip_glow", 1)).is_equal([1, 0.0])
	var sent: int = rig.calls.size()
	_view.advance(STEP)
	assert_int(rig.calls.size()).is_equal(sent)
	_tool.clear()
	_view.advance(STEP)
	assert_array(rig.last(&"set_tip_glow", 0)).is_equal([0, 0.0])


func _new_tool() -> T01Tool:
	var tool: T01Tool = T01Tool.new()
	tool.name = "T01Tool"
	_stage.add_child(tool)
	tool.set_physics_process(false)
	return tool


## Builds a tool with a view model showing [param scene], stepped by hand.
func _make(scene: PackedScene) -> void:
	_tool = _new_tool()
	_view = ViewmodelMotion.new()
	_view.name = "ViewmodelMotion"
	_view.viewmodel_scene = scene
	_tool.add_child(_view)
	_view.set_process(false)


func _make_fake() -> FakeRig:
	_make(FakeRig.packed())
	return _view.rig() as FakeRig


func _advance(seconds: float) -> void:
	for _step: int in ceili(seconds / STEP):
		_view.advance(STEP)


## Steps [param seconds] and returns the lean (radians) at its largest pitch.
func _largest_turn(seconds: float) -> Vector3:
	var largest: Vector3 = Vector3.ZERO
	for _step: int in ceili(seconds / (STEP * 0.25)):
		_view.advance(STEP * 0.25)
		var turn: Vector3 = _view.dynamic_transform().basis.get_euler()
		if absf(turn.x) > absf(largest.x):
			largest = turn
	return largest


func _add_prop(prop_name: String, archetype: StringName) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype)
	_stage.add_child(prop)
	return PropFactory.vessel_of(prop)
