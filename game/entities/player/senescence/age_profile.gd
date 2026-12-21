class_name AgeProfile
extends Resource
## How a body changes between the age a clone is printed at (31) and the end of the human
## lifeline (90): every quantity is an [AgeCurve] over age in years.
##
## Two sets of curves live here. The [b]reference[/b] curves ([code]ref_*[/code]) are what
## the literature reports for real people; nothing in the game reads them directly, they
## are the yardstick the second set is measured against and what the tests pin down. The
## [b]design[/b] curves are what the game plays: derived from the reference set and then
## exaggerated where the real change is too small to notice on a screen, softened where the
## real change would make the game a chore. Every departure and its reason is written next
## to the curve and collected in docs/design/46-senescence.md, with the sources.
##
## All design curves are neutral at [constant PRINT_AGE]: zero loss, scale one. A clone
## cannot be younger than that (decision P33), so 31 is the game's normal body and its
## normal sight, and the age vision effect is switched off entirely there.

## Age a clone is printed at; the youngest age the game can show.
const PRINT_AGE: float = 31.0
## End of the human lifeline; the wearer collapses here.
const END_AGE: float = 90.0
## Height of the eyes above the floor as a share of stature (Drillis and Contini 1966, as
## reproduced in Winter, Biomechanics and Motor Control of Human Movement).
const EYE_HEIGHT_FRACTION: float = 0.936

@export_group("Reference: body")
## Standing height lost since 31, in metres. Baltimore Longitudinal Study, men: loss starts
## at about 30 and accelerates, about 3 cm by 70 and 5 cm by 80 (Sorkin 1999). The value at
## 90 continues that acceleration and is an extrapolation.
@export var ref_stature_loss_m: AgeCurve
## Comfortable walking speed in metres per second (Bohannon and Williams Andrews 2011,
## Bohannon 1997). Published anchors: 1.434 for men in their forties, about 0.95 for the
## 80 to 99 stratum; the knots in between are interpolated.
@export var ref_walk_speed_ms: AgeCurve
## Amplitude of the hand's physiological tremor relative to a young adult. Flat: neither
## Raethjen 2000 nor Elble 2003 found an effect of age on it in healthy people.
@export var ref_tremor_gain: AgeCurve

@export_group("Reference: eye")
## Best corrected visual acuity in logMAR for healthy eyes (Elliott 1995): -0.16 in the late
## twenties, -0.02 past 75. Lower is sharper; 0.0 is 6/6.
@export var ref_acuity_logmar: AgeCurve
## Amplitude of accommodation in dioptres, Hofstetter's average 18.5 - 0.30 x age, which
## reaches zero just before 62.
@export var ref_accommodation_d: AgeCurve
## Pupil diameter in millimetres in indoor light. The slope is Winn 1994 (0.015 to 0.043 mm
## per year depending on light level, 0.03 used); the 4.5 mm starting value is an assumption.
@export var ref_pupil_mm: AgeCurve
## Optical density the lens has gained at 400 nm since 31 (Pokorny 1987): 0.12 per decade
## up to 60, 0.40 per decade after. A density of 1 passes a tenth of the light.
@export var ref_lens_density_400nm: AgeCurve
## Light scattered inside the eye relative to 31: (1 + (age / 65)^4), doubling by 65 and
## tripling by 77 against a young eye (Van den Berg 2007).
@export var ref_straylight_factor: AgeCurve
## Extra minutes needed to recover dark sensitivity after a strong bleach, against 31:
## 2.76 minutes per decade (Jackson 1999).
@export var ref_dark_recovery_extra_min: AgeCurve

@export_group("Design: body")
## Standing height lost, in metres. Same as the reference curve.
@export var stature_loss_m: AgeCurve
## How far the eyes sink below their standing place because the back bends, in metres.
## Design only: measured height already contains the real stoop, and that whole real drop
## (7 cm at 90) is smaller than a head bob, so the habitual stoop is added on top to make
## the view about 22 cm lower at 90. Exaggerated roughly three times.
@export var stoop_drop_m: AgeCurve
## Forward pitch of the head at rest, in degrees (positive looks down). Kept to 3 degrees
## so the horizon stays close to where the player put it.
@export var stoop_pitch_deg: AgeCurve
## Walking and sprinting speed as a share of the 31-year-old's. Softened: real comfortable
## speed falls to about two thirds by 90, the game stops at 0.78 because slow walking is a
## chore, not a puzzle.
@export var speed_scale: AgeCurve
## Jump apex height as a share of the 31-year-old's. Design only; never under 0.6 so that a
## step the young body clears with room to spare stays reachable.
@export var jump_scale: AgeCurve
## Stride length as a share of the 31-year-old's: steps get shorter and more frequent.
@export var stride_scale: AgeCurve
## How much further the tool lags behind a view turn, as a multiple of the normal sway.
@export var sway_scale: AgeCurve
## Tremble of the held tool in metres. Exaggerated: healthy old hands do not shake more
## (see [member ref_tremor_gain]); the game shows the tremor people expect because without
## it the old hands look like young hands, and it makes the dial harder to read.
@export var tremor_position_m: AgeCurve
## Tremble of the held tool in degrees.
@export var tremor_rotation_deg: AgeCurve
## Frequency of the tremble in hertz.
@export var tremor_hz: AgeCurve
## Standing effort, 0 to 1: how loud breathing and the heartbeat are when nothing happens.
@export var strain: AgeCurve

