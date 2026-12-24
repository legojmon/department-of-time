# gdlint:disable=max-public-methods
class_name AgingShapeCurve
extends RefCounted
## Maps the protagonist's age in years to what [PlayerAgingRig] shows: the weights of the
## stored age shapes and the parameters of skin, hair and posture.
##
## Pure functions, no nodes. The stored ages are the shapes written by
## [code]tools/assets/dot_assets/character_aging.py[/code]: the base mesh is the print age
## (31) and [code]age_40[/code] ... [code]age_90[/code] are blend shapes on every mesh.
## Ages outside 31..90 are clamped: a clone cannot get younger than its print age
## (docs/DECISIONS.md P33) and nothing is stored past 90.

## Age the clone is printed at; the base mesh.
const PRINT_AGE: float = 31.0
## Oldest stored shape.
const OLDEST_AGE: float = 90.0
## Ages of the stored shapes in years, ascending. The first one is the base mesh.
const STORED_AGES: PackedFloat32Array = [31.0, 40.0, 50.0, 60.0, 70.0, 80.0, 90.0]
## Blend shape of every stored age after the first, in the order of [method morph_weights].
const MORPH_NAMES: Array[StringName] = [
	&"age_40", &"age_50", &"age_60", &"age_70", &"age_80", &"age_90"
]
## Age at which the middle-aged skin photograph is shown alone.
const SKIN_MID_AGE: float = 55.0
## Age from which the old skin photograph is shown alone.
const SKIN_OLD_AGE: float = 85.0
## Recession rank the hairline has reached at [constant OLDEST_AGE]; hair with a higher rank
## is the horseshoe that stays above the ears and around the back of the head.
const MAX_HAIR_RECESSION: float = 0.74
## Blend shapes of the face used for the reaction during a rapid age-up.
const EXPRESSION_EYES_WIDE: StringName = &"expr_eyes_wide"
const EXPRESSION_EYES_CLOSED: StringName = &"expr_eyes_closed"
const EXPRESSION_JAW_SLACK: StringName = &"expr_jaw_slack"


## [param years] limited to the range the rig can show.
static func clamp_years(years: float) -> float:
	return clampf(years, PRINT_AGE, OLDEST_AGE)


## Position of [param years] in the stored range: 0 at the print age, 1 at the oldest age.
static func age_fraction(years: float) -> float:
	return inverse_lerp(PRINT_AGE, OLDEST_AGE, clamp_years(years))


## Index of the stored age at the start of the segment that holds [param years]; the last
## segment also holds its end. Always a valid index into [constant STORED_AGES] with a
## successor.
static func segment_index(years: float) -> int:
	var clamped: float = clamp_years(years)
	var last_segment: int = STORED_AGES.size() - 2
	for index: int in range(last_segment + 1):
		if clamped < STORED_AGES[index + 1]:
			return index
	return last_segment


## Weight of every stored shape at [param years], one per entry of [constant STORED_AGES].
##
## A Catmull-Rom spline through the stored shapes (finite-difference tangents on the uneven
## age grid, one-sided at both ends): at a stored age its weight is exactly 1 and the others
## 0, the weights always sum to 1, and the change of shape has no kinks at the stored ages,
## so a rapid age-up does not visibly step from one shape to the next. Between stored ages a
## neighbour's weight can be slightly negative (never below -0.1).
static func stored_weights(years: float) -> PackedFloat32Array:
	var weights: PackedFloat32Array = PackedFloat32Array()
	weights.resize(STORED_AGES.size())
	weights.fill(0.0)
	var clamped: float = clamp_years(years)
	var index: int = segment_index(clamped)
	var span: float = STORED_AGES[index + 1] - STORED_AGES[index]
	var t: float = (clamped - STORED_AGES[index]) / span
	var t2: float = t * t
	var t3: float = t2 * t
	weights[index] += 2.0 * t3 - 3.0 * t2 + 1.0
	weights[index + 1] += -2.0 * t3 + 3.0 * t2
	_add_tangent(weights, index, (t3 - 2.0 * t2 + t) * span)
	_add_tangent(weights, index + 1, (t3 - t2) * span)
	return weights


## Blend shape weights at [param years] in the order of [constant MORPH_NAMES]: the stored
## weights without the base mesh, whose share is what is left of 1.
static func morph_weights(years: float) -> PackedFloat32Array:
	return stored_weights(years).slice(1)


## Shares of the young, middle-aged and old skin photographs at [param years] as x, y, z;
## they sum to 1.
static func skin_weights(years: float) -> Vector3:
	var clamped: float = clamp_years(years)
	if clamped <= SKIN_MID_AGE:
		var to_mid: float = inverse_lerp(PRINT_AGE, SKIN_MID_AGE, clamped)
		return Vector3(1.0 - to_mid, to_mid, 0.0)
	var to_old: float = clampf(inverse_lerp(SKIN_MID_AGE, SKIN_OLD_AGE, clamped), 0.0, 1.0)
	return Vector3(0.0, 1.0 - to_old, to_old)


