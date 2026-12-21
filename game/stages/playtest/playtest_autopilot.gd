class_name PlaytestAutopilot
extends Node
## Plays the play-test room's lesson by itself and checks it: aims at the fallen cabinet and
## fires the past emitter, aims at the cake and fires the future emitter, holds F until the
## cabinet stands and the door opens, walks out through the door, tries the jump course and
## holds R to reset the room. Saves a screenshot at each step and a JSON report to the
## [code]--out=<dir>[/code] user argument, then quits with 0 when every check passed.
## Uses the same input actions and commands as a player (Input.action_press and
## [method PlayerController.run_command]); only the aim is set directly.

const REPORT_NAME: String = "playtest_report.json"

var _room: PlaytestRoom
var _out_dir: String = ""
var _checks: Array[Dictionary] = []
var _shots: Array[String] = []
var _values: Dictionary = {}
## Actions the run holds down. Godot lets go of every action when the window loses focus,
## so they are pressed again on every physics tick while held.
var _held: Dictionary[StringName, bool] = {}
## Frames per second (real, not the fixed step) at each screenshot.
var _fps: PackedFloat64Array = PackedFloat64Array()


func _init() -> void:
	process_physics_priority = -100


func _physics_process(_delta: float) -> void:
	for action: StringName in _held:
		if not Input.is_action_pressed(action):
			Input.action_press(action)


## Starts the run in [param room]; returns at once, the run goes on over the next frames.
func run(room: PlaytestRoom) -> void:
	_room = room
	_out_dir = _argument("--out=", ProjectSettings.globalize_path("res://../build/playtest"))
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_play.call_deferred()


func _play() -> void:
	var player: PlayerController = _room.player
	var tool: T01Tool = player.t01()
	var total_before: int = _room.ledger.total_ms()
	await _seconds(1.2)
	await _shot("01_spawn")
	_check("cabinet starts fallen across the exit", _room.cabinet.is_fallen())
	_check("exit objective starts open", not _room.is_objective_done(&"clear_door"))
	_check("door starts shut", not _room.door.is_open())
	_values["eye_height_m"] = player.camera().global_position.y - player.global_position.y

	# A wide look from the gallery.
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(-7.6, PlaytestRoom.MEZZANINE_HEIGHT, -3.0)))
	_look_at(Vector3(3.0, 1.0, -9.0))
	await _seconds(0.8)
	await _shot("02_gallery_overview")

	# Walk up close and couple the cabinet (past) to the cake (future).
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(-0.6, 0.0, -6.5)))
	await _seconds(0.4)
	_look_at(_room.cabinet_centre())
	await _physics_frames(2)
	player.run_command(PlayerInput.Command.SELECT_PAST)
	await _seconds(0.14)
	await _shot("03_past_cabinet")
	_check("left click selects the cabinet as past", tool.past_target == _room.cabinet.vessel)
	_look_at(_room.cake_centre())
	await _physics_frames(2)
	player.run_command(PlayerInput.Command.SELECT_FUTURE)
	await _seconds(0.14)
	await _shot("04_future_cake")
	_check("right click selects the cake as future", tool.future_target == _room.cake.vessel)

	# The clock alone is too small: check the coupling refuses what it cannot hold.
	_values["clock_headroom_ms"] = _room.clock.vessel.state.headroom_ms()
	_values["cabinet_rewind_needed_ms"] = (
		_room.cabinet.vessel.state.age_ms
		- _room.cabinet.vessel.state.lifeline.find_event(&"fallen").at_ms
	)

	# Hold F until the cabinet stands up.
	_look_at(_room.cabinet_centre().lerp(_room.cake_centre(), 0.5))
	var started_ms: int = Time.get_ticks_msec()
	_hold(&"transfer")
	player.run_command(PlayerInput.Command.TRANSFER_PRESS)
	await _seconds(1.6)
	_check("holding F starts a transfer", tool.is_transferring())
	_check(
		"both arcs hold their ports while time moves",
		(
			_room.arcs.arc(T01Tool.SIDE_PAST).is_holding()
			and _room.arcs.arc(T01Tool.SIDE_FUTURE).is_holding()
		)
	)
	await _shot("05_transferring")
	var waited: float = 0.0
	while not _room.is_objective_done(&"clear_door") and waited < 12.0:
		await _physics_frames(1)
		waited += 1.0 / Engine.physics_ticks_per_second
	_let_go(&"transfer")
	_values["transfer_hold_s"] = 1.6 + waited
	_values["transfer_wall_ms"] = Time.get_ticks_msec() - started_ms
	_values["moved_ms"] = tool.moved_ms()
	_check("the cabinet stands again", _room.is_objective_done(&"clear_door"))
	_check("time is conserved by the transfer", _room.ledger.total_ms() == total_before)
	_values["cake_phase"] = str(_room.cake.vessel.state.phase())
	_values["cake_age_ms"] = _room.cake.vessel.state.age_ms
	await _seconds(1.4)
	await _shot("06_cabinet_up")
	var waited_door: float = 0.0
	while not _room.door.is_open() and waited_door < 4.0:
		await _physics_frames(1)
		waited_door += 1.0 / Engine.physics_ticks_per_second
	_check("the door opens", _room.door.is_open())
	_look_at(_room.cake_centre())
	await _seconds(0.3)
	await _shot("07_cake_aged")

	# Walk out through the door.
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -6.0)))
	player.set_look(0.0, 0.0)
	await _seconds(0.3)
	_hold(&"move_forward")
	var walked: float = 0.0
	var shot_door: bool = false
	while not _room.is_objective_done(&"exit") and walked < 8.0:
		await _physics_frames(1)
		walked += 1.0 / Engine.physics_ticks_per_second
		if not shot_door and player.global_position.z < -10.6:
			shot_door = true
			await _shot("08_through_door")
	_let_go(&"move_forward")
	_values["walk_to_exit_s"] = walked
	_values["walk_end"] = [
		player.global_position.x, player.global_position.y, player.global_position.z
	]
	_values["exit_line_z"] = _room.exit_line_z
	_check("walking through the door reaches the lift lobby", _room.is_objective_done(&"exit"))
	await _seconds(0.5)
	await _shot("09_corridor")

	# Jump course: the 0.9 m block can be jumped onto, the 1.4 m block cannot.
	var low_jump: Dictionary = await _jump_onto(2)
	_values["jump_0_9"] = low_jump
	var low_landed: bool = low_jump["landed_on_top"]
	_check("a running jump reaches the 0.9 m block", low_landed)
	await _shot("10_jump_block")
	var high_jump: Dictionary = await _jump_onto(3)
	_values["jump_1_4"] = high_jump
	var high_landed: bool = high_jump["landed_on_top"]
	_check("the 1.4 m block is out of reach", not high_landed)

	# Coyote time (C20): a jump pressed 5 ticks (83 ms) after walking off a ledge still
	# takes off; one pressed 10 ticks (167 ms) after does not.
	var late_ok: bool = await _coyote_try(5)
	var too_late: bool = await _coyote_try(10)
	_check("a jump 83 ms after walking off an edge still takes off", late_ok)
	_check("a jump 167 ms after walking off an edge does not", not too_late)

	# Hold R: the room returns to its baseline, the cabinet falls, the door shuts.
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.6, 0.0, -5.0)))
	_look_at(_room.cabinet_centre())
	await _seconds(0.3)
	_hold(&"reset_room")
	await _seconds(PlayerController.RESET_HOLD_S + 0.3)
	_let_go(&"reset_room")
	await _seconds(1.5)
	await _shot("11_after_reset")
	_check("R puts the cabinet back across the exit", _room.cabinet.is_fallen())
	_check("R closes the objective again", not _room.is_objective_done(&"clear_door"))
	_check("R keeps the room total", _room.ledger.total_ms() == total_before)
	await _age_views()
	_finish()


