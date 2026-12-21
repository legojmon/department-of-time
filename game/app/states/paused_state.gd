class_name PausedState
extends AppState
## PAUSED: stops the scene tree and shows [constant MENU_SCENE] when it exists, otherwise
## a translucent placeholder. The [code]pause[/code] action resumes.
##
## The menu scene talks back through optional signals on its root:
## [code]resume_requested()[/code], [code]quit_to_title_requested()[/code].

const MENU_SCENE: String = "res://ui/menus/pause.tscn"

var _view: Node


## Pauses the tree and shows the pause menu or its placeholder.
func enter(_previous: App.State) -> void:
	app.get_tree().paused = true
	_view = App.instantiate_optional(MENU_SCENE)
	if _view == null:
		_view = PlaceholderScreen.create("app.paused.heading", "", "app.paused.hint", {}, false)
	else:
		App.connect_optional(_view, &"resume_requested", app.resume_game)
		App.connect_optional(_view, &"quit_to_title_requested", app.return_to_title)
	app.interface.add_child(_view)


## Unpauses the tree and removes the pause view.
func exit(_next: App.State) -> void:
	app.get_tree().paused = false
	_view.queue_free()
	_view = null


## Resumes the game on the [code]pause[/code] action.
func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		app.get_viewport().set_input_as_handled()
		app.resume_game()
