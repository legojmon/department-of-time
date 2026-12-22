class_name BodyPlaceholder
## A stand-in for the player's body until a rigged CC0 character replaces it (through
## [member PlayerController.body_scene]): a civil servant in a dark wool suit and white shirt,
## gloves on, assembled from capsules, boxes and lathes. Monochrome, like the protagonist in
## the mirror (DECISIONS P21).
##
## Layout, which a replacement scene should follow: origin at the feet, facing -Z, 1.78 m
## tall with the eyes at 1.62 m; a node named [constant AIM_PIVOT] at the right shoulder that
## turns with the view's pitch, and a [Marker3D] named [constant TOOL_SOCKET] under it where
## the hand holds the T-01's grip.

## Node that pitches the right arm with the view.
const AIM_PIVOT: String = "AimPivot"
## Where the world copy of the T-01 is attached, in the right hand.
const TOOL_SOCKET: String = "ToolSocket"
## Right shoulder joint, relative to the feet.
const SHOULDER: Vector3 = Vector3(0.205, 1.44, 0.0)
## Model-space point of the T-01 that sits in the palm (see [T01HandsBuilder]).
const GRIP_IN_TOOL: Vector3 = Vector3(0.0, -0.07, 0.042)

static var _meshes: Dictionary[StringName, ArrayMesh] = {}


## A new placeholder body (without the tool).
static func build() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "PlaceholderBody"
	var torso: MeshInstance3D = MeshInstance3D.new()
	torso.name = "Figure"
	torso.mesh = _cached(&"figure")
	root.add_child(torso)
	var pivot: Node3D = Node3D.new()
	pivot.name = AIM_PIVOT
	pivot.position = SHOULDER
	root.add_child(pivot)
	var arm: MeshInstance3D = MeshInstance3D.new()
	arm.name = "RightArm"
	arm.mesh = _cached(&"right_arm")
	pivot.add_child(arm)
	var socket: Marker3D = Marker3D.new()
	socket.name = TOOL_SOCKET
	socket.position = _right_hand() - SHOULDER - GRIP_IN_TOOL
	pivot.add_child(socket)
	return root


static func _cached(key: StringName) -> ArrayMesh:
	var cached: ArrayMesh = _meshes.get(key, null)
	if cached == null:
		cached = _figure() if key == &"figure" else _right_arm()
		_meshes[key] = cached
	return cached


static func _material(kind: T01Materials.Kind) -> StandardMaterial3D:
	return T01Materials.get_material(kind, false)


