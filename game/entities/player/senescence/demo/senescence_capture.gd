extends Node
## Capture and measurement driver for the senescence demo. Renders the demo room into an
## off-screen viewport of a fixed size, so the pictures do not depend on the window.
##
## [codeblock]
## godot --path game --rendering-driver vulkan --position -20000,200 --resolution 640x360 \
##       --fixed-fps 60 --disable-vsync res://tests/visual/scenes/senescence_capture.tscn -- \
##       --mode=stills --out-dir=C:/abs/dir [--size=1920x1080]
## [/codeblock]
## Modes: [code]stills[/code] saves the view at 31, 45, 60, 75 and 90; [code]strip[/code]
## saves a contact sheet of a rapid ageing from 31 to 80 in 2.5 s; [code]perf[/code] prints
## the GPU time of the viewport with the effect off and at full strength;
## [code]options[/code] saves the view at 90 under each accessibility option.
## Exit codes: 0 done, 2 bad arguments, 3 no renderer.

const DEMO_SCENE: String = "res://tests/visual/scenes/senescence_demo.tscn"
const STILL_AGES: Array[float] = [31.0, 45.0, 60.0, 75.0, 90.0]
const SETTLE_FRAMES: int = 50
const STRIP_SECONDS: float = 2.5
const STRIP_TO_AGE: float = 80.0
const STRIP_TIMES: Array[float] = [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 2.8, 3.2, 4.5]
const PERF_FRAMES: int = 180
const PERF_ROUNDS: int = 3

var _mode: String = "stills"
var _out_dir: String = ""
var _size: Vector2i = Vector2i(1920, 1080)
var _viewport: SubViewport
var _demo: SenescenceDemo


func _ready() -> void:
	if not _parse(OS.get_cmdline_user_args()):
		printerr(
			"senescence_capture: usage: -- --mode=stills|strip|perf|options --out-dir=<abs dir>"
		)
		get_tree().quit(2)
		return
	if DisplayServer.get_name() == "headless":
		printerr("senescence_capture: needs a renderer; run without --headless")
		get_tree().quit(3)
		return
	_viewport = SubViewport.new()
	_viewport.size = _size
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	add_child(_viewport)
	var packed: PackedScene = load(DEMO_SCENE) as PackedScene
	_demo = packed.instantiate() as SenescenceDemo
	_demo.sweep = false
	_viewport.add_child(_demo)
	var view: TextureRect = TextureRect.new()
	view.texture = _viewport.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	@warning_ignore("missing_await")
	_run()


func _run() -> void:
	match _mode:
		"stills":
			await _stills()
		"strip":
			await _strip()
		"options":
			await _options()
		"perf":
			await _perf()
		"debug":
			_demo.controller.debug_view = true
			_demo.age_years = 75.0
			_demo.controller.snap()
			await _frames(10)
			var image: Image = await _grab()
			image.save_jpg(_out_dir.path_join("debug_75.jpg"), 0.9)
	print("senescence_capture: %s done, engine_errors=%d" % [_mode, Log.engine_error_count()])
	get_tree().quit(0 if Log.engine_error_count() == 0 else 1)


func _stills() -> void:
	for age: float in STILL_AGES:
		_demo.age_years = age
		_demo.controller.snap()
		await _frames(SETTLE_FRAMES)
		var image: Image = await _grab()
		image.save_jpg(_out_dir.path_join("age_%d.jpg" % roundi(age)), 0.9)
		print(
			(
				"senescence_capture: age %d eye %.3f m pitch %.1f deg fov x%.3f"
				% [
					roundi(age),
					_demo.controller.eye_height_m,
					_demo.controller.head_pitch_deg,
					_demo.controller.fov_scale
				]
			)
		)


func _strip() -> void:
	_demo.age_years = AgeProfile.PRINT_AGE
	_demo.controller.snap()
	await _frames(SETTLE_FRAMES)
	var cell: Vector2i = Vector2i(640, 360)
	var sheet: Image = Image.create_empty(cell.x * 3, cell.y * 3, false, Image.FORMAT_RGB8)
	var elapsed: float = 0.0
	var next: int = 0
	while next < STRIP_TIMES.size():
		if elapsed >= STRIP_TIMES[next] - 0.0001:
			var image: Image = await _grab()
			image.convert(Image.FORMAT_RGB8)
			image.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
			@warning_ignore("integer_division")
			var corner: Vector2i = Vector2i(cell.x * (next % 3), cell.y * (next / 3))
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, cell), corner)
			print(
				(
					"senescence_capture: strip t=%.2f age %.1f eye %.3f blur %.2f"
					% [
						elapsed,
						_demo.controller.age_years,
						_demo.controller.eye_height_m,
						_demo.controller.vision.far_blur
					]
				)
			)
			next += 1
		await get_tree().process_frame
		elapsed += 1.0 / 60.0
		var progress: float = clampf(elapsed / STRIP_SECONDS, 0.0, 1.0)
		_demo.age_years = lerpf(AgeProfile.PRINT_AGE, STRIP_TO_AGE, progress)
	sheet.save_jpg(_out_dir.path_join("rapid_ageing_31_to_80.jpg"), 0.9)


