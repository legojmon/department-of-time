class_name T01HandsBuilder
## The gloved right hand closed on the T-01's grip, the shirt cuff and the uniform sleeve,
## built from swept tubes, ellipsoids and lathes in the tool's model space (see
## [T01ModelBuilder]). Only the first-person view model has them; the mirrors see the body's
## own arm.
##
## The hand is laid out around the grip's axis: [constant GRIP_TOP] is the centre of the
## grip's top, [constant GRIP_AXIS] runs down the grip and [constant GRIP_FRONT] points out of
## its front face. Fingers wrap from the right flank, round the front, to the left flank; the
## index finger lies on the trigger and the thumb along the left of the receiver.

const GRIP_TOP: Vector3 = Vector3(0.0, -0.022, 0.023)
const GRIP_AXIS: Vector3 = Vector3(0.0, -0.937, 0.349)
const GRIP_FRONT: Vector3 = Vector3(0.0, -0.349, -0.937)
## Half width (x) and half depth (along [constant GRIP_FRONT]) of the grip's cross-section.
const GRIP_HALF: Vector2 = Vector2(0.0158, 0.0245)
## Direction the forearm leaves the wrist: back, down and to the right.
const FOREARM: Vector3 = Vector3(0.32, -0.62, 0.72)

## (distance down the grip, finger radius, end angle) of the middle, ring and little finger.
const FINGERS: Array[Vector3] = [
	Vector3(0.034, 0.0089, 3.45),
	Vector3(0.0555, 0.0086, 3.4),
	Vector3(0.0765, 0.0077, 3.2),
]


## Adds the hand, cuff and sleeve to [param batch] with the view-model materials.
static func add_right_hand(batch: MeshKit.Batch) -> void:
	var leather: StandardMaterial3D = T01Materials.get_material(T01Materials.Kind.LEATHER, true)
	for finger: Vector3 in FINGERS:
		batch.add(_wrapped_finger(finger.x, finger.y, finger.z), Transform3D.IDENTITY, leather)
	batch.add(_index_finger(), Transform3D.IDENTITY, leather)
	batch.add(_thumb(), Transform3D.IDENTITY, leather)
	for blob: Array in _palm_shapes():
		var centre: Vector3 = blob[0]
		var radii: Vector3 = blob[1]
		batch.add(
			T01ModelBuilder.unit(&"sphere"),
			T01ModelBuilder.sized(centre, radii * 2.0, _grip_basis()),
			leather
		)
	_add_cuff_and_sleeve(batch)


## Point on the grip's surface at [param angle] (0 = right flank, PI/2 = front, PI = left
## flank) and [param depth] metres down the grip, pushed out by [param lift].
static func grip_point(angle: float, depth: float, lift: float) -> Vector3:
	return (
		GRIP_TOP
		+ GRIP_AXIS * depth
		+ Vector3.RIGHT * cos(angle) * (GRIP_HALF.x + lift)
		+ GRIP_FRONT * sin(angle) * (GRIP_HALF.y + lift)
	)


static func _grip_basis() -> Basis:
	return Basis(Vector3.RIGHT, GRIP_AXIS, GRIP_FRONT).orthonormalized()


## A finger closed round the grip, with its three phalanges as slightly bent segments and
## the knuckles standing proud.
static func _wrapped_finger(depth: float, radius: float, end_angle: float) -> ArrayMesh:
	var path: PackedVector3Array = []
	var radii: PackedFloat32Array = []
	var start_angle: float = -0.3
	var joints: PackedFloat32Array = [start_angle, 0.75, 1.95, end_angle]
	for segment: int in 3:
		var a0: float = joints[segment]
		var a1: float = joints[segment + 1]
		for step: int in 3:
			var angle: float = lerpf(a0, a1, step / 3.0)
			var knuckle: float = 0.0022 if step == 0 and segment > 0 else 0.0
			var taper: float = lerpf(1.06, 0.86, (angle - start_angle) / (end_angle - start_angle))
			# Each phalanx is straight, so its middle sits inside the circle through its ends.
			var sag: float = -0.0016 if step != 0 else 0.0
			path.append(
				grip_point(angle, depth + 0.002 * sin(angle), radius + 0.0006 + knuckle + sag)
			)
			radii.append(radius * taper)
	path.append(grip_point(end_angle, depth, radius + 0.0005))
	radii.append(radius * 0.82)
	return MeshKit.sweep(path, radii, 12)


