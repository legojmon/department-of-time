extends GdUnitTestSuite
## Unit tests for TimeUnits.parse() and its round trips with format_amount().

const SECOND: int = TimeUnits.MS_PER_SECOND
const MINUTE: int = TimeUnits.MS_PER_MINUTE
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _locale_before: String


func before() -> void:
	_locale_before = TranslationServer.get_locale()


func before_test() -> void:
	TranslationServer.set_locale("ko")


func after() -> void:
	TranslationServer.set_locale(_locale_before)


func test_parse_single_units() -> void:
	assert_int(TimeUnits.parse("6y")).is_equal(6 * YEAR)
	assert_int(TimeUnits.parse("2d")).is_equal(2 * DAY)
	assert_int(TimeUnits.parse("12h")).is_equal(12 * HOUR)
	assert_int(TimeUnits.parse("20m")).is_equal(20 * MINUTE)
	assert_int(TimeUnits.parse("45s")).is_equal(45 * SECOND)
	assert_int(TimeUnits.parse("250ms")).is_equal(250)
	assert_int(TimeUnits.parse("0s")).is_equal(0)


func test_parse_combinations() -> void:
	assert_int(TimeUnits.parse("3h20m")).is_equal(3 * HOUR + 20 * MINUTE)
	assert_int(TimeUnits.parse("3h 20m")).is_equal(3 * HOUR + 20 * MINUTE)
	assert_int(TimeUnits.parse("1y2d3h4m5s6ms")).is_equal(
		YEAR + 2 * DAY + 3 * HOUR + 4 * MINUTE + 5 * SECOND + 6
	)
	assert_int(TimeUnits.parse("  22y  ")).is_equal(22 * YEAR)


func test_parse_decimals_that_give_whole_milliseconds() -> void:
	assert_int(TimeUnits.parse("4.5s")).is_equal(4500)
	assert_int(TimeUnits.parse("0.5d")).is_equal(12 * HOUR)
	assert_int(TimeUnits.parse("1.25h")).is_equal(HOUR + 15 * MINUTE)
	assert_int(TimeUnits.parse("0.001s")).is_equal(1)
	assert_int(TimeUnits.parse("0.000001y")).is_equal(31_536)
	assert_int(TimeUnits.parse("2.0d")).is_equal(2 * DAY)


func test_parse_rejects_malformed_text() -> void:
	for text: String in [
		"",
		"   ",
		"5",
		"h",
		"-2d",
		"+2d",
		"2x",
		"2 d",
		"2D",
		"2d,3h",
		"d2",
		"1..5s",
		"1.s",
		".5s",
		"2d3d",
		"3m2h",
		"2s3ms4s",
		"1e3s",
		"２d"
	]:
		assert_int(TimeUnits.parse(text)).override_failure_message("'%s' parsed" % text).is_equal(
			-1
		)


func test_parse_rejects_fractions_of_a_millisecond() -> void:
	assert_int(TimeUnits.parse("0.0001s")).is_equal(-1)
	assert_int(TimeUnits.parse("1.5ms")).is_equal(-1)
	assert_int(TimeUnits.parse("0.0000001y")).is_equal(-1)


func test_parse_at_the_int_limit() -> void:
	assert_int(TimeUnits.parse("292471208y")).is_equal(292_471_208 * YEAR)
	assert_int(TimeUnits.parse("292471208y 247d")).is_equal(292_471_208 * YEAR + 247 * DAY)
	assert_int(TimeUnits.parse("292471209y")).is_equal(-1)
	assert_int(TimeUnits.parse("292471208y 248d")).is_equal(-1)
	assert_int(TimeUnits.parse("300000000y")).is_equal(-1)
	assert_int(TimeUnits.parse("9999999999999999ms")).is_equal(-1)
	assert_int(TimeUnits.parse("999999999999999ms")).is_equal(999_999_999_999_999)


func test_parse_then_format_round_trip() -> void:
	assert_str(TimeUnits.format_amount(TimeUnits.parse("2y114d"))).is_equal("2년 114일")
	assert_str(TimeUnits.format_amount(TimeUnits.parse("3h 20m"), true)).is_equal("+3시간 20분")
	assert_str(TimeUnits.format_amount(TimeUnits.parse("4.2s"))).is_equal("4.2초")
	assert_str(TimeUnits.format_amount(TimeUnits.parse("22y"))).is_equal("22년")


func test_format_then_parse_round_trip_in_english() -> void:
	TranslationServer.set_locale("en")
	var amounts: Array[int] = [
		2 * YEAR + 114 * DAY,
		300 * YEAR,
		22 * YEAR - 2 * DAY,
		2 * DAY,
		12 * HOUR,
		3 * HOUR + 20 * MINUTE,
		MINUTE + 30 * SECOND,
		45 * SECOND,
		4200,
		200,
	]
	for amount: int in amounts:
		var text: String = TimeUnits.format_amount(amount)
		assert_int(TimeUnits.parse(text)).override_failure_message(text).is_equal(amount)
