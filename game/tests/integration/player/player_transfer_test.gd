extends GdUnitTestSuite
## The player end to end in a small room: aiming with the probe, selecting with the T-01,
## holding the transfer action for a number of physics frames, and what that does to the
## ledger and the order of the Events signals. Also clearing with Esc, the interaction
## range, carrying a prop that stays a vessel, and holding R to reset the room.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const HOLD_FRAMES: int = 45

var _stage: StageRoot
var _player: PlayerController
var _cabinet: TimeVessel
var _cake: TimeVessel
var _events: Array = []


func before_test() -> void:
	_events.clear()
	_stage = auto_free(PlayerRoom.stage())
	_cabinet = PlayerRoom.add_prop(_stage, "Cabinet", &"fallen_cabinet", Vector3(-1.2, 1.0, -4.0))
	_cake = PlayerRoom.add_prop(_stage, "Cake", &"birthday_cake", Vector3(1.2, 1.0, -4.0))
	add_child(_stage)
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	Events.beam_fired.connect(_on_beam)
	Events.coupling_changed.connect(_on_coupling)
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(_on_progress)
	Events.transfer_stopped.connect(_on_stopped)
	Events.notice.connect(_on_notice)


func after_test() -> void:
	for action: StringName in [&"transfer", &"reset_room"]:
		Input.action_release(action)
	Events.beam_fired.disconnect(_on_beam)
	Events.coupling_changed.disconnect(_on_coupling)
	Events.transfer_started.disconnect(_on_started)
	Events.transfer_progress.disconnect(_on_progress)
	Events.transfer_stopped.disconnect(_on_stopped)
	Events.notice.disconnect(_on_notice)


func test_the_probe_focuses_the_prop_in_the_middle_of_the_view() -> void:
	await _aim(_cabinet)
	assert_object(_player.probe().focused_vessel).is_same(_cabinet)
	await _aim(_cake)
	assert_object(_player.probe().focused_vessel).is_same(_cake)
	PlayerRoom.aim_at(_player, Vector3(0.0, 1.0, -8.0))
	await _physics_frames(2)
	assert_object(_player.probe().focused_vessel).is_null()


func test_holding_transfer_moves_time_and_signals_in_order() -> void:
	await _select_both()
	var total: int = _stage.ledger.total_ms()
	var cabinet_age: int = _cabinet.state.age_ms
	var cake_age: int = _cake.state.age_ms
	Input.action_press(&"transfer")
	await _physics_frames(HOLD_FRAMES)
	assert_bool(_player.t01().is_transferring()).is_true()
	Input.action_release(&"transfer")
	await _physics_frames(2)
	assert_bool(_player.t01().is_transferring()).is_false()

	var kinds: PackedStringArray = []
	for event: Array in _events:
		kinds.append(str(event[0]))
	var progress_count: int = kinds.count("progress")
	# Pressed between two ticks: the tool sees it on every tick of the hold, give or take one.
	assert_int(progress_count).is_between(HOLD_FRAMES - 1, HOLD_FRAMES + 1)
	var expected: PackedStringArray = ["beam", "coupling", "beam", "coupling", "started"]
	for _index: int in progress_count:
		expected.append("progress")
	expected.append("stopped")
	assert_array(Array(kinds)).is_equal(Array(expected))

	assert_array(_events[1]).is_equal(["coupling", _cabinet, null])
	assert_array(_events[3]).is_equal(["coupling", _cabinet, _cake])
	assert_array(_events[4]).is_equal(["started", _cabinet, _cake])
	var stopped: Array = _events.back()
	var moved: int = stopped[1]
	assert_int(stopped[2]).is_equal(TransferSession.Stop.RELEASED)
	assert_int(moved).is_greater(0)
	var last: int = 0
	for event: Array in _events:
		if event[0] == "progress":
			assert_int(event[1]).is_greater(last)
			last = event[1]
	assert_int(last).is_equal(moved)
	assert_int(cabinet_age - _cabinet.state.age_ms).is_equal(moved)
	assert_int(_cake.state.age_ms - cake_age).is_equal(moved)
	assert_int(_stage.ledger.total_ms()).is_equal(total)


