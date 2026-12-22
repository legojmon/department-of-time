class_name BarcodePattern
## Bar layouts for the barcode motif the interface shares with the T-01 (C21): the tool shows
## its two time levels as strips of thin bars of varying width that fill up, and the HUD's
## level strips and the bureau's printed forms use the same bars.
##
## Pure functions. A layout is a flat array of pairs, [code][x0, w0, x1, w1, ...][/code]:
## the left edge and the width of each bar in pixels from the start of the strip. The same
## length and seed always give the same bars, so a strip does not shimmer between frames.

## Width of the thinnest bar and the thinnest gap at 1080p.
const MODULE_PX: float = 2.0

## Bar widths in modules; mostly thin, a few thick, like a printed code.
const _BAR_UNITS: PackedInt32Array = [1, 1, 2, 1, 1, 3, 1, 2, 1, 1, 2, 1, 3, 1, 1, 2]
## Gap widths in modules.
const _GAP_UNITS: PackedInt32Array = [1, 1, 1, 2, 1, 1, 2, 1]


## Bars that fill a strip [param length_px] long. [param seed_value] picks the pattern;
## [param module_px] is the width of one module. Every bar lies inside the strip and is at
## least half a module wide. Returns an empty array when the strip is shorter than one module.
static func layout(
	length_px: float, seed_value: int = 0, module_px: float = MODULE_PX
) -> PackedFloat32Array:
	var bars: PackedFloat32Array = []
	if length_px < module_px or module_px <= 0.0:
		return bars
	var state: int = _next(seed_value + 1)
	var x: float = 0.0
	while x < length_px - module_px * 0.5:
		state = _next(state)
		var width: float = float(_BAR_UNITS[(state >> 16) % _BAR_UNITS.size()]) * module_px
		width = minf(width, length_px - x)
		bars.append(x)
		bars.append(width)
		state = _next(state)
		x += width + float(_GAP_UNITS[(state >> 16) % _GAP_UNITS.size()]) * module_px
	return bars


## Number of bars in [param bars].
static func bar_count(bars: PackedFloat32Array) -> int:
	@warning_ignore("integer_division")
	return bars.size() / 2


## Number of bars of [param bars] that are filled when the strip is filled up to
## [param fill_px]: a bar counts once the fill has reached its middle.
static func lit_count(bars: PackedFloat32Array, fill_px: float) -> int:
	var count: int = 0
	for index: int in range(0, bars.size(), 2):
		if bars[index] + bars[index + 1] * 0.5 <= fill_px:
			count += 1
		else:
			break
	return count


## Number of bars lit for [param fraction] (0..1) of a strip [param length_px] long.
static func lit_for_fraction(bars: PackedFloat32Array, fraction: float, length_px: float) -> int:
	return lit_count(bars, clampf(fraction, 0.0, 1.0) * length_px)


static func _next(state: int) -> int:
	return (state * 1103515245 + 12345) & 0x7fffffff
