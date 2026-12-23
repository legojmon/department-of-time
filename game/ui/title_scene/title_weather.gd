class_name TitleWeather
extends Node3D
## The live rain of the title's street: drops, rings, splashes and dust, all standing still.
## It moves in three ways only: [method run_time] lets it fall for a moment, [method slip] by
## a finger's breadth, and [method ring_at] leaves a ring on the water.

## The rain has fallen for as long as it was asked to.
signal time_ran

## Speed of the falling rain in metres a second, and how long one exposure smears it.
const FALL_SPEED: float = 5.4
const EXPOSURE_S: float = 0.02
## Seconds the rain takes to reach its speed.
const FALL_EASE_S: float = 0.07
const RAIN_COUNT: Array[int] = [900, 2200, 3200]
const NEAR_COUNT: Array[int] = [34, 58, 70]
## The rain slips this far when 출근 is looked at, in this time, and catches itself again.
const SLIP_M: float = 0.055
const SLIP_S: float = 0.22
## Rings the player leaves on the water before the first is used again.
const RINGS: int = 10
## Age at which such a ring is caught, and the seconds it spreads until then.
const RING_AGE: float = 0.62
const RING_S: float = 0.55

## Reduced motion.
var calm: bool = false:
	set(value):
		calm = value
		if near_rain != null:
			near_rain.calm = value
## The drops one can look into.
var near_rain: TitleNearRain

var _run_left: float = 0.0
var _ran: float = 0.0
var _fallen: float = 0.0
var _slip_left: float = 0.0
var _moving: Array[ShaderMaterial] = []
var _lit: Array[ShaderMaterial] = []
var _rain: MultiMeshInstance3D
var _dust: MultiMeshInstance3D
var _rings: MultiMesh
var _ring_ages: PackedFloat32Array = []
var _next_ring: int = 0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_rain()
	_build_near_rain()
	_build_splashes()
	_build_ripples()
	_build_dust()
	_build_touch_rings()


## Moves what is moving by [param delta]; the scene calls it every frame.
func advance(delta: float) -> void:
	if _run_left > 0.0:
		_advance(delta)
	elif _slip_left > 0.0:
		_slip(delta)
	_spread_rings(delta)


## Number of drops and dust for a quality tier (0..2).
func set_density(tier: int) -> void:
	_rain.multimesh.visible_instance_count = RAIN_COUNT[tier]
	# The nearest drops come last (they are drawn over the others), so trim from the front.
	near_rain.multimesh.visible_instance_count = NEAR_COUNT[tier]
	_dust.visible = tier > 0


## Light of the shelter's lamp on the drops, 0..1.
func set_lamp(level: float) -> void:
	for material: ShaderMaterial in _lit:
		material.set_shader_parameter(&"lamp", level)


## True when nothing moves.
func is_still() -> bool:
	var spreading: bool = false
	for age: float in _ring_ages:
		spreading = spreading or (age >= 0.0 and age < RING_AGE)
	return _run_left <= 0.0 and _slip_left <= 0.0 and not spreading and not near_rain.is_moving()


## Rings left so far, for placing the next.
func next_ring() -> int:
	return _next_ring


## Lets time run for [param seconds]: the rain falls, rings spread, splashes collapse. Emits
## [signal time_ran] at the end; the rain then hangs again.
func run_time(seconds: float) -> void:
	_run_left = maxf(seconds, 0.001)


## The rain gives way by a finger's breadth and is caught again.
func slip() -> void:
	if _run_left <= 0.0 and _slip_left <= 0.0:
		_slip_left = SLIP_S


## True while the rain falls.
func is_time_running() -> bool:
	return _run_left > 0.0


## How far the rain has fallen since the scene opened, in metres.
func fallen() -> float:
	return _fallen


## Leaves a ring on the water at [param where]; it spreads a little and is caught.
func ring_at(where: Vector3) -> void:
	var size: float = 0.34 + 0.035 * absf(where.z)
	var turned: Basis = Basis.IDENTITY.scaled(Vector3(size, 1.0, size))
	_rings.set_instance_transform(_next_ring, Transform3D(turned, where + Vector3(0.0, 0.004, 0.0)))
	_ring_ages[_next_ring] = 0.0
	_next_ring = (_next_ring + 1) % RINGS


func _advance(delta: float) -> void:
	var step: float = minf(delta, _run_left)
	_ran += step
	_run_left -= step
	var speed: float = FALL_SPEED * clampf(_ran / FALL_EASE_S, 0.0, 1.0)
	_fallen += speed * step
	var done: bool = _run_left <= 0.0
	for material: ShaderMaterial in _moving:
		material.set_shader_parameter(&"fallen", _fallen)
		material.set_shader_parameter(&"smear", 0.0 if done else speed * EXPOSURE_S)
		material.set_shader_parameter(&"ran", _ran)
	if done:
		time_ran.emit()


func _slip(delta: float) -> void:
	var step: float = minf(delta, _slip_left)
	var before: float = _slip_left / SLIP_S
	_slip_left -= step
	var after: float = _slip_left / SLIP_S
	# Starts at once and brakes to a stop.
	_fallen += (before * before - after * after) * (SLIP_M * 0.35 if calm else SLIP_M)
	for material: ShaderMaterial in _moving:
		material.set_shader_parameter(&"fallen", _fallen)


