class_name BootState
extends AppState
## BOOT: logs the build, then moves on a frame later to the title, or straight to
## LOADING when the command line named a start stage. Autoloads are ready by then.


## Logs the build and schedules the move to TITLE or LOADING for the next frame.
func enter(_previous: App.State) -> void:
	var build: Array = [
		ProjectSettings.get_setting("application/config/name"),
		ProjectSettings.get_setting("application/config/version"),
		Engine.get_version_info().string,
		RenderingServer.get_current_rendering_driver_name(),
		DisplayServer.get_name(),
	]
	Log.info(&"boot", "%s %s, Godot %s, %s on %s" % build)
	_advance.call_deferred()


func _advance() -> void:
	if app.options.start_stage != &"":
		app.start_game(app.options.start_stage)
	else:
		app.change_state(App.State.TITLE)
