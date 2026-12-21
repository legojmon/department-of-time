class_name T01Model
extends Node3D
## The moving parts and lights of the fallback (primitive) T-01, built by [T01ModelBuilder]:
## two vials whose liquid shows the levels of the two targets, two crystal tips that glow
## while their side holds a target, a rotor that spins while time flows, the rear dial's
## needle and the trigger. [T01FallbackRig] wraps it in the rig API.
##
## The same model exists twice: as the first-person view model and as the world copy the
## mirrors see in the player's hand. Both are driven with [method show_state] every frame and
## smooth the values the same way, so the mirror always matches the hand.

## Height of the liquid column of a full vial, in metres.
const LIQUID_HEIGHT: float = 0.058
## Fill shown when a side has no target: a film of liquid left in the vial.
const EMPTY_FILL: float = 0.04
## Rotor speed at the full transfer rate, in radians per second.
const ROTOR_MAX_SPEED: float = 16.0
## Needle sweep from rest to full scale, in radians.
const NEEDLE_SWEEP: float = 250.0 * PI / 180.0
## Trigger travel when fully pulled, in radians.
const TRIGGER_TRAVEL: float = 16.0 * PI / 180.0

## Liquid column pivots at the bottom of each vial: index 0 past, 1 future.
var liquid_columns: Array[Node3D] = []
## Liquid materials, index 0 past, 1 future.
var liquid_materials: Array[StandardMaterial3D] = []
## Crystal materials, index 0 past, 1 future.
var crystal_materials: Array[StandardMaterial3D] = []
## Lights at the crystal tips (view model only), index 0 past, 1 future.
var tip_lights: Array[OmniLight3D] = []
## Spins around its local Z axis.
var rotor: Node3D
## Turns around its local Y axis (the dial's axis).
var needle: Node3D
## Pivots around its local X axis.
var trigger: Node3D

var _fill: Vector2 = Vector2(EMPTY_FILL, EMPTY_FILL)
var _fill_velocity: Vector2 = Vector2.ZERO
var _glow: Vector2 = Vector2.ZERO
var _flash: Vector2 = Vector2.ZERO
var _flow: float = 0.0
var _rotor_angle: float = 0.0
var _needle_value: float = 0.0
var _needle_velocity: float = 0.0
var _trigger_pull: float = 0.0
var _clock: float = 0.0


## Shows the tool's state, smoothed over [param delta] seconds. Levels are 0..1 fractions of
## each target's lifeline (ignored for a side without a target); [param flow] is the transfer
## rate as a fraction of the room's full rate.
func show_state(
	past_level: float,
	future_level: float,
	past_active: bool,
	future_active: bool,
	flow: float,
	delta: float
) -> void:
	var step: float = clampf(delta, 0.0, 0.1)
	_clock += step
	var target_fill: Vector2 = Vector2(
		_fill_for(past_level, past_active), _fill_for(future_level, future_active)
	)
	# Liquid follows its level on a lightly under-damped spring, so it settles like liquid.
	var spring: Vector2 = (target_fill - _fill) * 120.0 - _fill_velocity * 16.0
	_fill_velocity += spring * step
	_fill += _fill_velocity * step
	_fill = _fill.clamp(Vector2.ZERO, Vector2.ONE)
	_glow = _glow.lerp(
		Vector2(1.0 if past_active else 0.0, 1.0 if future_active else 0.0), 1.0 - exp(-10.0 * step)
	)
	_flash = _flash * exp(-7.0 * step)
	_flow = lerpf(_flow, clampf(flow, 0.0, 1.0), 1.0 - exp(-6.0 * step))
	_rotor_angle = wrapf(_rotor_angle + _flow * ROTOR_MAX_SPEED * step, 0.0, TAU)
	var needle_spring: float = (flow - _needle_value) * 90.0 - _needle_velocity * 11.0
	_needle_velocity += needle_spring * step
	_needle_value += _needle_velocity * step
	_trigger_pull = lerpf(_trigger_pull, 1.0 if flow > 0.0 else 0.0, 1.0 - exp(-18.0 * step))
	_apply()


## Flashes the crystal of one side: the beam was fired from it.
func flash(past: bool) -> void:
	if past:
		_flash.x = 1.0
	else:
		_flash.y = 1.0


## Displayed fill of the two vials (0..1), for tests and the HUD.
func displayed_fill() -> Vector2:
	return _fill


## Current rotor angle in radians.
func rotor_angle() -> float:
	return _rotor_angle


func _fill_for(level: float, active: bool) -> float:
	if not active:
		return EMPTY_FILL
	return lerpf(EMPTY_FILL, 1.0, clampf(level, 0.0, 1.0))


func _apply() -> void:
	for side: int in liquid_columns.size():
		var column: Node3D = liquid_columns[side]
		column.scale = Vector3(1.0, maxf(_fill[side], 0.005) * LIQUID_HEIGHT, 1.0)
	var shimmer: float = 0.5 + 0.5 * sin(_clock * 9.0)
	for side: int in liquid_materials.size():
		# Kept low so the colour survives tone mapping instead of burning out to white.
		var energy: float = 0.18 + 0.32 * _glow[side] + 0.55 * _flow + 0.9 * _flash[side]
		liquid_materials[side].emission_energy_multiplier = energy
	for side: int in crystal_materials.size():
		var pulse: float = 0.85 + 0.15 * sin(_clock * 3.1 + side * 1.7)
		var energy: float = (
			1.3 * _glow[side] * pulse
			+ (0.8 + 0.4 * shimmer) * _flow * _glow[side]
			+ 2.6 * _flash[side]
		)
		crystal_materials[side].emission_energy_multiplier = energy
	for side: int in tip_lights.size():
		var light: OmniLight3D = tip_lights[side]
		light.light_energy = 0.03 * _glow[side] + 0.16 * _flow * _glow[side] + 0.45 * _flash[side]
		light.visible = light.light_energy > 0.01
	if rotor != null:
		rotor.rotation = Vector3(0.0, 0.0, _rotor_angle)
	if needle != null:
		var tremble: float = 0.012 * _flow * sin(_clock * 37.0)
		needle.rotation = Vector3(
			0.0, -(clampf(_needle_value, -0.05, 1.08) + tremble) * NEEDLE_SWEEP, 0.0
		)
	if trigger != null:
		trigger.rotation = Vector3(_trigger_pull * TRIGGER_TRAVEL, 0.0, 0.0)
