class_name BodyMetrics
extends RefCounted
## Where this body's eyes are and how tall its collision capsule is, at a given age.
##
## Pure arithmetic on an [AgeProfile]: the stature the body was printed with, minus the
## height it has lost, times the share of stature the eyes sit at, minus the stoop. The
## player model is 1.717 m tall, which puts the eyes of the 31-year-old at 1.607 m and those
## of the 90-year-old about 22 cm lower.

## Stature of the player model, in metres.
const DEFAULT_STATURE_M: float = 1.717
## Crouching height as a share of the standing height at the same age.
const CROUCH_FRACTION: float = 0.62
## The capsule ends this far above the eyes at least, so the camera never sits in its cap.
const MIN_HEADROOM_M: float = 0.08
## Share of the stoop that lowers the top of the head (the rest only tips it forward).
const STOOP_HEIGHT_SHARE: float = 0.75

## Curves the metrics are read from.
var profile: AgeProfile
## Stature at the print age, in metres.
var stature_m: float = DEFAULT_STATURE_M


func _init(age_profile: AgeProfile = null, stature: float = DEFAULT_STATURE_M) -> void:
	profile = age_profile if age_profile != null else AgeProfile.new()
	stature_m = stature


## Upright height in metres at [param age_years]: what a stadiometer would read.
func standing_height_m(age_years: float) -> float:
	return stature_m - profile.stature_loss_m.sample(AgeProfile.clamp_age(age_years))


## Height of the eyes above the floor in metres at [param age_years], stoop included.
func eye_height_m(age_years: float) -> float:
	var age: float = AgeProfile.clamp_age(age_years)
	return (
		AgeProfile.EYE_HEIGHT_FRACTION * standing_height_m(age) - profile.stoop_drop_m.sample(age)
	)


## Height of the collision capsule in metres at [param age_years]: the top of the stooped
## head, and never less than [constant MIN_HEADROOM_M] above the eyes.
func capsule_height_m(age_years: float) -> float:
	var age: float = AgeProfile.clamp_age(age_years)
	var top: float = standing_height_m(age) - STOOP_HEIGHT_SHARE * profile.stoop_drop_m.sample(age)
	return maxf(top, eye_height_m(age) + MIN_HEADROOM_M)


## Height of the eyes while crouching, in metres.
func crouch_eye_height_m(age_years: float) -> float:
	return eye_height_m(age_years) * CROUCH_FRACTION


## Height of the collision capsule while crouching, in metres.
func crouch_capsule_height_m(age_years: float) -> float:
	return capsule_height_m(age_years) * CROUCH_FRACTION


## How far the eyes have sunk since the print age, in metres (0 at 31).
func eye_drop_m(age_years: float) -> float:
	return eye_height_m(AgeProfile.PRINT_AGE) - eye_height_m(age_years)
