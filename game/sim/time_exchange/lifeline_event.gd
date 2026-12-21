class_name LifelineEvent
extends Resource
## One marked moment on a [Lifeline], such as "fell over" or "mould". The object's look
## changes at this age, and the target readout labels the mark with [member label_key].

## Age at which the event happens, in milliseconds from the start of the lifeline.
@export_range(0, 1, 1, "or_greater", "hide_slider", "suffix:ms") var at_ms: int = 0
## Phase id the object is in from this age on (see [method Lifeline.phase_at]).
@export var id: StringName = &""
## Translation key of the short label shown on the lifeline.
@export var label_key: String = ""


func _init(event_at_ms: int = 0, event_id: StringName = &"", event_label_key: String = "") -> void:
	at_ms = event_at_ms
	id = event_id
	label_key = event_label_key
