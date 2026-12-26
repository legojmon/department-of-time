extends GdUnitTestSuite
## Esc in the play-test rooms: the pause slip stops the room and lets go of it again, and the
## graphics quality in the settings reaches the room.

const ROOMS: Array[String] = ["room", "ledge", "ice", "wearer"]

var _tier: int = 0


func before() -> void:
	_tier = Settings.get_int(&"video", &"quality_tier")


func after() -> void:
	Settings.set_value(&"video", &"quality_tier", _tier)
	get_tree().paused = false


func test_esc_pauses_and_resumes_every_room() -> void:
	for room_name: String in ROOMS:
		var room: StageRoot = await _room(room_name)
		var shell: PlaytestShell = room.get_node(^"PlayShell") as PlaytestShell
		_press_pause()
		await get_tree().process_frame
		assert_bool(shell.is_open()).override_failure_message(room_name).is_true()
		assert_bool(get_tree().paused).is_true()
		_press_pause()
		await get_tree().process_frame
		assert_bool(shell.is_open()).override_failure_message(room_name).is_false()
		assert_bool(get_tree().paused).is_false()
		room.free()


func test_the_pause_screen_opens_the_room_anew() -> void:
	var room: StageRoot = await _room("room")
	var shell: PlaytestShell = room.get_node(^"PlayShell") as PlaytestShell
	var asked: Array[int] = [0]
	shell.restarting.connect(func() -> void: asked[0] += 1)
	_press_pause()
	await get_tree().process_frame
	assert_bool(shell.menu().row(PauseMenu.Item.RESTART).disabled).is_false()
	shell.menu().choose(PauseMenu.Item.RESTART)
	await await_millis(roundi(PauseMenu.CHOICE_DELAY_S * 1000.0) + 300)
	assert_int(asked[0]).is_equal(1)
	assert_bool(shell.is_open()).is_false()
	assert_bool(get_tree().paused).is_false()
	room.free()


func test_quality_setting_reaches_the_room() -> void:
	var room: StageRoot = await _room("room")
	for tier: int in [0, 2, 1]:
		Settings.set_value(&"video", &"quality_tier", tier)
		var scale: float = PlaytestDressing.SCALES[tier]
		assert_float(room.get_viewport().scaling_3d_scale).is_equal_approx(scale, 0.001)
	room.free()


## With fewer steps than the engine reads, the walls are lit by whatever is left in memory.
func test_bounced_light_has_every_step_the_engine_reads() -> void:
	var setting: String = "rendering/reflections/sky_reflections/roughness_layers"
	var layers: int = ProjectSettings.get_setting_with_override(setting)
	var edges: Array[int] = [32, 64, 128, 256, 512, 1024, 2048]
	var edge: int = edges[PlaytestAir.bounce().radiance_size]
	assert_int(roundi(log(edge) / log(2.0)) + 1).is_greater_equal(layers)


func _room(room_name: String) -> StageRoot:
	var path: String = "res://stages/playtest/playtest_%s.tscn" % room_name
	var room: StageRoot = (load(path) as PackedScene).instantiate()
	add_child(room)
	await get_tree().physics_frame
	return room


func _press_pause() -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = &"pause"
	event.pressed = true
	get_viewport().push_input(event)