@export_group("Design: vision")
## Strongest focus the eye can hold comfortably, in dioptres: half of Hofstetter's amplitude
## (the usual reserve rule), never under 0.6. One over this is the nearest sharp distance:
## 22 cm at 31, 40 cm at 45, a metre at 55.
@export var near_focus_d: AgeCurve
## Blur of things closer than the nearest sharp distance, as a multiple of the optical
## blur. Exaggerated two and a half times: the true blur circle of the tool on the forearm
## is about two pixels at 720p.
@export var near_blur_gain: AgeCurve
## Full-frame softness at every distance, 0 to 1 of the blur stack. Exaggerated about ten
## times: a healthy 90-year-old still resolves more than a 720p screen can show.
@export var far_blur: AgeCurve
## Veiling light: share of the scattered image laid over the view. Follows
## [member ref_straylight_factor].
@export var haze: AgeCurve
## Even grey veil that lifts the blacks, as a share of the scene's average brightness.
@export var contrast_veil: AgeCurve
## Extra weight of bright sources in the scattered image: the halo round a lamp.
@export var glare: AgeCurve
## Strength of the spikes round bright sources.
@export var starburst: AgeCurve
## Yellowing of the lens, 0 to 1 of [constant AgeVisionParams.LENS_TINT]. Only coloured
## pixels take it: the world is black and white and colour means time (decision P20).
@export var lens_tint: AgeCurve
## Sepia veil over the greys, as a share. Stays under the style bible's "too little to call
## a colour".
@export var sepia: AgeCurve
## Darkening of the edge of the view.
@export var vignette: AgeCurve
## Field of view as a share of the normal one. Softened to a few percent.
@export var fov_scale: AgeCurve
## Visibility of the floaters, 0 to 1.
@export var floaters: AgeCurve
## Seconds the eye needs to get used to the dark again after looking at a bright light.
## Compressed: the real recovery takes minutes ([member ref_dark_recovery_extra_min]).
@export var dark_adapt_s: AgeCurve
## How much darker the view is while the eye is still used to the light, 0 to 1.
@export var dark_adapt_strength: AgeCurve

@export_group("Design: hearing")
## Cut-off of the low-pass filter on the world's sound, in hertz: high notes go first.
@export var hearing_cutoff_hz: AgeCurve
## Level change of the world's sound, in decibels.
@export var hearing_level_db: AgeCurve
## Level of the ringing in the ears, 0 to 1. A hook only; there is no sound for it yet.
@export var tinnitus: AgeCurve


func _init() -> void:
	_init_reference()
	_init_body()
	_init_vision()
	_init_hearing()


## [param age_years] limited to the ages the game can show.
static func clamp_age(age_years: float) -> float:
	return clampf(age_years, PRINT_AGE, END_AGE)


## Nearest distance in metres that is still sharp at [param age_years].
func near_point_m(age_years: float) -> float:
	return 1.0 / maxf(near_focus_d.sample(age_years), 0.01)


## Every curve by property name: reference and design.
func curves() -> Dictionary[StringName, AgeCurve]:
	var found: Dictionary[StringName, AgeCurve] = {}
	for property: Dictionary in get_property_list():
		var property_name: StringName = property["name"]
		var value: Variant = get(property_name)
		if value is AgeCurve:
			var curve: AgeCurve = value
			found[property_name] = curve
	return found


## Returns human-readable problems; empty when every curve is usable.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	for property: Dictionary in get_property_list():
		if property["class_name"] != &"AgeCurve":
			continue
		var property_name: StringName = property["name"]
		var value: Variant = get(property_name)
		if value is AgeCurve:
			var curve: AgeCurve = value
			for problem: String in curve.validate():
				problems.append("%s: %s" % [property_name, problem])
		else:
			problems.append("%s is not set" % property_name)
	return problems


