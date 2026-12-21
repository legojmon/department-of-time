class_name AgeFloaters
extends RefCounted
## Four floaters in the eye: where they are in the view this frame.
##
## Floaters hang in the fluid of the eye. When the eye turns they stay behind for a moment,
## then swing after it and past it before they settle, and all the while they wander a
## little. [method step] is fed the camera's orientation each frame and moves them so.

const COUNT: int = 4
## Resting place of each floater in the view (uv), its radius as a share of the view height
## and its weight.
const REST: Array[Vector4] = [
	Vector4(0.33, 0.37, 0.034, 1.0),
	Vector4(0.67, 0.29, 0.052, 0.7),
	Vector4(0.59, 0.63, 0.027, 0.9),
	Vector4(0.26, 0.68, 0.06, 0.5),
]
## Share of a view turn the floaters are left behind by.
const LAG: float = 0.4
## How far they wander from their resting place (uv).
const WANDER: float = 0.035

var _springs: Array[AgeSpring] = []
var _last_basis: Basis = Basis.IDENTITY
var _has_basis: bool = false
var _time: float = 0.0


func _init() -> void:
	for index: int in COUNT * 2:
		# Each floater a little different, all of them loose.
		_springs.append(AgeSpring.new(0.45 + 0.07 * float(index % COUNT), 0.45))


## Advances the floaters by [param delta] seconds for a camera now oriented as [param basis]
## with a horizontal field of view of [param fov_degrees].
func step(delta: float, basis: Basis, fov_degrees: float) -> void:
	_time += delta
	var turn: Vector2 = Vector2.ZERO
	if _has_basis:
		var change: Vector3 = (_last_basis.inverse() * basis).get_euler()
		var fov: float = deg_to_rad(clampf(fov_degrees, 1.0, 179.0))
		# Turning left (positive yaw) slides the world, and what lags with it, to the right.
		turn = Vector2(change.y, -change.x) / fov
		turn = turn.limit_length(0.25)
	_last_basis = basis
	_has_basis = true
	for index: int in COUNT:
		var x: AgeSpring = _springs[index * 2]
		var y: AgeSpring = _springs[index * 2 + 1]
		x.position += turn.x * LAG
		y.position += turn.y * LAG
		x.step(delta)
		y.step(delta)


## Places of the floaters for the shader: x, y (uv), radius, weight for each.
func packed() -> PackedFloat32Array:
	var data: PackedFloat32Array = PackedFloat32Array()
	for index: int in COUNT:
		var place: Vector2 = position_of(index)
		data.append_array([place.x, place.y, REST[index].z, REST[index].w])
	return data


## Place of floater [param index] in the view (uv).
func position_of(index: int) -> Vector2:
	var rest: Vector4 = REST[index]
	var phase: float = float(index) * 1.7
	var wander: Vector2 = Vector2(
		sin(_time * 0.13 + phase) + 0.5 * sin(_time * 0.31 + phase * 2.0),
		cos(_time * 0.11 + phase) + 0.5 * sin(_time * 0.23 + phase)
	)
	return (
		Vector2(rest.x, rest.y)
		+ wander * WANDER
		+ Vector2(_springs[index * 2].position, _springs[index * 2 + 1].position)
	)
