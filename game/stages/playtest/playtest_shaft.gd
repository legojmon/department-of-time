class_name PlaytestShaft
extends Node3D
## The central shaft by glass cage (C28; docs/research/level-architecture.md, SL4): the
## loading screen as a reveal. The player stands in an open-topped glass lift at the ground
## floor and rides it down the Bureau's spine past the lit lobby of every department; grey
## daylight from the frozen city falls from above, the time pipes on the walls carry more and
## more colour, and the reservoir glows at the bottom. E sends the cage down or back up.
## [br][br]
## With the user argument [code]--autopilot[/code] it rides to B9 and back, saves screenshots
## and [code]shaft_report.json[/code] to [code]--out=<dir>[/code] and quits with 0 when every
## check passed.

const PLAYER_SCENE: PackedScene = preload("res://entities/player/player.tscn")
const REPORT_NAME: String = "shaft_report.json"
## The floor the ride ends at (B9, the reservoir's gallery).
const LAST_STOP: int = 9
## Seconds for the ride from G to B9.
const RIDE_S: float = 30.0
const CAGE_HALF: float = 1.8
const CAGE_HEIGHT: float = 2.6
## Seconds before the cage leaves on its own when the scene opens.
const AUTO_START_S: float = 3.0

var player: PlayerController
var hud: PlaytestHud
var aging: PlaytestAging
## The moving lift; the player rides it like any floor.
var cage: AnimatableBody3D

var _autopilot: bool = false
var _environment: Environment
var _quality: PlaytestDressing.Quality = PlaytestDressing.Quality.BALANCED
## Ride progress 0 (G) .. 1 (B9), and the direction it moves in (+1 down, -1 up, 0 stopped).
var _progress: float = 0.0
var _direction: int = 0
var _auto_start: float = AUTO_START_S
var _out_dir: String = ""
var _checks: Array[Dictionary] = []
var _shots: Array[String] = []
var _values: Dictionary = {}
var _fps: PackedFloat64Array = PackedFloat64Array()


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	_environment = _build_environment()
	PlaytestShaftKit.build_shaft(self)
	PlaytestShaftKit.build_light(self)
	_build_cage()
	_quality = PlaytestRoom._quality_from_arguments()
	_apply_quality()
	player = PLAYER_SCENE.instantiate() as PlayerController
	player.name = "Player"
	add_child(player)
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.12, 0.8)))
	player.set_look(0.0, -8.0)
	aging = PlaytestAging.new()
	aging.name = "Aging"
	add_child(aging)
	aging.bind(player, PlaytestRoom._stature_from_arguments())
	hud = PlaytestHud.new()
	hud.name = "Hud"
	hud.show_capture_hint = not _autopilot
	add_child(hud)
	hud.bind(player, null)
	hud.hide_basics()
	PlaytestAir.film(self)
	PlaytestSound.attach(self, player, aging, &"bed_shaft")
	if _autopilot:
		_auto_start = INF
		_out_dir = PlaytestAutopilot._argument(
			"--out=", ProjectSettings.globalize_path("res://../build/shaft")
		)
		DirAccess.make_dir_recursive_absolute(_out_dir)
		_run.call_deferred()


## Sends the cage down (from G) or back up (from B9); does nothing while it moves.
func call_cage() -> void:
	if _direction != 0:
		return
	_direction = 1 if _progress < 0.5 else -1


## True while the cage is moving.
func is_riding() -> bool:
	return _direction != 0


## Index of the floor the cage is at or passing (0 = G).
func current_floor() -> int:
	return clampi(roundi(-cage.global_position.y / PlaytestShaftKit.FLOOR_STEP), 0, LAST_STOP)


func _physics_process(delta: float) -> void:
	if _auto_start < INF:
		_auto_start -= delta
		if _auto_start <= 0.0:
			_auto_start = INF
			call_cage()
	if _direction == 0:
		return
	_progress = clampf(_progress + _direction * delta / RIDE_S, 0.0, 1.0)
	if _progress <= 0.0 or _progress >= 1.0:
		_direction = 0
	# Eased at both ends, so the cage starts and stops without a jolt.
	var eased: float = _progress * _progress * (3.0 - 2.0 * _progress)
	cage.position = Vector3(0.0, lerpf(0.0, PlaytestShaftKit.floor_y(LAST_STOP), eased), 0.0)


