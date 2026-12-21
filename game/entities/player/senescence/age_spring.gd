class_name AgeSpring
extends RefCounted
## A damped spring on one number, integrated in closed form so that it settles the same
## way at any frame rate and never blows up on a long frame.
##
## The body uses it to follow an age that can jump by decades in a second: the eye height
## sinks after its target with a little weight, and the focus of the eyes overshoots and
## hunts before it settles.

## Where the spring is now.
var position: float = 0.0
## How fast it is moving, per second.
var velocity: float = 0.0
## Where it is heading.
var target: float = 0.0
## Natural frequency in hertz: higher is stiffer and faster.
var frequency_hz: float = 2.0
## 1.0 returns as fast as possible without overshoot; below 1.0 overshoots and rings.
var damping_ratio: float = 1.0


func _init(hz: float = 2.0, damping: float = 1.0, at: float = 0.0) -> void:
	frequency_hz = hz
	damping_ratio = damping
	snap(at)


## Puts the spring at rest at [param at].
func snap(at: float) -> void:
	position = at
	target = at
	velocity = 0.0


## Advances the spring by [param delta] seconds and returns the new position.
func step(delta: float) -> float:
	if delta <= 0.0 or frequency_hz <= 0.0:
		return position
	var omega: float = TAU * frequency_hz
	var zeta: float = maxf(damping_ratio, 0.0)
	var offset: float = position - target
	var next_offset: float = 0.0
	var next_velocity: float = 0.0
	if zeta < 0.9999:
		var omega_d: float = omega * sqrt(1.0 - zeta * zeta)
		var decay: float = exp(-zeta * omega * delta)
		var cosine: float = cos(omega_d * delta)
		var sine: float = sin(omega_d * delta)
		var b: float = (velocity + zeta * omega * offset) / omega_d
		next_offset = decay * (offset * cosine + b * sine)
		next_velocity = (
			decay * ((b * omega_d - zeta * omega * offset) * cosine)
			- decay * ((offset * omega_d + zeta * omega * b) * sine)
		)
	elif zeta <= 1.0001:
		var decay: float = exp(-omega * delta)
		var b: float = velocity + omega * offset
		next_offset = decay * (offset + b * delta)
		next_velocity = decay * (b - omega * (offset + b * delta))
	else:
		var root: float = omega * sqrt(zeta * zeta - 1.0)
		var slow: float = -zeta * omega + root
		var fast: float = -zeta * omega - root
		var a: float = (velocity - fast * offset) / (slow - fast)
		var b: float = offset - a
		next_offset = a * exp(slow * delta) + b * exp(fast * delta)
		next_velocity = a * slow * exp(slow * delta) + b * fast * exp(fast * delta)
	position = target + next_offset
	velocity = next_velocity
	return position


## True when the spring is within [param tolerance] of its target and nearly still.
func is_settled(tolerance: float = 0.0005) -> bool:
	return absf(position - target) <= tolerance and absf(velocity) <= tolerance * TAU
