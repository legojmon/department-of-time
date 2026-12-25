class_name SurfaceLayout
extends RefCounted
## Places the static pieces of the frozen street: buildings, street furniture, limits.
##
## Pure data: it only fills an [ExteriorBatcher] and a few lists, so it runs headless and the
## tests can count what it places. Deterministic for a given seed.

## Kit pieces of the ordinary buildings as (name, width).
const BUILDINGS: Dictionary[StringName, float] = {
	&"bld_a": 14.0,
	&"bld_b": 18.0,
	&"bld_c": 10.0,
	&"bld_d": 22.0,
	&"bld_e": 12.0,
	&"bld_f": 16.0,
	&"bld_g": 8.0,
	&"bld_h": 20.0,
	&"bld_i": 12.0,
	&"bld_j": 16.0,
	&"bld_k": 9.0,
	&"bld_l": 14.0,
	&"bld_m": 10.0,
	&"bld_n": 18.0,
}
## Heights of the same pieces (for collision boxes and the rain shelter map).
const BUILDING_HEIGHTS: Dictionary[StringName, float] = {
	&"bld_a": 14.6,
	&"bld_b": 17.8,
	&"bld_c": 11.3,
	&"bld_d": 24.3,
	&"bld_e": 21.1,
	&"bld_f": 14.6,
	&"bld_g": 17.8,
	&"bld_h": 30.8,
	&"bld_i": 14.6,
	&"bld_j": 21.1,
	&"bld_k": 11.3,
	&"bld_l": 17.8,
	&"bld_m": 14.6,
	&"bld_n": 11.3,
}
const BUILDING_DEPTH: float = 12.0
## Metres at which a house changes to its plain copy ([code]<piece>_lod1[/code]).
const BUILDING_LOD_DISTANCE: float = 46.0
const NORTH_ROW: Array[StringName] = [&"bld_h", &"bld_e", &"bld_a", &"bld_m", &"bld_f"]
const NORTH_EAST_ROW: Array[StringName] = [
	&"bld_d", &"bld_b", &"bld_l", &"bld_h", &"bld_k", &"bld_j", &"bld_a", &"bld_e", &"bld_n"
]
const SOUTH_ROW: Array[StringName] = [
	&"bld_c", &"bld_j", &"bld_l", &"bld_g", &"bld_k", &"bld_f", &"bld_b", &"bld_i", &"bld_a"
]
const SOUTH_EAST_ROW: Array[StringName] = [
	&"bld_h", &"bld_d", &"bld_m", &"bld_c", &"bld_e", &"bld_a", &"bld_g", &"bld_f", &"bld_i"
]
const WEST_ROW_NORTH: Array[StringName] = [&"bld_d", &"bld_e", &"bld_j", &"bld_b"]
const WEST_ROW_SOUTH: Array[StringName] = [&"bld_h", &"bld_l", &"bld_a", &"bld_d"]

## Instanced and single pieces to draw.
var batcher: ExteriorBatcher = ExteriorBatcher.new()
## Solids for collision.
var solids: Array[ExteriorRecords.Solid] = []
## Roofs for the rain shelter map (see [RainShelterMap]).
var roofs: Array[ExteriorRecords.Roof] = []
## Buildings, for occluders.
var buildings: Array[ExteriorRecords.Placement] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Fills the lists. Call once.
func generate(seed_value: int = 1647) -> void:
	_rng.seed = seed_value
	_place_buildings()
	_place_lighting_and_wires()
	_place_street_furniture()
	_place_limits()