static func _index_finger() -> ArrayMesh:
	return (
		MeshKit
		. sweep(
			[
				Vector3(0.021, -0.027, 0.016),
				Vector3(0.0205, -0.033, 0.0),
				Vector3(0.0165, -0.039, -0.0135),
				Vector3(0.0085, -0.0435, -0.0205),
				Vector3(-0.0015, -0.0445, -0.0225),
				Vector3(-0.0085, -0.042, -0.0185),
			],
			[0.0094, 0.0092, 0.0089, 0.0085, 0.0081, 0.0076],
			12
		)
	)


static func _thumb() -> ArrayMesh:
	# Lies along the lower left flank of the receiver, pointing forward.
	return (
		MeshKit
		. sweep(
			[
				Vector3(-0.02, -0.04, 0.05),
				Vector3(-0.035, -0.031, 0.037),
				Vector3(-0.0435, -0.023, 0.019),
				Vector3(-0.0455, -0.0185, 0.003),
			],
			[0.0114, 0.0104, 0.0095, 0.0086],
			12
		)
	)


## Ellipsoids that fill out the hand: [centre, radii] in the grip's basis.
static func _palm_shapes() -> Array[Array]:
	var right: Vector3 = Vector3.RIGHT
	var back: Vector3 = -GRIP_FRONT
	return [
		# Back of the hand over the finger roots on the right flank.
		[GRIP_TOP + GRIP_AXIS * 0.05 + right * 0.0225 + back * 0.002, Vector3(0.0125, 0.05, 0.03)],
		# Web between thumb and index finger, over the top of the grip.
		[GRIP_TOP + GRIP_AXIS * 0.004 + right * 0.008 + back * 0.022, Vector3(0.021, 0.017, 0.022)],
		# Heel of the palm against the back strap.
		[GRIP_TOP + GRIP_AXIS * 0.058 + right * 0.004 + back * 0.03, Vector3(0.019, 0.042, 0.013)],
		# Ball of the thumb on the left flank.
		[
			GRIP_TOP + GRIP_AXIS * 0.03 - right * 0.0165 + back * 0.022,
			Vector3(0.0125, 0.032, 0.019)
		],
		# Wrist.
		[_wrist(), Vector3(0.027, 0.03, 0.022)],
	]


static func _wrist() -> Vector3:
	return GRIP_TOP + GRIP_AXIS * 0.062 - GRIP_FRONT * 0.044 + Vector3.RIGHT * 0.008


static func _add_cuff_and_sleeve(batch: MeshKit.Batch) -> void:
	var forearm: Vector3 = FOREARM.normalized()
	var wrist: Vector3 = _wrist()
	var gauntlet: ArrayMesh = (
		MeshKit
		. lathe(
			[
				Vector2(0.0255, -0.012),
				Vector2(0.0285, 0.01),
				Vector2(0.0305, 0.038),
				Vector2(0.0335, 0.055),
				Vector2(0.0335, 0.055),
				Vector2(0.0345, 0.058),
				Vector2(0.0315, 0.06),
			],
			24
		)
	)
	var leather: StandardMaterial3D = T01Materials.get_material(T01Materials.Kind.LEATHER, true)
	batch.add(gauntlet, MeshKit.along(wrist, wrist + forearm), leather)
	var cuff: ArrayMesh = (
		MeshKit
		. lathe(
			[
				Vector2(0.0328, 0.052),
				Vector2(0.0372, 0.054),
				Vector2(0.0382, 0.058),
				Vector2(0.0382, 0.066),
				Vector2(0.0365, 0.069),
			],
			28
		)
	)
	var shirt: StandardMaterial3D = T01Materials.get_material(T01Materials.Kind.SHIRT, true)
	batch.add(cuff, MeshKit.along(wrist, wrist + forearm), shirt)
	var sleeve_profile: PackedVector2Array = [
		Vector2(0.0372, 0.066),
		Vector2(0.0432, 0.068),
		Vector2(0.0442, 0.074),
		Vector2(0.0442, 0.074),
	]
	# Loose wool: a few soft folds along the forearm.
	for fold: int in 6:
		var at: float = 0.09 + fold * 0.05
		var swell: float = 0.0455 + fold * 0.0016
		sleeve_profile.append(Vector2(swell + 0.0018, at))
		sleeve_profile.append(Vector2(swell, at + 0.025))
	sleeve_profile.append(Vector2(0.056, 0.42))
	var sleeve: ArrayMesh = MeshKit.lathe(sleeve_profile, 32)
	var wool: StandardMaterial3D = T01Materials.get_material(T01Materials.Kind.WOOL, true)
	batch.add(sleeve, MeshKit.along(wrist, wrist + forearm), wool)
