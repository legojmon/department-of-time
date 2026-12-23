# gdlint:disable=max-public-methods
extends GdUnitTestSuite
## Tests for the sound director: which sound answers which event, where, and that loops
## follow what they belong to. Sounds are observed through [signal SfxDirector.played].

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const HOUR: int = 3600000

var _stage: StageRoot
var _player: PlayerController
var _sfx: SfxDirector
var _clock: TimeVessel
var _locker: TimeVessel
var _ice: TimeVessel
var _reel: TimeVessel
var _shutter: TimeVessel
var _heard: Array[StringName] = []
var _places: Array[Vector3] = []


func before_test() -> void:
	_stage = PlayerRoom.stage()
	add_child(_stage)
	_clock = PlayerRoom.add_prop(_stage, "Clock", &"supply_clock", Vector3(-4.0, 1.0, -4.0))
	_locker = PlayerRoom.add_prop(_stage, "Locker", &"leaning_locker", Vector3(4.0, 1.0, -4.0))
	_ice = PlayerRoom.add_prop(_stage, "Ice", &"ice_floor", Vector3(8.0, 1.0, -4.0))
	_reel = PlayerRoom.add_prop(_stage, "Reel", &"blank_reel", Vector3(-8.0, 1.0, -4.0))
	_shutter = PlayerRoom.add_prop(_stage, "Shutter", &"jammed_shutter", Vector3(0.0, 1.0, -8.0))
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	_sfx = SfxDirector.new(SfxBank.new(1))
	_stage.add_child(_sfx)
	_sfx.bind(_player, _stage)
	# The tests run the clocks by hand.
	_sfx.props.set_process(false)
	_sfx.played.connect(_on_played)
	_heard.clear()
	_places.clear()


func after_test() -> void:
	_stage.queue_free()
	await get_tree().process_frame


func _on_played(id: StringName, position: Vector3) -> void:
	_heard.append(id)
	_places.append(position)


## Puts [param vessel] at [param hours] the way a reset does: through the room's ledger.
func _set_age(vessel: TimeVessel, hours: int) -> void:
	var entry: Dictionary = {TimeLedger.SNAPSHOT_AGE: hours * HOUR, TimeLedger.SNAPSHOT_FLOOR: 0}
	_stage.ledger.restore({TimeLedger.SNAPSHOT_VESSELS: {String(vessel.state.id): entry}})


func test_steps_are_told_apart_by_floor_speed_and_foot() -> void:
	assert_str(SfxDirector.step_id(&"", 3.2, 0)).is_equal("foot_concrete_walk_l")
	assert_str(SfxDirector.step_id(&"concrete", 5.2, 1)).is_equal("foot_concrete_run_r")
	assert_str(SfxDirector.step_id(&"steel", 5.2, 0)).is_equal("foot_steel_run_l")
	assert_str(SfxDirector.step_id(&"ice", 3.2, 1)).is_equal("foot_ice_walk_r")
	assert_str(SfxDirector.step_id(&"water", 3.2, 0)).is_equal("foot_water_walk_l")
	assert_str(SfxDirector.step_id(&"carpet", 3.2, 0)).is_equal("foot_concrete_walk_l")


func test_every_step_that_can_be_asked_for_exists() -> void:
	for floor_name: StringName in SfxDirector.FLOORS:
		for speed: float in [1.0, 6.0]:
			for foot: int in 2:
				var id: StringName = SfxDirector.step_id(floor_name, speed, foot)
				assert_bool(SfxCatalog.has(id)).override_failure_message(id).is_true()


func test_every_sound_named_in_the_rules_exists() -> void:
	for archetype: StringName in SfxProps.CROSSINGS:
		var lifeline: Lifeline = Database.archetype(archetype).lifeline
		for event_id: StringName in SfxProps.CROSSINGS[archetype]:
			assert_object(lifeline.find_event(event_id)).is_not_null()
			for id: StringName in SfxProps.CROSSINGS[archetype][event_id]:
				assert_bool(SfxCatalog.has(id)).override_failure_message(id).is_true()
	for archetype: StringName in SfxProps.STRAINS:
		assert_bool(SfxCatalog.has(SfxProps.STRAINS[archetype])).is_true()
	for archetype: StringName in SfxProps.WINDING:
		assert_bool(SfxCatalog.is_loop(SfxProps.WINDING[archetype])).is_true()


