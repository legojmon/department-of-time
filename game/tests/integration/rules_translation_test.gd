extends GdUnitTestSuite
## Every player-facing text of the exchange rules (docs/DECISIONS.md P28, P30) has a key in
## game/loc/rules.csv with Korean and English text, and the code uses those keys. The tables
## the import generates are checked on their own, so a missing project registration fails
## only the registration test, with the setting to add in its message.

const CSV_PATH: String = "res://loc/rules.csv"
const TRANSLATIONS_SETTING: String = "internationalization/locale/translations"
const TABLES: Dictionary[String, String] = {
	"ko": "res://loc/rules.ko.translation",
	"en": "res://loc/rules.en.translation",
}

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


func test_generated_tables_translate_every_rules_key() -> void:
	for locale: String in TABLES:
		var table: Translation = load(TABLES[locale]) as Translation
		assert_object(table).override_failure_message(TABLES[locale]).is_not_null()
		if table == null:
			continue
		assert_str(table.locale).is_equal(locale)
		for key: String in _code_keys():
			var text: String = table.get_message(StringName(key))
			var label: String = "%s: %s" % [locale, key]
			assert_str(text).override_failure_message(label).is_not_empty()
			assert_str(text).override_failure_message(label).is_not_equal(key)
	var korean: Translation = load(TABLES["ko"]) as Translation
	if korean != null:
		assert_str(korean.get_message(StringName(StageRoot.CARRY_OUT_NOTICE_KEY))).is_equal(
			"반출 결재."
		)


func test_the_project_registers_the_rules_tables() -> void:
	var registered: PackedStringArray = ProjectSettings.get_setting(
		TRANSLATIONS_SETTING, PackedStringArray()
	)
	for path: String in TABLES.values():
		(
			assert_bool(registered.has(path))
			. override_failure_message("add %s to %s" % [path, TRANSLATIONS_SETTING])
			. is_true()
		)
	for locale: String in TABLES:
		TranslationServer.set_locale(locale)
		for key: String in _code_keys():
			var text: String = TranslationServer.translate(StringName(key))
			assert_str(text).override_failure_message("%s: %s" % [locale, key]).is_not_equal(key)


func _code_keys() -> PackedStringArray:
	return [
		StageRoot.CARRY_OUT_NOTICE_KEY,
		TransferDriver.STRUCK_OFF_NOTICE_KEY,
		ExchangeCheck.STRUCK_OFF_KEY,
		"event.fallen_cabinet.rotted",
	]
