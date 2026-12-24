class_name ExteriorPerfProbe
extends Node3D
## Measures frame cost from a list of camera stations in an exterior environment and prints
## one line per station plus a summary, then quits.
##
## Run in a window (a headless run renders nothing) with vsync off:
## [codeblock]
## godot --path game --rendering-driver vulkan --resolution 1280x720 --disable-vsync \
##       --position -20000,200 res://tests/visual/scenes/exterior_surface_perf.tscn
## [/codeblock]
## Output lines start with [code]PERF[/code]: GPU and CPU render time of the main viewport
## (ms, median over the sample), frame time (ms, median and 95th percentile), draw calls and
## primitives of the last frame.

@export var environment_scene: PackedScene
@export var eyes: PackedVector3Array = PackedVector3Array()
@export var targets: PackedVector3Array = PackedVector3Array()
@export var warmup_frames: int = 90
@export var sample_frames: int = 240
@export_range(20.0, 110.0, 0.1) var fov: float = 75.0
@export var setup: Dictionary = {}

var _camera: Camera3D
var _station: int = 0
var _frame: int = 0
var _gpu: PackedFloat32Array = PackedFloat32Array()
var _cpu: PackedFloat32Array = PackedFloat32Array()
var _frame_ms: PackedFloat32Array = PackedFloat32Array()
var _last_usec: int = 0
var _worst_frame: float = 0.0
var _worst_gpu: float = 0.0


func _ready() -> void:
	var environment: Node3D = environment_scene.instantiate() as Node3D
	for property: String in setup:
		environment.set(property, setup[property])
	add_child(environment)
	_camera = Camera3D.new()
	_camera.fov = fov
	_camera.near = 0.08
	_camera.far = 6000.0
	add_child(_camera)
	_camera.make_current()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_move()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	_frame += 1
	if _frame > warmup_frames:
		var viewport: RID = get_viewport().get_viewport_rid()
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		_cpu.append(
			(
				RenderingServer.viewport_get_measured_render_time_cpu(viewport)
				+ RenderingServer.get_frame_setup_time_cpu()
			)
		)
		_frame_ms.append((now - _last_usec) / 1000.0)
	_last_usec = now
	if _frame < warmup_frames + sample_frames:
		return
	_report()
	_station += 1
	_frame = 0
	_gpu.clear()
	_cpu.clear()
	_frame_ms.clear()
	if _station >= eyes.size():
		print(
			(
				"PERF summary worst_median_frame_ms=%.2f worst_median_gpu_ms=%.2f"
				% [_worst_frame, _worst_gpu]
			)
		)
		get_tree().quit()
		return
	_move()


func _move() -> void:
	_camera.look_at_from_position(eyes[_station], targets[_station], Vector3.UP)


func _report() -> void:
	var frame_median: float = _percentile(_frame_ms, 0.5)
	var gpu_median: float = _percentile(_gpu, 0.5)
	_worst_frame = maxf(_worst_frame, frame_median)
	_worst_gpu = maxf(_worst_gpu, gpu_median)
	var draws: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var primitives: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	var line: String = (
		"PERF station=%d gpu_ms=%.2f cpu_ms=%.2f" % [_station, gpu_median, _percentile(_cpu, 0.5)]
	)
	line += (
		" frame_ms=%.2f frame_p95_ms=%.2f fps=%.1f"
		% [frame_median, _percentile(_frame_ms, 0.95), 1000.0 / maxf(frame_median, 0.001)]
	)
	line += " draws=%d prims=%d" % [draws, primitives]
	print(line)


func _percentile(values: PackedFloat32Array, fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(roundi((sorted.size() - 1) * fraction), 0, sorted.size() - 1)]
