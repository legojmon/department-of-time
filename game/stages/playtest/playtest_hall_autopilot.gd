class_name PlaytestHallAutopilot
extends Node
## Plays the longer rooms (B1-08, B1-10) through and checks that they work as designed: the
## obvious transfer is not enough, the room's one idea is needed, the way out opens, time is
## conserved and R undoes everything. Drives the player through the same input actions and
## commands as a person; only the aim is set directly. Screenshots and a JSON report go to
## [code]--out=<dir>[/code]; quits with 0 when every check passed.

const REPORT_NAME: String = "playtest_report.json"
const MAX_HOLD_S: float = 12.0

var _hall: PlaytestHall
var _player: PlayerController
var _tool: T01Tool
var _out_dir: String = ""
var _checks: Array[Dictionary] = []
var _values: Dictionary = {}
var _fps: PackedFloat64Array = PackedFloat64Array()
## Actions held down; pressed again every tick because Godot drops them on focus loss.
var _held: Dictionary[StringName, bool] = {}


func _init() -> void:
	process_physics_priority = -100


func _physics_process(_delta: float) -> void:
	for action: StringName in _held:
		if not Input.is_action_pressed(action):
			Input.action_press(action)


## Starts the run in [param hall]; it goes on over the next frames.
func run(hall: PlaytestHall) -> void:
	_hall = hall
	_player = hall.player
	_tool = hall.player.t01()
	_out_dir = _argument("--out=", ProjectSettings.globalize_path("res://../build/playtest"))
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_play.call_deferred()


func _play() -> void:
	var total: int = _hall.ledger.total_ms()
	await _seconds(1.0)
	await _shot("01_spawn")
	_check("the way out starts shut", not _hall.is_objective_done(&"open_shutter"))
	if _hall is PlaytestLedgeRoom:
		await _play_ledge(_hall as PlaytestLedgeRoom)
	elif _hall is PlaytestIceRoom:
		await _play_ice(_hall as PlaytestIceRoom)
	_check("time is conserved by the whole solution", _hall.ledger.total_ms() == total)
	await _walk_out()
	await _reset(total)
	_finish()


func _play_ledge(room: PlaytestLedgeRoom) -> void:
	var unaided: float = await _climb()
	_values["climb_without_locker_m"] = snappedf(unaided, 0.001)
	_check("the ledge is out of reach at first", unaided < PlaytestLedgeRoom.LEDGE_HEIGHT - 0.2)
	await _stand(Vector3(2.0, 0.0, 0.0))
	_check(
		"the tape cannot be aimed at from the floor",
		await _aim(_deck(room.reel)) != room.reel.vessel
	)
	await _select(room.shutter_centre() + Vector3.UP * 0.9, true, room.shutter.vessel)
	await _select(room.clock.global_position, false, room.clock.vessel)
	await _hold_transfer(Callable())
	_check("the clock alone does not open the shutter", not room.shutter.is_open())
	_check("the clock is full", room.clock.vessel.state.headroom_ms() == 0)
	_check("the locker still stands", not room.locker.is_fallen())
	await _select(_locker_centre(room), false, room.locker.vessel)
	await _shot("02_leaning_locker")
	await _hold_transfer(room.locker.is_fallen)
	_check("three more hours bring the locker down", room.locker.is_fallen())
	_check("the shutter is still shut", not room.shutter.is_open())
	await _seconds(1.2)
	_look_at(Vector3(-1.9, 0.6, -5.0))
	await _seconds(0.3)
	await _shot("03_locker_down")
	var climbed: float = await _climb()
	_values["climb_with_locker_m"] = snappedf(climbed, 0.001)
	_check(
		"the fallen locker is a step onto the ledge",
		absf(climbed - PlaytestLedgeRoom.LEDGE_HEIGHT) < 0.06
	)
	await _shot("04_on_the_ledge")
	await _stand(Vector3(0.0, PlaytestLedgeRoom.LEDGE_HEIGHT, -6.4))
	await _select(_deck(room.reel), false, room.reel.vessel)
	await _shot("05_blank_tape")
	await _hold_transfer(room.shutter.is_open)
	_check("the tape takes the rest and the shutter opens", room.shutter.is_open())
	_look_at(room.shutter.global_position + Vector3.UP * 1.6)
	await _seconds(1.4)
	await _shot("06_shutter_open")
	await _stand(Vector3(0.0, PlaytestLedgeRoom.LEDGE_HEIGHT, -6.4))


