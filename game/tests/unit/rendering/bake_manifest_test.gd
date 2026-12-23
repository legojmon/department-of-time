extends GdUnitTestSuite
## Tests for the bake verification logic of tools/bake/bake.ps1 (BakeManifest).

const SCENE: String = "res://tests/visual/scenes/lookdev_room.tscn"


func test_expected_outputs_sit_next_to_the_scene() -> void:
	var outputs: PackedStringArray = BakeManifest.expected_outputs(SCENE)
	(
		assert_array(outputs)
		. contains_exactly(
			[
				"res://tests/visual/scenes/lookdev_room.lmbake",
				"res://tests/visual/scenes/lookdev_room.exr",
			]
		)
	)
	(
		assert_int(BakeManifest.outputs_of(PackedStringArray([SCENE, "res://a/b.tscn"])).size())
		. is_equal(4)
	)


func test_unchanged_reports_missing_and_identical_outputs() -> void:
	var snap_before: Dictionary = {
		"a": {"exists": true, "modified": 10, "md5": "x"},
		"b": {"exists": true, "modified": 10, "md5": "x"},
		"c": {"exists": false, "modified": 0, "md5": ""},
	}
	var snap_after: Dictionary = {
		"a": {"exists": true, "modified": 10, "md5": "x"},
		"b": {"exists": true, "modified": 20, "md5": "y"},
		"c": {"exists": false, "modified": 0, "md5": ""},
	}
	assert_array(BakeManifest.unchanged(snap_before, snap_after)).contains_exactly(["a", "c"])


func test_unchanged_accepts_new_files_and_json_floats() -> void:
	var snap_before: Dictionary = {"a": {"exists": false, "modified": 0.0, "md5": ""}}
	var snap_after: Dictionary = {"a": {"exists": true, "modified": 5, "md5": "z"}}
	assert_array(BakeManifest.unchanged(snap_before, snap_after)).is_empty()
	var same_before: Dictionary = {"a": {"exists": true, "modified": 5.0, "md5": "z"}}
	assert_array(BakeManifest.unchanged(same_before, snap_after)).contains_exactly(["a"])


func test_scan_log_reads_scene_lines_and_errors() -> void:
	var text: String = (
		"\n"
		. join(
			[
				"Godot Engine v4.8",
				"DOT_BAKE OK scene=%s seconds=42.0" % SCENE,
				"DOT_BAKE FAILED scene=res://b.tscn reason=no LightmapGI node",
				"ERROR: Condition failed. Returning: BAKE_ERROR_CANT_CREATE_IMAGE",
				"DOT_BAKE finished failed=1",
			]
		)
	)
	var scan: Dictionary = BakeManifest.scan_log(text)
	assert_array(scan["ok"]).contains_exactly([SCENE])
	assert_array(scan["failed"]).contains_exactly(["res://b.tscn"])
	var errors: PackedStringArray = scan["errors"]
	assert_int(errors.size()).is_equal(1)
	assert_bool(scan["finished"]).is_true()
	assert_int(scan["failed_count"]).is_equal(1)


func test_problems_is_empty_for_a_clean_bake() -> void:
	var text: String = "DOT_BAKE OK scene=%s seconds=3.0\nDOT_BAKE finished failed=0\n" % SCENE
	var found: PackedStringArray = BakeManifest.problems(
		PackedStringArray([SCENE]), BakeManifest.scan_log(text), PackedStringArray()
	)
	assert_array(found).is_empty()


func test_problems_catches_a_bake_that_exited_cleanly_without_output() -> void:
	# The editor exits 0 here: only the log and the files tell the truth.
	var text: String = "Godot Engine v4.8\nSCRIPT ERROR: Parse Error\n"
	var found: PackedStringArray = BakeManifest.problems(
		PackedStringArray([SCENE]),
		BakeManifest.scan_log(text),
		BakeManifest.expected_outputs(SCENE)
	)
	assert_int(found.size()).is_equal(5)
	assert_str(found[0]).contains("did not finish")


func test_snapshot_records_real_files() -> void:
	var path: String = "user://bake_manifest_test.txt"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("lightmap")
	file.close()
	var snap: Dictionary = BakeManifest.snapshot(PackedStringArray([path, "user://missing.exr"]))
	assert_bool(snap[path]["exists"]).is_true()
	assert_str(snap[path]["md5"]).is_equal("lightmap".md5_text())
	assert_bool(snap["user://missing.exr"]["exists"]).is_false()
	DirAccess.remove_absolute(path)
