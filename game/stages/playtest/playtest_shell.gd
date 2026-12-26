class_name PlaytestShell
extends CanvasLayer
## What every play-test place needs around it: it takes the mouse, gives it back on Esc with
## the pause slip, pauses when the player looks away from the game, and applies the graphics
## quality chosen in the settings (F3 steps through it). It sits before the player among the
## place's children, so Esc first lets go of chosen things and only then pauses.

## The place is about to be opened anew from the pause screen.
signal restarting

const TITLE_SCENE: String = "res://app/app.tscn"
const VIDEO: StringName = &"video"
const TIER: StringName = &"quality_tier"

var _hud: PlaytestHud
var _sounds: SfxUi
var _apply_tier: Callable
var _menu: PauseMenu


## Adds the shell to [param place]. [param apply_tier] takes a [enum PlaytestDressing.Quality]
## and may be empty.
static func attach(
	place: Node, hud: PlaytestHud, sounds: SfxUi, apply_tier: Callable = Callable()
) -> PlaytestShell:
	var shell: PlaytestShell = PlaytestShell.new()
	shell.name = "PlayShell"
	shell._hud = hud
	shell._sounds = sounds
	shell._apply_tier = apply_tier
	place.add_child(shell)
	place.move_child(shell, 0)
	return shell


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.changed.connect(_on_setting_changed)
	if not _is_scripted() and DisplayServer.window_is_focused():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	get_tree().paused = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _is_scripted() and _hud != null:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			open()


func _input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button == null or not button.pressed or is_open() or _is_scripted():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# The click that takes the mouse only takes the mouse; it fires nothing.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or is_open():
		return
	if key.keycode == KEY_F1:
		_hud.toggle_controls()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_F3 and _apply_tier.is_valid():
		var tier: int = (Settings.get_int(VIDEO, TIER) + 1) % PlaytestDressing.QUALITY_COUNT
		Settings.set_value(VIDEO, TIER, tier)
		Settings.save_to_disk()
		_hud.show_quality(tier)
		get_viewport().set_input_as_handled()


## True while the pause slip is up.
func is_open() -> bool:
	return _menu != null


## The pause slip, or null.
func menu() -> PauseMenu:
	return _menu


## Stops the place and puts the pause slip over it.
func open() -> void:
	if is_open():
		return
	get_tree().paused = true
	if not _is_scripted():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu = PauseMenu.new()
	_menu.resume_requested.connect(close)
	_menu.quit_to_title_requested.connect(_leave)
	_menu.restart_stage_requested.connect(_restart)
	add_child(_menu)
	if _sounds != null:
		_sounds.pause_slap()
		_sounds.bind_menu(_menu)


## Puts the slip away and goes on.
func close() -> void:
	if not is_open():
		return
	_menu.queue_free()
	_menu = null
	get_tree().paused = false
	if not _is_scripted():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## 교육실 처음부터 (P34): the place as it was on entry, with the wearer at the door and
## everything that was carried off or struck off back in it. Opening it anew is all of that.
func _restart() -> void:
	close()
	restarting.emit()
	if get_tree().current_scene == get_parent():
		var error: Error = get_tree().reload_current_scene()
		if error != OK:
			push_error("PlaytestShell: cannot reopen the place: %s" % error_string(error))


func _leave() -> void:
	close()
	if not _is_scripted():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var error: Error = get_tree().change_scene_to_file(TITLE_SCENE)
	if error != OK:
		push_error("PlaytestShell: cannot open the title: %s" % error_string(error))


func _on_setting_changed(section: StringName, key: StringName) -> void:
	if section == VIDEO and key == TIER and _apply_tier.is_valid():
		_apply_tier.call(Settings.get_int(VIDEO, TIER))


static func _is_scripted() -> bool:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	return (
		arguments.has("--autopilot")
		or arguments.has("--tour")
		or DisplayServer.get_name() == "headless"
	)