func _play_ice(room: PlaytestIceRoom) -> void:
	_check("the floor starts frozen", room.ice.is_frozen())
	await _stand(Vector3(1.0, 0.0, 3.7))
	_check("the ice hides the tape from the aim", await _aim(_deck(room.reel)) == room.ice.vessel)
	await _shot("02_light_under_the_ice")
	await _select(room.shutter_centre(), true, room.shutter.vessel)
	await _select(Vector3(1.0, 0.0, 0.5), false, room.ice.vessel)
	await _hold_transfer(func() -> bool: return not room.ice.is_frozen())
	_check("four hours melt the floor", not room.ice.is_frozen())
	_check("the shutter is still shut", not room.shutter.is_open())
	await _seconds(1.2)
	_look_at(_deck(room.reel))
	await _seconds(0.3)
	await _shot("03_melted")
	await _basin_steps()
	await _stand(Vector3(1.0, 0.0, 3.7))
	await _select(_deck(room.reel), false, room.reel.vessel)
	await _hold_transfer(room.shutter.is_open)
	_check("the tape opens the shutter", room.shutter.is_open())
	_look_at(room.shutter.global_position + Vector3.UP * 1.0)
	await _seconds(1.2)
	await _shot("04_open_but_no_floor")
	# Give the ice some of its youth back, once from the bottom of the basin.
	await _stand(Vector3(2.0, 0.0, 3.7))
	await _select(Vector3(1.0, -PlaytestIceRoom.BASIN_DEPTH + 0.06, 0.0), true, room.ice.vessel)
	await _select(room.clock.global_position, false, room.clock.vessel)
	await _stand(Vector3(1.0, -PlaytestIceRoom.BASIN_DEPTH, 0.0))
	await _hold_transfer(Callable())
	_check("an hour back freezes the floor again", room.ice.is_frozen())
	_check("the shutter stays open", room.shutter.is_open())
	await _seconds(0.4)
	_values["lifted_to_m"] = snappedf(_player.global_position.y, 0.001)
	_check("freezing water lifts the wearer onto it", _player.global_position.y > -0.06)
	await _stand(Vector3(0.0, 0.0, 4.6))
	_look_at(room.shutter.global_position + Vector3.UP * 1.0)
	await _seconds(0.9)
	await _shot("05_refrozen")
	await _stand(Vector3(0.0, 0.0, 4.0))


## Drops into the melted basin and walks back up its steps.
func _basin_steps() -> void:
	await _stand(Vector3(0.0, 0.2, 2.4))
	await _seconds(0.6)
	var low: float = _player.global_position.y
	_check("without the ice there is no way across", low < -PlaytestIceRoom.BASIN_DEPTH + 0.2)
	_player.set_look(90.0, 0.0)
	_hold(&"move_forward")
	await _until(func() -> bool: return _player.global_position.y > -0.08, 5.0)
	_let_go(&"move_forward")
	_values["steps_reach_m"] = snappedf(_player.global_position.y, 0.001)
	_check("the steps lead back out", _player.global_position.y > -0.08)


## Runs at the gap in the parapet and jumps whenever it stands on something; returns the
## height of the feet at the end.
func _climb() -> float:
	await _stand(Vector3(-1.95, 0.0, -2.0))
	_player.set_look(0.0, -10.0)
	_hold(&"move_forward")
	var elapsed: float = 0.0
	while elapsed < 3.5 and _player.global_position.y < PlaytestLedgeRoom.LEDGE_HEIGHT - 0.03:
		await _physics_frames(1)
		elapsed += 1.0 / Engine.physics_ticks_per_second
		if _player.is_on_floor() and _player.global_position.z < -3.3:
			_player.run_command(PlayerInput.Command.JUMP)
	await _seconds(0.12)
	_let_go(&"move_forward")
	await _seconds(0.4)
	return _player.global_position.y


