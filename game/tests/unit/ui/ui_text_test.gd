extends GdUnitTestSuite
## Unit tests for UiText: the interface's strings reach the screen even when the project
## settings do not list the interface's translation files.


func after() -> void:
	UiText.ensure_translations()


func test_late_translations_reach_text_that_is_already_on_screen() -> void:
	UiText.forget()
	if not UiText.missing():
		# The project settings list the files: there is no fallback to test.
		UiText.ensure_translations()
		assert_int(UiText.added_count()).is_equal(0)
		return
	var probe: TranslationProbe = auto_free(TranslationProbe.new())
	add_child(probe)
	UiText.ensure_translations()
	assert_bool(UiText.missing()).is_false()
	assert_int(UiText.added_count()).is_equal(UiText.TRANSLATION_PATHS.size())
	# A control translates when its text is set; one made before the files were added only
	# shows its words after being told the translations changed.
	assert_int(probe.changes).is_greater_equal(1)
	var told: int = probe.changes
	UiText.ensure_translations()
	assert_int(probe.changes).is_equal(told)


func test_every_interface_key_has_both_languages() -> void:
	UiText.ensure_translations()
	var saved: String = TranslationServer.get_locale()
	for locale: String in ["ko", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in [
			"hud.meter.burden",
			"hud.check.wearer_printed",
			"hud.wearer.age",
			"menu.pause.restart",
			"menu.pause.restart_note",
		]:
			assert_str(tr(key)).is_not_equal(key)
	TranslationServer.set_locale(saved)


## Counts the times it is told that the translations changed.
class TranslationProbe:
	extends Node

	var changes: int = 0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			changes += 1
