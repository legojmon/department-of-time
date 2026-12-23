class_name TitleNearRain
extends MultiMeshInstance3D
## The drops near enough to look into. Each hangs where it stopped; the pointer pushes them
## aside, and a pushed drop rings like water and stays where it came to rest.

## Reach of the pointer around a drop, in parts of the picture's height.
const REACH: float = 0.045
## Height of the column the drops fall round in; the same as in the shader.
const COLUMN: float = 2.4
## Furthest a drop is ever pushed from where it hung, in metres at one metre away.
const FURTHEST: float = 0.045
const DRAG: float = 5.5
## Ringing: swings a second and how fast it dies away.
const RING_RATE: float = 9.0
const RING_DECAY: float = 3.2

## Reduced motion: drops give way less and hardly ring.
var calm: bool = false

var _at: PackedVector3Array = []
var _radii: PackedFloat32Array = []
var _hangs: PackedByteArray = []
var _push: PackedVector2Array = []
var _speed: PackedVector2Array = []
var _ring: PackedFloat32Array = []
var _phase: PackedFloat32Array = []
var _awake: Dictionary[int, bool] = {}


## Takes the drops over from [param drops]; [param places] are their positions and
## [param radii] their sizes; [param hanging] marks (1) those on the gutter.
func set_up(
	drops: MultiMesh,
	places: PackedVector3Array,
	radii: PackedFloat32Array,
	hanging: PackedByteArray
) -> void:
	multimesh = drops
	_at = places
	_radii = radii
	_hangs = hanging
	_push.resize(places.size())
	_speed.resize(places.size())
	_ring.resize(places.size())
	_phase.resize(places.size())
	for index: int in places.size():
		drops.set_instance_color(index, Color(0.0, 0.0, 0.0, 0.0))


## The pointer passed [param pointer] (pixels of [param eye]'s view) at [param velocity]
## (picture heights a second). [param fallen] is how far the rain has fallen. Returns how many
## drops it met.
func touch(eye: Camera3D, pointer: Vector2, velocity: Vector2, fallen: float) -> int:
	var met: int = 0
	var height: float = eye.get_viewport().get_visible_rect().size.y
	for index: int in mini(_at.size(), _shown()):
		var there: Vector3 = place(index, fallen)
		var away: Vector2 = (eye.unproject_position(there) - pointer) / height
		var distance: float = away.length()
		if distance > REACH:
			continue
		met += 1
		var near: float = 1.0 - distance / REACH
		var push: Vector2 = velocity * 0.35 + away.normalized() * 0.16
		push = push.limit_length(0.6) * near * (0.3 if calm else 1.0)
		# On the gutter they only tremble.
		if _hangs[index] == 1:
			push *= 0.12
		_speed[index] += Vector2(push.x, -push.y) * absf(there.z)
		knock(index, near * clampf(0.35 + velocity.length(), 0.0, 1.0))
	return met


## Makes drop [param index] ring; [param strength] 0..1.
func knock(index: int, strength: float) -> void:
	_ring[index] = maxf(_ring[index], strength * (0.04 if calm else 0.19))
	_awake[index] = true


## Where drop [param index] hangs, once the rain has [param fallen].
func place(index: int, fallen: float) -> Vector3:
	var there: Vector3 = _at[index]
	if _hangs[index] == 0:
		there.y = fposmod(there.y - TitleScene.ROAD - fallen, COLUMN) + TitleScene.ROAD
	return there + Vector3(_push[index].x, _push[index].y, 0.0)


## The largest drop in view: the one the keyboard can reach. -1 when there is none.
func largest(eye: Camera3D, fallen: float) -> int:
	var view: Rect2 = eye.get_viewport().get_visible_rect()
	# Clear of the form on the left.
	var free: Rect2 = Rect2(view.size * Vector2(0.55, 0.12), view.size * Vector2(0.42, 0.80))
	var best: int = -1
	var most: float = 0.0
	for index: int in mini(_at.size(), _shown()):
		var there: Vector3 = place(index, fallen)
		var wide: float = _radii[index] / absf(there.z)
		if wide > most and free.has_point(eye.unproject_position(there)):
			best = index
			most = wide
	return best


## Radius of drop [param index] in metres.
func radius(index: int) -> float:
	return _radii[index]


## True while any drop is still moving.
func is_moving() -> bool:
	return not _awake.is_empty()


func _process(delta: float) -> void:
	if _awake.is_empty():
		return
	var step: float = minf(delta, 0.05)
	for index: int in _awake.keys():
		_speed[index] *= exp(-DRAG * step)
		var limit: float = FURTHEST * maxf(absf(_at[index].z), 0.3)
		_push[index] = (_push[index] + _speed[index] * step).limit_length(limit)
		_ring[index] *= exp(-RING_DECAY * step)
		_phase[index] += TAU * RING_RATE * step
		if _ring[index] < 0.004 and _speed[index].length() < 0.002:
			_ring[index] = 0.0
			_speed[index] = Vector2.ZERO
			_awake.erase(index)
		multimesh.set_instance_color(
			index,
			Color(_push[index].x, _push[index].y, _ring[index], fmod(_phase[index], TAU * 10.0))
		)


func _shown() -> int:
	var shown: int = multimesh.visible_instance_count
	return multimesh.instance_count if shown < 0 else shown
