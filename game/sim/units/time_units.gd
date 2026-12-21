class_name TimeUnits
## Units of game time and their text forms.
##
## Every time amount in the game is an [int] of milliseconds; this class converts between
## that and what players and designers read (docs/story/04-time-units.md).
## [br][br]
## [method format_amount] shows the two largest units ("2년 114일", "3시간 20분"), tenths
## below ten seconds ("4.2초") and whole numbers above. Parts are truncated, never rounded
## up, so a display never claims more time than there is. Unit names are translation keys
## ([constant UNIT_KEYS]); the words follow the current locale and Korean is the source.
## The ledger and clock formats are locale-neutral.

const MS_PER_SECOND: int = 1000
const MS_PER_MINUTE: int = 60_000
const MS_PER_HOUR: int = 3_600_000
## 근: one staff member's working day, nine hours.
const MS_PER_SHIFT: int = 32_400_000
const MS_PER_DAY: int = 86_400_000
## A year is 365 days; the bureau does not use months.
const MS_PER_YEAR: int = 31_536_000_000
## Most time one vessel can hold, and the most one room's ledger can total: the largest
## [int], 9 223 372 036 854 775 807 ms, about 292 471 208 years (docs/DECISIONS.md P31).
## Facility-scale figures (the debt of 410 000 years, the 320 million sealed years of the
## people above ground) are year-valued ledger numbers kept apart, never vessel ages.
const MAX_VESSEL_MS: int = 9_223_372_036_854_775_807

## Prefix of a rewinding (negative) amount: U+2212 MINUS SIGN.
const MINUS_SIGN: String = "\u2212"
## Prefix of an advancing amount in signed displays.
const PLUS_SIGN: String = "+"

## Display units from the largest down.
const DISPLAY_UNITS_MS: PackedInt64Array = [
	MS_PER_YEAR, MS_PER_DAY, MS_PER_HOUR, MS_PER_MINUTE, MS_PER_SECOND
]
## Translation key of the short name of each entry of [constant DISPLAY_UNITS_MS].
const UNIT_KEYS: PackedStringArray = [
	"unit.year", "unit.day", "unit.hour", "unit.minute", "unit.second"
]

## Amounts under this many seconds are shown with tenths of a second.
const _TENTHS_BELOW_SECONDS: int = 10
## Digits accepted by [method parse] before and after the decimal point.
const _MAX_WHOLE_DIGITS: int = 15
const _MAX_FRACTION_DIGITS: int = 6
## Unit suffixes accepted by [method parse].
const _PARSE_UNITS: Dictionary[String, int] = {
	"y": MS_PER_YEAR,
	"d": MS_PER_DAY,
	"h": MS_PER_HOUR,
	"m": MS_PER_MINUTE,
	"s": MS_PER_SECOND,
	"ms": 1,
}


## Formats an amount for the screen, for example "2년 114일", "3시간 20분" or "4.2초".
## Negative amounts start with [constant MINUS_SIGN]; with [param signed], positive amounts
## start with [constant PLUS_SIGN]. Zero has no sign.
static func format_amount(ms: int, signed: bool = false) -> String:
	var prefix: String = ""
	if ms < 0:
		prefix = MINUS_SIGN
	elif ms > 0 and signed:
		prefix = PLUS_SIGN
	var parts: PackedInt64Array = _split(ms)
	var remainder_ms: int = absi(ms % MS_PER_SECOND)
	var seconds_index: int = DISPLAY_UNITS_MS.size() - 1
	var largest: int = 0
	while largest < seconds_index and parts[largest] == 0:
		largest += 1
	if largest == seconds_index and parts[seconds_index] < _TENTHS_BELOW_SECONDS:
		@warning_ignore("integer_division")
		var tenths: int = remainder_ms / 100
		return "%s%d.%d%s" % [prefix, parts[seconds_index], tenths, _unit_name(seconds_index)]
	var text: String = "%s%d%s" % [prefix, parts[largest], _unit_name(largest)]
	if largest < seconds_index and parts[largest + 1] > 0:
		text += " %d%s" % [parts[largest + 1], _unit_name(largest + 1)]
	return text


## Formats an amount for ledgers and slips: years.days:hours:minutes:seconds, for example
## "0006.114:07:30:00". Negative amounts start with [constant MINUS_SIGN].
static func format_ledger(ms: int) -> String:
	var parts: PackedInt64Array = _split(ms)
	return (
		"%s%04d.%03d:%02d:%02d:%02d"
		% [MINUS_SIGN if ms < 0 else "", parts[0], parts[1], parts[2], parts[3], parts[4]]
	)


