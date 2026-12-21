class_name ObjectiveDef
extends Resource
## One objective of a stage, shown on the badge panel. The stage scene decides when it is
## done and reports it through [code]StageRoot.set_objective()[/code].

@export var id: StringName = &""
## Translation key of the objective text.
@export var text_key: String = ""


func _init(objective_id: StringName = &"", objective_text_key: String = "") -> void:
	id = objective_id
	text_key = objective_text_key


## Returns human-readable problems; empty when the objective is valid.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if id == &"":
		problems.append("id is empty")
	if text_key.is_empty():
		problems.append("text_key is empty")
	return problems
