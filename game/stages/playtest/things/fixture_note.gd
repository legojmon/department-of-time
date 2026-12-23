class_name FixtureNote
extends Fixture
## A sheet someone wrote on. Nobody here remembers yesterday, so people leave themselves
## paper; E holds the sheet up to read it and puts it back.

## [param text_key] is the sheet's text, "" when it is put back.
signal read(text_key: String)

var text_key: String = ""

var _up: bool = false


func _ready() -> void:
	interactable.verb_key = "verb.read"


func is_up() -> bool:
	return _up


func _on_used(_actor: Node) -> void:
	_up = not _up
	visible = not _up
	interactable.verb_key = "verb.put_down" if _up else "verb.read"
	_announce(&"page_lift" if _up else &"page_down")
	read.emit(text_key if _up else "")


## Puts the sheet back when the reader walks away.
func put_back() -> void:
	if _up:
		_on_used(null)
