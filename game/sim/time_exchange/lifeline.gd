class_name Lifeline
extends Resource
## An object's line of life: how much time it can have lived ([member life_ms]) and the
## marked events on it. An object's age is a point on this line; its look and its colour
## are functions of that point alone (docs/design/10-time-exchange.md §2).

## Saturation of a registered object at the smallest non-zero age, so that even a little
## time reads as colour (docs/story/04-time-units.md §5).
const CHROMA_MIN: float = 0.15
## Exponent applied to the level before mapping it to saturation.
const CHROMA_EXPONENT: float = 0.6

## End of the line in milliseconds. The object cannot receive time beyond it.
@export_range(0, 1, 1, "or_greater", "hide_slider", "suffix:ms") var life_ms: int = 0
## Marked events, sorted by [member LifelineEvent.at_ms].
@export var events: Array[LifelineEvent] = []
## Time received can never be rewound out (law 5): burnt, eaten, scattered.
@export var irreversible: bool = false


func _init(
	line_life_ms: int = 0, line_events: Array[LifelineEvent] = [], line_irreversible: bool = false
) -> void:
	life_ms = line_life_ms
	events = line_events
	irreversible = line_irreversible


## Fraction of the line lived at [param age_ms], clamped to 0..1. 0 for an empty line.
func level(age_ms: int) -> float:
	if life_ms <= 0:
		return 0.0
	return clampf(float(age_ms) / float(life_ms), 0.0, 1.0)


## Saturation at [param age_ms]: 0 at age 0, otherwise from [constant CHROMA_MIN] at the
## start of the line to 1 at its end, following level ^ [constant CHROMA_EXPONENT].
func chroma(age_ms: int) -> float:
	if age_ms <= 0:
		return 0.0
	return lerpf(CHROMA_MIN, 1.0, pow(level(age_ms), CHROMA_EXPONENT))


## Id of the last event at or before [param age_ms], or [code]&""[/code] before the first.
## An event applies from its own age on (half-open: [code]at_ms <= age[/code]). When two
## events share an age, the later one in [member events] wins.
func phase_at(age_ms: int) -> StringName:
	var event: LifelineEvent = event_at(age_ms)
	return event.id if event != null else &""


## The event whose phase the object is in at [param age_ms] (the one [method phase_at]
## names), or null before the first.
func event_at(age_ms: int) -> LifelineEvent:
	var current: LifelineEvent = null
	for event: LifelineEvent in events:
		if event == null or event.at_ms > age_ms:
			continue
		if current == null or event.at_ms >= current.at_ms:
			current = event
	return current


## The event with [param event_id], or null.
func find_event(event_id: StringName) -> LifelineEvent:
	if event_id == &"":
		return null
	for event: LifelineEvent in events:
		if event != null and event.id == event_id:
			return event
	return null


## True when an object of [param age_ms] has reached event [param event_id]:
## [code]age_ms >= at_ms[/code], the same state [method phase_at] shows. Objectives read
## this rather than raw ages (docs/DECISIONS.md P32). False for an unknown event.
func has_reached(event_id: StringName, age_ms: int) -> bool:
	var event: LifelineEvent = find_event(event_id)
	return event != null and age_ms >= event.at_ms


## Age at which the object is destroyed: the earliest event that
## [member LifelineEvent.destroys], or -1 when nothing on the line destroys it.
func destruction_ms() -> int:
	var earliest: int = -1
	for event: LifelineEvent in events:
		if event != null and event.destroys and (earliest < 0 or event.at_ms < earliest):
			earliest = event.at_ms
	return earliest


## True when an object of [param age_ms] is destroyed and so struck off the register:
## it is at or past [method destruction_ms] (docs/DECISIONS.md P30).
func is_struck_off_at(age_ms: int) -> bool:
	var destroyed_at: int = destruction_ms()
	return destroyed_at >= 0 and age_ms >= destroyed_at


## Returns human-readable problems; empty when the lifeline is valid.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if life_ms <= 0:
		problems.append("life_ms must be positive, got %d" % life_ms)
	var seen: Dictionary[StringName, bool] = {}
	var previous_at: int = 0
	for index: int in events.size():
		var event: LifelineEvent = events[index]
		if event == null:
			problems.append("events[%d] is empty" % index)
			continue
		var label: String = "events[%d] '%s'" % [index, event.id]
		if event.id == &"":
			problems.append("events[%d] has no id" % index)
		elif seen.has(event.id):
			problems.append("%s: duplicate id" % label)
		seen[event.id] = true
		if event.label_key.is_empty():
			problems.append("%s: label_key is empty" % label)
		if event.at_ms < 0 or event.at_ms > life_ms:
			problems.append("%s: at_ms %d is outside 0..life_ms" % [label, event.at_ms])
		if event.at_ms < previous_at:
			problems.append("%s: events are not sorted by at_ms" % label)
		previous_at = event.at_ms
	return problems
