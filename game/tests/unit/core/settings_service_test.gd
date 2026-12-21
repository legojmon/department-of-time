extends GdUnitTestSuite
## Unit tests for SettingsService (autoload Settings): defaults, validation, persistence.

var _settings: SettingsService


func before_test() -> void:
	_settings = auto_free(SettingsService.new())
	_settings.file_path = create_temp_dir("settings_service_test").path_join("settings.cfg")


func after_test() -> void:
	clean_temp_dir()


func test_starts_with_defaults() -> void:
	assert_bool(_settings.get_bool(&"video", &"vsync")).is_true()
	assert_float(_settings.get_float(&"input", &"mouse_sensitivity")).is_equal_approx(0.12, 0.0001)
	assert_str(_settings.get_string(&"interface", &"locale")).is_empty()


func test_numbers_are_clamped() -> void:
	assert_bool(_settings.set_value(&"interface", &"subtitle_scale", 4.0)).is_true()
	assert_float(_settings.get_float(&"interface", &"subtitle_scale")).is_equal(1.5)
	assert_bool(_settings.set_value(&"video", &"quality_tier", -3)).is_true()
	assert_int(_settings.get_int(&"video", &"quality_tier")).is_equal(0)


func test_int_is_accepted_for_float_setting() -> void:
	assert_bool(_settings.set_value(&"interface", &"subtitle_scale", 1)).is_true()
	assert_float(_settings.get_float(&"interface", &"subtitle_scale")).is_equal(1.0)


func test_wrong_type_is_rejected() -> void:
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await (
		assert_error(func() -> void: _settings.set_value(&"video", &"vsync", "yes"))
		. is_push_error("Settings: video/vsync rejects String")
	)
	assert_bool(_settings.get_bool(&"video", &"vsync")).is_true()


func test_changed_is_emitted_only_for_real_changes() -> void:
	var monitor: Object = monitor_signals(_settings, false)
	_settings.set_value(&"interface", &"subtitle_scale", 1.0)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).wait_until(200).is_not_emitted(
		"changed", [&"interface", &"subtitle_scale"]
	)
	_settings.set_value(&"interface", &"subtitle_scale", 1.25)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await assert_signal(monitor).is_emitted("changed", [&"interface", &"subtitle_scale"])


func test_save_and_load_round_trip() -> void:
	_settings.set_value(&"input", &"invert_y", true)
	_settings.set_value(&"interface", &"subtitle_scale", 1.25)
	assert_int(_settings.save_to_disk()).is_equal(OK)
	var reloaded: SettingsService = auto_free(SettingsService.new())
	reloaded.file_path = _settings.file_path
	reloaded.load_from_disk()
	assert_bool(reloaded.get_bool(&"input", &"invert_y")).is_true()
	assert_float(reloaded.get_float(&"interface", &"subtitle_scale")).is_equal(1.25)


func test_load_ignores_values_of_the_wrong_type() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value("interface", "subtitle_scale", "huge")
	file.set_value("input", "invert_y", true)
	file.save(_settings.file_path)
	_settings.load_from_disk()
	assert_float(_settings.get_float(&"interface", &"subtitle_scale")).is_equal(1.0)
	assert_bool(_settings.get_bool(&"input", &"invert_y")).is_true()