func test_feet_sound_on_their_own_side() -> void:
	_player.footstep.emit(0, 3.2, &"steel")
	_player.footstep.emit(1, 3.2, &"steel")
	assert_array(_heard).contains_exactly([&"foot_steel_walk_l", &"foot_steel_walk_r"])
	assert_float(_places[0].x).is_less(_places[1].x)


func test_jump_and_landings() -> void:
	_player.jumped.emit()
	_player.landed.emit(1.0)
	_player.landed.emit(6.5)
	_player.landed.emit(11.0)
	assert_array(_heard).contains_exactly([&"jump_takeoff", &"land_soft", &"land_hard"])


func test_the_tool_answers_each_side_with_its_own_body() -> void:
	var feel: T01Feedback = _player.t01().feedback
	feel.latch.emit(T01Tool.SIDE_PAST, 1.0)
	feel.latch.emit(T01Tool.SIDE_FUTURE, 1.0)
	feel.refused.emit(1.0)
	assert_array(_heard).contains_exactly(
		[&"t01_select_past", &"t01_select_future", &"t01_refused"]
	)


func test_two_targets_let_go_at_once_are_one_click() -> void:
	var feel: T01Feedback = _player.t01().feedback
	feel.unlatch.emit(T01Tool.SIDE_PAST)
	feel.unlatch.emit(T01Tool.SIDE_FUTURE)
	assert_array(_heard).contains_exactly([&"t01_deselect"])


func test_a_hit_bites_at_the_port_and_a_miss_licks_the_wall() -> void:
	_player.t01().beam_fired.emit(true, Vector3.ONE, _locker)
	_player.t01().beam_fired.emit(false, Vector3(1.0, 2.0, 3.0), null)
	assert_array(_heard).contains_exactly([&"arc_attach", &"arc_release"])
	assert_vector(_places[0]).is_equal_approx(_locker.port_global_position(), Vector3.ONE * 0.01)
	assert_vector(_places[1]).is_equal_approx(Vector3(1.0, 2.0, 3.0), Vector3.ONE * 0.01)


func test_a_transfer_ends_softly_when_let_go_and_hard_when_one_side_ran_out() -> void:
	var feel: T01Feedback = _player.t01().feedback
	feel.transfer_started.emit(1.0)
	feel.transfer_stopped.emit(TransferSession.Stop.RELEASED, 0.4)
	feel.transfer_stopped.emit(TransferSession.Stop.FUTURE_FULL, 1.0)
	assert_array(_heard).contains_exactly([&"transfer_start", &"transfer_stop", &"transfer_end"])


func test_the_locker_creaks_then_falls_and_can_be_righted() -> void:
	_set_age(_locker, 21)
	assert_array(_heard).contains_exactly([&"locker_lean"])
	_heard.clear()
	_set_age(_locker, 23)
	assert_array(_heard).contains_exactly([&"locker_fall"])
	_heard.clear()
	_set_age(_locker, 20)
	assert_array(_heard).contains_exactly([&"locker_right"])


func test_the_ice_goes_and_comes_back() -> void:
	_set_age(_ice, 6)
	_set_age(_ice, 3)
	assert_array(_heard).contains_exactly([&"ice_melt", &"ice_freeze"])


func test_the_floor_is_ice_until_it_is_water() -> void:
	var collider: Node = _ice.get_parent().get_node(^"Body")
	var under: Vector3 = _ice.port_global_position() + Vector3.DOWN
	assert_str(_sfx.props.wet_floor(collider, under)).is_equal("ice")
	assert_str(_sfx.props.wet_floor(_stage, under)).is_empty()
	_set_age(_ice, 6)
	assert_str(_sfx.props.wet_floor(_stage, under)).is_equal("water")
	assert_str(_sfx.props.wet_floor(_stage, under + Vector3.UP * 3.0)).is_empty()


