class_name ObjectArchetype
extends Resource
## Definition of one kind of registered (time-bearing) object, authored as a .tres in
## res://data/archetypes. A prop's [code]TimeVessel[/code] names it by [member id] and builds
## its ledger record from it.

@export var id: StringName = &""
## Translation key of the name shown in the target readout.
@export var display_name_key: String = ""
@export var kind: ObjectClass.Kind = ObjectClass.Kind.BREAKABLE
## Scale class of the object's lifeline, its vessel size (docs/story/04-time-units.md §4).
## Informational: the room, not the object, sets the transfer rate.
@export var scale: ScaleClass.Scale = ScaleClass.Scale.DAYS
@export var lifeline: Lifeline
## Age at stage start in [method TimeUnits.parse] format, for example "22y" or "2h".
@export var default_age: String = "0s"
## res:// path of the prop scene.
@export var scene_path: String = ""
## Colour of the flow particles when time leaves this object.
@export var dominant_color: Color = Color.WHITE
## Start behind the T-01 safety lock. [constant ObjectClass.Kind.PERSON] objects are locked
## whatever this says.
@export var locked_by_default: bool = false


## [member default_age] in milliseconds, or -1 when it does not parse.
func default_age_ms() -> int:
	return TimeUnits.parse(default_age)


## Returns human-readable problems; empty when the definition is valid.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if id == &"":
		problems.append("id is empty")
	if display_name_key.is_empty():
		problems.append("display_name_key is empty")
	if lifeline == null:
		problems.append("lifeline is missing")
	else:
		for problem: String in lifeline.validate():
			problems.append("lifeline: %s" % problem)
	var age: int = default_age_ms()
	if age < 0:
		problems.append("default_age '%s' is not a time amount" % default_age)
	elif lifeline != null and age > lifeline.life_ms:
		problems.append("default_age '%s' is beyond the end of the lifeline" % default_age)
	if not DataChecks.is_scene_path(scene_path):
		problems.append("scene_path '%s' is not a res:// scene path" % scene_path)
	return problems