func _spread_rings(delta: float) -> void:
	for index: int in RINGS:
		var age: float = _ring_ages[index]
		if age < 0.0 or age >= RING_AGE:
			continue
		age = RING_AGE if calm else minf(age + delta * RING_AGE / RING_S, RING_AGE)
		_ring_ages[index] = age
		_rings.set_instance_custom_data(index, Color(age, 0.0, 0.0, 0.0))


func _build_touch_rings() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE
	_rings = _multimesh(plane, RINGS)
	_ring_ages.resize(RINGS)
	_ring_ages.fill(-1.0)
	for index: int in RINGS:
		# Out of sight until it is needed.
		_rings.set_instance_transform(
			index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0))
		)
		_rings.set_instance_custom_data(index, Color(0.0, 0.0, 0.0, 0.0))
	var look: ShaderMaterial = TitleScene.material("ripple")
	look.set_shader_parameter(&"panorama", TitleScene.texture("env"))
	look.set_shader_parameter(&"strength", 1.9)
	_scatter("TouchRings", _rings, look, 1)
	# These are timed one by one.
	_moving.erase(look)


func _build_rain() -> void:
	var random: RandomNumberGenerator = _random(1647)
	var most: int = RAIN_COUNT[2]
	var drops: MultiMesh = _multimesh(_quad(), most)
	for index: int in most:
		# Two in five hang in or around the shaft, where they are seen.
		var at: Vector3
		if index % 5 < 2:
			var along: float = random.randf_range(0.0, 7.5)
			var side: Vector3 = Vector3(random.randfn(0.0, 0.62), 0.0, random.randfn(0.0, 0.62))
			at = TitleScene.SHAFT_FOOT + TitleScene.SHAFT_TOWARDS * along + side
		else:
			var depth: float = 1.6 + 22.0 * pow(random.randf(), 1.5)
			at = _through_frame(
				random.randf_range(-0.05, 1.05), random.randf_range(-0.1, 1.0), depth
			)
			at.y = random.randf_range(TitleScene.ROAD, TitleScene.ROAD + 6.2)
		drops.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
		var radius: float = random.randf_range(0.0011, 0.0024)
		var light: float = pow(random.randf(), 2.0) * 1.5 + 0.25
		drops.set_instance_custom_data(index, Color(radius, light, random.randf(), 0.0))
	var look: ShaderMaterial = TitleScene.material("rain")
	_lit.append(look)
	_rain = _scatter("Rain", drops, look, 2)


## The drops one can look into. Nearest last, so they are drawn over the others.
func _build_near_rain() -> void:
	var random: RandomNumberGenerator = _random(47)
	var most: int = NEAR_COUNT[2]
	var entries: Array[Dictionary] = []
	for index: int in most - 14:
		var depth: float = 0.42 + 2.1 * pow(random.randf(), 1.4)
		var at: Vector3 = _through_frame(random.randf_range(0.42, 1.0), random.randf(), depth)
		(
			entries
			. append(
				{
					"at": at,
					"radius": random.randf_range(0.0022, 0.0046) * (0.75 + 0.35 * minf(depth, 1.4)),
					"blur": clampf((0.62 - depth) * 1.6, 0.0, 0.6),
					"hangs": 0.0,
				}
			)
		)
	# Placed by hand: the few that carry the foreground.
	for big: Array in [
		[Vector2(0.905, 0.60), 0.52, 0.0098, 0.0],
		[Vector2(0.515, 0.215), 0.62, 0.0082, 0.0],
		[Vector2(0.800, 0.845), 0.58, 0.0076, 0.0],
		[Vector2(0.575, 0.690), 0.80, 0.0070, 0.0],
		[Vector2(0.962, 0.330), 0.44, 0.0084, 0.25],
		[Vector2(0.420, 0.900), 0.40, 0.0086, 0.45],
	]:
		var spot: Vector2 = big[0]
		var away: float = big[1]
		var size: float = big[2]
		var haze: float = big[3]
		entries.append(
			{"at": _through_frame(spot.x, spot.y, away), "radius": size, "blur": haze, "hangs": 0.0}
		)
	# Along the lip of the shelter's gutter, about to let go.
	for index: int in 8:
		var along: float = 2.7 + index * 0.62 + random.randf_range(-0.2, 0.2)
		entries.append(
			{
				"at": Vector3(-0.96, 2.362, -along),
				"radius": random.randf_range(0.0055, 0.0085),
				"blur": 0.0,
				"hangs": 1.0
			}
		)
	entries.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var first: Vector3 = a["at"]
			var second: Vector3 = b["at"]
			return first.z < second.z
	)
	var drops: MultiMesh = _multimesh(_quad(), entries.size(), true)
	var places: PackedVector3Array = []
	var radii: PackedFloat32Array = []
	var hanging: PackedByteArray = []
	for index: int in entries.size():
		var entry: Dictionary = entries[index]
		var at: Vector3 = entry["at"]
		var radius: float = entry["radius"]
		var blur: float = entry["blur"]
		var hangs: float = entry["hangs"]
		drops.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
		drops.set_instance_custom_data(index, Color(radius, random.randf(), blur, hangs))
		places.append(at)
		radii.append(radius)
		hanging.append(int(hangs))
	var look: ShaderMaterial = TitleScene.material("drop")
	look.set_shader_parameter(&"panorama", TitleScene.texture("env"))
	_lit.append(look)
	near_rain = TitleNearRain.new()
	_scatter("NearRain", drops, look, 5, near_rain)
	near_rain.set_up(drops, places, radii, hanging)


