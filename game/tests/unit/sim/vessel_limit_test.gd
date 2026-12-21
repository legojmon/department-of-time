extends GdUnitTestSuite
## Unit tests for the size limit of one vessel (docs/DECISIONS.md P31): ages are int64
## milliseconds, so one vessel and one room hold at most TimeUnits.MAX_VESSEL_MS, about
## 292 million years. Facility-scale figures are year-valued ledger numbers, not vessels.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const YEAR: int = TimeUnits.MS_PER_YEAR


func test_max_vessel_ms_is_the_int64_maximum() -> void:
	assert_int(TimeUnits.MAX_VESSEL_MS).is_equal(9_223_372_036_854_775_807)


func test_max_vessel_ms_is_about_292_million_years() -> void:
	@warning_ignore("integer_division")
	var years: int = TimeUnits.MAX_VESSEL_MS / YEAR
	assert_int(years).is_equal(292_471_208)
	# The debt fits; the 320 million sealed years above ground would not.
	assert_int(410_000 * YEAR).is_less(TimeUnits.MAX_VESSEL_MS)
	assert_int(years).is_less(320_000_000)


func test_a_vessel_holds_the_whole_range() -> void:
	var full: VesselState = Fixtures.vessel(
		&"full", TimeUnits.MAX_VESSEL_MS, TimeUnits.MAX_VESSEL_MS
	)
	assert_int(full.age_ms).is_equal(TimeUnits.MAX_VESSEL_MS)
	assert_int(full.until_struck_off_ms()).is_equal(TimeUnits.MAX_VESSEL_MS)
	assert_str(TimeUnits.format_ledger(full.age_ms)).starts_with("292471208.")


func test_a_room_total_past_the_limit_is_refused() -> void:
	var ledger: TimeLedger = Fixtures.ledger(
		[Fixtures.vessel(&"full", TimeUnits.MAX_VESSEL_MS, TimeUnits.MAX_VESSEL_MS)]
	)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await (
		assert_error(func() -> void: ledger.register(Fixtures.vessel(&"one", YEAR, 1)))
		. is_push_error("TimeLedger: vessel 'one' would take the room total past the int range")
	)
	assert_int(ledger.total_ms()).is_equal(TimeUnits.MAX_VESSEL_MS)