func _place_buildings() -> void:
	var line: float = SurfacePlan.BUILDING_LINE
	var kerb: float = SurfacePlan.KERB_HEIGHT
	_row(NORTH_ROW, SurfacePlan.TRAM_STREET.y + 4.0 + 2.5, -line, 0.0, true)
	_row(NORTH_EAST_ROW, SurfacePlan.CROSS_STREET.y + 4.0, -line, 0.0, true)
	_row([&"bld_g"], SurfacePlan.BUREAU_WIDTH * 0.5 + 1.0, -line, 0.0, true)
	_row(SOUTH_ROW, SurfacePlan.TRAM_STREET.y + 4.0, line, PI, true)
	_row(SOUTH_EAST_ROW, SurfacePlan.CROSS_STREET.y + 4.0, line, PI, true)
	# The far side of the tram street closes the view to the west; these face east.
	var west_x: float = SurfacePlan.TRAM_STREET.x - 4.0
	var z: float = -15.0
	for piece: StringName in WEST_ROW_NORTH:
		var width: float = BUILDINGS[piece]
		_building(piece, Vector3(west_x, kerb, z - width * 0.5), PI * 0.5, false)
		z -= width
	z = 15.0
	for piece: StringName in WEST_ROW_SOUTH:
		var width: float = BUILDINGS[piece]
		_building(piece, Vector3(west_x, kerb, z + width * 0.5), PI * 0.5, false)
		z += width
	_building(&"bld_station", SurfacePlan.STATION_ORIGIN + Vector3(0.0, kerb, 0.0), PI * 0.5, false)
	# Side-street fronts north and south of the avenue (facing the side street).
	var side: Vector2 = SurfacePlan.CROSS_STREET
	var z_far: float = line + BUILDING_DEPTH
	_side_row([&"bld_k", &"bld_e", &"bld_c", &"bld_j"], side.x - 4.0, -z_far, -1.0, -PI * 0.5)
	_side_row([&"bld_m", &"bld_g", &"bld_n", &"bld_a"], side.y + 4.0, -z_far, -1.0, PI * 0.5)
	_side_row([&"bld_i", &"bld_l", &"bld_k", &"bld_f"], side.x - 4.0, z_far, 1.0, -PI * 0.5)
	_side_row([&"bld_g", &"bld_c", &"bld_d", &"bld_m"], side.y + 4.0, z_far, 1.0, PI * 0.5)
	var bureau: Transform3D = Transform3D(Basis.IDENTITY, SurfacePlan.BUREAU_ORIGIN)
	batcher.add_single(&"bureau_portal", bureau)


## A row of buildings along the avenue starting at [param start_x] and running east.
func _row(pieces: Array[StringName], start_x: float, z: float, yaw: float, shadows: bool) -> void:
	var x: float = start_x
	for piece: StringName in pieces:
		var width: float = BUILDINGS[piece]
		_building(piece, Vector3(x + width * 0.5, SurfacePlan.KERB_HEIGHT, z), yaw, shadows)
		x += width


## A row along the side street, starting at [param start_z] and running away from the avenue.
func _side_row(
	pieces: Array[StringName], x: float, start_z: float, direction: float, yaw: float
) -> void:
	var z: float = start_z
	for piece: StringName in pieces:
		var width: float = BUILDINGS[piece]
		_building(
			piece, Vector3(x, SurfacePlan.KERB_HEIGHT, z + direction * width * 0.5), yaw, true
		)
		z += direction * width


func _building(piece: StringName, origin: Vector3, yaw: float, shadows: bool) -> void:
	var xform: Transform3D = Transform3D(Basis(Vector3.UP, yaw), origin)
	# Near by, the house with everything on it; across the street and in the wet road, the
	# plain one. The visibility range is measured from the middle of the house.
	var near: ExteriorRecords.Placement = batcher.add_single(
		piece, xform, 0.0, BUILDING_LOD_DISTANCE, false
	)
	near.casts_shadow = shadows
	var placed: ExteriorRecords.Placement = batcher.add_single(
		StringName(piece + "_lod1"), xform, BUILDING_LOD_DISTANCE, 0.0, true
	)
	placed.casts_shadow = shadows
	buildings.append(placed)
	var width: float = BUILDINGS.get(piece, 30.0)
	var height: float = BUILDING_HEIGHTS.get(piece, 40.0)
	var depth: float = BUILDING_DEPTH if piece != &"bld_station" else 18.0
	var centre: Vector3 = xform * Vector3(0.0, height * 0.5, -depth * 0.5)
	solids.append(ExteriorRecords.Solid.box(centre, Vector3(width, height, depth), yaw))
	roofs.append(
		ExteriorRecords.Roof.box(
			Vector2(centre.x, centre.z),
			Vector2(width * 0.5, depth * 0.5 + 1.2),
			yaw,
			SurfacePlan.SHELTER_HEIGHT
		)
	)


