extends GdUnitTestSuite
## Tests for DatabaseService (autoload Database): typed lookups on the shipped data, and
## validation at load time against fixture folders written to a temporary directory.

var _database: DatabaseService
var _root: String


func before_test() -> void:
	_root = create_temp_dir("database_service_test")
	DirAccess.make_dir_recursive_absolute(_root.path_join("archetypes"))
	DirAccess.make_dir_recursive_absolute(_root.path_join("stages"))
	_database = auto_free(DatabaseService.new())
	_database.archetype_dir = _root.path_join("archetypes")
	_database.stage_dir = _root.path_join("stages")


func after_test() -> void:
	clean_temp_dir()


func test_autoload_serves_the_shipped_definitions() -> void:
	(
		assert_array(Database.archetype_ids())
		. is_equal(
			[
				&"birthday_cake",
				&"blank_reel",
				&"fallen_cabinet",
				&"ice_floor",
				&"jammed_shutter",
				&"leaning_locker",
				&"seized_shutter",
				&"supply_clock",
				&"wall_clock",
				&"wearer",
			]
		)
	)
	assert_array(Database.stage_ids()).is_equal(
		[&"edu_01", &"playtest_ice", &"playtest_ledge", &"playtest_wearer"]
	)
	var cabinet: ObjectArchetype = Database.archetype(&"fallen_cabinet")
	assert_str(cabinet.id).is_equal("fallen_cabinet")
	var stage: StageDef = Database.stage(&"edu_01")
	assert_str(stage.floor_label).is_equal("B1")


func test_shipped_data_has_no_problems() -> void:
	assert_array(Array(Database.problems())).is_empty()


func test_unknown_ids_return_null() -> void:
	assert_object(Database.archetype(&"no_such_thing")).is_null()
	assert_object(Database.stage(&"no_such_stage")).is_null()


func test_valid_fixtures_load_without_problems() -> void:
	_save(_archetype(&"cake"), "archetypes/cake.tres")
	_save(_archetype(&"clock"), "archetypes/nested/clock.tres")
	_save(_stage(&"room"), "stages/room.tres")
	_database.reload()
	assert_array(_database.archetype_ids()).is_equal([&"cake", &"clock"])
	assert_array(_database.stage_ids()).is_equal([&"room"])
	assert_array(Array(_database.problems())).is_empty()


func test_invalid_definition_is_reported_and_left_out() -> void:
	var broken: ObjectArchetype = _archetype(&"broken")
	broken.display_name_key = ""
	var path: String = _save(broken, "archetypes/broken.tres")
	_database.reload()
	assert_object(_database.archetype(&"broken")).is_null()
	assert_array(Array(_database.problems())).is_equal(["%s: display_name_key is empty" % path])


func test_wrong_class_is_reported() -> void:
	var path: String = _save(_stage(&"room"), "archetypes/room.tres")
	_database.reload()
	assert_array(_database.archetype_ids()).is_empty()
	assert_array(Array(_database.problems())).is_equal(
		["%s: is not a resource of class ObjectArchetype" % path]
	)


func test_duplicate_id_is_reported_and_the_first_kept() -> void:
	_save(_archetype(&"cake"), "archetypes/a_cake.tres")
	var second: String = _save(_archetype(&"cake"), "archetypes/b_cake.tres")
	_database.reload()
	assert_array(_database.archetype_ids()).is_equal([&"cake"])
	assert_str(_database.archetype(&"cake").resource_path).ends_with("a_cake.tres")
	assert_array(Array(_database.problems())).is_equal(
		["%s: id 'cake' is already used by another definition" % second]
	)


func test_unknown_next_stage_is_reported() -> void:
	var stage: StageDef = _stage(&"room")
	stage.next_stage_id = &"nowhere"
	var path: String = _save(stage, "stages/room.tres")
	_database.reload()
	assert_array(Array(_database.problems())).is_equal(
		["%s: next_stage_id 'nowhere' is not a known stage" % path]
	)


func test_linked_stages_are_fine() -> void:
	var first: StageDef = _stage(&"first")
	first.next_stage_id = &"second"
	_save(first, "stages/first.tres")
	_save(_stage(&"second"), "stages/second.tres")
	_database.reload()
	assert_array(Array(_database.problems())).is_empty()


func test_missing_folders_give_an_empty_registry() -> void:
	_database.archetype_dir = _root.path_join("nothing_here")
	_database.stage_dir = _root.path_join("nor_here")
	_database.reload()
	assert_array(_database.archetype_ids()).is_empty()
	assert_array(_database.stage_ids()).is_empty()
	assert_array(Array(_database.problems())).is_empty()


func test_reload_starts_from_scratch() -> void:
	var broken: ObjectArchetype = _archetype(&"broken")
	broken.id = &""
	var path: String = _save(broken, "archetypes/broken.tres")
	_database.reload()
	assert_int(_database.problems().size()).is_equal(1)
	DirAccess.remove_absolute(path)
	_save(_archetype(&"cake"), "archetypes/cake.tres")
	_database.reload()
	assert_array(Array(_database.problems())).is_empty()
	assert_array(_database.archetype_ids()).is_equal([&"cake"])


func test_problems_is_a_copy() -> void:
	_database.problems().append("tampered")
	assert_array(Array(_database.problems())).is_empty()


func _save(resource: Resource, relative_path: String) -> String:
	var path: String = _root.path_join(relative_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	assert_int(ResourceSaver.save(resource, path)).is_equal(OK)
	return path


func _archetype(id: StringName) -> ObjectArchetype:
	var archetype: ObjectArchetype = ObjectArchetype.new()
	archetype.id = id
	archetype.display_name_key = "object.%s.name" % id
	archetype.lifeline = Lifeline.new(TimeUnits.MS_PER_DAY)
	archetype.default_age = "1h"
	archetype.scene_path = "res://entities/objects/%s/%s.tscn" % [id, id]
	return archetype


func _stage(id: StringName) -> StageDef:
	var stage: StageDef = StageDef.new()
	stage.id = id
	stage.title_key = "stage.%s.title" % id
	stage.department_key = "department.test"
	stage.floor_label = "B9"
	stage.scene_path = "res://stages/%s/%s.tscn" % [id, id]
	return stage
