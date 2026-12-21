class_name StageDef
extends Resource
## Definition of one stage (a dead zone), authored as a .tres in res://data/stages.
## [code]Stages.load_stage()[/code] looks it up by [member id] and loads [member scene_path];
## the scene's [code]StageRoot[/code] reads the rate and objectives from it.

@export var id: StringName = &""
## Translation key of the room's title.
@export var title_key: String = ""
## Translation key of the department shown on the badge panel.
@export var department_key: String = ""
## Floor shown on the badge panel, for example "B1". Not translated.
@export var floor_label: String = ""
## Scale of the room; sets the default transfer rate.
@export var scale: ScaleClass.Scale = ScaleClass.Scale.SECONDS
## Amount moved per real second at full speed, in [method TimeUnits.parse] format, when the
## room overrides its scale's rate; empty to use the scale default.
@export var rate_override: String = ""
## res:// path of the stage scene. Its root must be a StageRoot.
@export var scene_path: String = ""
## Stage that follows this one; empty when none is defined yet.
@export var next_stage_id: StringName = &""
@export var objectives: Array[ObjectiveDef] = []


## Transfer rate of the room in milliseconds per real second: [member rate_override] when
## set, otherwise the scale's default. 0 when the override does not parse.
func rate_ms_per_s() -> int:
	if rate_override.is_empty():
		return ScaleClass.rate_ms_per_s(scale)
	return maxi(TimeUnits.parse(rate_override), 0)


## The objective with [param objective_id], or null.
func objective(objective_id: StringName) -> ObjectiveDef:
	for candidate: ObjectiveDef in objectives:
		if candidate != null and candidate.id == objective_id:
			return candidate
	return null


## Returns human-readable problems; empty when the definition is valid. Cross-references to
## other stages are checked by [code]Database[/code].
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if id == &"":
		problems.append("id is empty")
	if title_key.is_empty():
		problems.append("title_key is empty")
	if department_key.is_empty():
		problems.append("department_key is empty")
	if floor_label.is_empty():
		problems.append("floor_label is empty")
	if rate_ms_per_s() <= 0:
		problems.append("rate_override '%s' is not a positive time amount" % rate_override)
	if not DataChecks.is_scene_path(scene_path):
		problems.append("scene_path '%s' is not a res:// scene path" % scene_path)
	if next_stage_id != &"" and next_stage_id == id:
		problems.append("next_stage_id points at the stage itself")
	var seen: Dictionary[StringName, bool] = {}
	for index: int in objectives.size():
		var entry: ObjectiveDef = objectives[index]
		if entry == null:
			problems.append("objectives[%d] is empty" % index)
			continue
		for problem: String in entry.validate():
			problems.append("objectives[%d]: %s" % [index, problem])
		if entry.id != &"" and seen.has(entry.id):
			problems.append("objectives[%d]: duplicate id '%s'" % [index, entry.id])
		seen[entry.id] = true
	return problems
