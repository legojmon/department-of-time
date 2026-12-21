extends GdUnitTestSuite
## Every player-facing text of the exchange rules (docs/DECISIONS.md P28, P30) has a key in
## game/loc/rules.csv with Korean and English text, and the code uses those keys.

const CSV_PATH: String = "res://loc/rules.csv"

var _locale_before: String


func before() -> void:
	_locale_before = TranslationServer.get_locale()


func after() -> void:
	TranslationServer.set_locale(_locale_before)


func test_rules_csv_has_the_project_columns() -> void:
	var file: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
	assert_object(file).is_not_null()
	assert_array(Array(file.get_csv_line())).is_equal(["keys", "ko", "en"])
	var keys: PackedStringArray = []
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() == 1 and row[0].is_empty():
			continue
		assert_int(row.size()).override_failure_message(",".join(row)).is_equal(3)
		assert_bool(keys.has(row[0])).override_failure_message(row[0]).is_false()
		keys.append(row[0])
		assert_str(row[1]).override_failure_message(row[0]).is_not_empty()
		assert_str(row[2]).override_failure_message(row[0]).is_not_empty()
	for key: String in _code_keys():
		assert_bool(keys.has(key)).override_failure_message(key).is_true()


func test_every_rules_key_is_translated_in_both_languages() -> void:
	for locale: String in ["ko", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in _code_keys():
			var text: String = TranslationServer.translate(StringName(key))
			assert_str(text).override_failure_message("%s: %s" % [locale, key]).is_not_equal(key)


func test_korean_carry_out_notice() -> void:
	TranslationServer.set_locale("ko")
	assert_str(TranslationServer.translate(StringName(StageRoot.CARRY_OUT_NOTICE_KEY))).is_equal(
		"반출 결재."
	)


func _code_keys() -> PackedStringArray:
	return [
		StageRoot.CARRY_OUT_NOTICE_KEY,
		TransferDriver.STRUCK_OFF_NOTICE_KEY,
		ExchangeCheck.STRUCK_OFF_KEY,
		"event.fallen_cabinet.rotted",
	]