func _place_lighting_and_wires() -> void:
	var kerb: float = SurfacePlan.KERB_HEIGHT
	var edge: float = SurfacePlan.AVENUE_HALF_WIDTH + 0.9
	for index: int in range(-10, 11):
		var x: float = 9.0 + index * 28.0
		if _in_side_street(x, 2.0):
			continue
		batcher.add(&"lamppost", Transform3D(Basis.IDENTITY, Vector3(x, kerb, -edge)))
		batcher.add(&"lamppost", Transform3D(Basis(Vector3.UP, PI), Vector3(x + 14.0, kerb, edge)))
	# Poles and their conductors along the back of the south pavement, and one line up the
	# side street.
	var back: float = SurfacePlan.BUILDING_LINE - 0.7
	for index: int in range(-8, 9):
		var x: float = -2.0 + index * 32.0
		var here: Transform3D = Transform3D(Basis.IDENTITY, Vector3(x, kerb, back))
		batcher.add(&"utility_pole", here)
		batcher.add(&"wire_span", here)
	var side_x: float = SurfacePlan.CROSS_STREET.y + 0.8
	for index: int in range(-6, 6):
		var z: float = -16.0 + index * 32.0
		var turn: Basis = Basis(Vector3.UP, -PI * 0.5)
		var there: Transform3D = Transform3D(turn, Vector3(side_x, kerb, z))
		batcher.add(&"utility_pole", there)
		batcher.add(&"wire_span", there)
	# Signals: one mast beyond each stop line and at the junction.
	var main: Vector4 = SurfacePlan.CROSSING_MAIN
	var half: float = SurfacePlan.AVENUE_HALF_WIDTH + 0.6
	batcher.add(
		&"traffic_light", Transform3D(Basis.IDENTITY, Vector3(main.x + main.z + 1.2, kerb, -half))
	)
	batcher.add(
		&"traffic_light",
		Transform3D(Basis(Vector3.UP, PI), Vector3(main.x - main.z - 1.2, kerb, half))
	)
	var side: Vector2 = SurfacePlan.CROSS_STREET
	batcher.add(&"traffic_light", Transform3D(Basis.IDENTITY, Vector3(side.y + 0.8, kerb, -half)))
	batcher.add(
		&"traffic_light", Transform3D(Basis(Vector3.UP, PI), Vector3(side.x - 0.8, kerb, half))
	)
	batcher.add(
		&"traffic_light",
		Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(side.x - 0.6, kerb, -half - 0.4))
	)
	batcher.add(
		&"traffic_light",
		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(side.y + 0.6, kerb, half + 0.4))
	)


