class_name AgeVisionParams
extends RefCounted
## What the eyes of one age do to the view: the numbers the age vision effect draws with.
##
## A plain snapshot. [method from_profile] reads the design curves of an [AgeProfile] at an
## age and applies the player's [SenescenceSettings]; the [SenescenceController] adds the
## focus pulse and hands the result to [AgeVisionEffect], which turns it into shader
## uniforms on the render thread.

## Light a fully yellowed lens lets through: blue goes first (Pokorny 1987).
const LENS_TINT: Color = Color(1.0, 0.93, 0.62)
## Tone of the veil over the greys.
const SEPIA_TONE: Color = Color(1.06, 1.0, 0.88)
## Blur radius of the top of the blur stack, as a share of the view height. Sets how many
## dioptres of defocus reach full blur; the stack's real radius is about this.
const FULL_BLUR_RADIUS: float = 0.0085
## Below this much of anything the effect is switched off.
const EPSILON: float = 0.002

## Strongest focus the eye holds, in dioptres; nearer than one over this is blurred.
var near_focus_d: float = 4.6
## Blur of near things as a multiple of the optical blur circle.
var near_blur_gain: float = 0.0
## Pupil diameter in metres (a smaller pupil blurs less).
var pupil_m: float = 0.0045
## Largest near blur, 0 to 1 of the blur stack.
var near_blur_limit: float = 1.0
## Full-frame blur, 0 to 1 of the blur stack.
var far_blur: float = 0.0
## Share of scattered light laid over the view.
var haze: float = 0.0
## Even veil, as a share of the average brightness in view.
var contrast_veil: float = 0.0
## Extra weight of bright sources in the scattered light.
var glare: float = 0.0
## Strength of the spikes round bright sources.
var starburst: float = 0.0
## Yellowing of the lens, 0 to 1.
var lens_tint: float = 0.0
## Sepia share on the greys.
var sepia: float = 0.0
## Darkening of the edge of the view.
var vignette: float = 0.0
## Visibility of the floaters, 0 to 1.
var floaters: float = 0.0
## Seconds to get used to the dark again.
var dark_adapt_s: float = 0.35
## Strength of the dark adaptation lag, 0 to 1.
var dark_adapt_strength: float = 0.0
## 1 shows the blur level and distance bands instead of the view (tests and tuning).
var debug_view: float = 0.0
## The controller's clock in seconds. The effect moves the floaters and the adaptation by
## the difference between frames, so a fixed frame step gives the same pictures every run.
var time_s: float = 0.0


## The view of [param age_years] with [param settings] applied (null means defaults).
static func from_profile(
	profile: AgeProfile, age_years: float, settings: SenescenceSettings = null
) -> AgeVisionParams:
	var age: float = AgeProfile.clamp_age(age_years)
	var options: SenescenceSettings = settings if settings != null else SenescenceSettings.new()
	var strength: float = options.vision_strength
	var params: AgeVisionParams = AgeVisionParams.new()
	params.near_focus_d = profile.near_focus_d.sample(age)
	params.near_blur_gain = profile.near_blur_gain.sample(age) * strength
	params.pupil_m = profile.ref_pupil_mm.sample(age) * 0.001
	params.near_blur_limit = options.scaled_blur(1.0, SenescenceSettings.REDUCED_NEAR_BLUR)
	params.far_blur = options.scaled_blur(
		profile.far_blur.sample(age), SenescenceSettings.REDUCED_FAR_BLUR
	)
	params.haze = profile.haze.sample(age) * strength
	params.contrast_veil = profile.contrast_veil.sample(age) * strength
	params.glare = profile.glare.sample(age) * strength
	params.starburst = profile.starburst.sample(age) * strength
	params.lens_tint = profile.lens_tint.sample(age) * strength
	params.sepia = profile.sepia.sample(age) * strength
	params.vignette = profile.vignette.sample(age) * strength
	params.floaters = profile.floaters.sample(age) * strength
	params.dark_adapt_s = profile.dark_adapt_s.sample(age)
	params.dark_adapt_strength = profile.dark_adapt_strength.sample(age) * strength
	return params


## Adds [param amount] (0 to 1) of full-frame blur: the focus hunting during rapid ageing.
## Ignored when the limit of the blur is reduced.
func add_pulse(amount: float, settings: SenescenceSettings = null) -> void:
	if settings != null and settings.reduce_blur:
		return
	var strength: float = settings.vision_strength if settings != null else 1.0
	far_blur = clampf(far_blur + maxf(amount, 0.0) * strength, 0.0, 1.0)


## True when nothing would change on screen, so the effect can be switched off.
func is_neutral() -> bool:
	return (
		not has_blur()
		and haze < EPSILON
		and contrast_veil < EPSILON
		and starburst < EPSILON
		and lens_tint < EPSILON
		and sepia < EPSILON
		and vignette < EPSILON
		and floaters < EPSILON
		and dark_adapt_strength < EPSILON
		and debug_view < 0.5
	)


## True when anything is blurred.
func has_blur() -> bool:
	return far_blur >= EPSILON or (near_blur_gain >= EPSILON and near_blur_limit >= EPSILON)


## Blur level (0 to 1 of the blur stack) of a point [param distance_m] away, for a camera
## with a vertical field of view of [param fov_degrees]. The same arithmetic as the shader.
func near_blur_at(distance_m: float, fov_degrees: float) -> float:
	var defocus: float = maxf(1.0 / maxf(distance_m, 0.02) - near_focus_d, 0.0)
	return minf(defocus * blur_per_dioptre(fov_degrees), near_blur_limit)


## Blur level per dioptre of defocus. The optical blur circle of a defocused eye spans
## (pupil diameter x defocus) radians; its radius as a share of the view height is that
## over twice the field of view; [member near_blur_gain] exaggerates it.
func blur_per_dioptre(fov_degrees: float) -> float:
	var fov: float = deg_to_rad(clampf(fov_degrees, 1.0, 179.0))
	return near_blur_gain * pupil_m / (2.0 * fov) / FULL_BLUR_RADIUS


## Distance from the camera in metres of a depth buffer value [param depth] under
## [param projection], the matrix a compositor effect is handed (perspective, reversed Z,
## depth 0 to 1). Mirrors the shader.
static func linear_depth_m(depth: float, projection: Projection) -> float:
	return projection.w.z / maxf(depth + projection.z.z, 0.000001)


## Vertical field of view of [param projection] in degrees.
static func vertical_fov_degrees(projection: Projection) -> float:
	return rad_to_deg(2.0 * atan(1.0 / maxf(absf(projection.y.y), 0.0001)))


## A copy, for handing across threads.
func duplicate_params() -> AgeVisionParams:
	var copy: AgeVisionParams = AgeVisionParams.new()
	for property: Dictionary in get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var property_name: StringName = property["name"]
			copy.set(property_name, get(property_name))
	return copy