## The same view through the eyes of a 31, 60 and 90-year-old wearer, and a taller one.
func _age_views() -> void:
	var player: PlayerController = _room.player
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(-1.9, 0.0, -4.3)))
	await _seconds(0.3)
	var eyes: Dictionary = {}
	for years: int in [31, 60, 90]:
		_room.aging.set_age(years, true)
		_look_at(_room.cake_centre())
		await _seconds(0.6)
		eyes[years] = snappedf(player.camera().global_position.y - player.global_position.y, 0.001)
		_values["speed_scale_%d" % years] = snappedf(_room.aging.senescence.speed_scale, 0.001)
		await _shot("12_age_%d" % years)
	_values["eye_height_by_age"] = eyes
	var eye_31: float = eyes[31]
	var eye_90: float = eyes[90]
	_check("a 1.717 m wearer's eyes sit near 1.61 m at 31", absf(eye_31 - 1.607) < 0.03)
	_check("the eyes sink with age", eye_90 < eye_31 - 0.1)
	var slow: float = _values["speed_scale_90"]
	_check("a 90-year-old walks slower", slow < 0.9)
	_room.aging.set_age(31, true)
	_room.aging.set_stature(1.9)
	await _seconds(1.5)
	var tall: float = player.camera().global_position.y - player.global_position.y
	_values["eye_height_190cm"] = snappedf(tall, 0.001)
	_check("a 1.90 m wearer sees from higher up", tall > eye_31 + 0.12)
	await _shot("13_stature_190")
	_room.aging.set_stature(BodyMetrics.DEFAULT_STATURE_M)


