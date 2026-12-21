class_name LoadingState
extends AppState
## LOADING: asks [code]Stages[/code] for [member App.pending_stage_id] and shows a loading
## notice. Moves to PLAYING when the stage is mounted, and also when it fails to load:
## PLAYING then shows the missing-stage notice instead of a world.

var _view: PlaceholderScreen


## Shows the loading notice and asks Stages for the pending stage.
func enter(_previous: App.State) -> void:
	_view = PlaceholderScreen.create("app.loading.heading")
	app.interface.add_child(_view)
	Events.stage_loaded.connect(_on_stage_loaded)
	Stages.stage_load_failed.connect(_on_stage_load_failed)
	Stages.load_stage(app.pending_stage_id)


## Stops listening for the load result and removes the notice.
func exit(_next: App.State) -> void:
	Events.stage_loaded.disconnect(_on_stage_loaded)
	Stages.stage_load_failed.disconnect(_on_stage_load_failed)
	_view.queue_free()
	_view = null


func _on_stage_loaded(stage_id: StringName) -> void:
	if stage_id == app.pending_stage_id:
		app.change_state(App.State.PLAYING)


func _on_stage_load_failed(stage_id: StringName, _reason: StageDirector.LoadFailure) -> void:
	if stage_id == app.pending_stage_id:
		app.change_state(App.State.PLAYING)
