extends GdUnitTestSuite
## Unit tests for LogService (autoload Log): line format and the engine-error counter.


func test_format_line_has_time_level_channel_and_message() -> void:
	var line: String = LogService.format_line(LogService.Level.WARN, &"stage", "door stuck", 12.5)
	assert_str(line).is_equal("  12.500 WARN  [stage] door stuck")


func test_engine_warnings_are_counted() -> void:
	var service: LogService = auto_free(LogService.new())
	push_warning("log_service_test: expected warning")
	assert_int(service.engine_warning_count()).is_equal(1)
	assert_int(service.engine_error_count()).is_equal(0)


func test_engine_errors_are_counted() -> void:
	var service: LogService = auto_free(LogService.new())
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await (
		assert_error(func() -> void: push_error("log_service_test: expected error"))
		. is_push_error("log_service_test: expected error")
	)
	assert_int(service.engine_error_count()).is_equal(1)


func test_log_messages_are_not_engine_errors() -> void:
	var service: LogService = auto_free(LogService.new())
	service.error(&"test", "log_service_test: expected message, not an engine error")
	service.warn(&"test", "log_service_test: expected message, not an engine warning")
	assert_int(service.engine_error_count()).is_equal(0)
	assert_int(service.engine_warning_count()).is_equal(0)