## Runs at the jump block [param index] from 3 m away, jumps 0.45 m before its edge and
## reports the highest feet height and whether the player ended on top.
func _jump_onto(index: int) -> Dictionary:
	var player: PlayerController = _room.player
	var top: Vector3 = _room.jump_tops[index]
	var start: Vector3 = Vector3(top.x - 7.0, 0.0, top.z)
	player.teleport(Transform3D(Basis.IDENTITY, start))
	player.set_look(-90.0, -8.0)
	await _seconds(0.4)
	_hold(&"move_forward")
	_hold(&"sprint")
	var edge_x: float = top.x - 0.9
	var peak: float = 0.0
	var jumped: bool = false
	var elapsed: float = 0.0
	while elapsed < 3.0:
		await _physics_frames(1)
		elapsed += 1.0 / Engine.physics_ticks_per_second
		peak = maxf(peak, player.global_position.y)
		# Take off where the rising feet clear the edge: about a third of a second ahead.
		var run_speed: float = player.velocity.x
		if not jumped and player.global_position.x > edge_x - 0.35 - run_speed * 0.3:
			jumped = true
			_hold(&"jump")
		if jumped and player.is_on_floor() and player.global_position.y > top.y - 0.05:
			break  # landed on top: stop before running off the far side
	_let_go(&"move_forward")
	_let_go(&"sprint")
	_let_go(&"jump")
	await _seconds(0.5)
	var feet: float = player.global_position.y
	return {
		"block_height_m": top.y,
		"peak_feet_m": snappedf(peak, 0.001),
		"final_feet_m": snappedf(feet, 0.001),
		"landed_on_top": absf(feet - top.y) < 0.05 and player.is_on_floor(),
	}


func _hold(action: StringName) -> void:
	_held[action] = true
	Input.action_press(action)


func _let_go(action: StringName) -> void:
	_held.erase(action)
	Input.action_release(action)


## Walks east off the 0.6 m block, presses jump [param wait_ticks] physics ticks after the
## feet leave it, and reports whether the body took off in the air near the ledge's height
## (a late jump). A press too late for that is buffered and takes off on touchdown instead,
## from the floor, which does not count here.
func _coyote_try(wait_ticks: int) -> bool:
	var player: PlayerController = _room.player
	var top: Vector3 = _room.jump_tops[1]
	player.teleport(Transform3D(Basis.IDENTITY, top + Vector3(0.2, 0.0, 0.0)))
	player.set_look(-90.0, 0.0)
	await _seconds(0.3)
	_hold(&"move_forward")
	var waited: int = 0
	while player.is_on_floor() and waited < 120:
		await _physics_frames(1)
		waited += 1
	await _physics_frames(wait_ticks)
	player.run_command(PlayerInput.Command.JUMP)
	var takeoff_height: float = -1.0
	for _tick: int in 30:
		await _physics_frames(1)
		if player.vertical_speed() > 0.5:
			takeoff_height = player.global_position.y
			break
	_let_go(&"move_forward")
	await _seconds(0.8)
	return takeoff_height > top.y - 0.3


func _look_at(point: Vector3) -> void:
	var eye: Vector3 = _room.player.camera().global_position
	var direction: Vector3 = point - eye
	var yaw: float = rad_to_deg(atan2(-direction.x, -direction.z))
	var pitch: float = rad_to_deg(atan2(direction.y, Vector2(direction.x, direction.z).length()))
	_room.player.set_look(yaw, pitch)


func _check(label: String, passed: bool) -> void:
	_checks.append({"check": label, "passed": passed})
	Log.info(&"playtest", "%s %s" % ["PASS" if passed else "FAIL", label])


func _shot(shot_name: String) -> void:
	_fps.append(Engine.get_frames_per_second())
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		Log.warn(&"playtest", "no image for %s" % shot_name)
		return
	var path: String = _out_dir.path_join(shot_name + ".png")
	if image.save_png(path) == OK:
		_shots.append(path)


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _finish() -> void:
	var failed: int = 0
	for check: Dictionary in _checks:
		var passed: bool = check["passed"]
		if not passed:
			failed += 1
	var report: Dictionary = {
		"scene": "res://stages/playtest/playtest_room.tscn",
		"godot": Engine.get_version_info()["string"],
		"renderer": RenderingServer.get_video_adapter_name(),
		"checks": _checks,
		"passed": _checks.size() - failed,
		"failed": failed,
		"values": _values,
		"fps_at_shots": _fps,
		"input_latency": _room.player.latency.report(),
		"arguments": OS.get_cmdline_user_args(),
		"screenshots": _shots,
	}
	var file: FileAccess = FileAccess.open(_out_dir.path_join(REPORT_NAME), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	Log.info(
		&"playtest", "autopilot done: %d passed, %d failed" % [_checks.size() - failed, failed]
	)
	get_tree().quit(0 if failed == 0 else 1)


static func _argument(prefix: String, fallback: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.substr(prefix.length())
	return fallback