func _process(_delta: float) -> void:
	if player == null:
		return
	var depth: float = -cage.global_position.y
	var state: String = "하강 중" if _direction > 0 else ("상승 중" if _direction < 0 else "정지")
	hud.set_extra_text(
		(
			"중앙 수직갱 · 승강기 %s   %s   깊이 %.0f m   E: 승강기 호출"
			% [state, PlaytestShaftKit.FLOORS[current_floor()], depth]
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
	if key == null or not key.pressed or key.echo:
		if event.is_action_pressed(&"pause") and not _autopilot:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	match key.keycode:
		KEY_F1:
			hud.toggle_controls()
		KEY_E:
			_auto_start = INF
			call_cage()
		KEY_F3:
			_quality = (
				((_quality + 1) % PlaytestDressing.QUALITY_COUNT) as PlaytestDressing.Quality
			)
			_apply_quality()
			hud.show_quality(_quality)
		_:
			return
	get_viewport().set_input_as_handled()


## The room presets, then the shaft's own fog: thicker and longer than a room's, off on LOW.
func _apply_quality() -> void:
	PlaytestDressing.apply_quality(self, _environment, _quality)
	_environment.ssil_enabled = false
	_environment.volumetric_fog_density = (
		0.016 if _quality == PlaytestDressing.Quality.HIGH else 0.012
	)
	_environment.volumetric_fog_length = 40.0 if _quality == PlaytestDressing.Quality.HIGH else 28.0
	get_viewport().scaling_3d_scale = [0.6, 0.8, 1.0][_quality]


func _build_environment() -> Environment:
	var env: Environment = PlaytestDressing.build_environment(self)
	env.background_color = Color(0.008, 0.008, 0.01)
	env.ambient_light_energy = 0.12
	env.ssil_enabled = false
	env.volumetric_fog_density = 0.016
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_albedo = Color(0.9, 0.9, 0.92)
	env.adjustment_saturation = 1.0
	var viewport: Viewport = get_viewport()
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	viewport.scaling_3d_scale = 0.8
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	return env


## An open-topped cage of glass on a steel frame, hanging from four cables: a moving floor
## for the player (an [AnimatableBody3D], so standing on it carries the player along).
func _build_cage() -> void:
	cage = AnimatableBody3D.new()
	cage.name = "Cage"
	cage.sync_to_physics = true
	cage.collision_layer = PlaytestKit.LAYER_WORLD
	cage.collision_mask = 0
	add_child(cage)
	var steel: StandardMaterial3D = PlaytestKit.plain_material(Color(0.16, 0.16, 0.17), 0.4, 0.8)
	var deck: StandardMaterial3D = PlaytestKit.plain_material(Color(0.22, 0.22, 0.22), 0.7, 0.5)
	var glass: StandardMaterial3D = PlaytestKit.plain_material(Color(0.7, 0.8, 0.85), 0.05, 0.0)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.12
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var span: float = CAGE_HALF * 2.0
	# A steel grating: one solid collider, bars with gaps to look down the shaft through.
	_cage_part("Deck", Vector3(0.0, -0.1, 0.0), Vector3(span, 0.2, span), null, true)
	var bars: int = 15
	for bar: int in bars:
		var x: float = -CAGE_HALF + (bar + 0.5) * span / bars
		_cage_part("DeckBar%d" % bar, Vector3(x, -0.03, 0.0), Vector3(0.05, 0.06, span), deck)
	for edge: float in [-1.0, 1.0]:
		_cage_part(
			"DeckEdge",
			Vector3(0.0, -0.05, edge * (CAGE_HALF - 0.05)),
			Vector3(span, 0.1, 0.1),
			steel
		)
		_cage_part("DeckCross", Vector3(0.0, -0.06, edge * 0.6), Vector3(span, 0.08, 0.04), steel)
	for side: int in 4:
		var along_x: bool = side % 2 == 0
		var sign_value: float = -1.0 if side < 2 else 1.0
		var centre: Vector3 = (
			Vector3(0.0, CAGE_HEIGHT * 0.5, sign_value * CAGE_HALF)
			if along_x
			else Vector3(sign_value * CAGE_HALF, CAGE_HEIGHT * 0.5, 0.0)
		)
		var size: Vector3 = (
			Vector3(span, CAGE_HEIGHT, 0.04) if along_x else Vector3(0.04, CAGE_HEIGHT, span)
		)
		_cage_part("Glass%d" % side, centre, size, glass, true)
		var rail_size: Vector3 = Vector3(span, 0.06, 0.08) if along_x else Vector3(0.08, 0.06, span)
		_cage_part("TopRail%d" % side, centre + Vector3.UP * CAGE_HEIGHT * 0.5, rail_size, steel)
		_cage_part("HandRail%d" % side, centre + Vector3.DOWN * 0.25, rail_size, steel)
	for corner_x: float in [-1.0, 1.0]:
		for corner_z: float in [-1.0, 1.0]:
			var corner: Vector3 = Vector3(corner_x * CAGE_HALF, 0.0, corner_z * CAGE_HALF)
			_cage_part(
				"Post",
				corner + Vector3.UP * CAGE_HEIGHT * 0.5,
				Vector3(0.1, CAGE_HEIGHT, 0.1),
				steel
			)
			var cable: MeshInstance3D = PlaytestKit.cylinder(
				cage,
				"Cable",
				corner * 0.9 + Vector3.UP * (CAGE_HEIGHT + 90.0),
				0.025,
				180.0,
				steel,
				PlaytestKit.NO_COLLISION,
				6
			)
			cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "CageLamp"
	lamp.position = Vector3(0.0, CAGE_HEIGHT - 0.2, 0.0)
	lamp.light_color = Color(1.0, 0.9, 0.78)
	lamp.light_energy = 0.8
	lamp.omni_range = 4.5
	cage.add_child(lamp)


func _cage_part(
	part_name: String, centre: Vector3, size: Vector3, material: Material, solid: bool = false
) -> void:
	if material != null:
		PlaytestKit.box(cage, part_name, centre, size, material, PlaytestKit.NO_COLLISION)
	if not solid:
		return
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = part_name + "Shape"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = centre
	cage.add_child(shape)


func _run() -> void:
	await _seconds(1.5)
	player.set_look(0.0, 6.0)
	await _shot("01_ground_floor_lobby")
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(1.2, 0.12, -1.2)))
	player.set_look(-45.0, -55.0)
	await _seconds(0.6)
	await _shot("02_looking_down_from_g")
	var g_saturation: float = _view_saturation()
	call_cage()
	var grounded_ticks: int = 0
	var ticks: int = 0
	var worst_gap: float = 0.0
	var shots_at: Dictionary[int, String] = {3: "03_passing_b3", 6: "04_passing_b6"}
	while is_riding():
		await get_tree().physics_frame
		ticks += 1
		if player.is_on_floor():
			grounded_ticks += 1
		worst_gap = maxf(worst_gap, absf(player.global_position.y - cage.global_position.y))
		var at: int = current_floor()
		if shots_at.has(at):
			player.set_look(200.0 if at == 3 else 0.0, -10.0 if at == 3 else -30.0)
			await _shot(shots_at[at])
			shots_at.erase(at)
	await _seconds(0.6)
	player.set_look(-45.0, -62.0)
	await _seconds(0.4)
	await _shot("05_reservoir_from_b9")
	var b9_saturation: float = _view_saturation()
	player.set_look(0.0, 70.0)
	await _seconds(0.3)
	await _shot("06_daylight_above")
	_values["ride_ticks"] = ticks
	_values["grounded_share"] = snappedf(float(grounded_ticks) / maxf(ticks, 1), 0.001)
	_values["largest_feet_gap_m"] = snappedf(worst_gap, 0.001)
	_values["saturation_g"] = snappedf(g_saturation, 0.001)
	_values["saturation_b9"] = snappedf(b9_saturation, 0.001)
	_values["live_pipes_by_floor"] = range(PlaytestShaftKit.FLOORS.size()).map(
		PlaytestShaftKit.live_pipes
	)
	_check("the cage reaches B9", current_floor() == LAST_STOP)
	_check(
		"the player rides the cage down (on the deck 95% of the ride)",
		grounded_ticks > ticks * 0.95
	)
	_check("the player never leaves the cage (feet within 0.5 m of the deck)", worst_gap < 0.5)
	_check("the view down at B9 holds more colour than at G", b9_saturation > g_saturation + 0.03)
	_check(
		"live pipes multiply with depth",
		PlaytestShaftKit.live_pipes(LAST_STOP) > PlaytestShaftKit.live_pipes(1)
	)
	call_cage()
	while is_riding():
		await get_tree().physics_frame
	_check(
		"the cage brings the player back to G",
		current_floor() == 0 and player.global_position.y > -0.5
	)
	_finish()


## Mean HSV saturation of the frame, sampled on a coarse grid.
func _view_saturation() -> float:
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return 0.0
	var total: float = 0.0
	var count: int = 0
	for gy: int in 24:
		for gx: int in 40:
			var colour: Color = image.get_pixel(
				int((gx + 0.5) * image.get_width() / 40.0),
				int((gy + 0.5) * image.get_height() / 24.0)
			)
			total += colour.s * colour.v
			count += 1
	return total / count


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
		"scene": "res://stages/playtest/playtest_shaft.tscn",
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
		&"playtest", "shaft autopilot: %d passed, %d failed" % [_checks.size() - failed, failed]
	)
	get_tree().quit(0 if failed == 0 else 1)
