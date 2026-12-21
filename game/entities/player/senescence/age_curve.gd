class_name AgeCurve
extends Resource
## One quantity as a function of age in years: knots joined by straight lines, held flat
## outside the first and the last knot.
##
## Straight lines on purpose. Every number in an [AgeProfile] is either a published value at
## a stated age or a design value somebody chose, and with straight lines the curve passes
## through exactly those numbers and nothing overshoots between them.

## Ages of the knots in years, strictly increasing.
@export var ages: PackedFloat32Array = PackedFloat32Array()
## Value at each knot; same length as [member ages].
@export var levels: PackedFloat32Array = PackedFloat32Array()


## Builds a curve from (age, value) pairs given in increasing age.
static func from_points(points: Array[Vector2]) -> AgeCurve:
	var curve: AgeCurve = AgeCurve.new()
	for point: Vector2 in points:
		curve.ages.append(point.x)
		curve.levels.append(point.y)
	return curve


## Builds a curve whose value is the same at every age.
static func constant(level: float) -> AgeCurve:
	return from_points([Vector2(AgeProfile.PRINT_AGE, level), Vector2(AgeProfile.END_AGE, level)])


## Value at [param age_years].
func sample(age_years: float) -> float:
	var count: int = mini(ages.size(), levels.size())
	if count == 0:
		return 0.0
	if age_years <= ages[0]:
		return levels[0]
	for index: int in range(1, count):
		if age_years <= ages[index]:
			var span: float = ages[index] - ages[index - 1]
			if span <= 0.0:
				return levels[index]
			return lerpf(levels[index - 1], levels[index], (age_years - ages[index - 1]) / span)
	return levels[count - 1]


## True when the value never falls (or, with [param rising] false, never rises) with age.
func is_monotonic(rising: bool) -> bool:
	for index: int in range(1, mini(ages.size(), levels.size())):
		var step: float = levels[index] - levels[index - 1]
		if (rising and step < 0.0) or (not rising and step > 0.0):
			return false
	return true


## Returns human-readable problems; empty when the curve is usable.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if ages.size() != levels.size():
		problems.append("%d ages but %d values" % [ages.size(), levels.size()])
	if ages.is_empty():
		problems.append("no knots")
	for index: int in range(1, ages.size()):
		if ages[index] <= ages[index - 1]:
			problems.append("ages must increase: %s then %s" % [ages[index - 1], ages[index]])
	return problems
