extends Node
## Frame-time benchmark of the look-development room. Run on a hidden desktop with v-sync off:
## [codeblock]
## tools\hidden.ps1 <godot console exe> --path game --rendering-driver vulkan \
##       --resolution 1280x720 --disable-vsync \
##       res://tests/visual/scenes/lookdev_bench.tscn -- --tier=default --frames=600
## [/codeblock]
## Warms up (pipeline compilation, reflection probe), then measures every frame's wall time
## and the root viewport's measured CPU and GPU render time, prints min / p05 / median / p95 /
## p99 and quits. The low end matters when another program shares the GPU: the median then
## includes the time this process waited for it. A busy CPU matters just as much on an
## integrated GPU, which shares its power budget: compare runs only on a calm machine.
## Budget: 16.7 ms at 1280x720 on the Default tier.
## [br][br]
## With [code]--costs[/code] it instead prints what each feature costs: every feature is
## switched off in turn, always next to a fresh measurement of the full room, and the median
## difference over several rounds is printed (so clock and temperature drift cancel out).

const WARMUP_FRAMES: int = 240
## Rounds, settling frames and measured frames of the cost breakdown.
const COST_ROUNDS: int = 7
const COST_SETTLE: int = 8
const COST_FRAMES: int = 30

var _tier: int = 1
var _frames: int = 600
var _frame_ms: PackedFloat64Array = []
var _gpu_ms: PackedFloat64Array = []
var _cpu_ms: PackedFloat64Array = []
var _costs: bool = false
var _room: Node


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--tier="):
			_tier = _parse_tier(argument.trim_prefix("--tier="))
		elif argument.begins_with("--frames="):
			_frames = maxi(argument.trim_prefix("--frames=").to_int(), 60)
		elif argument == "--costs":
			_costs = true
	var room: Node = (
		(load("res://tests/visual/scenes/lookdev_room.tscn") as PackedScene).instantiate()
	)
	room.set(&"tier", _tier)
	add_child(room)
	_room = room
	var viewport: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	if _costs:
		@warning_ignore("missing_await")
		_measure_costs()
	else:
		@warning_ignore("missing_await")
		_measure(viewport)


## The tier called [param text]: its number or its name in any case. An unknown one ends the run,
## so that a typo cannot be measured as the Low tier.
func _parse_tier(text: String) -> int:
	if text.is_valid_int() and Quality.Tier.values().has(text.to_int()):
		return text.to_int()
	if Quality.Tier.has(text.to_upper()):
		return Quality.Tier[text.to_upper()]
	push_error("lookdev_bench: unknown tier '%s'" % text)
	get_tree().quit(1)
	return Quality.Tier.DEFAULT


func _measure(viewport: RID) -> void:
	for i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	var last: int = Time.get_ticks_usec()
	for i: int in _frames:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		_frame_ms.append(float(now - last) / 1000.0)
		last = now
		_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		_cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
	# The window size, not the visible rect: with the project's stretch mode the visible rect
	# is always the 1920 x 1080 base size.
	var size: Vector2i = get_window().size
	var lines: int = roundi(float(size.y) * get_viewport().scaling_3d_scale)
	print(
		(
			"BENCH tier=%s window=%dx%d buffer_3d_lines=%d frames=%d"
			% [Quality.Tier.find_key(_tier), size.x, size.y, lines, _frames]
		)
	)
	print("BENCH frame_ms min=%.2f p05=%.2f median=%.2f p95=%.2f p99=%.2f" % _stats(_frame_ms))
	print("BENCH gpu_ms min=%.2f p05=%.2f median=%.2f p95=%.2f p99=%.2f" % _stats(_gpu_ms))
	print("BENCH cpu_render_ms min=%.2f p05=%.2f median=%.2f p95=%.2f p99=%.2f" % _stats(_cpu_ms))
	print(
		(
			"BENCH draw_calls=%d primitives=%d"
			% [
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			]
		)
	)
	get_tree().quit(0)


## What can be switched off: name -> callable taking true (on) or false (off).
func _features() -> Dictionary[String, Callable]:
	var view: Viewport = get_viewport()
	var env: Environment = (_room.get_node(^"WorldEnvironment") as WorldEnvironment).environment
	var out: Dictionary[String, Callable] = {
		"ssao": func(on: bool) -> void: env.ssao_enabled = on,
		"glow": func(on: bool) -> void: env.glow_enabled = on,
		"volumetric_fog": func(on: bool) -> void: env.volumetric_fog_enabled = on,
		"adjustment": func(on: bool) -> void: env.adjustment_enabled = on,
		"fxaa":
		func(on: bool) -> void:
			view.screen_space_aa = (
				Viewport.SCREEN_SPACE_AA_FXAA if on else Viewport.SCREEN_SPACE_AA_DISABLED
			),
		"lightmap_bicubic":
		func(on: bool) -> void: RenderingServer.lightmaps_set_bicubic_filter(on),
	}
	for path: String in [
		"Mirror/PlanarMirror",
		"RoomProbe",
		"LightmapGI",
		"Lights/CorridorKey",
		"Lights/ExhibitKey",
		"PostOverlay",
		"Effects/Dust",
		"Effects/ShaftHaze",
		"Props",
	]:
		var node: Node = _room.get_node(NodePath(path))
		out[path] = func(on: bool) -> void: node.set(&"visible", on)
	return out


func _measure_costs() -> void:
	var features: Dictionary[String, Callable] = _features()
	for i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	var full: PackedFloat64Array = []
	var saved: Dictionary[String, PackedFloat64Array] = {}
	for round_index: int in COST_ROUNDS:
		for feature: String in features:
			var before: float = await _median_frame()
			features[feature].call(false)
			var without: float = await _median_frame()
			features[feature].call(true)
			full.append(before)
			var list: PackedFloat64Array = saved.get(feature, PackedFloat64Array())
			list.append(before - without)
			saved[feature] = list
	print("COST tier=%s full room median=%.2f ms" % [Quality.Tier.find_key(_tier), _stats(full)[2]])
	for feature: String in saved:
		var s: Array[float] = _stats(saved[feature])
		print("COST %-22s %6.2f ms  (rounds %.2f .. %.2f)" % [feature, s[2], s[0], s[4]])
	get_tree().quit(0)


func _median_frame() -> float:
	for i: int in COST_SETTLE:
		await get_tree().process_frame
	var times: PackedFloat64Array = []
	var last: int = Time.get_ticks_usec()
	for i: int in COST_FRAMES:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
	return _stats(times)[2]


static func _stats(values: PackedFloat64Array) -> Array[float]:
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	return [
		sorted[0],
		sorted[int(n * 0.05)],
		sorted[n >> 1],
		sorted[mini(n - 1, int(n * 0.95))],
		sorted[mini(n - 1, int(n * 0.99))],
	]
