class_name PlaytestWearerAutopilot
extends Node
## Plays the third training room (employee-borne, P33) by itself and checks it. At the
## print age the wearer cannot pay (the shutter as the future side is refused). Then the run
## selects only the shutter as the past side and holds F until the shutter rolls up, the
## wearer has aged by the shutter's years and the relay's close-up shows the face. Q pays
## part of it back (the wearer grows younger and the shutter seizes again), F opens it once
## more, the run walks out and R gives back the room and the years. Screenshots and a JSON
## report go to [code]--out=<dir>[/code]; quits with 0 when every check passed.

const REPORT_NAME: String = "wearer_report.json"
const YEAR_MS: int = TimeUnits.MS_PER_YEAR

var _room: PlaytestWearerRoom
var _out_dir: String = ""
var _checks: Array[Dictionary] = []
var _shots: Array[String] = []
var _values: Dictionary = {}
var _held: Dictionary[StringName, bool] = {}
var _fps: PackedFloat64Array = PackedFloat64Array()
var _notices: PackedStringArray = PackedStringArray()


func _init() -> void:
	process_physics_priority = -100


func _physics_process(_delta: float) -> void:
	for action: StringName in _held:
		if not Input.is_action_pressed(action):
			Input.action_press(action)


## Starts the run in [param room]; the run goes on over the next frames.
func run(room: PlaytestWearerRoom) -> void:
	_room = room
	_out_dir = PlaytestAutopilot._argument(
		"--out=", ProjectSettings.globalize_path("res://../build/playtest")
	)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Events.notice.connect(func(key: String, _shown_for: float) -> void: _notices.append(key))
	_play.call_deferred()


func _play() -> void:
	var tool: T01Tool = _room.player.t01()
	var wearer: WearerVessel = _room.wearer
	var total: int = _room.ledger.total_ms()
	var eye_young: float = _eye()
	await _seconds(1.2)
	await _shot("01_spawn")
	_check("셔터가 닫힌 채 시작한다", not _room.shutter.is_open())
	_check("착용자는 찍힌 나이 31세로 시작한다", is_equal_approx(wearer.age_years(), 31.0))
	_check("방에 값을 치를 비치 물품이 없다", _room.ledger.states().size() == 2)
	# At the print age the wearer has nothing to pay with.
	_look_at(_room.shutter_centre())
	await _physics_frames(2)
	_room.player.run_command(PlayerInput.Command.SELECT_FUTURE)
	await _physics_frames(2)
	_check("미래 쪽만 고르면 반대쪽은 착용자다", tool.coupled(T01Tool.SIDE_PAST) == wearer)
	_hold(&"transfer")
	await _seconds(0.8)
	_let_go(&"transfer")
	await _physics_frames(2)
	_check("찍힌 나이에서는 낼 시간이 없다", is_equal_approx(wearer.age_years(), 31.0))
	_check("그때 찍힌 나이 안내가 뜬다", _notices.has(T01Tool.NOTICE_WEARER_PRINTED))
	_room.player.run_command(PlayerInput.Command.CLEAR)
	# Rewind the shutter with the wearer's own time.
	_room.player.run_command(PlayerInput.Command.SELECT_PAST)
	await _physics_frames(2)
	_check("과거 쪽만 고르면 직원 부담이다", tool.is_self_payment())
	_check("직원 부담의 미래 쪽은 착용자다", tool.coupled(T01Tool.SIDE_FUTURE) == wearer)
	await _shot("02_selected")
	_hold(&"transfer")
	await _seconds(2.6)
	_check("늙는 동안 중계기 근접 화면이 뜬다", _room.face_cut.is_showing())
	await _shot("03_ageing_closeup")
	var waited: float = 0.0
	while not _room.is_objective_done(&"open_shutter") and waited < 14.0:
		await _seconds(0.1)
		waited += 0.1
	_let_go(&"transfer")
	_values["seconds_to_open"] = waited + 2.6
	await _seconds(0.5)
	_values["age_after_opening"] = wearer.age_years()
	_check("셔터가 올라간다", _room.is_objective_done(&"open_shutter"))
	_check("착용자가 셔터의 햇수만큼 늙는다", wearer.age_years() >= 31.0 + 26.9)
	_check("방의 총량이 그대로다", _room.ledger.total_ms() == total)
	await _seconds(1.0)
	var eye_old: float = _eye()
	_values["eye_height_31"] = eye_young
	_values["eye_height_after"] = eye_old
	_check("늙은 만큼 눈높이가 내려간다", eye_old < eye_young - 0.03)
	await _shot("04_opened_aged")
	await _seconds(2.5)
	_check("손을 떼고 잠시 뒤 근접 화면이 빠진다", not _room.face_cut.is_showing())
	await _shot("05_aged_first_person")
	await _pay_back(tool, wearer, total)
	await _walk_out()
	# R: the room's books, with the wearer's years, go back to the start.
	_hold(&"reset_room")
	await _seconds(PlayerController.RESET_HOLD_S + 0.4)
	_let_go(&"reset_room")
	await _seconds(1.5)
	_check("R은 착용자의 나이도 되돌린다", is_equal_approx(wearer.age_years(), 31.0))
	_check("R은 셔터도 되돌린다", not _room.shutter.is_open())
	_check("R 뒤에도 총량이 그대로다", _room.ledger.total_ms() == total)
	await _shot("08_after_reset")
	_finish()


