class_name TitleScene
extends Node3D
## The picture behind the title: the frozen street at 16:47, seen low from the tram stop.
##
## Street, crowd and lighting are a picture rendered from the modelled vista
## ([code]tools/blender/title[/code]) and laid back on the same shapes, so they shift with
## depth as the camera drifts. Everything between the eye and the street is live: the hanging
## drops, the shaft of light, rings and splashes caught on the water, and dust at the lens.
## [br][br]
## Nothing in the world moves until [method run_time]: for a moment the rain falls.

## The rain has fallen for as long as it was asked to.
signal time_ran

enum Tier { LOW, BALANCED, HIGH }

## Where the picture was taken from, and how. Same numbers as [code]plan.py[/code].
const EYE: Vector3 = Vector3(0.0, 1.05, 0.0)
const FOCAL: float = 1570.0 / 1080.0
const VANISH: Vector2 = Vector2(0.58, 0.62)
const OVERSCAN: float = 1.10
const PLATE_ASPECT: float = 16.0 / 9.0
const NEAR: float = 0.1
const FAR: float = 260.0

## Part of the plate the cut-out of the person covers: left, top, width, height
## (printed by [code]plates.py[/code]).
const FIGURE_RECT: Vector4 = Vector4(0.627841, 0.487374, 0.09375, 0.366162)
## Distance to the card the person is drawn on.
const FIGURE_DISTANCE: float = 6.8
const ROAD: float = -0.16
const SHAFT_TOWARDS: Vector3 = Vector3(0.62235, 0.72273, -0.30114)
const SHAFT_FOOT: Vector3 = Vector3(0.82, -0.16, -6.55)

## Speed of the falling rain in metres a second, and how long one exposure smears it.
const FALL_SPEED: float = 5.4
const EXPOSURE_S: float = 0.02
## Seconds the rain takes to reach its speed.
const FALL_EASE_S: float = 0.07

## How far the camera wanders from [constant EYE], in metres.
const DRIFT: Vector3 = Vector3(0.024, 0.009, 0.020)
## Periods of the wandering in seconds. No two share a factor, so it never visibly repeats.
const DRIFT_PERIODS: Array[Vector2] = [
	Vector2(37.0, 61.0), Vector2(43.0, 71.0), Vector2(53.0, 89.0)
]
## How far the camera leans towards the pointer, in metres.
const LEAN: Vector2 = Vector2(0.012, 0.005)

const RAIN_COUNT: Array[int] = [900, 2200, 3200]
const NEAR_COUNT: Array[int] = [34, 58, 70]
const SHAFT_STEPS: Array[int] = [4, 7, 12]

## Set by the menu: where the pointer is, -1..1 from the centre of the screen.
var pointer: Vector2 = Vector2.ZERO
## Holds the camera still at its middle position (stills and tests).
var hold_still: bool = false

var _clock: float = 0.0
var _lean: Vector2 = Vector2.ZERO
var _run_left: float = 0.0
var _ran: float = 0.0
var _fallen: float = 0.0
var _moving: Array[ShaderMaterial] = []
var _shaft: ShaderMaterial
var _rain: MultiMeshInstance3D
var _near_rain: MultiMeshInstance3D
var _dust: MultiMeshInstance3D

@onready var _camera: Camera3D = $Camera
@onready var _environment: WorldEnvironment = $Environment


func _ready() -> void:
	# The camera is moved every drawn frame, not every physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_dress_vista()
	_build_shaft()
	_build_rain()
	_build_near_rain()
	_build_splashes()
	_build_ripples()
	_build_dust()
	apply_tier(Settings.get_int(&"video", &"quality_tier") as Tier)
	Events.quality_changed.connect(_on_quality_changed)
	get_viewport().size_changed.connect(_frame)
	_frame()


func _process(delta: float) -> void:
	_clock += delta
	_lean = _lean.lerp(pointer.limit_length(1.0), 1.0 - exp(-delta * 2.2))
	_camera.position = EYE + (Vector3.ZERO if hold_still else drift_at(_clock) + _leaning())
	if _run_left > 0.0:
		_advance(delta)


## Lets time run for [param seconds]: the rain falls, rings spread, splashes collapse. Emits
## [signal time_ran] at the end; the rain then hangs again.
func run_time(seconds: float) -> void:
	_run_left = maxf(seconds, 0.001)


## True while the rain falls.
func is_time_running() -> bool:
	return _run_left > 0.0


## How far the rain has fallen since the scene opened, in metres.
func fallen() -> float:
	return _fallen


