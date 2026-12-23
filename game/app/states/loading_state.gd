class_name LoadingState
extends AppState
## LOADING: asks [code]Stages[/code] for [member App.pending_stage_id] and shows a loading
## notice. Moves to PLAYING when the stage is mounted, and also when it fails to load:
## PLAYING then shows the missing-stage notice instead of a world.
## [br][br]
## With [member App.pending_scene] set it opens that scene in place of the App, behind a black
## screen, and goes back to TITLE when it cannot be loaded.

var _view: Control


## Shows the loading notice and asks Stages for the pending stage.
func enter(_previous: App.State) -> void:
	if not app.pending_scene.is_empty():
		_view = _black_screen()
		app.interface.add_child(_view)
		@warning_ignore("missing_await")  # Fire and forget: it ends by leaving this state.
		_open_scene(app.pending_scene)
		return
	_view = PlaceholderScreen.create("app.loading.heading")
	app.interface.add_child(_view)
	Events.stage_loaded.connect(_on_stage_loaded)
	Stages.stage_load_failed.connect(_on_stage_load_failed)
	Stages.load_stage(app.pending_stage_id)


## Stops listening for the load result and removes the notice.
func exit(_next: App.State) -> void:
	if Events.stage_loaded.is_connected(_on_stage_loaded):
		Events.stage_loaded.disconnect(_on_stage_loaded)
		Stages.stage_load_failed.disconnect(_on_stage_load_failed)
	_view.queue_free()
	_view = null


## Loads [param path] in the background and changes to it.
func _open_scene(path: String) -> void:
	var tree: SceneTree = app.get_tree()
	var error: Error = ResourceLoader.load_threaded_request(path, "PackedScene")
	while (
		error == OK
		and (
			ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS
		)
	):
		await tree.process_frame
		if not is_instance_valid(app):
			return
	var scene: PackedScene = null
	if error == OK:
		scene = ResourceLoader.load_threaded_get(path) as PackedScene
	if scene == null:
		Log.error(&"app", "cannot load the start scene %s" % path)
		app.change_state(App.State.TITLE)
		return
	Log.info(&"app", "opening %s" % path)
	tree.change_scene_to_packed(scene)


## The cut from the title: black, with one small line in the corner.
func _black_screen() -> Control:
	var black: ColorRect = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.theme = UiStyle.theme()
	var line: Label = UiBuild.label("app.loading.heading", &"CaptionLabel")
	line.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	line.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	line.grow_vertical = Control.GROW_DIRECTION_BEGIN
	line.offset_right = -UiStyle.SCREEN_MARGIN
	line.offset_bottom = -UiStyle.SCREEN_MARGIN
	black.add_child(line)
	return black


func _on_stage_loaded(stage_id: StringName) -> void:
	if stage_id == app.pending_stage_id:
		app.change_state(App.State.PLAYING)


func _on_stage_load_failed(stage_id: StringName, _reason: StageDirector.LoadFailure) -> void:
	if stage_id == app.pending_stage_id:
		app.change_state(App.State.PLAYING)
