extends GdUnitTestSuite
## Integration tests that drive the main scene with real input events.
## Input events are not delivered under --headless, so these tests skip there and run in
## the windowed test run (addons/gdUnit4/runtest.cmd, or tools/dev.ps1 test -Windowed).

const APP_SCENE: String = "res://app/app.tscn"
const SKIP_REASON: String = "needs a window: input events are not delivered headless"

# gdUnit reads the do_skip and skip_reason parameters itself; the tests never use them.
# gdlint: disable=unused-argument
@warning_ignore("unused_parameter")
func test_enter_on_the_title_starts_the_game(
	do_skip: bool = DisplayServer.get_name() == "headless", skip_reason: String = SKIP_REASON
) -> void:
	var runner: GdUnitSceneRunner = scene_runner(APP_SCENE)
	# The play-test scene would replace the test runner; go through the stage loader instead.
	(runner.scene() as App).start_scene = ""
	await _expect_state(runner, App.State.TITLE)
	runner.simulate_key_pressed(KEY_ENTER)
	@warning_ignore("redundant_await")  # A coroutine at run time.
	await runner.await_input_processed()
	await _expect_state(runner, App.State.PLAYING)


@warning_ignore("unused_parameter")
func test_escape_pauses_and_resumes(
	do_skip: bool = DisplayServer.get_name() == "headless", skip_reason: String = SKIP_REASON
) -> void:
	var runner: GdUnitSceneRunner = scene_runner(APP_SCENE)
	(runner.scene() as App).start_scene = ""
	await _expect_state(runner, App.State.TITLE)
	(runner.scene() as App).start_game()
	await _expect_state(runner, App.State.PLAYING)
	runner.simulate_key_pressed(KEY_ESCAPE)
	@warning_ignore("redundant_await")  # A coroutine at run time.
	await runner.await_input_processed()
	await _expect_state(runner, App.State.PAUSED)
	assert_bool(get_tree().paused).is_true()
	runner.simulate_key_pressed(KEY_ESCAPE)
	@warning_ignore("redundant_await")  # A coroutine at run time.
	await runner.await_input_processed()
	await _expect_state(runner, App.State.PLAYING)
	assert_bool(get_tree().paused).is_false()


# gdlint: enable=unused-argument
func _expect_state(runner: GdUnitSceneRunner, wanted: App.State) -> void:
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await runner.await_func("state").wait_until(2000).is_equal(wanted)