## Displacement of the camera after [param seconds].
static func drift_at(seconds: float) -> Vector3:
	var sway: Vector3 = Vector3.ZERO
	for axis: int in 3:
		var period: Vector2 = DRIFT_PERIODS[axis]
		sway[axis] = (
			sin(TAU * seconds / period.x) * 0.62 + sin(TAU * seconds / period.y + 1.3 * axis) * 0.38
		)
	return sway * DRIFT


## Matches the cost of the scene to a quality tier.
func apply_tier(tier: Tier) -> void:
	var index: int = clampi(int(tier), 0, 2)
	_rain.multimesh.visible_instance_count = RAIN_COUNT[index]
	# The nearest drops come last (they are drawn over the others), so trim from the front.
	_near_rain.multimesh.visible_instance_count = NEAR_COUNT[index]
	_shaft.set_shader_parameter(&"steps", SHAFT_STEPS[index])
	_dust.visible = tier != Tier.LOW
	_environment.environment.glow_enabled = tier != Tier.LOW


## The frame of the picture in the view: its height at [constant NEAR], for a view of
## [param aspect]. Wider views than the plate are cropped above and below.
static func frame_height(aspect: float) -> float:
	var height: float = NEAR / FOCAL
	return height if aspect <= PLATE_ASPECT else height * PLATE_ASPECT / aspect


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


func _leaning() -> Vector3:
	return Vector3(_lean.x * LEAN.x, -_lean.y * LEAN.y, 0.0)


## Sets the off-centre frustum: the vanishing point sits right of and below the middle while
## the camera keeps looking level, so verticals stay vertical.
func _frame() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	if view.y <= 0.0:
		return
	var aspect: float = view.x / view.y
	var full: float = NEAR / FOCAL
	var size: float = frame_height(aspect)
	var width: float = minf(aspect, PLATE_ASPECT) * full
	var offset: Vector2 = Vector2((0.5 - VANISH.x) * width, (VANISH.y - 0.5) * full)
	_camera.set_frustum(size, offset, NEAR, FAR)


func _dress_vista() -> void:
	for entry: Array in [["World", "plate_world"], ["Near", "plate_near"]]:
		var part_name: String = entry[0]
		var plate_name: String = entry[1]
		var part: MeshInstance3D = $Vista.find_child(part_name, true, false) as MeshInstance3D
		var material: ShaderMaterial = _material("plate")
		material.set_shader_parameter(&"plate", _texture(plate_name))
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var card: MeshInstance3D = MeshInstance3D.new()
	card.name = "Person"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = _card_size() * 1.04
	card.mesh = quad
	card.position = _card_centre()
	var look: ShaderMaterial = _material("figure")
	look.set_shader_parameter(&"plate", _texture("plate_figure"))
	look.set_shader_parameter(&"plate_rect", FIGURE_RECT)
	card.material_override = look
	_add(card)


## Position on the card plane of a point of the plate (0..1, from the top left).
func _on_card(plate: Vector2) -> Vector3:
	var from_vanish: Vector2 = (plate - Vector2(0.5, 0.5)) * OVERSCAN + Vector2(0.5, 0.5) - VANISH
	var scale_there: float = FIGURE_DISTANCE / FOCAL
	return (
		EYE
		+ Vector3(
			from_vanish.x * PLATE_ASPECT * scale_there,
			-from_vanish.y * scale_there,
			-FIGURE_DISTANCE
		)
	)


func _card_centre() -> Vector3:
	return _on_card(
		Vector2(FIGURE_RECT.x + FIGURE_RECT.z * 0.5, FIGURE_RECT.y + FIGURE_RECT.w * 0.5)
	)


func _card_size() -> Vector2:
	var scale_there: float = FIGURE_DISTANCE / FOCAL * OVERSCAN
	return Vector2(FIGURE_RECT.z * PLATE_ASPECT, FIGURE_RECT.w) * scale_there


func _build_shaft() -> void:
	var beam: MeshInstance3D = MeshInstance3D.new()
	beam.name = "Shaft"
	var shape: CylinderMesh = CylinderMesh.new()
	shape.top_radius = 1.4
	shape.bottom_radius = 1.4
	shape.height = 12.0
	shape.radial_segments = 24
	shape.rings = 1
	beam.mesh = shape
	var tilt: Quaternion = Quaternion(Vector3.UP, SHAFT_TOWARDS.normalized())
	beam.transform = Transform3D(Basis(tilt), SHAFT_FOOT + SHAFT_TOWARDS * 5.4)
	_shaft = _material("shaft")
	_shaft.render_priority = 1
	beam.material_override = _shaft
	_add(beam)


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
			at = SHAFT_FOOT + SHAFT_TOWARDS * along + side
		else:
			var depth: float = 1.6 + 22.0 * pow(random.randf(), 1.5)
			at = _through_frame(
				random.randf_range(-0.05, 1.05), random.randf_range(-0.1, 1.0), depth
			)
			at.y = random.randf_range(ROAD, ROAD + 6.2)
		drops.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
		var radius: float = random.randf_range(0.0011, 0.0024)
		var light: float = pow(random.randf(), 2.0) * 1.5 + 0.25
		drops.set_instance_custom_data(index, Color(radius, light, random.randf(), 0.0))
	_rain = _scatter("Rain", drops, _material("rain"), 2)


