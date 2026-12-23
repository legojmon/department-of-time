class_name PlaytestSurface
extends Node3D
## 지상 16:47 on foot (C28): the frozen avenue in front of the Bureau ([ExteriorSurface]) with
## the player, the T-01 and the wearer's ageing body, to walk and look around. Nothing here
## can be traded yet; the brass port on the lamppost is the one coloured thing.
## [br][br]
## With the user argument [code]--autopilot[/code] it visits the spawn points, walks across
## the crossing, saves screenshots and [code]surface_report.json[/code] to
## [code]--out=<dir>[/code], and quits with 0 when every check passed.

const PLAYER_SCENE: PackedScene = preload("res://entities/player/player.tscn")
const REPORT_NAME: String = "surface_report.json"

var surface: ExteriorSurface
var player: PlayerController
var hud: PlaytestHud
var aging: PlaytestAging

var _autopilot: bool = false
var _out_dir: String = ""
var _checks: Array[Dictionary] = []
var _shots: Array[String] = []
var _values: Dictionary = {}
var _fps: PackedFloat64Array = PackedFloat64Array()


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	surface = ExteriorSurface.new()
	surface.name = "Surface"
	surface.colour_hint_enabled = true
	add_child(surface)
	player = PLAYER_SCENE.instantiate() as PlayerController
	player.name = "Player"
	add_child(player)
	player.teleport(surface.spawn_transform(&"BureauSteps"))
	aging = PlaytestAging.new()
	aging.name = "Aging"
	add_child(aging)
	aging.bind(player)
	hud = PlaytestHud.new()
	hud.name = "Hud"
	hud.show_capture_hint = not _autopilot
	add_child(hud)
	hud.bind(player, null)
	hud.hide_basics()
	PlaytestAir.film(self)
	PlaytestSound.attach(self, player, aging, &"bed_street")
	if _autopilot:
		_out_dir = _argument("--out=", ProjectSettings.globalize_path("res://../build/surface"))
		DirAccess.make_dir_recursive_absolute(_out_dir)
		_run.call_deferred()


func _process(_delta: float) -> void:
	if player == null:
		return
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	hud.set_extra_text(
		(
			"지상 · 16:47에 멈춘 거리   나이 %d세   눈높이 %.2f m   속도 %.1f m/s"
			% [
				roundi(aging.age_years()),
				player.camera().global_position.y - player.global_position.y,
				speed
			]
		)
	)


func _input(event: InputEvent) -> void:
	if _autopilot:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F1:
		hud.toggle_controls()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"pause") and not _autopilot:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()


func _run() -> void:
	await _seconds(1.5)
	var views: Dictionary[StringName, Vector2] = {
		&"BureauSteps": Vector2(0.0, -4.0),
		&"Crossing": Vector2(0.0, -2.0),
		&"EastEnd": Vector2(0.0, 2.0),
		&"WestEnd": Vector2(0.0, 6.0),
	}
	var index: int = 1
	for spawn: StringName in views:
		player.teleport(surface.spawn_transform(spawn))
		var look: Vector2 = player.look_angles()
		player.set_look(look.x + views[spawn].x, views[spawn].y)
		await _seconds(1.0)
		await _shot("%02d_%s" % [index, String(spawn).to_snake_case()])
		index += 1
	# Walk across the crossing among the frozen crowd.
	player.teleport(surface.spawn_transform(&"Crossing"))
	await _seconds(0.5)
	var start: Vector3 = player.global_position
	Input.action_press(&"move_forward")
	var lowest: float = INF
	for _tick: int in 180:
		await get_tree().physics_frame
		if not Input.is_action_pressed(&"move_forward"):
			Input.action_press(&"move_forward")
		lowest = minf(lowest, player.global_position.y)
	Input.action_release(&"move_forward")
	await _shot("%02d_walked" % index)
	var walked: float = (
		Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	)
	_values["walked_m"] = snappedf(walked, 0.01)
	_values["lowest_feet_m"] = snappedf(lowest, 0.001)
	_values["stats"] = surface.stats()
	_check("the street can be walked (more than 5 m in 3 s)", walked > 5.0)
	_check("the street holds the player up", lowest > -0.5)
	_check("the frozen crowd stands on the crossing", surface.stats()[&"figures_on_crossing"] > 0)
	_finish()


func _check(label: String, passed: bool) -> void:
	_checks.append({"check": label, "passed": passed})
	Log.info(&"playtest", "%s %s" % ["PASS" if passed else "FAIL", label])


func _shot(shot_name: String) -> void:
	_fps.append(Engine.get_frames_per_second())
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = _out_dir.path_join(shot_name + ".png")
	if image != null and not image.is_empty() and image.save_png(path) == OK:
		_shots.append(path)


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _finish() -> void:
	var failed: int = 0
	for check: Dictionary in _checks:
		var passed: bool = check["passed"]
		if not passed:
			failed += 1
	var report: Dictionary = {
		"scene": "res://stages/playtest/playtest_surface.tscn",
		"renderer": RenderingServer.get_video_adapter_name(),
		"checks": _checks,
		"passed": _checks.size() - failed,
		"failed": failed,
		"values": _values,
		"fps_at_shots": _fps,
		"screenshots": _shots,
	}
	var file: FileAccess = FileAccess.open(_out_dir.path_join(REPORT_NAME), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	Log.info(
		&"playtest",
		"surface autopilot done: %d passed, %d failed" % [_checks.size() - failed, failed]
	)
	get_tree().quit(0 if failed == 0 else 1)


static func _argument(prefix: String, fallback: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.substr(prefix.length())
	return fallback
