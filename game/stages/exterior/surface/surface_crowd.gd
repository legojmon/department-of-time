class_name SurfaceCrowd
extends RefCounted
## Places the frozen people, vehicles and birds of the street.
##
## Pure data, deterministic for a given seed. Figures face their local +Z; a yaw of 0 walks
## south (+Z), a yaw of PI/2 east (+X).

const WALKERS: Array[StringName] = [
	&"fig_salaryman",
	&"fig_office_woman",
	&"fig_mother_child",
	&"fig_old_man",
	&"fig_worker",
	&"fig_umbrella_man",
	&"fig_salaryman",
	&"fig_office_woman",
]
const RUNNERS: Array[StringName] = [&"fig_runner", &"fig_student"]
const STANDERS: Array[StringName] = [&"fig_waiting_woman", &"fig_watch_man"]
## Figures that hold an open umbrella, with the canopy's rim height.
const UMBRELLAS: Dictionary[StringName, float] = {
	&"fig_salaryman": 1.95,
	&"fig_office_woman": 1.78,
	&"fig_mother_child": 1.76,
	&"fig_waiting_woman": 1.74,
	&"fig_watch_man": 2.05,
	&"fig_umbrella_man": 1.72,
}
const UMBRELLA_RADIUS: float = 0.58
const CARS: Array[StringName] = [
	&"sedan", &"sedan", &"taxi", &"hatchback", &"hatchback", &"van", &"light_truck", &"sedan"
]
## Roof height and half size (across, along) of each vehicle.
const VEHICLE_ROOFS: Dictionary[StringName, Vector3] = {
	&"sedan": Vector3(0.85, 1.38, 2.15),
	&"taxi": Vector3(0.85, 1.38, 2.15),
	&"hatchback": Vector3(0.85, 1.38, 1.9),
	&"van": Vector3(0.86, 1.9, 2.2),
	&"light_truck": Vector3(0.85, 1.95, 2.4),
	&"city_bus": Vector3(1.24, 3.05, 5.2),
	&"tram": Vector3(1.22, 2.95, 7.0),
}
## Figures on the main crossing. The brief asks for thirty or more.
const CROSSING_FIGURES: int = 36

var figures: Array[ExteriorRecords.Placement] = []
var vehicles: Array[ExteriorRecords.Placement] = []
var pigeons: Array[ExteriorRecords.Placement] = []
## Roofs for the rain shelter map: umbrellas and vehicle roofs.
var roofs: Array[ExteriorRecords.Roof] = []
## How many figures stand on the main crossing.
var on_main_crossing: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _taken: Array[Vector3] = []


## Fills the lists. Call once.
func generate(seed_value: int = 1647) -> void:
	_rng.seed = seed_value
	_place_crossing()
	_place_pavements()
	_place_vehicles()
	_place_pigeons()


func _place_crossing() -> void:
	var main: Vector4 = SurfacePlan.CROSSING_MAIN
	var placed: int = 0
	var tries: int = 0
	while placed < CROSSING_FIGURES and tries < 4000:
		tries += 1
		var runner: bool = _rng.randf() < 0.14
		var piece: StringName = (
			RUNNERS[_rng.randi() % RUNNERS.size()]
			if runner
			else WALKERS[_rng.randi() % WALKERS.size()]
		)
		var spot: Vector2 = Vector2(
			main.x + _rng.randf_range(-main.z + 0.7, main.z - 0.7),
			main.y + _rng.randf_range(-main.w + 0.4, main.w - 0.4)
		)
		var southward: bool = _rng.randf() < 0.55
		# People keep to their right, loosely.
		if southward == (spot.x > main.x) and _rng.randf() < 0.55:
			continue
		var yaw: float = (0.0 if southward else PI) + _rng.randf_range(-0.22, 0.22)
		if _figure(piece, Vector3(spot.x, 0.0, spot.y), yaw):
			placed += 1
	on_main_crossing = placed
	# Small crossings over the side street.
	for crossing: Vector4 in [SurfacePlan.CROSSING_SIDE_NORTH, SurfacePlan.CROSSING_SIDE_SOUTH]:
		for _index: int in 5:
			var spot: Vector2 = Vector2(
				crossing.x + _rng.randf_range(-crossing.z + 0.6, crossing.z - 0.6),
				crossing.y + _rng.randf_range(-crossing.w + 0.5, crossing.w - 0.5)
			)
			var eastward: bool = _rng.randf() < 0.5
			var yaw: float = (PI * 0.5 if eastward else -PI * 0.5) + _rng.randf_range(-0.2, 0.2)
			_figure(WALKERS[_rng.randi() % WALKERS.size()], Vector3(spot.x, 0.0, spot.y), yaw)