## Formats a time of day as hours and minutes, for example "17:52". Values outside one day
## wrap around.
static func format_clock(ms_of_day: int) -> String:
	var time: int = posmod(ms_of_day, MS_PER_DAY)
	@warning_ignore("integer_division")
	var hours: int = time / MS_PER_HOUR
	@warning_ignore("integer_division")
	var minutes: int = (time % MS_PER_HOUR) / MS_PER_MINUTE
	return "%02d:%02d" % [hours, minutes]


## Parses a designer-written amount such as "6y", "2d", "3h20m", "3h 20m", "4.5s" or "250ms"
## into milliseconds. Units are y, d, h, m, s and ms, each used at most once and from the
## largest down; groups may be separated by spaces. A group may have a decimal part when the
## result is a whole number of milliseconds. Returns -1 for anything else, including empty
## text, signs, unknown units and amounts that do not fit in an [int].
static func parse(text: String) -> int:
	var source: String = text.strip_edges()
	if source.is_empty():
		return -1
	var total: int = 0
	var previous_unit: int = 0
	var index: int = 0
	while index < source.length():
		if source[index] == " ":
			index += 1
			continue
		var whole_end: int = _scan(source, index, _is_digit)
		var whole_digits: String = source.substr(index, whole_end - index)
		index = whole_end
		var fraction_digits: String = ""
		if index < source.length() and source[index] == ".":
			var fraction_end: int = _scan(source, index + 1, _is_digit)
			fraction_digits = source.substr(index + 1, fraction_end - index - 1)
			if fraction_digits.is_empty():
				return -1
			index = fraction_end
		var unit_end: int = _scan(source, index, _is_unit_letter)
		var unit: int = _PARSE_UNITS.get(source.substr(index, unit_end - index), 0)
		index = unit_end
		if whole_digits.is_empty() or unit == 0:
			return -1
		if previous_unit != 0 and unit >= previous_unit:
			return -1
		previous_unit = unit
		var amount: int = _group_ms(whole_digits, fraction_digits, unit)
		if amount < 0 or amount > MAX_VESSEL_MS - total:
			return -1
		total += amount
	return total


## Whole display units of [param ms] from the largest down, as magnitudes. Works on the
## signed value so that the most negative [int] does not overflow.
static func _split(ms: int) -> PackedInt64Array:
	var parts: PackedInt64Array = []
	var rest: int = ms
	for unit: int in DISPLAY_UNITS_MS:
		@warning_ignore("integer_division")
		var whole: int = rest / unit
		parts.append(absi(whole))
		rest = rest % unit
	return parts


static func _unit_name(index: int) -> String:
	return String(TranslationServer.translate(StringName(UNIT_KEYS[index])))


## Milliseconds of one "<whole>.<fraction><unit>" group, or -1 when it overflows or is not a
## whole number of milliseconds.
static func _group_ms(whole_digits: String, fraction_digits: String, unit: int) -> int:
	if whole_digits.length() > _MAX_WHOLE_DIGITS or fraction_digits.length() > _MAX_FRACTION_DIGITS:
		return -1
	var whole: int = whole_digits.to_int()
	@warning_ignore("integer_division")
	var whole_limit: int = MAX_VESSEL_MS / unit
	if whole > whole_limit:
		return -1
	var amount: int = whole * unit
	if fraction_digits.is_empty():
		return amount
	var denominator: int = 10 ** fraction_digits.length()
	var numerator: int = fraction_digits.to_int() * unit
	if numerator % denominator != 0:
		return -1
	@warning_ignore("integer_division")
	var fraction: int = numerator / denominator
	if fraction > MAX_VESSEL_MS - amount:
		return -1
	return amount + fraction


## Index of the first character at or after [param from] that [param accepts] rejects.
static func _scan(source: String, from: int, accepts: Callable) -> int:
	var index: int = from
	while index < source.length() and accepts.call(source.unicode_at(index)):
		index += 1
	return index


static func _is_digit(code: int) -> bool:
	return code >= 48 and code <= 57  # 0-9


static func _is_unit_letter(code: int) -> bool:
	return code >= 97 and code <= 122  # a-z
