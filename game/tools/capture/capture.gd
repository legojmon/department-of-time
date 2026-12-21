extends Node
## Screenshot harness for visual tests. Instances a target scene, waits a fixed number of
## frames, saves the root viewport as PNG and quits.
##
## Usage (real GPU required; the headless display driver cannot render):
## [codeblock]
## godot --path game --rendering-driver vulkan --resolution 1920x1080 --fixed-fps 60 \
##       --disable-vsync res://tools/capture/capture.tscn -- \
##       --scene=res://tests/visual/scenes/x.tscn --out=C:/abs/path/x.png --frames=30
## [/codeblock]
## Exit codes: 0 saved and no engine errors, 1 saved but engine errors were logged,
## 2 bad arguments (the output must be an absolute or user:// .png path), 3 no renderer or
## the image could not be read back or written,
## 4 the scene failed to load.

const DEFAULT_FRAMES: int = 30

var _scene_path: String = ""
var _out_path: String = ""
var _frames: int = DEFAULT_FRAMES


func _ready() -> void:
	if not _parse_arguments(OS.get_cmdline_user_args()):
		printerr("capture: usage: -- --scene=<res path> --out=<absolute .png> [--frames=N]")
		get_tree().quit(2)
		return
	if not FrameCapture.can_render():
		printerr("capture: the headless display driver cannot render; run without --headless")
		get_tree().quit(3)
		return
	var packed: PackedScene = (
		load(_scene_path) as PackedScene if ResourceLoader.exists(_scene_path) else null
	)
	if packed == null:
		printerr("capture: cannot load ", _scene_path)
		get_tree().quit(4)
		return
	add_child(packed.instantiate())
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
		else:
			return false
	return not _scene_path.is_empty() and FrameCapture.is_valid_output_path(_out_path)


func _capture_and_quit() -> void:
	var result: FrameCapture.Result = await FrameCapture.capture(get_viewport(), _frames, _out_path)
	var engine_errors: int = Log.engine_error_count()
	var code: int = 0
	if result != FrameCapture.Result.SAVED:
		code = 3
	elif engine_errors > 0:
		code = 1
	print(
		(
			"capture: %s -> %s %s engine_errors=%d exit=%d"
			% [_scene_path, _out_path, FrameCapture.Result.find_key(result), engine_errors, code]
		)
	)
	get_tree().quit(code)
