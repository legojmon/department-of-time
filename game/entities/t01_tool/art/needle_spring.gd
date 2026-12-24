class_name T01NeedleSpring
extends RefCounted
## Damped spring that carries the T-01 dial needle towards its target.
##
## The motion is integrated in closed form, so it is stable and frame-rate independent for any
## time step: a hitch never throws the needle off the scale. With a damping ratio below 1 the
## needle overshoots a little and settles, like a moving-coil instrument.

## Natural frequency in hertz: how quickly the needle answers.
var frequency_hz: float = 4.5
## 1 is critically damped (no overshoot); lower values ring longer.
var damping_ratio: float = 0.42
## Current reading.
var value: float = 0.0
## Current speed of the reading, per second.
var velocity: float = 0.0


## Advances the spring by [param delta] seconds towards [param target]; returns the reading.
func step(target: float, delta: float) -> float:
	var state: Vector2 = integrate(value, velocity, target, frequency_hz, damping_ratio, delta)
	value = state.x
	velocity = state.y
	return value


## Puts the needle on [param target] at rest.
func snap(target: float) -> void:
	value = target
	velocity = 0.0


## Exact solution of x'' + 2*z*w*x' + w*w*(x - target) = 0 after [param delta] seconds, from
## position [param position] and speed [param speed]. Returns (position, speed). Ratios of 1 and
## above are treated as critically damped.
static func integrate(
	position: float, speed: float, target: float, spring_hz: float, ratio: float, delta: float
) -> Vector2:
	if delta <= 0.0 or spring_hz <= 0.0:
		return Vector2(position, speed)
	var omega: float = TAU * spring_hz
	var offset: float = position - target
	if ratio >= 1.0:
		var decay: float = exp(-omega * delta)
		var slope: float = speed + omega * offset
		return Vector2(
			target + decay * (offset + slope * delta), decay * (speed - omega * slope * delta)
		)
	var zeta: float = maxf(ratio, 0.0)
	var damped: float = omega * sqrt(1.0 - zeta * zeta)
	var envelope: float = exp(-zeta * omega * delta)
	var cosine: float = cos(damped * delta)
	var sine: float = sin(damped * delta)
	var quadrature: float = (speed + zeta * omega * offset) / damped
	return Vector2(
		target + envelope * (offset * cosine + quadrature * sine),
		envelope * (speed * cosine - (zeta * omega * quadrature + damped * offset) * sine)
	)