## Q turns the coupling round: the wearer pays years back into the shutter, grows younger
## and the shutter seizes again; F with the sides turned back opens it once more.
func _pay_back(tool: T01Tool, wearer: WearerVessel, total: int) -> void:
	var before: float = wearer.age_years()
	_look_at(_room.shutter_centre())
	_room.player.run_command(PlayerInput.Command.SWAP)
	await _physics_frames(2)
	_check("Q는 셔터를 미래 쪽으로 넘긴다", tool.future_target == _room.shutter.vessel)
	_hold(&"transfer")
	await _seconds(1.8)
	await _shot("06_paying_back_closeup")
	_let_go(&"transfer")
	await _seconds(0.3)
	_values["age_after_paying_back"] = wearer.age_years()
	_check("직원 부담으로 내면 착용자가 젊어진다", wearer.age_years() < before - 2.0)
	_check("셔터가 다시 녹슬어 붙는다", not _room.is_objective_done(&"open_shutter"))
	_check("내도 총량이 그대로다", _room.ledger.total_ms() == total)
	_room.player.run_command(PlayerInput.Command.SWAP)
	_hold(&"transfer")
	var waited: float = 0.0
	while not _room.is_objective_done(&"open_shutter") and waited < 10.0:
		await _seconds(0.1)
		waited += 0.1
	_let_go(&"transfer")
	await _seconds(0.4)
	_check("다시 되감으면 셔터가 또 올라간다", _room.is_objective_done(&"open_shutter"))
	_room.player.run_command(PlayerInput.Command.CLEAR)
	await _seconds(2.8)


func _walk_out() -> void:
	_room.player.set_look(0.0, 0.0)
	_hold(&"move_forward")
	var walked: float = 0.0
	while not _room.is_objective_done(&"exit") and walked < 14.0:
		await _seconds(0.1)
		walked += 0.1
	_let_go(&"move_forward")
	_values["seconds_to_walk_out"] = walked
	_values["walk_speed_aged"] = _room.player.feel.walk_speed
	await _seconds(0.4)
	_check("늙은 몸으로도 셔터 너머로 나간다", _room.is_objective_done(&"exit"))
	_room.player.set_look(180.0, -2.0)
	await _seconds(0.5)
	await _shot("07_corridor_back")


func _eye() -> float:
	return _room.player.camera().global_position.y - _room.player.global_position.y


func _hold(action: StringName) -> void:
	_held[action] = true
	Input.action_press(action)


func _let_go(action: StringName) -> void:
	_held.erase(action)
	Input.action_release(action)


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
		"scene": "res://stages/playtest/playtest_wearer.tscn",
		"godot": Engine.get_version_info()["string"],
		"renderer": RenderingServer.get_video_adapter_name(),
		"checks": _checks,
		"passed": _checks.size() - failed,
		"failed": failed,
		"values": _values,
		"notices": _notices,
		"fps_at_shots": _fps,
		"arguments": OS.get_cmdline_user_args(),
		"screenshots": _shots,
	}
	var file: FileAccess = FileAccess.open(_out_dir.path_join(REPORT_NAME), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	Log.info(
		&"playtest", "wearer autopilot: %d passed, %d failed" % [_checks.size() - failed, failed]
	)
	get_tree().quit(0 if failed == 0 else 1)
