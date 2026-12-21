@abstract class_name AppState
extends RefCounted
## One state of [App]. A state builds its own views on [method enter], removes them on
## [method exit] and asks [App] for the next state; [App] validates transitions and sets
## the mouse mode.

## The app this state belongs to.
var app: App


func _init(owner_app: App) -> void:
	app = owner_app


## Called when the state becomes current. [param _previous] is the state before it.
func enter(_previous: App.State) -> void:
	pass


## Called when the state stops being current. [param _next] is the state after it.
func exit(_next: App.State) -> void:
	pass


## Receives input that no interface control consumed.
func handle_input(_event: InputEvent) -> void:
	pass
