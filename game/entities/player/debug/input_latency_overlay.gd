class_name InputLatencyOverlay
extends Label
## Debug overlay for the [InputLatencyProbe] of a player: press to first visible answer, in
## frames, for looking, selecting, transferring and jumping. [kbd]F4[/kbd] shows and hides it.
##
## It hangs itself under the [code]DebugTools[/code] autoload (a CanvasLayer above the game
## that only exists in debug builds), next to the frame-time overlay on [kbd]F3[/kbd]. In a
## release build there is no DebugTools and the overlay is never created.

const TOGGLE_KEY: Key = KEY_F4
const DEBUG_TOOLS_PATH: NodePath = ^"/root/DebugTools"

## The probe whose numbers are shown.
var probe: InputLatencyProbe


## Creates an overlay for [param latency_probe] under DebugTools. Returns null when
## DebugTools does not exist (release builds, tools).
static func attach(tree: SceneTree, latency_probe: InputLatencyProbe) -> InputLatencyOverlay:
	var host: Node = tree.root.get_node_or_null(DEBUG_TOOLS_PATH) if tree != null else null
	if host == null or host.is_queued_for_deletion():
		return null
	var overlay: InputLatencyOverlay = InputLatencyOverlay.new()
	overlay.probe = latency_probe
	host.add_child(overlay)
	return overlay


func _ready() -> void:
	name = "InputLatencyOverlay"
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	position = Vector2(16.0, 132.0)
	add_theme_font_size_override(&"font_size", 15)
	add_theme_color_override(&"font_color", Color(0.96, 0.96, 0.91))
	add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	set_process(false)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != TOGGLE_KEY:
		return
	set_overlay_visible(not visible)
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if probe == null:
		return
	text = "input to first visible answer (frames)\n" + probe.report()


## Shows or hides the overlay.
func set_overlay_visible(shown: bool) -> void:
	visible = shown
	set_process(shown)