func _place_pavements() -> void:
	var kerb: float = SurfacePlan.KERB_HEIGHT
	var half: float = SurfacePlan.AVENUE_HALF_WIDTH
	# Walkers along both pavements.
	var tries: int = 0
	var placed: int = 0
	while placed < 26 and tries < 2000:
		tries += 1
		var x: float = _rng.randf_range(SurfacePlan.WALK_WEST + 2.0, SurfacePlan.WALK_EAST - 3.0)
		var side_sign: float = -1.0 if _rng.randf() < 0.5 else 1.0
		var z: float = side_sign * (half + _rng.randf_range(1.9, 5.0))
		if not _on_pavement(x, z):
			continue
		var eastward: bool = _rng.randf() < 0.5
		var piece: StringName = WALKERS[_rng.randi() % WALKERS.size()]
		if _rng.randf() < 0.12:
			piece = RUNNERS[_rng.randi() % RUNNERS.size()]
		var yaw: float = (PI * 0.5 if eastward else -PI * 0.5) + _rng.randf_range(-0.25, 0.25)
		if _figure(piece, Vector3(x, kerb, z), yaw):
			placed += 1
	# People waiting: at the bus stop, at the kerbs of the main crossing, on the Bureau steps.
	for offset: float in [-2.6, -1.2, 0.4, 2.3]:
		var piece: StringName = STANDERS[_rng.randi() % STANDERS.size()]
		_figure(piece, Vector3(-27.0 + offset, kerb, -half - 1.15), _rng.randf_range(-0.5, 0.5))
	for spot: Vector3 in [
		Vector3(-7.2, kerb, half + 0.9),
		Vector3(7.0, kerb, half + 1.2),
		Vector3(-6.8, kerb, -half - 1.0),
		Vector3(28.6, kerb, -half - 2.2),
		Vector3(45.6, kerb, half + 2.4),
	]:
		var yaw: float = (PI if spot.z > 0.0 else 0.0) + _rng.randf_range(-0.6, 0.6)
		_figure(STANDERS[_rng.randi() % STANDERS.size()], spot, yaw)
	var steps: Vector3 = SurfacePlan.BUREAU_ORIGIN + Vector3(-2.6, 0.9, 1.6)
	_figure(&"fig_watch_man", steps, 0.35)
	_figure(
		&"fig_salaryman",
		SurfacePlan.BUREAU_ORIGIN + Vector3(2.2, 0.0, 6.6) + Vector3(0.0, kerb, 0.0),
		PI
	)


func _place_vehicles() -> void:
	var main: Vector4 = SurfacePlan.CROSSING_MAIN
	var lanes: Array[float] = [1.65, 4.95, 8.25]
	var stop_west: float = main.x - main.z - 2.6
	var stop_east: float = main.x + main.z + 2.6
	var side: Vector2 = SurfacePlan.CROSS_STREET
	for lane: float in lanes:
		# Eastbound (south half), stopped west of the crossing, and a few still rolling in.
		var x: float = stop_west - 2.4 - _rng.randf_range(0.0, 0.8)
		for _index: int in _rng.randi_range(3, 5):
			_car(Vector3(x, 0.0, lane + _rng.randf_range(-0.15, 0.15)), PI * 0.5)
			x -= _rng.randf_range(5.8, 7.4)
		_car(Vector3(x - _rng.randf_range(9.0, 22.0), 0.0, lane), PI * 0.5)
		# Eastbound beyond the junction, caught mid-drive.
		_car(Vector3(side.y + _rng.randf_range(6.0, 16.0), 0.0, lane), PI * 0.5)
		_car(Vector3(side.y + _rng.randf_range(24.0, 38.0), 0.0, lane), PI * 0.5)
		# Westbound (north half), stopped east of the crossing up to the junction.
		x = stop_east + 2.4 + _rng.randf_range(0.0, 0.8)
		for _index: int in 3:
			_car(Vector3(x, 0.0, -lane + _rng.randf_range(-0.15, 0.15)), -PI * 0.5)
			x += _rng.randf_range(5.8, 6.8)
		# Westbound queue held at the junction.
		x = side.y + 3.6 + _rng.randf_range(0.0, 1.0)
		for _index: int in _rng.randi_range(3, 5):
			_car(Vector3(x, 0.0, -lane + _rng.randf_range(-0.15, 0.15)), -PI * 0.5)
			x += _rng.randf_range(5.8, 7.6)
		# Westbound traffic that had already passed the crossing.
		_car(Vector3(_rng.randf_range(-34.0, -16.0), 0.0, -lane), -PI * 0.5)
		_car(Vector3(_rng.randf_range(-76.0, -48.0), 0.0, -lane), -PI * 0.5)
	# The side street: queues on both arms.
	for lane_x: float in [side.x + 1.9, side.x + 5.2]:
		var z: float = -SurfacePlan.AVENUE_HALF_WIDTH - 9.5
		for _index: int in 2:
			_car(Vector3(lane_x, 0.0, z), 0.0)
			z -= _rng.randf_range(5.8, 7.0)
	for lane_x: float in [side.y - 1.9, side.y - 5.2]:
		var z: float = SurfacePlan.AVENUE_HALF_WIDTH + 9.5
		for _index: int in 2:
			_car(Vector3(lane_x, 0.0, z), PI)
			z += _rng.randf_range(5.8, 7.0)
	# The bus, turning left out of the side street when the clock stopped.
	_vehicle(&"city_bus", Vector3(side.x + 5.6, 0.0, -0.6), -2.42)
	# The tram, stopped on the avenue's far end.
	var tram_x: float = (SurfacePlan.TRAM_STREET.x + SurfacePlan.TRAM_STREET.y) * 0.5
	_vehicle(&"tram", Vector3(tram_x, 0.0, 1.5), 0.0)


