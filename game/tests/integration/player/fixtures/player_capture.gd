extends Node
## Capture runner for the player module's visual scenes. It hosts the target scene in a
## [SubViewport] of the wanted size and saves that, so a 1920x1080 capture needs neither a
## fullscreen window nor a window larger than the screen: the window itself stays small and
## off-screen (DECISIONS C26).
##
## Usage (a real GPU is needed; the headless display driver cannot render):
## [codeblock]
## godot --path game --rendering-driver vulkan --position -20000,200 --resolution 640x360 \
##       --fixed-fps 60 --disable-vsync res://tests/visual/scenes/player_capture.tscn -- \
##       --scene=res://tests/visual/scenes/player_viewmodel.tscn --out=C:/abs/x.png \
##       [--frames=40] [--size=1920x1080]
## [/codeblock]
## Exit codes follow tools/capture: 0 saved and no engine errors, 1 saved but engine errors
## were logged, 2 bad arguments, 3 nothing could be rendered or written, 4 the scene failed
## to load.

const DEFAULT_FRAMES: int = 40

var _scene_path: String = ""
var _out_path: String = ""
var _frames: int = DEFAULT_FRAMES
var _size: Vector2i = Vector2i(1920, 1080)
var _viewport: SubViewport


func _ready() -> void:
	if not _parse_arguments(OS.get_cmdline_user_args()):
		printerr("player_capture: -- --scene=<res path> --out=<abs .png> [--frames=N] [--size=WxH]")
		get_tree().quit(2)
		return
	if not FrameCapture.can_render():
		printerr("player_capture: the headless display driver cannot render")
		get_tree().quit(3)
		return
	var packed: PackedScene = (
		load(_scene_path) as PackedScene if ResourceLoader.exists(_scene_path) else null
	)
	if packed == null:
		printerr("player_capture: cannot load ", _scene_path)
		get_tree().quit(4)
		return
	_viewport = SubViewport.new()
	_viewport.name = "CaptureViewport"
	_viewport.size = _size
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.audio_listener_enable_3d = false
	add_child(_viewport)
	_viewport.add_child(packed.instantiate())
	@warning_ignore("missing_await")  # Fire and forget: the coroutine ends the process.
	_capture_and_quit()


func _parse_arguments(arguments: PackedStringArray) -> bool:
	for argument: String in arguments:
		if argument.begins_with("--scene="):
			_scene_path = argument.trim_prefix("--scene=")
		elif argument.begins_with("--out="):
			_out_path = argument.trim_prefix("--out=")
		elif argument.begins_with("--frames="):
			var text: String = argument.trim_prefix("--frames=")
			if not text.is_valid_int():
				return false
			_frames = maxi(text.to_int(), 1)
		elif argument.begins_with("--size="):
			var parts: PackedStringArray = argument.trim_prefix("--size=").split("x")
			if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
				return false
			_size = Vector2i(maxi(parts[0].to_int(), 16), maxi(parts[1].to_int(), 16))
		else:
			return false
	return not _scene_path.is_empty() and FrameCapture.is_valid_output_path(_out_path)


func _capture_and_quit() -> void:
	var result: FrameCapture.Result = await FrameCapture.capture(_viewport, _frames, _out_path)
	var engine_errors: int = Log.engine_error_count()
	var code: int = 0
	if result != FrameCapture.Result.SAVED:
		code = 3
	elif engine_errors > 0:
		code = 1
	print(
		(
			"player_capture: %s -> %s %s engine_errors=%d exit=%d"
			% [_scene_path, _out_path, FrameCapture.Result.find_key(result), engine_errors, code]
		)
	)
	get_tree().quit(code)
