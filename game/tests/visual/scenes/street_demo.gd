extends Node3D
## Close looks at the frozen street, and what each of them costs.
##
## [codeblock]
## powershell -File tools/hidden.ps1 .tools/godot/Godot_v4.8-stable_win64_console.exe \
##       --path game --windowed --rendering-driver vulkan --resolution 1280x720 \
##       res://tests/visual/scenes/street_demo.tscn -- --shots=C:/abs/dir
## [/codeblock]
## Arguments: [code]--shots=<dir>[/code] saves a PNG of every view; [code]--only=shop,car[/code]
## picks some; [code]--balanced[/code] uses that preset instead of High; [code]--bench[/code]
## adds the median frame, graphics and processor times of each view to street.json.

## Eye and target of each view, in metres.
const VIEWS: Dictionary[String, Array] = {
	"wide": [Vector3(8.0, 1.65, 2.0), Vector3(-40.0, 5.0, -1.0)],
	"shops": [Vector3(-22.0, 1.75, 11.2), Vector3(-34.0, 2.3, 17.0)],
	"window": [Vector3(-30.0, 1.7, 13.2), Vector3(-31.5, 1.9, 17.0)],
	"signs": [Vector3(30.0, 1.7, 11.4), Vector3(16.0, 6.5, 17.0)],
	"across": [Vector3(-24.0, 1.7, 11.0), Vector3(-44.0, 4.0, -16.0)],
	"cars": [Vector3(80.0, 1.6, -1.5), Vector3(72.0, 0.8, 2.4)],
	"kiosk": [Vector3(11.5, 1.65, 9.6), Vector3(15.5, 1.5, 13.6)],
	"tree": [Vector3(-62.0, 1.7, 9.6), Vector3(-72.0, 3.4, 13.0)],
	"people": [Vector3(-3.0, 1.62, 5.6), Vector3(0.4, 1.35, 0.0)],
	"crowd": [Vector3(6.5, 1.62, 3.0), Vector3(0.0, 1.3, 0.5)],
	"truck": [Vector3(82.5, 1.65, -1.2), Vector3(77.5, 1.1, -2.6)],
	"bureau": [Vector3(-3.0, 1.65, 8.0), Vector3(1.0, 9.0, -16.0)],
	"roofs": [Vector3(-10.0, 24.0, 2.0), Vector3(-60.0, 9.0, 14.0)],
}

var _camera: Camera3D
var _out: String = ""
var _only: PackedStringArray = PackedStringArray()
var _bench: bool = false
var _tier: PlaytestDressing.Quality = PlaytestDressing.Quality.HIGH


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_out = argument.trim_prefix("--shots=")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",")
		elif argument == "--bench":
			_bench = true
		elif argument == "--balanced":
			_tier = PlaytestDressing.Quality.BALANCED
	var surface: ExteriorSurface = ExteriorSurface.new()
	surface.name = "Surface"
	surface.build_collision = false
	add_child(surface)
	_camera = Camera3D.new()
	_camera.fov = 70.0
	add_child(_camera)
	_camera.make_current()
	PlaytestAir.film(self)
	PlaytestDressing.sharpen(get_viewport(), _tier, Viewport.MSAA_2X)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	@warning_ignore("missing_await")  # Fire and forget: it ends with quit().
	_run(surface)


func _run(surface: ExteriorSurface) -> void:
	var report: Dictionary = {"stats": surface.stats(), "median_ms": {}, "gpu_ms": {}, "cpu_ms": {}}
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
	for view: String in VIEWS:
		if not _only.is_empty() and not _only.has(view):
			continue
		var eye: Vector3 = VIEWS[view][0]
		var target: Vector3 = VIEWS[view][1]
		_camera.look_at_from_position(eye, target)
		for _frame: int in 12:
			await get_tree().process_frame
		if _bench:
			var cost: PackedFloat64Array = await _cost()
			report["median_ms"][view] = cost[0]
			report["gpu_ms"][view] = cost[1]
			report["cpu_ms"][view] = cost[2]
		if not _out.is_empty():
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_out.path_join(view + ".png"))
	print(JSON.stringify(report))
	if not _out.is_empty():
		var file: FileAccess = FileAccess.open(_out.path_join("street.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	get_tree().quit(0)


## Medians over 60 frames: the time from frame to frame, and what the graphics chip and the
## processor spent on drawing. The last two suffer less from other programs.
func _cost() -> PackedFloat64Array:
	var target: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(target, true)
	var series: Array[PackedFloat64Array] = [
		PackedFloat64Array(), PackedFloat64Array(), PackedFloat64Array()
	]
	var last: int = Time.get_ticks_usec()
	for _frame: int in 60:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		series[0].append((now - last) / 1000.0)
		series[1].append(RenderingServer.viewport_get_measured_render_time_gpu(target))
		series[2].append(RenderingServer.viewport_get_measured_render_time_cpu(target))
		last = now
	var out: PackedFloat64Array = PackedFloat64Array()
	for times: PackedFloat64Array in series:
		times.sort()
		out.append(snappedf(times[times.size() >> 1], 0.1))
	return out