func _place_pigeons() -> void:
	var start: Vector3 = SurfacePlan.BUREAU_ORIGIN + Vector3(-10.0, 0.5, 5.0)
	var pieces: Array[StringName] = [&"pigeon_a", &"pigeon_b", &"pigeon_c"]
	for index: int in 38:
		var t: float = pow(_rng.randf(), 0.7)
		var travel: Vector3 = Vector3(11.0, 7.5, 9.0) * t
		var spread: Vector3 = (
			Vector3(
				_rng.randf_range(-1.0, 1.0),
				_rng.randf_range(-0.6, 0.8),
				_rng.randf_range(-1.0, 1.0)
			)
			* (0.6 + 3.2 * t)
		)
		var heading: float = atan2(11.0, 9.0) + _rng.randf_range(-0.5, 0.5)
		var basis: Basis = (
			Basis(Vector3.UP, heading)
			* Basis(Vector3.RIGHT, -_rng.randf_range(0.1, 0.7))
			* Basis(Vector3.BACK, _rng.randf_range(-0.4, 0.4))
		)
		var where: Transform3D = Transform3D(basis, start + travel + spread)
		pigeons.append(ExteriorRecords.Placement.new(pieces[index % 3], where))
	# A few that never took off.
	for index: int in 5:
		var at: Vector3 = (
			start + Vector3(_rng.randf_range(-2.5, 1.5), -0.32, _rng.randf_range(-1.5, 1.5))
		)
		var basis: Basis = Basis(Vector3.UP, _rng.randf() * TAU)
		pigeons.append(ExteriorRecords.Placement.new(&"pigeon_b", Transform3D(basis, at)))


func _figure(piece: StringName, at: Vector3, yaw: float) -> bool:
	var reach: float = 1.5 if piece == &"fig_mother_child" else 1.15
	for other: Vector3 in _taken:
		if Vector2(other.x - at.x, other.z - at.z).length() < reach:
			return false
	_taken.append(at)
	var xform: Transform3D = Transform3D(Basis(Vector3.UP, yaw), at)
	figures.append(ExteriorRecords.Placement.new(piece, xform))
	if UMBRELLAS.has(piece):
		var canopy: Vector3 = xform * Vector3(0.0, 0.0, -0.05)
		roofs.append(
			ExteriorRecords.Roof.disc(
				Vector2(canopy.x, canopy.z), UMBRELLA_RADIUS, at.y + UMBRELLAS[piece]
			)
		)
	return true


func _car(at: Vector3, yaw: float) -> void:
	_vehicle(CARS[_rng.randi() % CARS.size()], at, yaw + _rng.randf_range(-0.03, 0.03))


func _vehicle(piece: StringName, at: Vector3, yaw: float) -> void:
	var where: Transform3D = Transform3D(Basis(Vector3.UP, yaw), at)
	vehicles.append(ExteriorRecords.Placement.new(piece, where))
	var roof: Vector3 = VEHICLE_ROOFS[piece]
	roofs.append(
		ExteriorRecords.Roof.box(Vector2(at.x, at.z), Vector2(roof.x, roof.z), yaw, roof.y)
	)


func _on_pavement(x: float, z: float) -> bool:
	if SurfacePlan.is_road(x, z):
		return false
	var side: Vector2 = SurfacePlan.CROSS_STREET
	if x > side.x - 1.0 and x < side.y + 1.0:
		return false
	# Keep the foot of the Bureau steps and the bus shelter clear.
	if z < 0.0 and absf(x) < 6.0:
		return false
	return not (z < 0.0 and x > -30.0 and x < -24.0)
