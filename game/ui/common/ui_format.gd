class_name UiFormat
## Text the interface builds from numbers and rule outcomes. Pure functions: everything
## locale-dependent goes through translation keys (loc/ui_hud.csv) and [TimeUnits].
##
## Rules from docs/story/04-time-units.md §2: amounts on screen show the two largest units;
## a signed pair always carries "−" on the rewinding side and "+" on the advancing side, and
## both sides have exactly the same magnitude.

## Largest step of the tick ladder used by [method tick_steps].
const TICK_LADDER_MS: PackedInt64Array = [
	1_000,
	2_000,
	5_000,
	10_000,
	30_000,
	60_000,
	120_000,
	300_000,
	600_000,
	1_800_000,
	3_600_000,
	7_200_000,
	10_800_000,
	21_600_000,
	43_200_000,
	86_400_000,
	172_800_000,
	432_000_000,
	864_000_000,
	2_592_000_000,
	31_536_000_000,
	63_072_000_000,
	157_680_000_000,
	315_360_000_000,
	788_400_000_000,
	1_576_800_000_000,
	3_153_600_000_000,
]

## Translation key of each [enum TransferSession.Stop] value, by value.
const STOP_KEYS: PackedStringArray = [
	"hud.stop.running",
	"hud.stop.released",
	"hud.stop.past_empty",
	"hud.stop.future_full",
	"hud.stop.invalid",
]

## Translation key of each [enum ExchangeCheck.Reason] value, by value.
const CHECK_KEYS: PackedStringArray = [
	"hud.check.ok",
	"hud.check.missing",
	"hud.check.same_object",
	"hud.check.not_registered",
	"hud.check.locked",
	"hud.check.past_empty",
	"hud.check.future_full",
]
## Shown instead of the past-empty reason when the side that would pay is the wearer at the
## printed age.
const CHECK_WEARER_PRINTED_KEY: String = "hud.check.wearer_printed"

## Translation key of each [enum ObjectClass.Kind] value, by value.
const KIND_KEYS: PackedStringArray = [
	"hud.kind.breakable",
	"hud.kind.consumable",
	"hud.kind.growing",
	"hud.kind.device",
	"hud.kind.storage",
	"hud.kind.irreversible",
	"hud.kind.person",
]


## The two sides of a moved amount: [code]["−2일", "+2일"][/code]. The rewinding (past)
## side comes first. Both strings show the same magnitude; zero has no sign.
static func signed_pair(moved_ms: int) -> PackedStringArray:
	var magnitude: int = absi(moved_ms)
	return PackedStringArray(
		[TimeUnits.format_amount(-magnitude), TimeUnits.format_amount(magnitude, true)]
	)


## An unsigned amount ("2일", "3시간 20분").
static func amount(ms: int) -> String:
	return TimeUnits.format_amount(absi(ms))


## Where a lifeline event lies from the current age: "2일 전" when the object already
## passed it, "3시간 후" when it is ahead, "지금" when the age is exactly on it.
static func relative(event_ms: int, age_ms: int) -> String:
	if event_ms == age_ms:
		return tr_key("hud.time.now")
	var key: String = "hud.time.ago" if event_ms < age_ms else "hud.time.ahead"
	return tr_key(key).format({"amount": amount(age_ms - event_ms)})


## A person's age in whole years: "51세".
static func years_old(years: int) -> String:
	return tr_key("hud.wearer.age").format({"years": years})


## [param value] with thousands separators: 1848 -> "1,848".
static func thousands(value: int) -> String:
	var digits: String = str(absi(value))
	var grouped: String = ""
	var count: int = 0
	for index: int in range(digits.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			grouped = "," + grouped
		grouped = digits[index] + grouped
		count += 1
	return ("-" if value < 0 else "") + grouped


## A fraction as a whole percentage: 1.25 -> "125%".
static func percent(fraction: float) -> String:
	return "%d%%" % roundi(fraction * 100.0)


## Time of day as "17:52".
static func clock(ms_of_day: int) -> String:
	return TimeUnits.format_clock(ms_of_day)


## Translation key of a [enum TransferSession.Stop] value; the invalid key for unknown values.
static func stop_key(reason: int) -> String:
	if reason < 0 or reason >= STOP_KEYS.size():
		return STOP_KEYS[STOP_KEYS.size() - 1]
	return STOP_KEYS[reason]


## Translation key of an [enum ExchangeCheck.Reason] value.
static func check_key(reason: int) -> String:
	if reason < 0 or reason >= CHECK_KEYS.size():
		return CHECK_KEYS[1]
	return CHECK_KEYS[reason]


## Translation key of an [enum ObjectClass.Kind] value.
static func kind_key(kind: int) -> String:
	if kind < 0 or kind >= KIND_KEYS.size():
		return KIND_KEYS[0]
	return KIND_KEYS[kind]


## [param text] as BBCode with every run of digits (and the separators inside it) set in
## the gauge face, so numbers in prose follow doc 20 §1 ("숫자는 항상 계기 글꼴").
## Square brackets in the text are escaped.
static func gauge_digits_bbcode(text: String, font_size: int) -> String:
	var gauge_path: String = UiStyle.FACE_PATHS[UiStyle.Face.GAUGE]
	var opening: String = "[font=%s][font_size=%d]" % [gauge_path, font_size]
	var closing: String = "[/font_size][/font]"
	var out: String = ""
	var in_digits: bool = false
	for index: int in text.length():
		var character: String = text[index]
		var is_digit: bool = character >= "0" and character <= "9"
		var joins: bool = (
			in_digits
			and (character == "," or character == "." or character == ":")
			and index + 1 < text.length()
			and text[index + 1] >= "0"
			and text[index + 1] <= "9"
		)
		if is_digit and not in_digits:
			out += opening
			in_digits = true
		elif in_digits and not is_digit and not joins:
			out += closing
			in_digits = false
		if character == "[":
			out += "[lb]"
		elif character == "]":
			out += "[rb]"
		else:
			out += character
	if in_digits:
		out += closing
	return out


## Minor and major tick steps for a lifeline of [param life_ms] drawn [param track_px]
## pixels long: the smallest ladder steps whose ticks are at least [param min_minor_px] and
## [param min_major_px] apart, the major step a multiple of the minor one. Returns
## [code][0, 0][/code] when nothing fits.
static func tick_steps(
	life_ms: int, track_px: float, min_minor_px: float = 7.0, min_major_px: float = 56.0
) -> PackedInt64Array:
	if life_ms <= 0 or track_px <= 0.0:
		return PackedInt64Array([0, 0])
	var px_per_ms: float = track_px / float(life_ms)
	var minor: int = 0
	for step: int in TICK_LADDER_MS:
		if float(step) * px_per_ms >= min_minor_px:
			minor = step
			break
	if minor == 0:
		return PackedInt64Array([0, 0])
	var major: int = 0
	for step: int in TICK_LADDER_MS:
		if step >= minor and step % minor == 0 and float(step) * px_per_ms >= min_major_px:
			major = step
			break
	return PackedInt64Array([minor, major])


## The translation of [param key] in the current locale.
static func tr_key(key: String) -> String:
	return String(TranslationServer.translate(StringName(key)))
