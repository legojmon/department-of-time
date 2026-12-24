class_name AgingPoseModifier
extends SkeletonModifier3D
## Adds the stoop of old age and the tremble of a rapid age-up on top of whatever animation
## plays on the skeleton it is a child of.
##
## A skeleton modifier runs after the animation has written its pose and its result is not
## kept for the next frame, so the offsets never accumulate and never fight an
## [AnimationPlayer]. Offsets are rotations in skeleton space (X = pitch forward, Y = turn,
## Z = roll), applied from the spine outwards. Bones the skeleton lacks are skipped.

## Rotation of each bone at full stoop, in degrees of skeleton space. The spine rounds
## forward, the neck carries the head forward and the head tips back to keep looking ahead;
## the shoulders roll in.
const STOOP_DEGREES: Dictionary[StringName, Vector3] = {
	&"spine_01": Vector3(1.0, 0.0, 0.0),
	&"spine_02": Vector3(3.0, 0.0, 0.0),
	&"spine_03": Vector3(5.0, 0.0, 0.0),
	&"clavicle_l": Vector3(0.0, -5.0, 0.0),
	&"clavicle_r": Vector3(0.0, 5.0, 0.0),
	&"neck_01": Vector3(9.0, 0.0, 0.0),
	&"head": Vector3(-16.0, 0.0, 0.0),
}
## Rotation of each bone when the head has sunk all the way during a rapid age-up, in
## degrees of skeleton space.
const DIP_DEGREES: Dictionary[StringName, Vector3] = {
	&"spine_03": Vector3(3.0, 0.0, 0.0),
	&"neck_01": Vector3(7.0, 0.0, 1.5),
	&"head": Vector3(11.0, 0.0, 2.0),
}
## Largest rotation of each bone at full tremble, in degrees per axis of skeleton space.
const TREMBLE_DEGREES: Dictionary[StringName, Vector3] = {
	&"spine_03": Vector3(0.25, 0.15, 0.2),
	&"neck_01": Vector3(0.45, 0.35, 0.3),
	&"head": Vector3(0.7, 0.5, 0.55),
	&"hand_l": Vector3(2.2, 1.2, 1.8),
	&"hand_r": Vector3(2.2, 1.2, 1.8),
}
## Bones in the order they are rotated: every parent before its children.
const BONE_ORDER: Array[StringName] = [
	&"spine_01",
	&"spine_02",
	&"spine_03",
	&"clavicle_l",
	&"clavicle_r",
	&"neck_01",
	&"head",
	&"hand_l",
	&"hand_r",
]
## Base frequency of the tremble in hertz; each axis runs a little off it.
const TREMBLE_HZ: float = 9.0

## Stoop of old age, 0 (upright) .. 1.
@export_range(0.0, 1.0, 0.01) var stoop: float = 0.0
## Tremble, 0 (still) .. 1.
@export_range(0.0, 1.0, 0.01) var tremble: float = 0.0
## Sunken head, 0 (carried as usual) .. 1.
@export_range(0.0, 1.0, 0.01) var dip: float = 0.0

var _time: float = 0.0
var _bone_indices: PackedInt32Array = PackedInt32Array()
var _cached_skeleton_id: int = 0


## Rotation of [param bone] in degrees of skeleton space for the given [param stoop_amount],
## [param tremble_amount] and [param dip_amount] (all 0..1) at [param time] seconds. Zero for
## a bone in none of the tables. The tremble is a sum of two sines per axis, so it stays
## within the bone's entry in [constant TREMBLE_DEGREES].
static func bone_offset_degrees(
	bone: StringName,
	stoop_amount: float,
	tremble_amount: float,
	time: float,
	dip_amount: float = 0.0
) -> Vector3:
	var stoop_part: Vector3 = STOOP_DEGREES.get(bone, Vector3.ZERO)
	var offset: Vector3 = stoop_part * clampf(stoop_amount, 0.0, 1.0)
	var dip_part: Vector3 = DIP_DEGREES.get(bone, Vector3.ZERO)
	offset += dip_part * clampf(dip_amount, 0.0, 1.0)
	var shake: float = clampf(tremble_amount, 0.0, 1.0)
	if shake > 0.0 and TREMBLE_DEGREES.has(bone):
		var amplitude: Vector3 = TREMBLE_DEGREES[bone]
		# A phase per bone keeps the two hands and the head from moving in step.
		var phase: float = float(String(bone).hash() % 1000) * 0.001 * TAU
		var wave: Vector3 = Vector3(
			_wobble(time, 1.0, phase),
			_wobble(time, 1.13, phase + 1.7),
			_wobble(time, 0.89, phase + 3.1)
		)
		offset += amplitude * wave * shake
	return offset


func _process_modification_with_delta(delta: float) -> void:
	_time += delta
	if stoop <= 0.0 and tremble <= 0.0 and dip <= 0.0:
		return
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if _cached_skeleton_id != skeleton.get_instance_id():
		_cache_bones(skeleton)
	for slot: int in BONE_ORDER.size():
		var bone: int = _bone_indices[slot]
		if bone < 0:
			continue
		var degrees: Vector3 = bone_offset_degrees(BONE_ORDER[slot], stoop, tremble, _time, dip)
		if degrees.is_zero_approx():
			continue
		var pose: Transform3D = skeleton.get_bone_global_pose(bone)
		var radians: Vector3 = degrees * (PI / 180.0)
		pose.basis = Basis.from_euler(radians) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


func _cache_bones(skeleton: Skeleton3D) -> void:
	_cached_skeleton_id = skeleton.get_instance_id()
	_bone_indices.resize(BONE_ORDER.size())
	for slot: int in BONE_ORDER.size():
		_bone_indices[slot] = skeleton.find_bone(BONE_ORDER[slot])


## Two sines a fifth apart, in -1..1, so the shake does not read as a clean oscillation.
static func _wobble(time: float, rate: float, phase: float) -> float:
	var angle: float = time * TREMBLE_HZ * rate * TAU + phase
	return 0.6 * sin(angle) + 0.4 * sin(angle * 1.5 + phase * 0.5)