func test_the_beam_reports_what_it_hit() -> void:
	await _aim(_cabinet)
	_player.run_command(PlayerInput.Command.SELECT_PAST)
	var beam: Array = _events[0]
	assert_bool(beam[1]).is_true()
	assert_object(beam[3]).is_same(_cabinet)
	var hit: Vector3 = beam[2]
	# The front face of the 1 m box at z = -4.
	assert_float(hit.z).is_equal_approx(-3.5, 0.01)


func test_holding_transfer_with_one_target_shows_one_notice() -> void:
	await _aim(_cabinet)
	_player.run_command(PlayerInput.Command.SELECT_PAST)
	Input.action_press(&"transfer")
	await _physics_frames(10)
	Input.action_release(&"transfer")
	await _physics_frames(2)
	assert_array(_notices()).is_equal(["t01.notice.missing"])
	assert_bool(_player.t01().is_transferring()).is_false()


func test_escape_clears_the_targets_before_the_pause_menu() -> void:
	await _select_both()
	var escape: InputEventAction = InputEventAction.new()
	escape.action = &"pause"
	escape.pressed = true
	assert_bool(_player.handle_input_event(escape)).is_true()
	assert_bool(_player.t01().has_targets()).is_false()
	# Nothing left to clear: Esc falls through to the App.
	assert_bool(_player.handle_input_event(escape)).is_false()


func test_swap_command_swaps_the_coupling() -> void:
	await _select_both()
	assert_bool(_player.run_command(PlayerInput.Command.SWAP)).is_true()
	assert_object(_player.t01().past_target).is_same(_cake)
	assert_object(_player.t01().future_target).is_same(_cabinet)


func test_disabled_controls_release_a_running_transfer() -> void:
	await _select_both()
	Input.action_press(&"transfer")
	await _physics_frames(10)
	_player.set_controls_enabled(false)
	await _physics_frames(2)
	assert_bool(_player.t01().is_transferring()).is_false()
	assert_bool(_player.is_view_lowered()).is_true()
	assert_bool(_player.run_command(PlayerInput.Command.SWAP)).is_false()
	_player.set_controls_enabled(true)


func test_menu_open_lowers_the_tool_and_ignores_tool_commands() -> void:
	await _select_both()
	_player.set_menu_open(true)
	assert_bool(_player.is_view_lowered()).is_true()
	assert_bool(_player.run_command(PlayerInput.Command.SWAP)).is_false()
	assert_object(_player.t01().past_target).is_same(_cabinet)
	_player.set_menu_open(false)
	assert_bool(_player.is_view_lowered()).is_false()


func test_interactables_are_only_focused_within_reach() -> void:
	var near: Interactable = _add_switch("Near", Vector3(0.0, 1.5, -1.5))
	var far: Interactable = _add_switch("Far", Vector3(3.0, 1.5, -3.0))
	PlayerRoom.aim_at(_player, Vector3(0.0, 1.5, -1.5))
	await _physics_frames(2)
	assert_object(_player.probe().focused_interactable).is_same(near)
	var used: Array = []
	near.interacted.connect(func(actor: Node) -> void: used.append(actor))
	assert_bool(_player.run_command(PlayerInput.Command.INTERACT)).is_true()
	assert_array(used).is_equal([_player])
	PlayerRoom.aim_at(_player, Vector3(3.0, 1.5, -3.0))
	await _physics_frames(2)
	assert_object(_player.probe().focused_collider()).is_same(far.get_parent())
	assert_object(_player.probe().focused_interactable).is_null()


