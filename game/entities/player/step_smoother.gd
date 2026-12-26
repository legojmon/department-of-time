class_name StepSmoother
extends RefCounted
## Keeps the eye from jumping when the feet take a stair.
##
## A step moves the feet by its whole height in one physics tick, and the body is drawn
## interpolated across that tick, so an eye fixed to the body would rise at several metres
## per second. Instead the eye takes the whole rise at once (the lead, which cancels the
## part of the tick not drawn yet) and owes it back (the offset), and the debt then runs out
## smoothly. The sum [method eye_offset] is continuous: the eye never jumps.

## Most the eye may trail the feet, in metres.
const OFFSET_MAX: float = 0.4
## Slowest the eye closes the last of a step, in m/s.
const SETTLE_SPEED: float = 0.3

## Height the eye still has to make up, in metres: minus the rise of a step up, plus the
## drop of a step down, decaying to zero.
var _offset: float = 0.0
## Rise of the feet in the last physics tick when that tick took a step, else 0.
var _lead: float = 0.0


## Forgets any step in progress (teleports).
func reset() -> void:
	_offset = 0.0
	_lead = 0.0


## Records one physics tick. The feet went up or down by [param rise] metres while
## [param walking] on the floor; [param stepped] is whether the stair stepper moved them. A
## drop onto a lower tread by the floor snap is told from a ramp by being steeper than
## [param steepest_ramp], the most a walkable slope rises over the distance of this tick.
func note_tick(walking: bool, rise: float, stepped: bool, steepest_ramp: float) -> void:
	_lead = 0.0
	if not walking:
		return
	if not stepped and absf(rise) <= steepest_ramp:
		return
	_lead = rise
	_offset = clampf(_offset - rise, -OFFSET_MAX, OFFSET_MAX)


## Pays the debt down over [param delta] seconds of a rendered frame: [param smoothing] per
## second of what is left, and never slower than [constant SETTLE_SPEED].
func advance(delta: float, smoothing: float) -> void:
	var settle: float = maxf(absf(_offset) * smoothing, SETTLE_SPEED)
	_offset = move_toward(_offset, 0.0, settle * delta)


## What to add to the eye height when the body is drawn at [param fraction] (0..1) of the
## way through the last physics tick.
func eye_offset(fraction: float) -> float:
	return (1.0 - fraction) * _lead + _offset


## True while a step is still being smoothed out.
func is_settling() -> bool:
	return not is_zero_approx(_offset) or not is_zero_approx(_lead)
