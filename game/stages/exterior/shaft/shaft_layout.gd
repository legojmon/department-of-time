class_name ShaftLayout
extends RefCounted
## Places the shaft kit: rings, ledges, piers, risers, lifts, level marks, spans and lamps.

## Faces of the shaft: a point on the wall plane, the yaw that turns a wall piece (which faces
## +Z) into the void, and the half length of the wall.
const WALLS: Array[Dictionary] = [
	{&"at": Vector3(0.0, 0.0, -23.0), &"yaw": 0.0, &"half": 30.0},
	{&"at": Vector3(0.0, 0.0, 23.0), &"yaw": PI, &"half": 30.0},
	{&"at": Vector3(-30.0, 0.0, 0.0), &"yaw": PI * 0.5, &"half": 23.0},
	{&"at": Vector3(30.0, 0.0, 0.0), &"yaw": -PI * 0.5, &"half": 23.0},
]
## Spans on other levels, seen from the bridge: piece, height, x.
const SPANS: Array[Array] = [
	[&"service_bridge", 72.0, -17.0],
	[&"duct_span", 47.0, 19.0],
	[&"service_bridge", 36.0, 12.0],
	[&"duct_span", -30.0, -21.0],
	[&"service_bridge", -36.0, 17.0],
	[&"service_bridge", -72.0, -11.0],
	[&"duct_span", -98.0, 9.0],
	[&"service_bridge", -108.0, 21.0],
	[&"service_bridge", -144.0, -19.0],
]
## Freight lifts: wall index, offset along the wall.
const LIFTS: Array[Vector2] = [Vector2(2.0, -6.0), Vector2(3.0, -6.0)]

## Static pieces.
var batcher: ExteriorBatcher = ExteriorBatcher.new()
## Signal lamps, drawn with the blinking material.
var lamps: ExteriorBatcher = ExteriorBatcher.new()
## Where each lift's car and counterweight stand at rest (they are moved by the scene).
var lift_bases: Array[Transform3D] = []


## Fills the batchers. Deterministic.
func generate() -> void:
	batcher.chunk_size = 512.0
	lamps.chunk_size = 512.0
	for wall_index: int in WALLS.size():
		_wall(wall_index)
	for corner: int in 4:
		var sx: float = -1.0 if corner % 2 == 0 else 1.0
		var sz: float = -1.0 if corner < 2 else 1.0
		var yaw: float = atan2(-sx, -sz)
		for level: int in range(1, ShaftPlan.LEVELS + 1):
			var at: Vector3 = Vector3(
				sx * (ShaftPlan.HALF_X + 0.6),
				ShaftPlan.level_top(level) - ShaftPlan.LEVEL_HEIGHT,
				sz * (ShaftPlan.HALF_Z + 0.6)
			)
			batcher.add(&"corner_pier", Transform3D(Basis(Vector3.UP, yaw), at))
	for span: Array in SPANS:
		var piece: StringName = span[0]
		var height: float = span[1]
		var x: float = span[2]
		batcher.add(piece, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, height, 0.0)))
	batcher.add(&"roof_cap", Transform3D(Basis.IDENTITY, Vector3(0.0, ShaftPlan.TOP, 0.0)))
	# The walkable bridge and its two landings.
	batcher.add_single(&"bridge", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), 0.0, 0.0)
	batcher.add(&"landing", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -ShaftPlan.HALF_Z)))
	batcher.add(&"landing", Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, ShaftPlan.HALF_Z)))


## Transform of a wall piece: [param along] metres along wall [param wall_index] at a height.
func on_wall(wall_index: int, along: float, height: float, stretch: float = 1.0) -> Transform3D:
	var wall: Dictionary = WALLS[wall_index]
	var yaw: float = wall[&"yaw"]
	var origin: Vector3 = wall[&"at"]
	var basis: Basis = Basis(Vector3.UP, yaw)
	var at: Vector3 = origin + basis.x * along + Vector3(0.0, height, 0.0)
	return Transform3D(basis.scaled_local(Vector3(stretch, 1.0, 1.0)), at)


func _wall(wall_index: int) -> void:
	var wall: Dictionary = WALLS[wall_index]
	var half: float = wall[&"half"]
	var long_side: bool = half > 25.0
	var bays: int = roundi(half * 2.0 / ShaftPlan.BAY)
	var stretch: float = half * 2.0 / (bays * ShaftPlan.BAY)
	for bay: int in bays:
		var along: float = -half + (bay + 0.5) * ShaftPlan.BAY * stretch
		for ring: int in range(1, ShaftPlan.LEVELS + 1):
			var height: float = ShaftPlan.level_top(ring) - ShaftPlan.LEVEL_HEIGHT
			# The landings take the place of the ring where the bridge arrives.
			var at_landing: bool = long_side and is_zero_approx(height) and absf(along) < 5.0
			if not at_landing:
				batcher.add(&"ring_beam", on_wall(wall_index, along, height, stretch))
				if not long_side:
					batcher.add(&"cable_tray", on_wall(wall_index, along, height - 2.4, stretch))
		var storeys: int = ShaftPlan.LEVELS * 8
		for storey: int in storeys:
			if storey % 8 == 0:
				continue
			var height: float = ShaftPlan.TOP - storey * ShaftPlan.FLOOR_HEIGHT
			batcher.add(&"floor_ledge", on_wall(wall_index, along, height, stretch))
	var pier_offsets: Array[float] = [-11.5, 11.5]
	var riser_offsets: Array[float] = [16.5]
	if long_side:
		pier_offsets = [-20.0, -10.0, 10.0, 20.0]
		riser_offsets = [-25.0, -14.5, 15.5, 25.5]
	for level: int in range(1, ShaftPlan.LEVELS + 1):
		var base: float = ShaftPlan.level_top(level) - ShaftPlan.LEVEL_HEIGHT
		for offset: float in pier_offsets:
			batcher.add(&"pier", on_wall(wall_index, offset, base))
			lamps.add(
				&"signal_lamp",
				on_wall(wall_index, offset, base + 1.4).translated_local(Vector3(0.0, 0.0, 1.0))
			)
		for index: int in riser_offsets.size():
			var piece: StringName = (
				&"pipe_bundle_a" if (index + level) % 2 == 0 else &"pipe_bundle_b"
			)
			batcher.add(piece, on_wall(wall_index, riser_offsets[index], base))
		batcher.add(
			StringName("numeral_b%d" % level),
			on_wall(wall_index, 0.0, base + ShaftPlan.LEVEL_HEIGHT - 8.4)
		)
	for lift: Vector2 in LIFTS:
		if roundi(lift.x) != wall_index:
			continue
		for level: int in range(1, ShaftPlan.LEVELS + 1):
			var base: float = ShaftPlan.level_top(level) - ShaftPlan.LEVEL_HEIGHT
			batcher.add(&"lift_mast", on_wall(wall_index, lift.y, base))
		lift_bases.append(on_wall(wall_index, lift.y, 0.0))
	# Reservoir mains near the bottom of the long walls.
	if long_side:
		for offset: float in [-21.0, 22.0]:
			batcher.add(&"intake", on_wall(wall_index, offset, ShaftPlan.BOTTOM + 14.0))
