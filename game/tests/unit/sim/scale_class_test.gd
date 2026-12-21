extends GdUnitTestSuite
## Unit tests for ScaleClass: the room rates of docs/story/04-time-units.md §4.


func test_rates_per_real_second() -> void:
	assert_int(ScaleClass.rate_ms_per_s(ScaleClass.Scale.SECONDS)).is_equal(2 * 1000)
	assert_int(ScaleClass.rate_ms_per_s(ScaleClass.Scale.HOURS)).is_equal(30 * 60_000)
	assert_int(ScaleClass.rate_ms_per_s(ScaleClass.Scale.DAYS)).is_equal(2 * 86_400_000)
	assert_int(ScaleClass.rate_ms_per_s(ScaleClass.Scale.YEARS)).is_equal(31_536_000_000)
	assert_int(ScaleClass.rate_ms_per_s(ScaleClass.Scale.CENTURIES)).is_equal(25 * 31_536_000_000)


func test_rates_grow_with_the_scale() -> void:
	var previous: int = 0
	for value: int in ScaleClass.Scale.values():
		var rate: int = ScaleClass.rate_ms_per_s(value as ScaleClass.Scale)
		assert_int(rate).is_greater(previous)
		previous = rate


func test_value_outside_the_enum_has_no_rate() -> void:
	var outside: int = ScaleClass.Scale.size()
	assert_int(ScaleClass.rate_ms_per_s(outside as ScaleClass.Scale)).is_equal(0)
