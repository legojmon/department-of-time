extends GdUnitTestSuite
## Unit tests for StageDef (rate, objective lookup, validation) and ObjectiveDef.


func test_valid_stage_has_no_problems() -> void:
	assert_array(_valid().validate()).is_empty()


func test_rate_defaults_to_the_scale() -> void:
	var stage: StageDef = _valid()
	stage.rate_override = ""
	for value: int in ScaleClass.Scale.values():
		stage.scale = value as ScaleClass.Scale
		assert_int(stage.rate_ms_per_s()).is_equal(ScaleClass.rate_ms_per_s(stage.scale))


func test_rate_override_wins() -> void:
	var stage: StageDef = _valid()
	stage.rate_override = "12h"
	assert_int(stage.rate_ms_per_s()).is_equal(12 * TimeUnits.MS_PER_HOUR)


func test_bad_rate_override_is_zero_and_a_problem() -> void:
	var stage: StageDef = _valid()
	for text: String in ["fast", "0s", "-2d"]:
		stage.rate_override = text
		assert_int(stage.rate_ms_per_s()).is_equal(0)
		assert_array(Array(stage.validate())).is_equal(
			["rate_override '%s' is not a positive time amount" % text]
		)


func test_objective_lookup() -> void:
	var stage: StageDef = _valid()
	assert_str(stage.objective(&"exit").text_key).is_equal("objective.t.exit")
	assert_object(stage.objective(&"nope")).is_null()


func test_new_stage_reports_every_missing_field() -> void:
	var problems: PackedStringArray = StageDef.new().validate()
	(
		assert_array(Array(problems))
		. contains(
			[
				"id is empty",
				"title_key is empty",
				"department_key is empty",
				"floor_label is empty",
				"scene_path '' is not a res:// scene path",
			]
		)
	)
	assert_int(problems.size()).is_equal(5)


func test_next_stage_cannot_be_itself() -> void:
	var stage: StageDef = _valid()
	stage.next_stage_id = stage.id
	assert_array(Array(stage.validate())).is_equal(["next_stage_id points at the stage itself"])


func test_objective_problems() -> void:
	var stage: StageDef = _valid()
	stage.objectives.append(null)
	stage.objectives.append(ObjectiveDef.new(&"exit", "objective.t.exit_again"))
	stage.objectives.append(ObjectiveDef.new())
	(
		assert_array(Array(stage.validate()))
		. is_equal(
			[
				"objectives[2] is empty",
				"objectives[3]: duplicate id 'exit'",
				"objectives[4]: id is empty",
				"objectives[4]: text_key is empty",
			]
		)
	)


func test_objective_def() -> void:
	var objective: ObjectiveDef = ObjectiveDef.new(&"exit", "objective.t.exit")
	assert_str(objective.id).is_equal("exit")
	assert_str(objective.text_key).is_equal("objective.t.exit")
	assert_array(objective.validate()).is_empty()
	assert_array(Array(ObjectiveDef.new().validate())).is_equal(
		["id is empty", "text_key is empty"]
	)


func _valid() -> StageDef:
	var stage: StageDef = StageDef.new()
	stage.id = &"t"
	stage.title_key = "stage.t.title"
	stage.department_key = "department.t"
	stage.floor_label = "B1"
	stage.scale = ScaleClass.Scale.DAYS
	stage.scene_path = "res://stages/t/t.tscn"
	stage.objectives = [
		ObjectiveDef.new(&"clear_door", "objective.t.clear_door"),
		ObjectiveDef.new(&"exit", "objective.t.exit"),
	]
	return stage
