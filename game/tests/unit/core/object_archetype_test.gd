extends GdUnitTestSuite
## Unit tests for ObjectArchetype.validate() and DataChecks.

const DAY: int = TimeUnits.MS_PER_DAY


func test_valid_archetype_has_no_problems() -> void:
	assert_array(_valid().validate()).is_empty()


func test_default_age_in_milliseconds() -> void:
	var archetype: ObjectArchetype = _valid()
	assert_int(archetype.default_age_ms()).is_equal(2 * TimeUnits.MS_PER_HOUR)
	archetype.default_age = "soon"
	assert_int(archetype.default_age_ms()).is_equal(-1)


func test_new_archetype_reports_every_missing_field() -> void:
	var problems: PackedStringArray = ObjectArchetype.new().validate()
	(
		assert_array(Array(problems))
		. contains(
			[
				"id is empty",
				"display_name_key is empty",
				"lifeline is missing",
				"scene_path '' is not a res:// scene path",
			]
		)
	)
	assert_int(problems.size()).is_equal(4)


func test_lifeline_problems_are_prefixed() -> void:
	var archetype: ObjectArchetype = _valid()
	archetype.lifeline.life_ms = 0
	assert_array(Array(archetype.validate())).contains(
		["lifeline: life_ms must be positive, got 0"]
	)


func test_default_age_must_parse() -> void:
	var archetype: ObjectArchetype = _valid()
	archetype.default_age = "two days"
	assert_array(Array(archetype.validate())).is_equal(
		["default_age 'two days' is not a time amount"]
	)


func test_default_age_must_fit_on_the_lifeline() -> void:
	var archetype: ObjectArchetype = _valid()
	archetype.default_age = "13d"
	assert_array(Array(archetype.validate())).is_equal(
		["default_age '13d' is beyond the end of the lifeline"]
	)
	archetype.default_age = "12d"
	assert_array(archetype.validate()).is_empty()


func test_scene_path_must_be_a_res_scene() -> void:
	var archetype: ObjectArchetype = _valid()
	for path: String in [
		"", "entities/x.tscn", "user://x.tscn", "uid://abc", "res://x.gd", "C:/x.tscn"
	]:
		archetype.scene_path = path
		assert_array(archetype.validate()).override_failure_message(path).has_size(1)
	archetype.scene_path = "res://entities/objects/x/x.scn"
	assert_array(archetype.validate()).is_empty()


func test_data_checks_scene_path() -> void:
	assert_bool(DataChecks.is_scene_path("res://stages/edu_01/edu_01.tscn")).is_true()
	assert_bool(DataChecks.is_scene_path("res://stages/edu_01/edu_01.scn")).is_true()
	assert_bool(DataChecks.is_scene_path("res://stages/edu_01/edu_01.tres")).is_false()
	assert_bool(DataChecks.is_scene_path("stages/edu_01.tscn")).is_false()


func _valid() -> ObjectArchetype:
	var archetype: ObjectArchetype = ObjectArchetype.new()
	archetype.id = &"cake"
	archetype.display_name_key = "object.cake.name"
	archetype.kind = ObjectClass.Kind.CONSUMABLE
	archetype.lifeline = Lifeline.new(12 * DAY, [LifelineEvent.new(DAY, &"cream", "k")])
	archetype.default_age = "2h"
	archetype.scene_path = "res://entities/objects/cake/cake.tscn"
	return archetype