func _build_splashes() -> void:
	var random: RandomNumberGenerator = _random(9)
	var spots: Array[Vector3] = []
	for index: int in 16:
		var turn: float = random.randf() * TAU
		var out: float = sqrt(random.randf()) * 1.25
		spots.append(TitleScene.SHAFT_FOOT + Vector3(cos(turn) * out * 1.1, 0.002, sin(turn) * out))
	for index: int in 18:
		spots.append(
			Vector3(
				random.randf_range(0.3, 2.6), TitleScene.ROAD + 0.002, -random.randf_range(2.7, 6.0)
			)
		)
	for index: int in 10:
		spots.append(Vector3(random.randf_range(-0.9, 0.0), 0.004, -random.randf_range(2.6, 5.2)))
	var crowns: MultiMesh = _multimesh(TitleSplash.crown(random), spots.size())
	for index: int in spots.size():
		var size: float = random.randf_range(0.55, 1.25)
		var turn: Basis = Basis(Vector3.UP, random.randf() * TAU)
		var shape: Vector3 = Vector3(size, size * random.randf_range(0.5, 1.25), size)
		crowns.set_instance_transform(index, Transform3D(turn.scaled(shape), spots[index]))
		crowns.set_instance_custom_data(index, Color(random.randf() * 0.4, 0.0, 0.0, 0.0))
	var look: ShaderMaterial = TitleScene.material("splash")
	look.set_shader_parameter(&"panorama", TitleScene.texture("env"))
	_scatter("Splashes", crowns, look, 3)


func _build_ripples() -> void:
	var random: RandomNumberGenerator = _random(21)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE
	var count: int = 54
	var rings: MultiMesh = _multimesh(plane, count)
	for index: int in count:
		var at: Vector3
		if index % 3 == 0:
			at = Vector3(random.randf_range(-0.8, 0.0), 0.003, -random.randf_range(2.6, 9.0))
		else:
			at = Vector3(
				random.randf_range(0.25, 5.0),
				TitleScene.ROAD + 0.003,
				-random.randf_range(2.8, 12.0)
			)
		var size: float = random.randf_range(0.10, 0.30)
		rings.set_instance_transform(
			index, Transform3D(Basis.IDENTITY.scaled(Vector3(size, 1.0, size)), at)
		)
		rings.set_instance_custom_data(index, Color(random.randf(), 0.0, 0.0, 0.0))
	var look: ShaderMaterial = TitleScene.material("ripple")
	look.set_shader_parameter(&"panorama", TitleScene.texture("env"))
	_scatter("Ripples", rings, look, 1)


func _build_dust() -> void:
	var random: RandomNumberGenerator = _random(3)
	var motes: MultiMesh = _multimesh(_quad(), 22)
	for index: int in 22:
		var depth: float = random.randf_range(0.28, 0.75)
		motes.set_instance_transform(
			index,
			Transform3D(
				Basis.IDENTITY, _through_frame(random.randf_range(0.45, 1.0), random.randf(), depth)
			)
		)
		motes.set_instance_custom_data(
			index, Color(random.randf_range(0.0006, 0.0014), random.randf(), 0.0, 0.0)
		)
	_dust = _scatter("Dust", motes, TitleScene.material("dust"), 6)


## The point [param depth] metres in, seen at ([param x], [param y]) of the frame, 0..1 from
## the top left.
func _through_frame(x: float, y: float, depth: float) -> Vector3:
	var reach: float = depth / TitleScene.FOCAL
	return (
		TitleScene.EYE
		+ Vector3(
			(x - TitleScene.VANISH.x) * TitleScene.PLATE_ASPECT * reach,
			(TitleScene.VANISH.y - y) * reach,
			-depth
		)
	)


func _scatter(
	node_name: String,
	instances: MultiMesh,
	look: ShaderMaterial,
	priority: int,
	node: MultiMeshInstance3D = MultiMeshInstance3D.new()
) -> MultiMeshInstance3D:
	node.name = node_name
	node.multimesh = instances
	look.render_priority = priority
	node.material_override = look
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Shaders move the instances, so the engine cannot bound them.
	node.custom_aabb = AABB(Vector3(-40.0, -2.0, -80.0), Vector3(80.0, 40.0, 82.0))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_moving.append(look)
	add_child(node)
	return node


static func _quad() -> QuadMesh:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	return quad


static func _multimesh(mesh: Mesh, count: int, colours: bool = false) -> MultiMesh:
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.use_colors = colours
	instances.mesh = mesh
	instances.instance_count = count
	return instances


static func _random(seed_value: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	return random
