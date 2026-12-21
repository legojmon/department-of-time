class_name DebugToolsService
extends CanvasLayer
## Autoload [code]DebugTools[/code]: developer aids that exist only in debug builds.
##
## [kbd]F3[/kbd] toggles a frame-time overlay, [kbd]F5[/kbd] reloads every data definition
## from disk. Custom monitors appear in the editor debugger's Monitors tab under
## [code]dot/[/code]. In release builds the node frees itself on start-up. Gameplay code
## never calls into this node.

const OVERLAY_KEY: Key = KEY_F3
const RELOAD_KEY: Key = KEY_F5
const _MONITORS: Array[StringName] = [
	&"dot/engine_errors", &"dot/engine_warnings", &"dot/stage_loaded"
]

var _overlay: Label


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay = _build_overlay()
	add_child(_overlay)
	set_process(false)
	Performance.add_custom_monitor(_MONITORS[0], Log.engine_error_count)
	Performance.add_custom_monitor(_MONITORS[1], Log.engine_warning_count)
	Performance.add_custom_monitor(_MONITORS[2], _stage_loaded_monitor)


func _exit_tree() -> void:
	for monitor: StringName in _MONITORS:
		if Performance.has_custom_monitor(monitor):
			Performance.remove_custom_monitor(monitor)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		OVERLAY_KEY:
			set_overlay_visible(not _overlay.visible)
			get_viewport().set_input_as_handled()
		RELOAD_KEY:
			Database.reload()
			Log.info(&"debug", "data definitions reloaded")
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_overlay.text = (
		"%d fps  %.2f ms\nphysics %d Hz\nstage %s\nerrors %d  warnings %d"
		% [
			Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Engine.physics_ticks_per_second,
			Stages.current_id() if Stages.current_id() != &"" else &"-",
			Log.engine_error_count(),
			Log.engine_warning_count(),
		]
	)


## Shows or hides the frame-time overlay.
func set_overlay_visible(shown: bool) -> void:
	_overlay.visible = shown
	set_process(shown)


func _build_overlay() -> Label:
	var label: Label = Label.new()
	label.name = "Overlay"
	label.visible = false
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.position = Vector2(16.0, 16.0)
	label.add_theme_font_size_override(&"font_size", 15)
	label.add_theme_color_override(&"font_color", Color(0.96, 0.96, 0.91))
	label.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	return label


func _stage_loaded_monitor() -> int:
	return 1 if Stages.current() != null else 0
