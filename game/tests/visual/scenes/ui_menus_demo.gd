extends Node
## Visual test of the menus. Shows the title with the stand-in room muted in its background
## slot, moves down to 환경설정 and approves it, adjusts the settings form (master volume,
## then the language to English, which retranslates everything live), submits it, shows
## the English title, then the pause slip over the room (approving 조퇴), and finally the
## title on its still room tone without a 3D background. Every step goes through input
## events, as a player would.
##
## Settings are read from and written to a scratch file ([constant SETTINGS_FILE]) that is
## deleted at the end, so the demo never changes the player's settings.
##
## With [code]-- --shots=<absolute folder>[/code] it saves PNGs at the timeline points named
## in [constant SHOTS] (suffixed with the window size) and quits; without, it loops.
## [codeblock]
## godot --path game --rendering-driver vulkan --resolution 1920x1080 --position -20000,200 \
##       --fixed-fps 60 --disable-vsync res://tests/visual/scenes/ui_menus_demo.tscn \
##       -- --shots=C:/abs/dir --size=1920x1080
## [/codeblock]

const Room := preload("res://tests/visual/scenes/ui_demo_room.gd")
const TITLE_SCENE: PackedScene = preload("res://ui/menus/title.tscn")
const PAUSE_SCENE: PackedScene = preload("res://ui/menus/pause.tscn")
const SETTINGS_FILE: String = "user://ui_demo_settings.cfg"
## Timeline points to capture: seconds -> name.
const SHOTS: Dictionary[float, String] = {
	1.2: "01_title",
	1.78: "02_title_stamped",
	2.8: "03_settings",
	5.0: "04_settings_en",
	5.9: "05_title_en",
	7.3: "06_pause",
	8.15: "07_pause_stamped",
	9.4: "08_title_backdrop",
}
const END_S: float = 9.8

var _time: float = 0.0
var _steps: Array[Array] = []
var _next_step: int = 0
var _shots_dir: String = ""
var _shot_times: Array[float] = []
var _pending_shots: int = 0
var _saved_settings_path: String = ""
var _title: TitleMenu
var _pause: PauseMenu
var _room: Node3D


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_shots_dir = argument.trim_prefix("--shots=")
	Room.fit_window(get_window())
	_saved_settings_path = Settings.file_path
	Settings.file_path = SETTINGS_FILE
	Settings.reset_to_defaults()
	Settings.set_value(&"interface", &"locale", "ko")
	_show_title(true)
	_shot_times.assign(SHOTS.keys())
	_shot_times.sort()
	_plan()


func _exit_tree() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	Settings.file_path = _saved_settings_path


func _process(delta: float) -> void:
	_time += delta
	while _next_step < _steps.size() and _step_time(_next_step) <= _time:
		var action: Callable = _steps[_next_step][1]
		action.call()
		_next_step += 1
	while not _shot_times.is_empty() and _shot_times[0] <= _time:
		var at: float = _shot_times.pop_front()
		if not _shots_dir.is_empty():
			@warning_ignore("missing_await")  # Each shot finishes on its own frame.
			_shoot(SHOTS[at])
	if _time >= END_S:
		if not _shots_dir.is_empty():
			if _pending_shots == 0:
				get_tree().quit(0)
		else:
			get_tree().reload_current_scene()


func _plan() -> void:
	_at(1.3, _press.bind(&"ui_down"))
	_at(1.6, _press.bind(&"ui_accept"))
	for index: int in 5:
		_at(2.9 + 0.08 * index, _press.bind(&"ui_down"))
	for index: int in 4:
		_at(3.4 + 0.1 * index, _press.bind(&"ui_left"))
	for index: int in 4:
		_at(3.9 + 0.1 * index, _press.bind(&"ui_down"))
	_at(4.4, _press.bind(&"ui_right"))
	_at(5.2, _press.bind(&"ui_cancel"))
	_at(6.1, Settings.set_value.bind(&"interface", &"locale", "ko"))
	_at(6.2, _show_pause)
	_at(7.4, _press.bind(&"ui_down"))
	_at(7.5, _press.bind(&"ui_down"))
	_at(7.6, _press.bind(&"ui_down"))
	_at(7.8, _press.bind(&"ui_accept"))
	_at(8.4, _show_title.bind(false))


func _show_title(with_room: bool) -> void:
	_clear()
	_title = TITLE_SCENE.instantiate() as TitleMenu
	add_child(_title)
	# The demo's user folder may hold a save; keep the form the same on every machine.
	_title.row(TitleMenu.Item.CONTINUE).disabled = true
	if with_room:
		var room: Node3D = Node3D.new()
		Room.build(room)
		_title.set_background(room)
	_title.focus_first()


func _show_pause() -> void:
	_clear()
	_room = Node3D.new()
	Room.build(_room)
	add_child(_room)
	_pause = PAUSE_SCENE.instantiate() as PauseMenu
	# As the app shell will: the restart line is ruled out while nothing listens for it.
	_pause.restart_stage_requested.connect(_clear)
	add_child(_pause)
	var stage: StageDef = Database.stage(&"edu_01")
	if stage != null:
		_pause.show_place(
			"%s · %s · %s" % [stage.floor_label, tr(stage.department_key), tr(stage.title_key)]
		)


func _clear() -> void:
	for node: Node in [_title, _pause, _room]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_title = null
	_pause = null
	_room = null


func _at(seconds: float, action: Callable) -> void:
	_steps.append([seconds, action])
	_steps.sort_custom(_step_before)


func _step_time(index: int) -> float:
	var seconds: float = _steps[index][0]
	return seconds


static func _step_before(a: Array, b: Array) -> bool:
	var a_s: float = a[0]
	var b_s: float = b[0]
	return a_s < b_s


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var release: InputEventAction = InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _shoot(shot_name: String) -> void:
	_pending_shots += 1
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = (
		"%s/menus_%dx%d_%s.png" % [_shots_dir, image.get_width(), image.get_height(), shot_name]
	)
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	if image.save_png(path) != OK:
		printerr("ui_menus_demo: cannot write ", path)
	else:
		print("ui_menus_demo: saved ", path)
	_pending_shots -= 1
