extends GdUnitTestSuite
## Unit tests for LaunchOptions: command-line parsing of the game.


func test_no_arguments_is_a_normal_run() -> void:
	var options: LaunchOptions = LaunchOptions.parse([])
	assert_str(options.start_stage).is_empty()
	assert_bool(options.wants_capture()).is_false()
	assert_int(options.capture_frame).is_equal(LaunchOptions.DEFAULT_CAPTURE_FRAME)
	assert_array(options.problems).is_empty()


func test_start_and_capture() -> void:
	var options: LaunchOptions = LaunchOptions.parse(
		["--start=edu_01", "--capture=C:/captures/edu_01.png", "--capture-frame=90"]
	)
	assert_str(options.start_stage).is_equal("edu_01")
	assert_bool(options.wants_capture()).is_true()
	assert_str(options.capture_path).is_equal("C:/captures/edu_01.png")
	assert_int(options.capture_frame).is_equal(90)
	assert_array(options.problems).is_empty()


func test_relative_capture_path_is_refused() -> void:
	var options: LaunchOptions = LaunchOptions.parse(["--capture=shots/title.png"])
	assert_bool(options.wants_capture()).is_true()
	assert_array(options.problems).has_size(1)


func test_user_capture_path_is_accepted() -> void:
	var options: LaunchOptions = LaunchOptions.parse(["--capture=user://captures/title.png"])
	assert_array(options.problems).is_empty()


func test_bad_values_are_reported() -> void:
	var options: LaunchOptions = LaunchOptions.parse(["--capture-frame=soon", "--start=", "--fly"])
	assert_int(options.capture_frame).is_equal(LaunchOptions.DEFAULT_CAPTURE_FRAME)
	assert_array(options.problems).has_size(3)
