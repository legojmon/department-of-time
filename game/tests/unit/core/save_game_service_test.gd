extends GdUnitTestSuite
## Unit tests for SaveGameService (autoload SaveGame): round trips and rejected files.

var _saves: SaveGameService


func before_test() -> void:
	_saves = auto_free(SaveGameService.new())
	_saves.save_dir = create_temp_dir("save_game_service_test")


func after_test() -> void:
	clean_temp_dir()


func test_round_trip_keeps_values() -> void:
	var state: Dictionary = {"stage": "edu_01", "ages": {"fallen_cabinet": 693792000000.0}}
	assert_int(_saves.write_slot(3, state)).is_equal(OK)
	assert_dict(_saves.read_slot(3)).is_equal(state)


func test_integers_come_back_as_floats() -> void:
	_saves.write_slot(1, {"checkpoint": 3})
	var checkpoint: Variant = _saves.read_slot(1).get("checkpoint")
	assert_int(typeof(checkpoint)).is_equal(TYPE_FLOAT)


func test_write_replaces_previous_save_and_leaves_no_temp_file() -> void:
	_saves.write_slot(1, {"stage": "edu_01"})
	_saves.write_slot(1, {"stage": "edu_02"})
	assert_dict(_saves.read_slot(1)).is_equal({"stage": "edu_02"})
	assert_bool(FileAccess.file_exists(_saves.slot_path(1) + ".tmp")).is_false()


func test_missing_slot_reads_as_empty() -> void:
	assert_bool(_saves.has_slot(7)).is_false()
	assert_dict(_saves.read_slot(7)).is_empty()


func test_file_that_is_not_an_object_is_rejected() -> void:
	_write_raw(2, "[1, 2, 3]")
	assert_dict(_saves.read_slot(2)).is_empty()


func test_unknown_format_is_rejected() -> void:
	_write_raw(2, JSON.stringify({"format": SaveGameService.FORMAT_VERSION + 1, "state": {}}))
	assert_dict(_saves.read_slot(2)).is_empty()


func test_delete_slot() -> void:
	_saves.write_slot(4, {"stage": "edu_01"})
	assert_bool(_saves.has_slot(4)).is_true()
	assert_int(_saves.delete_slot(4)).is_equal(OK)
	assert_bool(_saves.has_slot(4)).is_false()
	assert_int(_saves.delete_slot(4)).is_equal(OK)


func _write_raw(slot: int, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_saves.save_dir)
	var file: FileAccess = FileAccess.open(_saves.slot_path(slot), FileAccess.WRITE)
	file.store_string(text)
	file.close()