func test_the_jammed_shutter_tears_loose_and_comes_down_again() -> void:
	_set_age(_shutter, 18)
	_set_age(_shutter, 19)
	assert_array(_heard).contains_exactly([&"shutter_unjam", &"shutter_down"])


func test_the_tape_winds_only_while_its_age_moves() -> void:
	var loop: SfxVoice = _sfx.find_child("Loop_tape_wind_0", true, false) as SfxVoice
	_set_age(_reel, 3)
	_sfx.props.advance(0.016)
	assert_float(loop.wanted).is_equal(1.0)
	_sfx.props.advance(SfxProps.WINDING_HOLD_S)
	assert_float(loop.wanted).is_equal(0.0)


func test_a_clock_ticks_once_a_second() -> void:
	for _frame: int in 600:
		_sfx.props.advance(1.0 / 60.0)
	assert_int(_heard.count(&"clock_tick")).is_between(9, 11)
	assert_int(_heard.size()).is_equal(_heard.count(&"clock_tick"))


func test_a_loop_swells_and_dies_away() -> void:
	var voice: SfxVoice = _sfx.add_loop(&"arc_held", 0)
	voice.wanted = 1.0
	voice.advance(voice.attack_s * 0.5)
	assert_float(voice.level()).is_equal_approx(0.5, 0.01)
	assert_bool(voice.playing).is_true()
	voice.wanted = 0.0
	voice.advance(voice.release_s)
	assert_float(voice.level()).is_equal(0.0)
	assert_bool(voice.playing).is_false()


func test_a_door_follows_its_objective() -> void:
	_stage.stage_id = &"here"
	_sfx.watch_objective(&"door", &"door_open", &"door_close", Vector3.BACK)
	Events.objective_changed.emit(&"here", &"door", true)
	Events.objective_changed.emit(&"here", &"door", false)
	Events.objective_changed.emit(&"elsewhere", &"door", true)
	assert_array(_heard).contains_exactly([&"door_open", &"door_close"])


func test_more_sounds_than_voices_take_the_oldest() -> void:
	for index: int in SfxDirector.VOICES + 5:
		assert_object(_sfx.play_at(&"cabinet_fall", Vector3.ZERO)).is_not_null()


func test_an_unknown_sound_plays_nothing() -> void:
	assert_object(_sfx.play_at(&"no_such_sound", Vector3.ZERO)).is_null()
	assert_array(_heard).is_empty()


func test_the_room_tone_changes_without_stopping_the_other_first() -> void:
	_sfx.set_bed(&"bed_shaft", 0.2)
	var players: Array[AudioStreamPlayer] = []
	for index: int in 2:
		players.append(_sfx.get_node("Bed%d" % index) as AudioStreamPlayer)
	assert_bool(players[0].playing and players[1].playing).is_true()
	assert_str(players[0].bus).is_equal("Ambience")


func test_menu_buttons_get_their_paper_and_stamp() -> void:
	var menu: VBoxContainer = auto_free(VBoxContainer.new())
	var button: Button = Button.new()
	menu.add_child(button)
	_sfx.ui.bind_menu(menu)
	_sfx.ui.bind_menu(menu)
	assert_int(button.focus_entered.get_connections().size()).is_equal(1)
	assert_int(button.pressed.get_connections().size()).is_equal(1)
	assert_object(_sfx.ui.play(&"ui_stamp_light")).is_not_null()


func test_a_one_shot_is_still_playing_after_its_first_frames() -> void:
	# A pooled voice once stopped itself in its first frame: every signal was right, and the
	# room was silent.
	var voice: SfxVoice = _sfx.play_at(&"cabinet_fall", Vector3(0.0, 1.0, -2.0))
	for _frame: int in 4:
		await get_tree().process_frame
	assert_bool(voice.playing).is_true()
	assert_float(voice.get_playback_position()).is_greater(0.0)


func test_the_lights_and_the_room_sag_with_the_flow() -> void:
	assert_bool(SfxCatalog.is_loop(&"lights_sag")).is_true()
	assert_object(_sfx.get_node_or_null(^"Loop_lights_sag_0")).is_not_null()