func test_a_carried_prop_stays_a_vessel_and_is_put_down() -> void:
	var cup: TimeVessel = PlayerRoom.add_prop(
		_stage, "Cup", &"wall_clock", Vector3(0.0, 0.1, -1.2)
	)
	var cup_root: Node3D = cup.get_parent() as Node3D
	cup_root.set_meta(ItemCarrier.CARRIABLE, true)
	# A small thing, not the factory's 1 m box: hung on the belt it must not wrap the eye.
	var cup_shape: BoxShape3D = (PropFactory.collider_of(cup_root) as CollisionShape3D).shape
	cup_shape.size = Vector3.ONE * 0.2
	var cup_mesh: BoxMesh = PropFactory.mesh_of(cup_root).mesh as BoxMesh
	cup_mesh.size = Vector3.ONE * 0.2
	await _physics_frames(2)
	await _aim(cup)
	assert_bool(_player.run_command(PlayerInput.Command.INTERACT)).is_true()
	assert_object(_player.held_item()).is_same(cup_root)
	assert_object(_player.probe().held_item).is_same(cup_root)
	await _physics_frames(3)
	assert_float(cup_root.global_position.distance_to(_player.global_position)).is_less(1.6)
	assert_bool(_stage.ledger.has_state(cup.state.id)).is_true()

	# Still a vessel: it can take the cake's place on the future side and receive time.
	await _aim(_cabinet)
	_player.run_command(PlayerInput.Command.SELECT_PAST)
	_player.t01().select_future(cup)
	assert_str(_player.t01().refusal_key()).is_empty()
	var cup_age: int = cup.state.age_ms
	Input.action_press(&"transfer")
	await _physics_frames(10)
	Input.action_release(&"transfer")
	await _physics_frames(2)
	assert_int(cup.state.age_ms).is_greater(cup_age)

	assert_bool(_player.run_command(PlayerInput.Command.DROP)).is_true()
	assert_object(_player.held_item()).is_null()
	assert_float(cup_root.global_position.y).is_equal_approx(0.0, 0.05)
	assert_bool(_player.run_command(PlayerInput.Command.DROP)).is_false()


func test_holding_reset_for_a_second_restores_the_room() -> void:
	await _select_both()
	var cabinet_age: int = _cabinet.state.age_ms
	Input.action_press(&"transfer")
	await _physics_frames(20)
	Input.action_release(&"transfer")
	await _physics_frames(2)
	assert_int(_cabinet.state.age_ms).is_less(cabinet_age)
	var progress: Array = []
	_player.reset_hold_changed.connect(func(value: float) -> void: progress.append(value))
	var resets: Array = []
	var on_reset: Callable = func(stage_id: StringName) -> void: resets.append(stage_id)
	Events.stage_reset.connect(on_reset)
	Input.action_press(&"reset_room")
	await _physics_frames(30)
	assert_array(resets).is_empty()
	await _physics_frames(35)
	Input.action_release(&"reset_room")
	await _physics_frames(2)
	Events.stage_reset.disconnect(on_reset)
	assert_array(resets).is_equal([&"edu_01"])
	assert_int(_cabinet.state.age_ms).is_equal(cabinet_age)
	assert_float(progress.max()).is_equal(1.0)
	assert_float(progress.back()).is_equal(0.0)


func test_hint_is_requested() -> void:
	var hints: Array = []
	_player.hint_requested.connect(func() -> void: hints.append(true))
	assert_bool(_player.run_command(PlayerInput.Command.HINT)).is_true()
	assert_int(hints.size()).is_equal(1)


func _select_both() -> void:
	await _aim(_cabinet)
	assert_bool(_player.run_command(PlayerInput.Command.SELECT_PAST)).is_true()
	await _aim(_cake)
	assert_bool(_player.run_command(PlayerInput.Command.SELECT_FUTURE)).is_true()
	assert_object(_player.t01().past_target).is_same(_cabinet)
	assert_object(_player.t01().future_target).is_same(_cake)


func _aim(vessel: TimeVessel) -> void:
	PlayerRoom.aim_at(_player, (vessel.get_parent() as Node3D).global_position)
	await _physics_frames(2)
	assert_object(_player.probe().focused_vessel).is_same(vessel)


func _add_switch(switch_name: String, centre: Vector3) -> Interactable:
	var body: StaticBody3D = PlayerRoom.add_box(_stage, switch_name, centre, Vector3.ONE * 0.3)
	body.collision_layer = PropFactory.INTERACTABLE_LAYER
	var handle: Interactable = Interactable.new()
	handle.name = "Interactable"
	body.add_child(handle)
	return handle


func _physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _notices() -> Array:
	var found: Array = []
	for event: Array in _events:
		if event[0] == "notice":
			found.append(event[1])
	return found


func _on_beam(rewind: bool, hit_position: Vector3, vessel: Node) -> void:
	_events.append(["beam", rewind, hit_position, vessel])


func _on_coupling(past: Node, future: Node) -> void:
	_events.append(["coupling", past, future])


func _on_started(past: Node, future: Node) -> void:
	_events.append(["started", past, future])


func _on_progress(moved_ms: int) -> void:
	_events.append(["progress", moved_ms])


func _on_stopped(moved_ms: int, reason: int) -> void:
	_events.append(["stopped", moved_ms, reason])


func _on_notice(text_key: String, _seconds: float) -> void:
	_events.append(["notice", text_key])
