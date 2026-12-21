class_name Interactable
extends Node
## Something the player can use with the interact action (E) from within 2 m: a door
## handle, a note, a switch. Place it as a direct child of the thing it belongs to; the aim
## probe finds it from the collider it hits with [method find_for], and the HUD shows
## [member verb_key] next to the key.

## The player used this. [param actor] is whoever did it, usually the player node.
signal interacted(actor: Node)

## Group every interactable is in.
const GROUP: StringName = &"interactables"

## Translation key of the one-word verb shown with the key prompt.
@export var verb_key: String = "verb.use"
## Disabled interactables ignore [method interact].
@export var enabled: bool = true


func _init() -> void:
	add_to_group(GROUP)


## Uses this interactable: emits [signal interacted] when [member enabled].
func interact(actor: Node) -> void:
	if enabled:
		interacted.emit(actor)


## Walks up from [param node] (typically a collider the aim ray hit) and returns the
## interactable of the thing it belongs to, or null. See [method ComponentLookup.find_on_prop].
static func find_for(node: Node) -> Interactable:
	return ComponentLookup.find_on_prop(node, Interactable) as Interactable
