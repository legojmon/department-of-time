extends GdUnitTestSuite
## Unit tests for FrameCapture: which output paths a capture may write to, and the
## headless guard that keeps a capture from waiting forever for a frame.


func test_absolute_and_user_png_paths_are_valid() -> void:
	assert_bool(FrameCapture.is_valid_output_path("C:/captures/title.png")).is_true()
	assert_bool(FrameCapture.is_valid_output_path("/tmp/title.PNG")).is_true()
	assert_bool(FrameCapture.is_valid_output_path("user://captures/title.png")).is_true()


func test_paths_inside_the_project_are_refused() -> void:
	assert_bool(FrameCapture.is_valid_output_path("captures/title.png")).is_false()
	assert_bool(FrameCapture.is_valid_output_path("res://title.png")).is_false()


func test_non_png_paths_are_refused() -> void:
	assert_bool(FrameCapture.is_valid_output_path("C:/captures/title.jpg")).is_false()
	assert_bool(FrameCapture.is_valid_output_path("")).is_false()


func test_bad_path_is_reported_before_rendering() -> void:
	var result: FrameCapture.Result = await FrameCapture.capture(get_viewport(), 0, "title.png")
	assert_int(result).is_equal(FrameCapture.Result.BAD_PATH)


# gdUnit reads the do_skip and skip_reason parameters itself; the test never uses them.
# gdlint: disable=unused-argument
@warning_ignore("unused_parameter")
func test_headless_capture_returns_at_once(
	do_skip: bool = DisplayServer.get_name() != "headless",
	skip_reason: String = "only meaningful under --headless"
) -> void:
	var path: String = "user://frame_capture_test.png"
	var result: FrameCapture.Result = await FrameCapture.capture(get_viewport(), 1, path)
	assert_int(result).is_equal(FrameCapture.Result.NO_RENDERER)
