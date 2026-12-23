extends Node
## Captures and measures the menus over their real backgrounds: the title over the frozen
## street, the moment after 출근, the settings form, and the pause slip over a play-test room.
##
## [codeblock]
## powershell -File tools/hidden.ps1 .tools/godot/Godot_v4.8-stable_win64_console.exe \
##       --path game --windowed --rendering-driver vulkan --resolution 1920x1080 \
##       res://tests/visual/scenes/title_demo.tscn -- --size=1920x1080 --shots=C:/abs/dir
## [/codeblock]
## [code]hidden.ps1[/code] keeps the window off the desktop in use.
## Arguments: [code]--shots=<dir>[/code] saves PNGs; [code]--only=title,run,settings,pause,
## touch,still[/code] picks some of them; [code]--locale=en[/code]; [code]--tier=0..2[/code];
## [code]--bench=<seconds>[/code] prints frame times of the title instead.
## [code]touch[/code] reaches every thing in the street with the keyboard focus and captures it.
## [code]still[/code] is the street alone at the window's size, camera at rest: the key art.

const Room := preload("res://tests/visual/scenes/ui_demo_room.gd")
const TITLE: String = "res://ui/menus/title.tscn"
const PAUSE: String = "res://ui/menus/pause.tscn"
const GAME_ROOM: String = "res://stages/playtest/playtest_room.tscn"
const SETTINGS_FILE: String = "user://title_demo_settings.cfg"
## Seconds after 출근 at which the moment is captured.
const RUN_SHOTS: Array[float] = [0.10, 0.22, 0.40, 0.62]

var _shots_dir: String = ""
var _only: PackedStringArray = ["title", "run", "settings", "pause"]
var _bench_s: float = 0.0
var _saved_settings_path: String = ""


func _ready() -> void:
	var tier: int = 1
	var locale: String = "ko"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_shots_dir = argument.trim_prefix("--shots=")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--bench="):
			_bench_s = argument.trim_prefix("--bench=").to_float()
		elif argument.begins_with("--tier="):
			tier = argument.trim_prefix("--tier=").to_int()
		elif argument.begins_with("--locale="):
			locale = argument.trim_prefix("--locale=")
	Room.fit_window(get_window())
	_saved_settings_path = Settings.file_path
	Settings.file_path = SETTINGS_FILE
	Settings.reset_to_defaults()
	Settings.set_value(&"interface", &"locale", locale)
	Settings.set_value(&"video", &"quality_tier", tier)
	@warning_ignore("missing_await")  # Fire and forget: it ends with quit().
	_run()


func _exit_tree() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	Settings.file_path = _saved_settings_path


func _run() -> void:
	if _bench_s > 0.0:
		await _bench()
	else:
		if _only.has("still"):
			await _still()
		if _only.has("title") or _only.has("run") or _only.has("settings"):
			await _title_shots()
		if _only.has("touch"):
			await _touch_shots()
		if _only.has("pause"):
			await _pause_shots()
	get_tree().quit(0)


func _title_shots() -> void:
	var title: TitleMenu = _open_title()
	await _seconds(1.0)
	if _only.has("title"):
		await _shoot("title")
	if _only.has("settings"):
		title.choose(TitleMenu.Item.SETTINGS)
		await _seconds(1.2)
		await _shoot("settings")
		title.settings_menu().close()
		await _seconds(0.4)
	if _only.has("run"):
		title.choose(TitleMenu.Item.START)
		var at: float = 0.0
		for moment: float in RUN_SHOTS:
			await _seconds(moment - at)
			at = moment
			await _shoot("run_%03dms" % roundi(moment * 1000.0))
	title.queue_free()


func _touch_shots() -> void:
	var title: TitleMenu = _open_title()
	await _seconds(0.8)
	var at: Array[float] = [1.3, 0.7, 0.35, 0.8, 2.0, 0.15, 0.7]
	for thing: int in TitleScene.Spot.size():
		title.spot(thing as TitleScene.Spot).grab_focus()
		await _seconds(at[thing])
		var spot_name: String = TitleScene.Spot.keys()[thing]
		await _shoot("touch_%s" % spot_name.to_lower())
	title.queue_free()


func _pause_shots() -> void:
	var room: Node = (load(GAME_ROOM) as PackedScene).instantiate()
	add_child(room)
	await _seconds(2.5)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var pause: PauseMenu = (load(PAUSE) as PackedScene).instantiate() as PauseMenu
	layer.add_child(pause)
	await _seconds(0.8)
	await _shoot("pause")


## The street as the title shows it, without the title.
func _still() -> void:
	var title: TitleMenu = _open_title()
	var slot: SubViewport = title.background_viewport()
	var scene: TitleScene = slot.get_child(0) as TitleScene
	scene.hold_still = true
	var picture: CanvasItem = title.get_node(^"BackgroundSlot") as CanvasItem
	(picture.material as ShaderMaterial).set_shader_parameter(&"shade", 0.0)
	for part: Node in title.get_children():
		if part is CanvasItem and part != picture:
			(part as CanvasItem).visible = false
	await _seconds(0.3)
	scene.apply_tier(TitleScene.Tier.HIGH)
	slot.msaa_3d = Viewport.MSAA_8X
	await _seconds(0.5)
	await _shoot("still")
	title.queue_free()


func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var title: TitleMenu = _open_title()
	var slot: SubViewport = title.background_viewport()
	RenderingServer.viewport_set_measure_render_time(slot.get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await _seconds(3.0)
	var times: PackedFloat64Array = []
	var slot_gpu: float = 0.0
	var ui_gpu: float = 0.0
	var before: int = Time.get_ticks_usec()
	var end: int = before + int(_bench_s * 1e6)
	while before < end:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		times.append((now - before) / 1000.0)
		before = now
		slot_gpu += RenderingServer.viewport_get_measured_render_time_gpu(slot.get_viewport_rid())
		ui_gpu += RenderingServer.viewport_get_measured_render_time_gpu(
			get_viewport().get_viewport_rid()
		)
	times.sort()
	var total: float = 0.0
	for time: float in times:
		total += time
	var count: int = times.size()
	print(
		(
			(
				"title_bench: window=%s tier=%d frames=%d mean=%.2fms median=%.2fms p95=%.2fms"
				+ " p99=%.2fms fps=%.1f gpu_scene=%.2fms gpu_interface=%.2fms"
			)
			% [
				get_window().size,
				Settings.get_int(&"video", &"quality_tier"),
				count,
				total / count,
				times[int(count * 0.5)],
				times[int(count * 0.95)],
				times[int(count * 0.99)],
				1000.0 * count / total,
				slot_gpu / count,
				ui_gpu / count,
			]
		)
	)


func _open_title() -> TitleMenu:
	var title: TitleMenu = (load(TITLE) as PackedScene).instantiate() as TitleMenu
	add_child(title)
	title.row(TitleMenu.Item.CONTINUE).disabled = true
	title.focus_first()
	return title


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(maxf(seconds, 0.001)).timeout


func _shoot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if _shots_dir.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	var path: String = (
		"%s/%s_%dx%d.png" % [_shots_dir, shot_name, image.get_width(), image.get_height()]
	)
	image.convert(Image.FORMAT_RGB8)
	if image.save_png(path) != OK:
		printerr("title_demo: cannot write ", path)
	else:
		print("title_demo: saved ", path)
