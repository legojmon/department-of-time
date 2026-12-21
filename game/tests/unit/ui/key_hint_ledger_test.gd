extends GdUnitTestSuite
## Unit tests for KeyHintLedger: key hints are shown only the first three times
## (docs/design/20-ui-typography.md §3), and the counts survive a restart.

const SCRATCH_FILE: String = "user://test_ui_hints.cfg"


func before_test() -> void:
	_remove_scratch()


func after_test() -> void:
	_remove_scratch()


func test_a_hint_shows_three_times() -> void:
	var ledger: KeyHintLedger = KeyHintLedger.new(SCRATCH_FILE)
	for shown: int in KeyHintLedger.MAX_SHOWS:
		assert_bool(ledger.should_show(&"transfer")).is_true()
		ledger.record_shown(&"transfer")
	assert_bool(ledger.should_show(&"transfer")).is_false()
	assert_int(ledger.times_shown(&"transfer")).is_equal(3)
	assert_bool(ledger.should_show(&"swap_targets")).is_true()


func test_counts_survive_a_restart() -> void:
	var first: KeyHintLedger = KeyHintLedger.new(SCRATCH_FILE)
	first.record_shown(&"transfer")
	first.record_shown(&"transfer")
	var second: KeyHintLedger = KeyHintLedger.new(SCRATCH_FILE)
	assert_int(second.times_shown(&"transfer")).is_equal(2)


func test_reset_forgets() -> void:
	var ledger: KeyHintLedger = KeyHintLedger.new(SCRATCH_FILE)
	ledger.record_shown(&"transfer")
	ledger.reset()
	assert_int(KeyHintLedger.new(SCRATCH_FILE).times_shown(&"transfer")).is_equal(0)


func test_bad_counts_in_the_file_are_clamped_or_ignored() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value("shown", "transfer", 99)
	file.set_value("shown", "swap_targets", "often")
	file.save(SCRATCH_FILE)
	var ledger: KeyHintLedger = KeyHintLedger.new(SCRATCH_FILE)
	assert_int(ledger.times_shown(&"transfer")).is_equal(KeyHintLedger.MAX_SHOWS)
	assert_int(ledger.times_shown(&"swap_targets")).is_equal(0)


func _remove_scratch() -> void:
	if FileAccess.file_exists(SCRATCH_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH_FILE))
