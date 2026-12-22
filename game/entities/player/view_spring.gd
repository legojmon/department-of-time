class_name ViewSpring
extends RefCounted
## A damped spring on a [Vector3], used for every secondary motion of the view and the tool:
## sway, kicks, the landing dip, lowering. One-dimensional users read [member value].x.
##
## The spring is solved in closed form for each step, so it is unconditionally stable and
## gives the same motion at 30, 60 or 240 frames per second. It is set by a natural
## [member frequency_hz] (how fast) and a [member damping_ratio] (1.0 critically damped: the
## fastest return without overshoot; lower overshoots, higher creeps).

## Damping ratios this close to 1 are treated as critical.
const CRITICAL_BAND: float = 0.0005

## Where the spring is.
var value: Vector3 = Vector3.ZERO
## How fast it is moving, per second.
var velocity: Vector3 = Vector3.ZERO
## Where it is pulled to.
var target: Vector3 = Vector3.ZERO
## Natural frequency in hertz.
var frequency_hz: float = 5.0
## Damping ratio (see the class description).
var damping_ratio: float = 1.0


func _init(hz: float = 5.0, damping: float = 1.0) -> void:
	frequency_hz = hz
	damping_ratio = damping


## Advances the spring by [param delta] seconds and returns the new [member value].
func step(delta: float) -> Vector3:
	if delta <= 0.0 or frequency_hz <= 0.0:
		return value
	var k: Vector4 = coefficients(frequency_hz, damping_ratio, delta)
	var offset: Vector3 = value - target
	var moved: Vector3 = offset * k.x + velocity * k.y
	velocity = offset * k.z + velocity * k.w
	value = target + moved
	return value


## Adds [param impulse] to the velocity: a kick the spring then absorbs.
func kick(impulse: Vector3) -> void:
	velocity += impulse


## Kicks so that the spring peaks [param peak] away from where it rests (exact when it is at
## rest and critically damped, close otherwise).
func kick_to_peak(peak: Vector3) -> void:
	velocity += peak * impulse_for_peak(frequency_hz)


## Puts the spring at [param at] (and its target there too), at rest.
func snap(at: Vector3 = Vector3.ZERO) -> void:
	value = at
	target = at
	velocity = Vector3.ZERO


## True when the spring is within [param tolerance] of its target and nearly still.
func is_settled(tolerance: float = 0.0001) -> bool:
	return (
		value.distance_squared_to(target) <= tolerance * tolerance
		and velocity.length_squared() <= tolerance * tolerance
	)


## Velocity per unit of peak displacement for a critically damped spring at rest: a kick of
## v peaks at v / (e * omega) after 1 / omega seconds.
static func impulse_for_peak(hz: float) -> float:
	return exp(1.0) * TAU * hz


## The step matrix of a damped spring: for an offset y from the target and a velocity v,
## after [param delta] seconds y' = x * y + y * v and v' = z * y + w * v (the Vector4's
## components in that order).
static func coefficients(hz: float, damping: float, delta: float) -> Vector4:
	var omega: float = TAU * hz
	var zeta: float = maxf(damping, 0.0)
	if absf(zeta - 1.0) <= CRITICAL_BAND:
		var decay: float = exp(-omega * delta)
		return Vector4(
			(1.0 + omega * delta) * decay,
			delta * decay,
			-omega * omega * delta * decay,
			(1.0 - omega * delta) * decay
		)
	if zeta < 1.0:
		var omega_d: float = omega * sqrt(1.0 - zeta * zeta)
		var envelope: float = exp(-zeta * omega * delta)
		var cosine: float = cos(omega_d * delta)
		var sine: float = sin(omega_d * delta)
		var ratio: float = zeta * omega / omega_d
		return Vector4(
			envelope * (cosine + ratio * sine),
			envelope * sine / omega_d,
			-envelope * sine * omega * omega / omega_d,
			envelope * (cosine - ratio * sine)
		)
	# Over-damped: two real decay rates.
	var root: float = omega * sqrt(zeta * zeta - 1.0)
	var slow: float = -zeta * omega + root
	var fast: float = -zeta * omega - root
	var e_slow: float = exp(slow * delta)
	var e_fast: float = exp(fast * delta)
	var span: float = slow - fast
	return Vector4(
		(slow * e_fast - fast * e_slow) / span,
		(e_slow - e_fast) / span,
		slow * fast * (e_fast - e_slow) / span,
		(slow * e_slow - fast * e_fast) / span
	)
