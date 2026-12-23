extends Node
## Headless end-to-end smoke test of the project skeleton: settings, autoloads, data,
## the time-exchange rules, saves, stage loading and the application state machine.
## Usage: godot --headless --fixed-fps 60 --path game res://tests/smoke/skeleton_smoke.tscn
## Exit code 0 = pass, 1 = assertion failures, 2 = engine errors were logged.
##
## This is a scene, not a -s script: a -s script is compiled before autoloads are
## registered, so it could not name Stages, SaveGame or Log.

const AUTOLOADS: PackedStringArray = [
	"Log", "Settings", "Events", "Database", "SaveGame", "Stages", "DebugTools"
]
## Default keyboard binding of each action fixed by docs/tech/CONTRACTS.md §2.
const KEY_BINDINGS: Dictionary[StringName, Key] = {
	&"move_forward": KEY_W,
	&"move_back": KEY_S,
	&"move_left": KEY_A,
	&"move_right": KEY_D,
	&"sprint": KEY_SHIFT,
	&"jump": KEY_SPACE,
	&"transfer": KEY_F,
	&"swap_targets": KEY_Q,
	&"interact": KEY_E,
	&"drop": KEY_G,
	&"badge": KEY_TAB,
	&"hint": KEY_H,
	&"reset_room": KEY_R,
	&"pause": KEY_ESCAPE,
}
## Default mouse binding of the two selection actions.
const MOUSE_BINDINGS: Dictionary[StringName, MouseButton] = {
	&"select_past": MOUSE_BUTTON_LEFT,
	&"select_future": MOUSE_BUTTON_RIGHT,
}
const RENDER_LAYERS: PackedStringArray = [
	"world", "props", "viewmodel", "body", "body_shadow_proxy", "mirror_surface", "ui_3d"
]
const PHYSICS_LAYERS: PackedStringArray = [
	"world", "player", "interactable", "props_dynamic", "triggers"
]
const AUDIO_BUSES: PackedStringArray = [
	"Master", "Music", "World", "Ambience", "SFX", "Voice", "UI"
]
## Contract signals of Events and their argument counts.
const EVENT_SIGNALS: Dictionary[StringName, int] = {
	&"focus_changed": 2,
	&"coupling_changed": 2,
	&"beam_fired": 3,
	&"transfer_started": 2,
	&"transfer_progress": 1,
	&"transfer_stopped": 2,
	&"stage_loaded": 1,
	&"stage_reset": 1,
	&"objective_changed": 3,
	&"remit_started": 1,
	&"remitted": 2,
	&"stage_completed": 1,
	&"notice": 2,
	&"subtitle": 3,
	&"quality_changed": 1,
}
const SMOKE_STAGE: String = "res://tests/smoke/smoke_stage.tscn"
const MAX_WAIT_FRAMES: int = 300

var _failures: PackedStringArray = []
var _failed_stages: Array[StringName] = []


func _ready() -> void:
	@warning_ignore("missing_await")  # Fire and forget: _run() ends with quit().
	_run()


func _run() -> void:
	_check_project_settings()
	_check_input_map()
	_check_audio_buses()
	_check_autoloads()
	_check_rules()
	_check_settings_service()
	_check_save_round_trip()
	await _check_stage_director()
	await _check_app_flow()
	_finish()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures.append(label)
		printerr("  FAIL ", label)


func _check_project_settings() -> void:
	_check(_setting_text("application/run/main_scene") == "res://app/app.tscn", "main scene")
	_check(_setting_text("physics/3d/physics_engine") == "Jolt Physics", "Jolt physics")
	_check(Engine.physics_ticks_per_second == 60, "60 physics ticks")
	_check(get_tree().physics_interpolation, "physics interpolation on")
	_check(
		_setting_text("rendering/rendering_device/driver.windows") == "vulkan",
		"Vulkan pinned on Windows"
	)
	_check(
		_setting_text("rendering/limits/global_shader_variables/buffer_size") == "262144",
		"shader globals buffer 262144"
	)
	_check(
		(
			_setting_text("display/window/size/viewport_width") == "1920"
			and _setting_text("display/window/size/viewport_height") == "1080"
			and _setting_text("display/window/stretch/mode") == "canvas_items"
			and _setting_text("display/window/stretch/aspect") == "expand"
		),
		"1920x1080 base, canvas_items, expand"
	)
	var texture_defaults: Dictionary = ProjectSettings.get_setting("importer_defaults/texture", {})
	var compress_mode: int = texture_defaults.get("compress/mode", 0)
	var mipmaps: bool = texture_defaults.get("mipmaps/generate", false)
	_check(compress_mode == 2 and mipmaps, "textures import VRAM compressed with mipmaps")
	_check(_layer_names_match("3d_render", RENDER_LAYERS), "3D render layer names")
	_check(_layer_names_match("3d_physics", PHYSICS_LAYERS), "3D physics layer names")
	_check(
		TranslationServer.translate(&"app.paused.heading") != &"app.paused.heading",
		"ui strings loaded"
	)


