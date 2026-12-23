class_name FixturePhone
extends Fixture
## The desk telephone. Lifting the receiver connects to the switchboard, which says one line
## each time and never remembers the caller.

## The switchboard speaks; [param text_key] is the line, "" when the receiver goes down.
signal spoken(text_key: String)

const LINES: PackedStringArray = [
	"thing.phone.1", "thing.phone.2", "thing.phone.3", "thing.phone.4"
]

var handset: Node3D
var dial: Node3D

var _rest: Transform3D
var _dial_rest: Basis
var _lifted: bool = false
var _calls: int = 0


func _ready() -> void:
	_rest = handset.transform
	_dial_rest = dial.basis
	interactable.verb_key = "verb.lift"


func is_lifted() -> bool:
	return _lifted


func _on_used(_actor: Node) -> void:
	_lifted = not _lifted
	interactable.verb_key = "verb.put_down" if _lifted else "verb.lift"
	_announce(&"phone_lift" if _lifted else &"phone_down")
	var held: Transform3D = _rest.translated(Vector3(0.05, 0.2, 0.1))
	held.basis = Basis.from_euler(Vector3(0.5, 0.35, 0.9))
	var motion: Tween = _motion()
	var goal: Transform3D = held if _lifted else _rest
	motion.tween_property(handset, ^"transform", goal, 0.3).set_trans(Tween.TRANS_CUBIC)
	if not _lifted:
		spoken.emit("")
		return
	# The dial runs back by itself: the exchange was already listening.
	motion.tween_method(_turn_dial, 0.0, 1.4, 0.25)
	motion.tween_method(_turn_dial, 1.4, 0.0, 0.7)
	var line: String = LINES[_calls % LINES.size()]
	_calls += 1
	motion.tween_callback(func() -> void: spoken.emit(line))


## Turns the dial about its own axis; its face is tilted, so a plain rotation will not do.
func _turn_dial(angle: float) -> void:
	dial.basis = _dial_rest * Basis(Vector3.UP, angle)