func _place_street_furniture() -> void:
	var kerb: float = SurfacePlan.KERB_HEIGHT
	var half: float = SurfacePlan.AVENUE_HALF_WIDTH
	# Pedestrian fences along the kerbs, open at crossings, the bus stop and the Bureau steps.
	var x: float = SurfacePlan.TRAM_STREET.y + 1.0
	while x < 200.0:
		for side_sign: float in [-1.0, 1.0]:
			if not _fence_gap(x, side_sign):
				var at: Vector3 = Vector3(x, kerb, side_sign * (half + 0.35))
				batcher.add(&"guard_rail", Transform3D(Basis.IDENTITY, at))
		x += 2.06
	# Trees on both pavements between the lampposts.
	for index: int in range(-9, 12):
		var tree_x: float = 2.0 + index * 14.0 + _rng.randf_range(-1.0, 1.0)
		for side_sign: float in [-1.0, 1.0]:
			if _in_side_street(tree_x, 4.0) or (side_sign < 0.0 and absf(tree_x) < 22.0):
				continue
			if _rng.randf() < 0.3:
				continue
			var turn: Basis = Basis(Vector3.UP, _rng.randf() * TAU).scaled(
				Vector3.ONE * _rng.randf_range(0.85, 1.15)
			)
			var at: Vector3 = Vector3(tree_x, kerb, side_sign * (half + 1.6))
			batcher.add(&"street_tree", Transform3D(turn, at))
			var litter: StringName = &"leaf_litter_a" if index % 2 == 0 else &"leaf_litter_b"
			batcher.add(litter, Transform3D(Basis(Vector3.UP, turn.get_euler().y), at))
	# The bus stop west of the Bureau, with its shelter roof.
	var stop: Vector3 = Vector3(-27.0, kerb, -half - 1.7)
	batcher.add(&"bus_stop", Transform3D(Basis.IDENTITY, stop))
	roofs.append(
		ExteriorRecords.Roof.box(Vector2(stop.x, stop.z - 0.2), Vector2(1.9, 0.75), 0.0, 2.55)
	)
	var booth: Vector3 = Vector3(21.0, kerb, -half - 4.6)
	batcher.add(&"phone_booth", Transform3D(Basis.IDENTITY, booth))
	roofs.append(ExteriorRecords.Roof.box(Vector2(booth.x, booth.z), Vector2(0.55, 0.55), 0.0, 2.4))
	batcher.add(
		&"phone_booth", Transform3D(Basis(Vector3.UP, PI), Vector3(-41.0, kerb, half + 4.4))
	)
	roofs.append(
		ExteriorRecords.Roof.box(Vector2(-41.0, half + 4.4), Vector2(0.55, 0.55), 0.0, 2.4)
	)
	var kiosk: Vector3 = Vector3(15.5, kerb, half + 3.6)
	batcher.add(&"kiosk", Transform3D(Basis(Vector3.UP, PI), kiosk))
	roofs.append(
		ExteriorRecords.Roof.box(Vector2(kiosk.x, kiosk.z + 0.3), Vector2(1.35, 1.2), 0.0, 2.4)
	)
	for spot: Vector3 in [
		Vector3(-12.0, kerb, half + 1.2),
		Vector3(24.0, kerb, -half - 1.1),
		Vector3(60.0, kerb, half + 1.2)
	]:
		batcher.add(&"post_box", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), spot))
	for index: int in 9:
		var bin_x: float = -84.0 + index * 21.0 + _rng.randf_range(-2.0, 2.0)
		if _in_side_street(bin_x, 1.0):
			continue
		var side_sign: float = -1.0 if index % 2 == 0 else 1.0
		batcher.add(
			&"trash_bin",
			Transform3D(Basis.IDENTITY, Vector3(bin_x, kerb, side_sign * (half + 1.3)))
		)
	for spot: Vector3 in [
		Vector3(-58.0, kerb, half + 5.2),
		Vector3(-57.2, kerb, half + 5.3),
		Vector3(64.0, kerb, -half - 5.3),
		Vector3(7.0, kerb, half + 5.3)
	]:
		var lean: Basis = (
			Basis(Vector3.UP, PI * 0.5 + _rng.randf_range(-0.2, 0.2)) * Basis(Vector3.BACK, 0.12)
		)
		batcher.add(&"bicycle", Transform3D(lean, spot))
	for spot: Vector2 in [
		Vector2(-18.0, 3.2),
		Vector2(14.0, -5.0),
		Vector2(37.0, 5.0),
		Vector2(62.0, -1.6),
		Vector2(-50.0, -6.4)
	]:
		batcher.add(&"manhole", Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)))
	# Distant cranes: the building boom, stopped.
	batcher.add_single(
		&"crane", Transform3D(Basis(Vector3.UP, 0.6), Vector3(150.0, 0.0, -120.0)), 0.0, 0.0, false
	)
	batcher.add_single(
		&"crane", Transform3D(Basis(Vector3.UP, 2.4), Vector3(-190.0, 0.0, 150.0)), 0.0, 0.0, false
	)
	batcher.add_single(
		&"crane", Transform3D(Basis(Vector3.UP, -1.0), Vector3(260.0, 0.0, 90.0)), 0.0, 0.0, false
	)


