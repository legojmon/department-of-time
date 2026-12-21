extends GdUnitTestSuite
## Integration tests for the Stages autoload (StageDirector) with the real Database and Events.

const FIXTURE_STAGE: String = "res://tests/smoke/smoke_stage.tscn"

var _mount: Node3D


func before_test() -> void:
	_mount = auto_free(Node3D.new())
	add_child(_mount)
	Stages.set_mount(_mount)


func after_test() -> void:
	Stages.unload()
	Stages.set_mount(null)


func test_unknown_stage_fails_on_a_later_frame() -> void:
	var monitor: Object = monitor_signals(Stages, false)
	Stages.load_stage(&"no_such_stage")
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).wait_until(1000).is_emitted(
		"stage_load_failed", [&"no_such_stage", StageDirector.LoadFailure.UNKNOWN_STAGE]
	)
	assert_object(Stages.current()).is_null()


func test_scene_is_mounted_and_announced() -> void:
	var monitor: Object = monitor_signals(Events, false)
	Stages.load_stage_scene(&"fixture", FIXTURE_STAGE)
	assert_bool(Stages.is_loading()).is_true()
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).wait_until(2000).is_emitted("stage_loaded", [&"fixture"])
	assert_str(Stages.current_id()).is_equal("fixture")
	assert_object(Stages.current().get_parent()).is_same(_mount)


func test_unload_removes_the_stage() -> void:
	var monitor: Object = monitor_signals(Stages, false)
	Stages.load_stage_scene(&"fixture", FIXTURE_STAGE)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(Events).wait_until(2000).is_emitted("stage_loaded", [&"fixture"])
	Stages.unload()
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).is_emitted("stage_unloaded", [&"fixture"])
	assert_object(Stages.current()).is_null()
	assert_int(_mount.get_child_count()).is_equal(0)


func test_missing_scene_fails() -> void:
	var monitor: Object = monitor_signals(Stages, false)
	Stages.load_stage_scene(&"ghost", "res://tests/smoke/does_not_exist.tscn")
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).wait_until(1000).is_emitted(
		"stage_load_failed", [&"ghost", StageDirector.LoadFailure.NO_SCENE]
	)


func test_no_mount_fails() -> void:
	Stages.set_mount(null)
	var monitor: Object = monitor_signals(Stages, false)
	Stages.load_stage_scene(&"fixture", FIXTURE_STAGE)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).wait_until(1000).is_emitted(
		"stage_load_failed", [&"fixture", StageDirector.LoadFailure.NO_MOUNT]
	)


func test_root_that_is_not_a_stage_root_fails() -> void:
	var monitor: Object = monitor_signals(Stages, false)
	Stages.load_stage_scene(&"plain", "res://tests/integration/fixtures/not_a_stage.tscn")
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).wait_until(2000).is_emitted(
		"stage_load_failed", [&"plain", StageDirector.LoadFailure.BAD_ROOT]
	)
	assert_object(Stages.current()).is_null()
	assert_int(_mount.get_child_count()).is_equal(0)


func test_current_stage_is_a_stage_root() -> void:
	Stages.load_stage_scene(&"fixture", FIXTURE_STAGE)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(Events).wait_until(2000).is_emitted("stage_loaded", [&"fixture"])
	var stage: StageRoot = Stages.current()
	assert_object(stage).is_not_null()
	assert_object(stage.ledger).is_not_null()
