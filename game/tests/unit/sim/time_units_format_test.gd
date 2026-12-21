extends GdUnitTestSuite
## Unit tests for TimeUnits: unit constants and the screen, ledger and clock formats
## (docs/story/04-time-units.md §1-2).

const SECOND: int = TimeUnits.MS_PER_SECOND
const MINUTE: int = TimeUnits.MS_PER_MINUTE
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const INT_MAX: int = 9_223_372_036_854_775_807
const INT_MIN: int = -9_223_372_036_854_775_807 - 1

var _locale_before: String


func before() -> void:
	_locale_before = TranslationServer.get_locale()


func before_test() -> void:
	TranslationServer.set_locale("ko")


func after() -> void:
	TranslationServer.set_locale(_locale_before)


func test_unit_constants_follow_from_each_other() -> void:
	assert_int(MINUTE).is_equal(60 * SECOND)
	assert_int(HOUR).is_equal(60 * MINUTE)
	assert_int(TimeUnits.MS_PER_SHIFT).is_equal(9 * HOUR)
	assert_int(DAY).is_equal(24 * HOUR)
	assert_int(YEAR).is_equal(365 * DAY)


func test_three_hundred_years_fit_with_room_to_spare() -> void:
	assert_int(300 * YEAR).is_equal(9_460_800_000_000)
	# A thousand 300-year vessels still sum without overflow.
	assert_bool(1000 * 300 * YEAR < INT_MAX).is_true()


func test_format_amount_matches_the_spec_examples() -> void:
	assert_str(TimeUnits.format_amount(-2 * YEAR - 114 * DAY, true)).is_equal("−2년 114일")
	assert_str(TimeUnits.format_amount(3 * HOUR + 20 * MINUTE, true)).is_equal("+3시간 20분")
	assert_str(TimeUnits.format_amount(-4200, true)).is_equal("−4.2초")
	assert_str(TimeUnits.format_amount(2 * YEAR + 114 * DAY, true)).is_equal("+2년 114일")
	assert_str(TimeUnits.format_amount(-2 * DAY, true)).is_equal("−2일")
	assert_str(TimeUnits.format_amount(2 * DAY, true)).is_equal("+2일")


func test_format_amount_uses_the_true_minus_sign() -> void:
	var text: String = TimeUnits.format_amount(-2 * DAY)
	assert_int(text.unicode_at(0)).is_equal(0x2212)
	assert_str(TimeUnits.MINUS_SIGN).is_equal("\u2212")


func test_format_amount_without_sign_flag() -> void:
	assert_str(TimeUnits.format_amount(2 * DAY)).is_equal("2일")
	assert_str(TimeUnits.format_amount(-2 * DAY)).is_equal("−2일")


func test_format_amount_zero_has_no_sign() -> void:
	assert_str(TimeUnits.format_amount(0)).is_equal("0.0초")
	assert_str(TimeUnits.format_amount(0, true)).is_equal("0.0초")


func test_format_amount_shows_tenths_below_ten_seconds() -> void:
	assert_str(TimeUnits.format_amount(1)).is_equal("0.0초")
	assert_str(TimeUnits.format_amount(250)).is_equal("0.2초")
	assert_str(TimeUnits.format_amount(5 * SECOND)).is_equal("5.0초")
	assert_str(TimeUnits.format_amount(9999)).is_equal("9.9초")
	assert_str(TimeUnits.format_amount(-9999, true)).is_equal("−9.9초")


func test_format_amount_shows_whole_numbers_from_ten_seconds() -> void:
	assert_str(TimeUnits.format_amount(10 * SECOND)).is_equal("10초")
	assert_str(TimeUnits.format_amount(10 * SECOND + 999)).is_equal("10초")
	assert_str(TimeUnits.format_amount(59_999)).is_equal("59초")


func test_format_amount_shows_the_two_largest_units() -> void:
	assert_str(TimeUnits.format_amount(MINUTE)).is_equal("1분")
	assert_str(TimeUnits.format_amount(3 * MINUTE + 20 * SECOND)).is_equal("3분 20초")
	assert_str(TimeUnits.format_amount(3 * HOUR + 20 * MINUTE + 59 * SECOND)).is_equal("3시간 20분")
	assert_str(TimeUnits.format_amount(22 * YEAR + 364 * DAY + 23 * HOUR)).is_equal("22년 364일")
	assert_str(TimeUnits.format_amount(300 * YEAR)).is_equal("300년")


func test_format_amount_drops_a_zero_second_unit() -> void:
	assert_str(TimeUnits.format_amount(2 * DAY + 30 * MINUTE)).is_equal("2일")
	assert_str(TimeUnits.format_amount(YEAR + 5 * HOUR)).is_equal("1년")
	assert_str(TimeUnits.format_amount(HOUR + 59 * SECOND)).is_equal("1시간")


func test_format_amount_handles_the_int_limits() -> void:
	assert_str(TimeUnits.format_amount(INT_MAX)).is_equal("292471208년 247일")
	assert_str(TimeUnits.format_amount(INT_MIN)).is_equal("−292471208년 247일")


func test_format_amount_follows_the_locale() -> void:
	TranslationServer.set_locale("en")
	assert_str(TimeUnits.format_amount(2 * YEAR + 114 * DAY, true)).is_equal("+2y 114d")
	assert_str(TimeUnits.format_amount(-4200, true)).is_equal("−4.2s")
	assert_str(TimeUnits.format_amount(3 * HOUR + 20 * MINUTE)).is_equal("3h 20m")


func test_format_ledger() -> void:
	var amount: int = 6 * YEAR + 114 * DAY + 7 * HOUR + 30 * MINUTE
	assert_str(TimeUnits.format_ledger(amount)).is_equal("0006.114:07:30:00")
	assert_str(TimeUnits.format_ledger(0)).is_equal("0000.000:00:00:00")
	assert_str(TimeUnits.format_ledger(SECOND + 999)).is_equal("0000.000:00:00:01")
	assert_str(TimeUnits.format_ledger(-2 * DAY)).is_equal("−0000.002:00:00:00")
	assert_str(TimeUnits.format_ledger(12_345 * YEAR + 59 * SECOND)).is_equal("12345.000:00:00:59")


func test_format_ledger_is_locale_neutral() -> void:
	var korean: String = TimeUnits.format_ledger(22 * YEAR)
	TranslationServer.set_locale("en")
	assert_str(TimeUnits.format_ledger(22 * YEAR)).is_equal(korean)


func test_format_clock() -> void:
	assert_str(TimeUnits.format_clock(17 * HOUR + 52 * MINUTE)).is_equal("17:52")
	assert_str(TimeUnits.format_clock(17 * HOUR + 52 * MINUTE + 59_999)).is_equal("17:52")
	assert_str(TimeUnits.format_clock(0)).is_equal("00:00")
	assert_str(TimeUnits.format_clock(DAY - 1)).is_equal("23:59")


func test_format_clock_wraps_around_the_day() -> void:
	assert_str(TimeUnits.format_clock(DAY + HOUR)).is_equal("01:00")
	assert_str(TimeUnits.format_clock(-MINUTE)).is_equal("23:59")
	assert_str(TimeUnits.format_clock(3 * DAY + 16 * HOUR + 47 * MINUTE)).is_equal("16:47")
