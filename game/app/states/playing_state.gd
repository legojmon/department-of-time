class_name PlayingState
extends AppState
## PLAYING: the stage runs and the mouse is captured. On entry from LOADING it gives the
## session a view: [constant HUD_SCENE] when a stage is mounted and the HUD exists, or the
## missing-stage notice when no stage could be loaded. Pauses on the [code]pause[/code]
## action. Gameplay that wants Esc first (the T-01 clears its targets) consumes the event
## before it reaches here.

const HUD_SCENE: String = "res://ui/hud/hud.tscn"


## Gives a new play session its view; a resume from PAUSED keeps the existing one.
func enter(previous: App.State) -> void:
	if previous == App.State.PAUSED:
		return
	if Stages.current() == null:
		var notice: PlaceholderScreen = PlaceholderScreen.create(
			"app.stage_missing.heading",
			"app.stage_missing.body",
			"app.stage_missing.hint",
			{"id": app.pending_stage_id}
		)
		app.set_session_view(notice)
	else:
		app.set_session_view(App.instantiate_optional(HUD_SCENE))


## Pauses on the [code]pause[/code] action.
func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		app.get_viewport().set_input_as_handled()
		app.pause_game()
