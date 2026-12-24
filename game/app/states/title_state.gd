class_name TitleState
extends AppState
## TITLE: shows [constant MENU_SCENE] when it exists, otherwise a built-in placeholder
## that starts the game on [code]ui_accept[/code] (Enter).
##
## The menu scene talks back through optional signals on its root:
## [code]start_requested()[/code], [code]quit_requested()[/code].

const MENU_SCENE: String = "res://ui/menus/title.tscn"

var _view: Node
var _is_placeholder: bool = false


## Shows the title menu, or the built-in placeholder when the menu scene is missing.
func enter(_previous: App.State) -> void:
	_view = App.instantiate_optional(MENU_SCENE)
	_is_placeholder = _view == null
	if _is_placeholder:
		_view = PlaceholderScreen.create(
			"app.title.heading", "app.title.subtitle", "app.title.prompt"
		)
	else:
		App.connect_optional(_view, &"start_requested", app.start_game)
		App.connect_optional(_view, &"quit_requested", app.quit_game)
	app.interface.add_child(_view)
	if not _is_placeholder:
		var sounds: SfxUi = SfxUi.new()
		sounds.name = "Sounds"
		_view.add_child(sounds)
		sounds.bind_menu(_view)


## Removes the title view.
func exit(_next: App.State) -> void:
	_view.queue_free()
	_view = null


## Starts the game on [code]ui_accept[/code] while the placeholder is shown.
func handle_input(event: InputEvent) -> void:
	if _is_placeholder and event.is_action_pressed(&"ui_accept"):
		app.get_viewport().set_input_as_handled()
		app.start_game()