func _options() -> void:
	var settings: SenescenceSettings = SenescenceSettings.new()
	_demo.controller.settings = settings
	_demo.age_years = AgeProfile.END_AGE
	var cases: Dictionary[String, Callable] = {
		"age_90_reduce_blur": func() -> void: settings.reduce_blur = true,
		"age_90_strength_50":
		func() -> void:
			settings.reduce_blur = false
			settings.vision_strength = 0.5,
		"age_90_fixed_height":
		func() -> void:
			settings.vision_strength = 1.0
			settings.fixed_camera_height = true,
	}
	for case_name: String in cases:
		cases[case_name].call()
		_demo.controller.snap()
		await _frames(SETTLE_FRAMES)
		var image: Image = await _grab()
		image.save_jpg(_out_dir.path_join(case_name + ".jpg"), 0.9)


func _perf() -> void:
	var viewport_rid: RID = _viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	var device: RenderingDevice = RenderingServer.get_rendering_device()
	_demo.controller.vision_effect().profile_passes = true
	var frame_best: Dictionary[String, float] = {}
	var effect_best: Dictionary[String, float] = {}
	var pass_best: Dictionary[String, float] = {}
	for round_index: int in PERF_ROUNDS:
		for age: float in [31.0, 90.0, 60.0]:
			_demo.age_years = age
			_demo.controller.snap()
			await _frames(40)
			var key: String = "age_%d" % roundi(age)
			var total: float = 0.0
			for _frame: int in PERF_FRAMES:
				await RenderingServer.frame_post_draw
				total += RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
				var passes: Dictionary[String, float] = _effect_times(device)
				var effect_ms: float = 0.0
				for pass_name: String in passes:
					effect_ms += passes[pass_name]
					_keep_lowest(pass_best, "%s %s" % [key, pass_name], passes[pass_name])
				if not passes.is_empty():
					_keep_lowest(effect_best, key, effect_ms)
			var mean: float = total / float(PERF_FRAMES)
			_keep_lowest(frame_best, key, mean)
			print(
				(
					"senescence_capture: perf round %d %s frame gpu mean %.3f ms, effect min %.3f ms"
					% [round_index, key, mean, _lowest(effect_best, key)]
				)
			)
	for pass_key: String in pass_best:
		print("senescence_capture: perf pass %s min %.3f ms" % [pass_key, pass_best[pass_key]])
	print(
		(
			(
				"senescence_capture: perf %dx%d best of %d: frame %.3f ms at 31 (effect off), "
				+ "effect %.3f ms at 60, %.3f ms at 90"
			)
			% [
				_size.x,
				_size.y,
				PERF_ROUNDS,
				_lowest(frame_best, "age_31"),
				_lowest(effect_best, "age_60"),
				_lowest(effect_best, "age_90")
			]
		)
	)


## GPU milliseconds of each pass of the age vision effect in the last measured frame, by
## pass name (several passes of one name are added up). Empty when the effect did not run.
func _effect_times(device: RenderingDevice) -> Dictionary[String, float]:
	var times: Dictionary[String, float] = {}
	var count: int = device.get_captured_timestamps_count()
	for index: int in count - 1:
		var stamp: String = device.get_captured_timestamp_name(index)
		if not stamp.begins_with("age_vision/") or stamp == "age_vision/end":
			continue
		var took: int = (
			device.get_captured_timestamp_gpu_time(index + 1)
			- device.get_captured_timestamp_gpu_time(index)
		)
		var pass_name: String = stamp.trim_prefix("age_vision/")
		var before: float = times[pass_name] if times.has(pass_name) else 0.0
		times[pass_name] = before + float(took) / 1000000.0
	return times


static func _keep_lowest(best: Dictionary[String, float], key: String, value: float) -> void:
	if not best.has(key) or value < best[key]:
		best[key] = value


static func _lowest(best: Dictionary[String, float], key: String) -> float:
	return best[key] if best.has(key) else 0.0


func _frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _parse(arguments: PackedStringArray) -> bool:
	for argument: String in arguments:
		if argument.begins_with("--mode="):
			_mode = argument.trim_prefix("--mode=")
		elif argument.begins_with("--out-dir="):
			_out_dir = argument.trim_prefix("--out-dir=")
		elif argument.begins_with("--size="):
			var parts: PackedStringArray = argument.trim_prefix("--size=").split("x")
			if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
				return false
			_size = Vector2i(parts[0].to_int(), parts[1].to_int())
		else:
			return false
	if _mode not in ["stills", "strip", "perf", "options", "debug"]:
		return false
	if _mode != "perf":
		if not _out_dir.is_absolute_path() or _out_dir.begins_with("res://"):
			return false
		DirAccess.make_dir_recursive_absolute(_out_dir)
	return true