static func _figure() -> ArrayMesh:
	var batch: MeshKit.Batch = MeshKit.Batch.new()
	var sphere: Mesh = T01ModelBuilder.unit(&"sphere")
	var box: Mesh = T01ModelBuilder.unit(&"box")
	for side: float in [-1.0, 1.0]:
		var x: float = 0.098 * side
		_limb(
			batch,
			Vector3(x, 0.93, 0.0),
			Vector3(x, 0.5, 0.012),
			0.078,
			0.064,
			T01Materials.Kind.CLOTH_DARK
		)
		_limb(
			batch,
			Vector3(x, 0.5, 0.012),
			Vector3(x, 0.085, 0.0),
			0.062,
			0.052,
			T01Materials.Kind.CLOTH_DARK
		)
		batch.add(
			box,
			T01ModelBuilder.sized(Vector3(x, 0.04, -0.045), Vector3(0.098, 0.08, 0.27)),
			_material(T01Materials.Kind.SHOE)
		)
		batch.add(
			sphere,
			T01ModelBuilder.sized(Vector3(x, 0.06, -0.16), Vector3(0.098, 0.07, 0.08)),
			_material(T01Materials.Kind.SHOE)
		)
	# Jacket: a tapered body from the hips to the shoulders, slightly flattened front to back.
	var jacket: ArrayMesh = (
		MeshKit
		. lathe(
			[
				Vector2(0.0, 0.86),
				Vector2(0.168, 0.87),
				Vector2(0.178, 0.98),
				Vector2(0.166, 1.12),
				Vector2(0.174, 1.3),
				Vector2(0.188, 1.4),
				Vector2(0.17, 1.47),
				Vector2(0.09, 1.51),
				Vector2(0.0, 1.515),
			],
			28
		)
	)
	batch.add(
		jacket,
		Transform3D(Basis.from_scale(Vector3(1.08, 1.0, 0.66)), Vector3.ZERO),
		_material(T01Materials.Kind.WOOL)
	)
	# Shirt front, tie and collar at the open neck of the jacket.
	batch.add(
		box,
		T01ModelBuilder.sized(
			Vector3(0.0, 1.4, -0.103), Vector3(0.09, 0.18, 0.02), Basis(Vector3.RIGHT, 0.12)
		),
		_material(T01Materials.Kind.SHIRT)
	)
	batch.add(
		box,
		T01ModelBuilder.sized(
			Vector3(0.0, 1.37, -0.113), Vector3(0.036, 0.2, 0.012), Basis(Vector3.RIGHT, 0.12)
		),
		_material(T01Materials.Kind.CLOTH_DARK)
	)
	var collar: ArrayMesh = MeshKit.lathe(
		[Vector2(0.056, 1.49), Vector2(0.068, 1.5), Vector2(0.066, 1.545), Vector2(0.058, 1.55)], 20
	)
	batch.add(collar, Transform3D.IDENTITY, _material(T01Materials.Kind.SHIRT))
	var neck: ArrayMesh = MeshKit.lathe(
		[Vector2(0.0, 1.5), Vector2(0.054, 1.5), Vector2(0.052, 1.6), Vector2(0.0, 1.6)], 16
	)
	batch.add(neck, Transform3D.IDENTITY, _material(T01Materials.Kind.SKIN))
	batch.add(
		sphere,
		T01ModelBuilder.sized(Vector3(0.0, 1.665, -0.01), Vector3(0.17, 0.215, 0.2)),
		_material(T01Materials.Kind.SKIN)
	)
	batch.add(
		sphere,
		T01ModelBuilder.sized(Vector3(0.0, 1.705, 0.012), Vector3(0.18, 0.16, 0.2)),
		_material(T01Materials.Kind.CLOTH_DARK)
	)
	batch.add(
		sphere,
		T01ModelBuilder.sized(Vector3(0.0, 1.635, -0.104), Vector3(0.03, 0.05, 0.03)),
		_material(T01Materials.Kind.SKIN)
	)
	# Left arm, hanging.
	var shoulder: Vector3 = Vector3(-SHOULDER.x, SHOULDER.y, 0.0)
	var elbow: Vector3 = Vector3(-0.228, 1.165, 0.02)
	var wrist: Vector3 = Vector3(-0.216, 0.925, -0.025)
	_limb(batch, shoulder, elbow, 0.062, 0.054, T01Materials.Kind.WOOL)
	_limb(batch, elbow, wrist, 0.052, 0.046, T01Materials.Kind.WOOL)
	batch.add(
		sphere,
		T01ModelBuilder.sized(wrist + Vector3(0.0, -0.075, -0.004), Vector3(0.06, 0.12, 0.085)),
		_material(T01Materials.Kind.LEATHER)
	)
	return batch.commit()


static func _right_arm() -> ArrayMesh:
	var batch: MeshKit.Batch = MeshKit.Batch.new()
	var elbow: Vector3 = Vector3(0.245, 1.19, -0.09) - SHOULDER
	var wrist: Vector3 = _right_hand() + Vector3(0.0, -0.025, 0.07) - SHOULDER
	_limb(batch, Vector3.ZERO, elbow, 0.062, 0.054, T01Materials.Kind.WOOL)
	_limb(batch, elbow, wrist, 0.052, 0.046, T01Materials.Kind.WOOL)
	var hand: Vector3 = _right_hand() - SHOULDER
	batch.add(
		T01ModelBuilder.unit(&"sphere"),
		T01ModelBuilder.sized(hand, Vector3(0.065, 0.1, 0.09)),
		_material(T01Materials.Kind.LEATHER)
	)
	return batch.commit()


## Where the right hand closes on the grip, relative to the feet.
static func _right_hand() -> Vector3:
	return Vector3(0.2, 1.3, -0.36)


## A limb segment: a tapered tube with rounded ends from [param from] to [param to].
static func _limb(
	batch: MeshKit.Batch,
	from: Vector3,
	to: Vector3,
	radius_from: float,
	radius_to: float,
	kind: T01Materials.Kind
) -> void:
	var tube: ArrayMesh = MeshKit.sweep(
		[from, from.lerp(to, 0.5), to],
		[radius_from, (radius_from + radius_to) * 0.5, radius_to],
		14
	)
	batch.add(tube, Transform3D.IDENTITY, _material(kind))