func _check_input_map() -> void:
	var wrong: PackedStringArray = []
	for action: StringName in KEY_BINDINGS:
		if not _bound_keys(action).has(KEY_BINDINGS[action]):
			wrong.append(action)
	for action: StringName in MOUSE_BINDINGS:
		if not _bound_buttons(action).has(MOUSE_BINDINGS[action]):
			wrong.append(action)
	var total: int = KEY_BINDINGS.size() + MOUSE_BINDINGS.size()
	_check(wrong.is_empty(), "%d actions have their default bindings %s" % [total, wrong])


func _check_audio_buses() -> void:
	var names: PackedStringArray = []
	for index: int in AudioServer.bus_count:
		names.append(AudioServer.get_bus_name(index))
	_check(names == AUDIO_BUSES, "audio buses %s" % [names])


func _setting_text(setting: String) -> String:
	return str(ProjectSettings.get_setting(setting))


func _layer_names_match(prefix: String, expected: PackedStringArray) -> bool:
	for index: int in expected.size():
		if _setting_text("layer_names/%s/layer_%d" % [prefix, index + 1]) != expected[index]:
			return false
	return true


func _bound_keys(action: StringName) -> Array[Key]:
	var keys: Array[Key] = []
	if InputMap.has_action(action):
		for event: InputEvent in InputMap.action_get_events(action):
			var key: InputEventKey = event as InputEventKey
			if key != null:
				keys.append(key.physical_keycode)
	return keys


func _bound_buttons(action: StringName) -> Array[MouseButton]:
	var buttons: Array[MouseButton] = []
	if InputMap.has_action(action):
		for event: InputEvent in InputMap.action_get_events(action):
			var button: InputEventMouseButton = event as InputEventMouseButton
			if button != null:
				buttons.append(button.button_index)
	return buttons


func _check_autoloads() -> void:
	var names: PackedStringArray = []
	for child: Node in get_tree().root.get_children():
		names.append(child.name)
	_check(names.slice(0, AUTOLOADS.size()) == AUTOLOADS, "autoloads in order: %s" % [names])
	var mismatched: PackedStringArray = []
	var events_script: Script = Events.get_script()
	var declared: Array[Dictionary] = events_script.get_script_signal_list()
	for info: Dictionary in declared:
		var signal_name: StringName = info["name"]
		var arguments: Array = info["args"]
		if EVENT_SIGNALS.get(signal_name, -1) != arguments.size():
			mismatched.append(signal_name)
	_check(
		mismatched.is_empty() and declared.size() == EVENT_SIGNALS.size(),
		"Events declares exactly the contract signals %s" % [mismatched]
	)
	_check(Database.stage(&"no_such_stage") == null, "unknown stage id returns null")
	var stage_files: int = DatabaseService.list_resource_paths(Database.STAGE_DIR).size()
	_check(
		Database.stage_ids().size() == stage_files, "one stage id per stage file (%d)" % stage_files
	)


func _check_rules() -> void:
	_check(Database.problems().is_empty(), "data has no problems %s" % [Database.problems()])
	var cabinet: ObjectArchetype = Database.archetype(&"fallen_cabinet")
	var cake: ObjectArchetype = Database.archetype(&"birthday_cake")
	var stage: StageDef = Database.stage(&"edu_01")
	_check(cabinet != null and cake != null and stage != null, "edu_01 definitions loaded")
	if cabinet == null or cake == null or stage == null:
		return
	var ledger: TimeLedger = TimeLedger.new()
	for archetype: ObjectArchetype in [cabinet, cake]:
		ledger.register(
			VesselState.new(
				archetype.id, archetype.kind, archetype.lifeline, archetype.default_age_ms()
			)
		)
	var total: int = ledger.total_ms()
	var session: TransferSession = TransferSession.new(
		ledger, cabinet.id, cake.id, stage.rate_ms_per_s()
	)
	for _frame: int in 252:
		session.step(1.0 / 60.0)
	_check(
		session.moved_ms == 2 * TimeUnits.MS_PER_DAY and ledger.total_ms() == total,
		"edu_01: 4.2 s moves two days from the cabinet to the cake, total unchanged"
	)


func _check_settings_service() -> void:
	_check(
		is_equal_approx(Settings.get_float(&"input", &"mouse_sensitivity"), 0.12),
		"default sensitivity"
	)
	var store: SettingsService = SettingsService.new()
	store.file_path = "user://smoke_settings.cfg"
	_check(store.set_value(&"interface", &"subtitle_scale", 9.0), "set subtitle scale")
	_check(
		is_equal_approx(store.get_float(&"interface", &"subtitle_scale"), 1.5),
		"subtitle scale clamped to 1.5"
	)
	_check(store.save_to_disk() == OK, "settings saved")
	var reread: SettingsService = SettingsService.new()
	reread.file_path = store.file_path
	reread.load_from_disk()
	_check(
		is_equal_approx(reread.get_float(&"interface", &"subtitle_scale"), 1.5),
		"settings read back"
	)
	DirAccess.remove_absolute(store.file_path)
	store.free()
	reread.free()


