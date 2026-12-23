class_name FixtureDrawer
extends Fixture
## A drawer that slides out along its own +Z. What lies in it moves with it.

const SLIDE_S: float = 0.42

## How far it comes out, in metres.
var travel: float = 0.3

var _shut: Vector3
var _open: bool = false


func _ready() -> void:
	_shut = position
	interactable.verb_key = "verb.open"


func is_open() -> bool:
	return _open


func _on_used(_actor: Node) -> void:
	_open = not _open
	interactable.verb_key = "verb.close" if _open else "verb.open"
	_announce(&"drawer_open" if _open else &"drawer_close")
	var goal: Vector3 = _shut + basis.z * travel if _open else _shut
	var slide: PropertyTweener = _motion().tween_property(self, ^"position", goal, SLIDE_S)
	slide.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if _open else Tween.EASE_IN)