func _init_reference() -> void:
	ref_stature_loss_m = _curve([[31, 0.0], [70, 0.03], [80, 0.05], [90, 0.075]])
	ref_walk_speed_ms = _curve([[31, 1.43], [45, 1.434], [70, 1.30], [90, 0.95]])
	ref_tremor_gain = AgeCurve.constant(1.0)
	ref_acuity_logmar = _curve([[27, -0.16], [78, -0.02], [90, 0.013]])
	ref_accommodation_d = _curve([[31, 9.2], [45, 5.0], [55, 2.0], [61.67, 0.0], [90, 0.0]])
	ref_pupil_mm = _curve([[31, 4.5], [90, 2.73]])
	ref_lens_density_400nm = _curve([[31, 0.0], [60, 0.348], [90, 1.548]])
	var straylight: Array[Vector2] = []
	var young: float = 1.0 + pow(PRINT_AGE / 65.0, 4.0)
	for age: int in [31, 40, 50, 60, 65, 70, 77, 85, 90]:
		straylight.append(Vector2(float(age), (1.0 + pow(float(age) / 65.0, 4.0)) / young))
	ref_straylight_factor = AgeCurve.from_points(straylight)
	ref_dark_recovery_extra_min = _curve([[31, 0.0], [90, 16.28]])


func _init_body() -> void:
	stature_loss_m = _curve([[31, 0.0], [70, 0.03], [80, 0.05], [90, 0.075]])
	stoop_drop_m = _curve([[31, 0.0], [45, 0.012], [60, 0.045], [75, 0.10], [90, 0.15]])
	stoop_pitch_deg = _curve([[31, 0.0], [45, 0.2], [60, 0.9], [75, 1.9], [90, 3.0]])
	speed_scale = _curve([[31, 1.0], [45, 1.0], [60, 0.95], [75, 0.88], [90, 0.78]])
	jump_scale = _curve([[31, 1.0], [45, 0.97], [60, 0.88], [75, 0.74], [90, 0.6]])
	stride_scale = _curve([[31, 1.0], [45, 1.0], [60, 0.94], [75, 0.87], [90, 0.8]])
	sway_scale = _curve([[31, 1.0], [45, 1.03], [60, 1.15], [75, 1.3], [90, 1.5]])
	tremor_position_m = _curve([[31, 0.0], [50, 0.0002], [70, 0.0007], [90, 0.0016]])
	tremor_rotation_deg = _curve([[31, 0.0], [50, 0.05], [70, 0.22], [90, 0.55]])
	tremor_hz = _curve([[31, 7.0], [90, 5.0]])
	strain = _curve([[31, 0.0], [50, 0.05], [70, 0.3], [90, 0.7]])


func _init_vision() -> void:
	near_focus_d = _curve([[31, 4.6], [45, 2.5], [55, 1.0], [57.67, 0.6], [90, 0.6]])
	near_blur_gain = _curve([[31, 0.0], [38, 2.5], [90, 2.5]])
	far_blur = _curve([[31, 0.0], [55, 0.0], [70, 0.08], [80, 0.16], [90, 0.26]])
	var veil: Array[Vector2] = []
	var halo: Array[Vector2] = []
	for age: int in [31, 40, 50, 60, 65, 70, 77, 85, 90]:
		var extra: float = ref_straylight_factor.sample(float(age)) - 1.0
		veil.append(Vector2(float(age), minf(0.065 * extra, 0.3)))
		halo.append(Vector2(float(age), minf(0.6 * extra, 2.0)))
	haze = AgeCurve.from_points(veil)
	glare = AgeCurve.from_points(halo)
	contrast_veil = _curve([[31, 0.0], [45, 0.0], [60, 0.025], [75, 0.06], [90, 0.11]])
	starburst = _curve([[31, 0.0], [50, 0.05], [70, 0.4], [90, 1.0]])
	lens_tint = _curve([[31, 0.0], [60, 0.22], [90, 1.0]])
	sepia = _curve([[31, 0.0], [60, 0.015], [90, 0.06]])
	vignette = _curve([[31, 0.0], [45, 0.02], [60, 0.12], [75, 0.24], [90, 0.38]])
	fov_scale = _curve([[31, 1.0], [45, 1.0], [60, 0.985], [75, 0.965], [90, 0.94]])
	floaters = _curve([[31, 0.0], [50, 0.2], [70, 0.7], [90, 1.0]])
	dark_adapt_s = _curve([[31, 0.35], [45, 0.8], [60, 2.0], [75, 4.2], [90, 7.0]])
	dark_adapt_strength = _curve([[31, 0.0], [50, 0.3], [70, 0.7], [90, 1.0]])


func _init_hearing() -> void:
	hearing_cutoff_hz = _curve([[31, 20000], [45, 16000], [60, 10000], [75, 6000], [90, 3200]])
	hearing_level_db = _curve([[31, 0.0], [60, -1.0], [75, -2.5], [90, -5.0]])
	tinnitus = _curve([[31, 0.0], [60, 0.1], [90, 0.5]])


static func _curve(points: Array) -> AgeCurve:
	var typed: Array[Vector2] = []
	for point: Array in points:
		var age: float = point[0]
		var level: float = point[1]
		typed.append(Vector2(age, level))
	return AgeCurve.from_points(typed)