func _check_save_round_trip() -> void:
	var saves: SaveGameService = SaveGameService.new()
	saves.save_dir = "user://smoke_saves"
	var state: Dictionary = {"stage": "edu_01", "checkpoint": 3}
	_check(saves.write_slot(1, state) == OK, "save written")
	_check(saves.write_slot(1, {"stage": "edu_02", "checkpoint": 4}) == OK, "save overwritten")
	var loaded: Dictionary = saves.read_slot(1)
	var loaded_stage: String = loaded.get("stage", "")
	var loaded_checkpoint: float = loaded.get("checkpoint", 0.0)
	_check(loaded_stage == "edu_02" and roundi(loaded_checkpoint) == 4, "save read back")
	_check(saves.read_slot(2).is_empty(), "missing slot reads as empty")
	_check(saves.delete_slot(1) == OK and not saves.has_slot(1), "slot deleted")
	DirAccess.remove_absolute(saves.save_dir)
	saves.free()


func _check_stage_director() -> void:
	var mount: Node3D = Node3D.new()
	mount.name = "SmokeMount"
	add_child(mount)
	Stages.set_mount(mount)
	Stages.stage_load_failed.connect(_on_stage_load_failed)

	Stages.load_stage(&"no_such_stage")
	_check(_failed_stages.is_empty(), "load failure is not reported synchronously")
	await get_tree().process_frame
	_check(_failed_stages == [&"no_such_stage"], "unknown stage reports stage_load_failed")

	Stages.load_stage_scene(&"smoke", SMOKE_STAGE)
	_check(Stages.is_loading(), "stage scene requested")
	var frames: int = 0
	while Stages.is_loading() and frames < MAX_WAIT_FRAMES:
		frames += 1
		await get_tree().process_frame
	_check(
		Stages.current() != null and Stages.current_id() == &"smoke",
		"stage root mounted after %d frames" % frames
	)
	_check(mount.has_node(^"SmokeStage/Block"), "stage is a child of the mount")
	Stages.unload()
	_check(Stages.current() == null and mount.get_child_count() == 0, "stage unloaded")

	Stages.stage_load_failed.disconnect(_on_stage_load_failed)
	Stages.set_mount(null)
	mount.queue_free()
	await get_tree().process_frame


func _check_app_flow() -> void:
	var app: App = (load("res://app/app.tscn") as PackedScene).instantiate() as App
	app.options = LaunchOptions.parse(["--start=edu_01"])
	_check(ResourceLoader.exists(app.start_scene), "start scene exists: %s" % app.start_scene)
	# That scene would replace this one; the flow below goes through the stage loader.
	app.start_scene = ""
	add_child(app)
	_check(await _wait_for_state(app, App.State.PLAYING), "--start reaches PLAYING")
	var notice: PlaceholderScreen = app.session_view() as PlaceholderScreen
	_check(notice != null, "missing stage shows the placeholder notice")
	if notice != null:
		var body: Label = notice.get_node(^"Column/Body") as Label
		_check(body.text.contains("edu_01"), "notice names the stage: %s" % body.text)
	_check(
		App.mouse_mode_for(App.State.PLAYING) == Input.MOUSE_MODE_CAPTURED,
		"PLAYING captures the mouse"
	)

	app.pause_game()
	_check(app.state() == App.State.PAUSED and get_tree().paused, "pause stops the tree")
	app.resume_game()
	_check(app.state() == App.State.PLAYING and not get_tree().paused, "resume restarts the tree")
	_check(app.session_view() == notice, "session view survives pause")

	app.return_to_title()
	_check(
		app.state() == App.State.TITLE and app.session_view() == null,
		"back to TITLE ends the session"
	)
	var title: TitleMenu = app.interface.get_node_or_null(^"TitleMenu") as TitleMenu
	_check(title != null, "title menu shown")
	_check(
		title != null and title.background_viewport().get_child_count() == 1,
		"title menu shows its scene"
	)
	app.start_game()
	_check(app.state() == App.State.LOADING, "start_game enters LOADING")
	_check(await _wait_for_state(app, App.State.PLAYING), "start stage reached from the title")
	_check(
		not App.can_transition(App.State.PLAYING, App.State.BOOT), "PLAYING -> BOOT is not allowed"
	)

	app.queue_free()
	await get_tree().process_frame


func _wait_for_state(app: App, wanted: App.State) -> bool:
	var frames: int = 0
	while app.state() != wanted and frames < MAX_WAIT_FRAMES:
		frames += 1
		await get_tree().process_frame
	return app.state() == wanted


func _on_stage_load_failed(stage_id: StringName, _reason: StageDirector.LoadFailure) -> void:
	_failed_stages.append(stage_id)


func _finish() -> void:
	var engine_errors: int = Log.engine_error_count()
	print(
		(
			"skeleton_smoke: failures=%d engine_errors=%d engine_warnings=%d"
			% [_failures.size(), engine_errors, Log.engine_warning_count()]
		)
	)
	if not _failures.is_empty():
		get_tree().quit(1)
	elif engine_errors > 0:
		get_tree().quit(2)
	else:
		get_tree().quit(0)
