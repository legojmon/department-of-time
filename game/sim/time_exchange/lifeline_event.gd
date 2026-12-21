class_name LifelineEvent
extends Resource
## One marked moment on a [Lifeline], such as "fell over" or "mould". The object's look
## changes at this age, and the target readout labels the mark with [member label_key].
## The event applies from [member at_ms] on: at exactly that age the object is already in
## it (docs/DECISIONS.md P32).

## Age at which the event happens, in milliseconds from the start of the lifeline.
@export_range(0, 1, 1, "or_greater", "hide_slider", "suffix:ms") var at_ms: int = 0
## Phase id the object is in from this age on (see [method Lifeline.phase_at]).
@export var id: StringName = &""
## Translation key of the short label shown on the lifeline.
@export var label_key: String = ""
## The object is destroyed here (ash, dust, collapse beyond repair): from this age on it is
## struck off the register (docs/DECISIONS.md P30, see [method Lifeline.destruction_ms]).
@export var destroys: bool = false


func _init(
	event_at_ms: int = 0,
	event_id: StringName = &"",
	event_label_key: String = "",
	event_destroys: bool = false
) -> void:
	at_ms = event_at_ms
	id = event_id
	label_key = event_label_key
	destroys = event_destroys