## The drops one can look into. Nearest last, so they are drawn over the others.
func _build_near_rain() -> void:
	var random: RandomNumberGenerator = _random(47)
	var most: int = NEAR_COUNT[2]
	var entries: Array[Dictionary] = []
	for index: int in most - 14:
		var depth: float = 0.42 + 2.1 * pow(random.randf(), 1.4)
		var at: Vector3 = _through_frame(random.randf(), random.randf(), depth)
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
	var drops: MultiMesh = _multimesh(_quad(), entries.size())
	for index: int in entries.size():
		var entry: Dictionary = entries[index]
		var at: Vector3 = entry["at"]
		var radius: float = entry["radius"]
		var blur: float = entry["blur"]
		var hangs: float = entry["hangs"]
		drops.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
		drops.set_instance_custom_data(index, Color(radius, random.randf(), blur, hangs))
	var look: ShaderMaterial = _material("drop")
	look.set_shader_parameter(&"panorama", _texture("env"))
	_near_rain = _scatter("NearRain", drops, look, 5)


func _build_splashes() -> void:
	var random: RandomNumberGenerator = _random(9)
	var spots: Array[Vector3] = []
	for index: int in 16:
		var turn: float = random.randf() * TAU
		var out: float = sqrt(random.randf()) * 1.25
		spots.append(SHAFT_FOOT + Vector3(cos(turn) * out * 1.1, 0.002, sin(turn) * out))
	for index: int in 18:
		spots.append(
			Vector3(random.randf_range(0.3, 2.6), ROAD + 0.002, -random.randf_range(2.7, 6.0))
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
	var look: ShaderMaterial = _material("splash")
	look.set_shader_parameter(&"panorama", _texture("env"))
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
				random.randf_range(0.25, 5.0), ROAD + 0.003, -random.randf_range(2.8, 12.0)
			)
		var size: float = random.randf_range(0.10, 0.30)
		rings.set_instance_transform(
			index, Transform3D(Basis.IDENTITY.scaled(Vector3(size, 1.0, size)), at)
		)
		rings.set_instance_custom_data(index, Color(random.randf(), 0.0, 0.0, 0.0))
	var look: ShaderMaterial = _material("ripple")
	look.set_shader_parameter(&"panorama", _texture("env"))
	_scatter("Ripples", rings, look, 1)


func _build_dust() -> void:
	var random: RandomNumberGenerator = _random(3)
	var motes: MultiMesh = _multimesh(_quad(), 22)
	for index: int in 22:
		var depth: float = random.randf_range(0.28, 0.75)
		motes.set_instance_transform(
			index,
			Transform3D(Basis.IDENTITY, _through_frame(random.randf(), random.randf(), depth))
		)
		motes.set_instance_custom_data(
			index, Color(random.randf_range(0.0012, 0.0034), random.randf(), 0.0, 0.0)
		)
	_dust = _scatter("Dust", motes, _material("dust"), 6)


## The point [param depth] metres in, seen at ([param x], [param y]) of the frame, 0..1 from
## the top left.
func _through_frame(x: float, y: float, depth: float) -> Vector3:
	var reach: float = depth / FOCAL
	return EYE + Vector3((x - VANISH.x) * PLATE_ASPECT * reach, (VANISH.y - y) * reach, -depth)


func _scatter(
	node_name: String, instances: MultiMesh, look: ShaderMaterial, priority: int
) -> MultiMeshInstance3D:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = instances
	look.render_priority = priority
	node.material_override = look
	# Shaders move the instances, so the engine cannot bound them.
	node.custom_aabb = AABB(Vector3(-40.0, -2.0, -80.0), Vector3(80.0, 40.0, 82.0))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_moving.append(look)
	_add(node)
	return node


func _add(node: Node3D) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)


func _on_quality_changed(tier: int) -> void:
	apply_tier(tier as Tier)


static func _quad() -> QuadMesh:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	return quad


static func _multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = mesh
	instances.instance_count = count
	return instances


static func _material(shader_name: String) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://ui/title_scene/%s.gdshader" % shader_name) as Shader
	return material


static func _texture(texture_name: String) -> Texture2D:
	return load("res://ui/title_scene/%s.exr" % texture_name) as Texture2D


static func _random(seed_value: int) -> RandomNumberGenerator:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	return random