func _place_limits() -> void:
	var half: float = SurfacePlan.AVENUE_HALF_WIDTH
	var line: float = SurfacePlan.BUILDING_LINE
	var kerb: float = SurfacePlan.KERB_HEIGHT
	# East: roadworks behind a hoarding across the whole street.
	var east: float = SurfacePlan.WALK_EAST + 1.5
	var z: float = -line + 1.5
	while z < line:
		var ground: float = kerb if absf(z) > half else 0.0
		var facing: Basis = Basis(Vector3.UP, -PI * 0.5)
		batcher.add(&"hoarding", Transform3D(facing, Vector3(east, ground, z)))
		z += 3.0
	for index: int in 7:
		var cone_z: float = -half + 1.5 + index * 2.8
		batcher.add(
			&"road_cone",
			Transform3D(Basis.IDENTITY, Vector3(east - 3.0 - (index % 2) * 0.6, 0.0, cone_z))
		)
	for index: int in 3:
		var turn: Basis = Basis(Vector3.UP, PI * 0.5 + _rng.randf_range(-0.15, 0.15))
		batcher.add(&"barricade", Transform3D(turn, Vector3(east - 5.0, 0.0, -6.0 + index * 6.0)))
	solids.append(
		ExteriorRecords.Solid.box(Vector3(east + 0.4, 4.0, 0.0), Vector3(1.0, 8.0, line * 2.0))
	)
	# West: level-crossing barricades in front of the stopped tram.
	var west: float = SurfacePlan.WALK_WEST - 0.6
	for index: int in 10:
		var turn: Basis = Basis(Vector3.UP, PI * 0.5)
		batcher.add(&"barricade", Transform3D(turn, Vector3(west, 0.0, -half + 1.0 + index * 2.0)))
	for side_sign: float in [-1.0, 1.0]:
		for index: int in 3:
			var turn: Basis = Basis(Vector3.UP, PI * 0.5)
			var at: Vector3 = Vector3(west, kerb, side_sign * (half + 1.0 + index * 2.06))
			batcher.add(&"guard_rail", Transform3D(turn, at))
	solids.append(
		ExteriorRecords.Solid.box(Vector3(west - 0.4, 4.0, 0.0), Vector3(0.6, 8.0, line * 2.0))
	)
	# Side street, both ways: barricades and cones across the carriageway and the pavements.
	var side: Vector2 = SurfacePlan.CROSS_STREET
	for side_sign: float in [-1.0, 1.0]:
		var limit_z: float = side_sign * (SurfacePlan.WALK_SIDE + 0.6)
		for index: int in 7:
			batcher.add(
				&"barricade",
				Transform3D(Basis.IDENTITY, Vector3(side.x + 1.0 + index * 2.0, 0.0, limit_z))
			)
		for index: int in 2:
			for edge_x: float in [side.x - 3.0 + index * 2.06, side.y + 1.0 + index * 2.06]:
				batcher.add(
					&"guard_rail", Transform3D(Basis.IDENTITY, Vector3(edge_x, kerb, limit_z))
				)
		var wall: Vector3 = Vector3((side.x + side.y) * 0.5, 4.0, limit_z + side_sign * 0.4)
		solids.append(ExteriorRecords.Solid.box(wall, Vector3(22.0, 8.0, 0.6)))


func _in_side_street(x: float, margin: float) -> bool:
	var side: Vector2 = SurfacePlan.CROSS_STREET
	var tram: Vector2 = SurfacePlan.TRAM_STREET
	return (
		(x > side.x - margin and x < side.y + margin)
		or (x > tram.x - margin and x < tram.y + margin)
	)


func _fence_gap(x: float, side_sign: float) -> bool:
	if _in_side_street(x, 3.5):
		return true
	var main: Vector4 = SurfacePlan.CROSSING_MAIN
	if absf(x - main.x) < main.z + 1.0:
		return true
	if x > SurfacePlan.WALK_EAST:
		return true
	# The bus stop and the foot of the Bureau steps stay open on the north side.
	return side_sign < 0.0 and ((x > -30.0 and x < -24.0) or absf(x) < 9.0)