## Share of grey hair, 0..1. Greying is the first thing to show: the first grey in the
## mid-thirties, near white by the early seventies.
static func hair_grey(years: float) -> float:
	var t: float = clampf(inverse_lerp(33.0, 73.0, clamp_years(years)), 0.0, 1.0)
	return lerpf(t, t * t * (3.0 - 2.0 * t), 0.5)


## Share of the strands lost all over the head before the hairline moves, 0..1: the crown is
## sparse and see-through by the early sixties.
static func hair_thin(years: float) -> float:
	return smoothstep(40.0, 66.0, clamp_years(years))


## Recession rank the hairline has reached, 0..[constant MAX_HAIR_RECESSION]: it starts to
## climb at fifty, after the hair has thinned.
static func hair_recede(years: float) -> float:
	return MAX_HAIR_RECESSION * smoothstep(50.0, 86.0, clamp_years(years))


## Share of grey in brows and lashes, 0..1; they turn later than the hair.
static func brow_grey(years: float) -> float:
	return smoothstep(46.0, 82.0, clamp_years(years))


## Density of the brows, 1 (full) down to 0.5: they get sparse hair by hair.
static func brow_density(years: float) -> float:
	return lerpf(1.0, 0.5, smoothstep(50.0, 90.0, clamp_years(years)))


## Density of the lashes, 1 (full) down to 0.45. Lashes stay dark; they only get sparse.
static func lash_density(years: float) -> float:
	return lerpf(1.0, 0.45, smoothstep(50.0, 90.0, clamp_years(years)))


## Weight of [constant EXPRESSION_EYES_CLOSED] at rest, 0..0.05: old lids hang a little,
## never so far that the iris is hidden.
static func lid_droop(years: float) -> float:
	return 0.05 * smoothstep(55.0, 90.0, clamp_years(years))


## Stoop of old age, 0..1: rounded back, head carried forward. The last thing to show.
static func stoop(years: float) -> float:
	return smoothstep(56.0, 90.0, clamp_years(years))


## Colour of the lived years, 0..1 (docs/DECISIONS.md P36): a clone is printed grey, and the
## years it absorbs itself put colour into skin, lips and eyes. 0 at the print age, 1 at
## [constant OLDEST_AGE].
static func lived_chroma(years: float) -> float:
	return age_fraction(years)


## Share of the age span covered after the fraction [param progress] (0..1) of a rapid
## age-up: a short ease in and out around a steady middle, so the change neither starts nor
## stops with a jolt.
static func rapid_progress(progress: float) -> float:
	var u: float = clampf(progress, 0.0, 1.0)
	return lerpf(u, u * u * (3.0 - 2.0 * u), 0.5)


## Strength of the tremble, 0..1, after the fraction [param progress] (0..1) of a rapid
## age-up: it rises quickly, holds through the middle and is gone when the age-up ends.
static func tremble_envelope(progress: float) -> float:
	var u: float = clampf(progress, 0.0, 1.0)
	return smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.7, 1.0, u))


## Weight of [constant EXPRESSION_EYES_WIDE] after the fraction [param progress] of a rapid
## age-up: he notices at once, stares, and the stare is gone by the middle.
static func rapid_eyes_wide(progress: float) -> float:
	var u: float = clampf(progress, 0.0, 1.0)
	return smoothstep(0.02, 0.12, u) * (1.0 - smoothstep(0.3, 0.52, u))


## Weight of [constant EXPRESSION_EYES_CLOSED] added during a rapid age-up, 0..1: the lids
## sink through the second half, then one slow dry blink, open again at the end.
static func rapid_lids(progress: float) -> float:
	var u: float = clampf(progress, 0.0, 1.0)
	var droop: float = 0.38 * smoothstep(0.45, 0.75, u) * (1.0 - smoothstep(0.94, 1.0, u))
	var blink: float = smoothstep(0.82, 0.88, u) * (1.0 - smoothstep(0.9, 0.96, u))
	return maxf(droop, blink)


## Weight of [constant EXPRESSION_JAW_SLACK] during a rapid age-up, 0..0.55: the jaw slackens
## after the stare and has closed again when the lids sink.
static func rapid_jaw(progress: float) -> float:
	var u: float = clampf(progress, 0.0, 1.0)
	return 0.55 * smoothstep(0.1, 0.34, u) * (1.0 - smoothstep(0.5, 0.8, u))


## How far the head has sunk during a rapid age-up, 0..1: it dips under the weight of the
## years in the middle and comes back up.
static func rapid_head_dip(progress: float) -> float:
	var u: float = clampf(progress, 0.0, 1.0)
	return smoothstep(0.22, 0.55, u) * (1.0 - smoothstep(0.6, 0.94, u))


## Adds the Catmull-Rom tangent at stored age [param knot], scaled by [param amount], to
## [param weights]: the slope between its two neighbours (itself at either end).
static func _add_tangent(weights: PackedFloat32Array, knot: int, amount: float) -> void:
	var before: int = maxi(knot - 1, 0)
	var after: int = mini(knot + 1, STORED_AGES.size() - 1)
	var slope: float = amount / (STORED_AGES[after] - STORED_AGES[before])
	weights[after] += slope
	weights[before] -= slope