func _walk_out() -> void:
	_player.set_look(0.0, 0.0)
	_hold(&"move_forward")
	var walked: float = await _until(func() -> bool: return _hall.is_objective_done(&"exit"), 13.0)
	_let_go(&"move_forward")
	_values["walk_out_s"] = snappedf(walked, 0.01)
	_check("the way out can be walked", _hall.is_objective_done(&"exit"))
	await _shot("07_left")


func _reset(total: int) -> void:
	await _stand(_hall.spawn)
	_hold(&"reset_room")
	await _seconds(PlayerController.RESET_HOLD_S + 0.3)
	_let_go(&"reset_room")
	await _seconds(0.6)
	_check("R shuts the way out again", not _hall.is_objective_done(&"open_shutter"))
	_check("R keeps the room total", _hall.ledger.total_ms() == total)


## Aims at [param point], fires the past or future emitter and checks what it took.
func _select(point: Vector3, past: bool, expected: TimeVessel) -> void:
	await _aim(point)
	var command: PlayerInput.Command = (
		PlayerInput.Command.SELECT_PAST if past else PlayerInput.Command.SELECT_FUTURE
	)
	_player.run_command(command)
	await _seconds(0.12)
	var got: TimeVessel = _tool.past_target if past else _tool.future_target
	_check("%s takes %s" % ["left" if past else "right", expected.display_name()], got == expected)


## Turns to [param point] and returns the registered object the aim ray finds there.
func _aim(point: Vector3) -> TimeVessel:
	_look_at(point)
	await _physics_frames(3)
	return _player.probe().focused_vessel


## Holds F until [param goal] is true or the transfer stops by itself.
func _hold_transfer(goal: Callable) -> void:
	_hold(&"transfer")
	_player.run_command(PlayerInput.Command.TRANSFER_PRESS)
	await _physics_frames(3)
	_check("holding F starts a transfer", _tool.is_transferring())
	var held: float = await _until(
		func() -> bool:
			var reached: bool = goal.is_valid() and goal.call()
			return reached or not _tool.is_transferring(),
		MAX_HOLD_S
	)
	_let_go(&"transfer")
	await _physics_frames(3)
	_values["hold_%d_s" % _values.size()] = snappedf(held, 0.01)


func _stand(at: Vector3) -> void:
	_player.teleport(Transform3D(Basis.IDENTITY, at))
	await _seconds(0.3)


func _until(done: Callable, limit_s: float) -> float:
	var elapsed: float = 0.0
	while elapsed < limit_s:
		var finished: bool = done.call()
		if finished:
			break
		await _physics_frames(1)
		elapsed += 1.0 / Engine.physics_ticks_per_second
	return elapsed


static func _deck(reel: PlaytestReel) -> Vector3:
	return reel.global_position + Vector3.UP * 0.86


static func _locker_centre(room: PlaytestLedgeRoom) -> Vector3:
	return room.locker.visual.to_global(Vector3(PlaytestLocker.WIDTH * 0.5, 0.9, -0.1))


func _look_at(point: Vector3) -> void:
	var direction: Vector3 = point - _player.camera().global_position
	var flat: float = Vector2(direction.x, direction.z).length()
	_player.set_look(
		rad_to_deg(atan2(-direction.x, -direction.z)), rad_to_deg(atan2(direction.y, flat))
	)


func _hold(action: StringName) -> void:
	_held[action] = true
	Input.action_press(action)


func _let_go(action: StringName) -> void:
	_held.erase(action)
	Input.action_release(action)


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
	image.save_png(_out_dir.path_join(shot_name + ".png"))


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
		"stage": String(_hall.stage_id),
		"checks": _checks,
		"passed": _checks.size() - failed,
		"failed": failed,
		"values": _values,
		"fps_at_shots": _fps,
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
