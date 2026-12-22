extends GdUnitTestSuite
## Unit tests for UiFormat: signed pairs (docs/story/04-time-units.md §2), relative event
## times, thousands separators, tick steps and the rule-outcome translation keys.

const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _locale: String = ""


func before() -> void:
	UiText.ensure_translations()
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("ko")


func after() -> void:
	TranslationServer.set_locale(_locale)


func test_signed_pair_puts_minus_on_the_past_and_plus_on_the_future() -> void:
	var pair: PackedStringArray = UiFormat.signed_pair(2 * DAY)
	assert_int(pair.size()).is_equal(2)
	assert_str(pair[0]).starts_with(TimeUnits.MINUS_SIGN)
	assert_str(pair[1]).starts_with("+")
	assert_str(pair[0]).is_equal(TimeUnits.format_amount(-2 * DAY))
	assert_str(pair[1]).is_equal(TimeUnits.format_amount(2 * DAY, true))


func test_signed_pair_sides_have_the_same_magnitude() -> void:
	for moved: int in [1, 999, 61_000, 3 * HOUR + 1, 22 * YEAR + 5 * DAY, -4 * DAY]:
		var pair: PackedStringArray = UiFormat.signed_pair(moved)
		assert_str(pair[0].trim_prefix(TimeUnits.MINUS_SIGN)).is_equal(pair[1].trim_prefix("+"))


func test_signed_pair_of_zero_has_no_sign() -> void:
	var pair: PackedStringArray = UiFormat.signed_pair(0)
	assert_str(pair[0]).is_equal(pair[1])
	assert_bool(pair[0].begins_with(TimeUnits.MINUS_SIGN)).is_false()
	assert_bool(pair[1].begins_with("+")).is_false()


func test_amount_is_unsigned() -> void:
	assert_str(UiFormat.amount(-3 * HOUR)).is_equal(TimeUnits.format_amount(3 * HOUR))


func test_relative_reads_ago_ahead_and_now() -> void:
	var amount: String = TimeUnits.format_amount(2 * DAY)
	assert_str(UiFormat.relative(DAY, 3 * DAY)).is_equal("%s 전" % amount)
	assert_str(UiFormat.relative(5 * DAY, 3 * DAY)).is_equal("%s 후" % amount)
	assert_str(UiFormat.relative(3 * DAY, 3 * DAY)).is_equal("지금")


func test_relative_follows_the_locale() -> void:
	var korean: String = UiFormat.relative(DAY, 3 * DAY)
	TranslationServer.set_locale("en")
	var english: String = UiFormat.relative(DAY, 3 * DAY)
	var english_amount: String = TimeUnits.format_amount(2 * DAY)
	TranslationServer.set_locale("ko")
	assert_str(english).is_not_equal(korean)
	assert_str(english).contains(english_amount)


func test_thousands_groups_digits() -> void:
	assert_str(UiFormat.thousands(0)).is_equal("0")
	assert_str(UiFormat.thousands(999)).is_equal("999")
	assert_str(UiFormat.thousands(1848)).is_equal("1,848")
	assert_str(UiFormat.thousands(1_234_567)).is_equal("1,234,567")
	assert_str(UiFormat.thousands(-1848)).is_equal("-1,848")


func test_percent_rounds() -> void:
	assert_str(UiFormat.percent(1.25)).is_equal("125%")
	assert_str(UiFormat.percent(0.804)).is_equal("80%")


func test_tick_steps_keep_ticks_apart() -> void:
	for life: int in [4 * HOUR, 12 * DAY, 40 * YEAR, 90 * YEAR]:
		var steps: PackedInt64Array = UiFormat.tick_steps(life, 400.0)
		var minor: int = steps[0]
		var major: int = steps[1]
		assert_int(minor).is_greater(0)
		assert_float(float(minor) * 400.0 / float(life)).is_greater_equal(7.0)
		if major > 0:
			assert_int(major % minor).is_equal(0)
			assert_float(float(major) * 400.0 / float(life)).is_greater_equal(56.0)


func test_tick_steps_of_nothing() -> void:
	assert_array(Array(UiFormat.tick_steps(0, 400.0))).is_equal([0, 0])
	assert_array(Array(UiFormat.tick_steps(DAY, 0.0))).is_equal([0, 0])


func test_outcome_keys_are_translated() -> void:
	for reason: int in TransferSession.Stop.size():
		_assert_translated(UiFormat.stop_key(reason))
	for reason: int in ExchangeCheck.Reason.size():
		_assert_translated(UiFormat.check_key(reason))
	for kind: int in ObjectClass.Kind.size():
		_assert_translated(UiFormat.kind_key(kind))


func test_unknown_outcomes_fall_back() -> void:
	assert_str(UiFormat.stop_key(99)).is_equal("hud.stop.invalid")
	assert_str(UiFormat.check_key(-1)).is_equal("hud.check.missing")
	assert_str(UiFormat.kind_key(42)).is_equal("hud.kind.breakable")


func test_gauge_digits_wrap_numbers_only() -> void:
	var bbcode: String = UiFormat.gauge_digits_bbcode("납부 1,848건 [완료]", 18)
	assert_str(bbcode).contains("1,848[/font_size][/font]건")
	assert_str(bbcode).contains("[lb]완료[rb]")
	assert_int(bbcode.count("[font=")).is_equal(1)


func _assert_translated(key: String) -> void:
	assert_str(UiFormat.tr_key(key)).is_not_equal(key)
