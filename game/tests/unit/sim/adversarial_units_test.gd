extends GdUnitTestSuite
## Adversarial tests for TimeUnits (docs/story/04-time-units.md §2): the two amounts shown
## during a transfer always have the same size and opposite signs, from one millisecond to
## the int limits.

const YEAR: int = TimeUnits.MS_PER_YEAR
const DAY: int = TimeUnits.MS_PER_DAY
const INT_MAX: int = 9_223_372_036_854_775_807


func test_rewound_and_advanced_amounts_read_the_same_but_for_the_sign() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 0x0414
	var amounts: Array[int] = [1, 99, 100, 999, 9_999, 10_000, 59_999, DAY - 1, 300 * YEAR, INT_MAX]
	for _index: int in 500:
		amounts.append(random.randi_range(1, 2_000_000_000) * random.randi_range(1, 4_000))
	var mismatches: PackedStringArray = []
	for amount: int in amounts:
		var magnitude: String = TimeUnits.format_amount(amount)
		var rewound: String = TimeUnits.format_amount(-amount, true)
		var advanced: String = TimeUnits.format_amount(amount, true)
		if (
			rewound != TimeUnits.MINUS_SIGN + magnitude
			or advanced != TimeUnits.PLUS_SIGN + magnitude
		):
			mismatches.append("%d: '%s' / '%s'" % [amount, rewound, advanced])
	assert_array(mismatches).is_empty()


func test_ledger_slips_of_opposite_amounts_differ_only_by_the_sign() -> void:
	for amount: int in [1_000, 6 * YEAR + 114 * DAY + 27_000_000, 300 * YEAR, INT_MAX]:
		assert_str(TimeUnits.format_ledger(-amount)).is_equal(
			TimeUnits.MINUS_SIGN + TimeUnits.format_ledger(amount)
		)
