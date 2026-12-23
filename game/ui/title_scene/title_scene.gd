class_name TitleScene
extends Node3D
## The picture behind the title: the frozen street at 16:47, seen low from the tram stop.
##
## Street, crowd and lighting are a picture rendered from the modelled vista
## ([code]tools/blender/title[/code]) and laid back on the same shapes, so they shift with
## depth as the camera drifts. Everything between the eye and the street is live: the hanging
## drops, the shaft of light, rings and splashes caught on the water, and dust at the lens.
## [br][br]
## Time stands still: nothing moves by itself. What the player touches gives way and stops
## again ([TitleParts], [TitleNearRain], [method attend], [method use]), and with
## [method run_time] the rain falls for a moment.

## The rain has fallen for as long as it was asked to.
signal time_ran

enum Tier { LOW, BALANCED, HIGH }

## What can be touched, from left to right.
enum Spot { LAMP, SHEET, SIGN, WATER, PERSON, RAIN, CLOCK }

## Where the picture was taken from, and how. Same numbers as [code]plan.py[/code].
const EYE: Vector3 = Vector3(0.0, 1.05, 0.0)
const FOCAL: float = 1570.0 / 1080.0
const VANISH: Vector2 = Vector2(0.58, 0.62)
const OVERSCAN: float = 1.10
const PLATE_ASPECT: float = 16.0 / 9.0
const NEAR: float = 0.1
const FAR: float = 260.0

## Brightness of the plates on the screen; the shaders' own default.
const EXPOSURE: float = 2.0
const ROAD: float = -0.16
const SHAFT_TOWARDS: Vector3 = Vector3(0.62235, 0.72273, -0.30114)
const SHAFT_FOOT: Vector3 = Vector3(0.82, -0.16, -6.55)

## How far the camera wanders from [constant EYE], in metres.
const DRIFT: Vector3 = Vector3(0.024, 0.009, 0.020)
## Periods of the wandering in seconds. No two share a factor, so it never visibly repeats.
const DRIFT_PERIODS: Array[Vector2] = [
	Vector2(37.0, 61.0), Vector2(43.0, 71.0), Vector2(53.0, 89.0)
]
## How far the camera leans towards the pointer, in metres.
const LEAN: Vector2 = Vector2(0.026, 0.010)

## Seconds without a touch after which the person looks round, once.
const IDLE_LOOK_S: float = 40.0
## Where the keyboard touches the water.
const WATER_AT: Vector3 = Vector3(1.70, ROAD, -5.6)

const SHAFT_STEPS: Array[int] = [4, 7, 12]

## Set by the menu: where the pointer is, -1..1 from the centre of the screen.
var pointer: Vector2 = Vector2.ZERO
## Holds the camera still at its middle position (stills and tests).
var hold_still: bool = false
## Reduced motion: no drift, no lean, and everything touched moves little.
var calm: bool = false:
	set(value):
		calm = value
		if _parts != null:
			_parts.calm = value
			_weather.calm = value

var _clock: float = 0.0
var _lean: Vector2 = Vector2.ZERO
var _shaft: ShaderMaterial
var _parts: TitleParts
var _weather: TitleWeather
var _lit: Array[ShaderMaterial] = []
var _idle: float = 0.0
var _looked: bool = false

@onready var _camera: Camera3D = $Camera
@onready var _environment: WorldEnvironment = $Environment


func _ready() -> void:
	# The camera is moved every drawn frame, not every physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_dress_vista()
	_build_shaft()
	_weather = TitleWeather.new()
	_weather.name = "Weather"
	_weather.time_ran.connect(time_ran.emit)
	_add(_weather)
	_parts = TitleParts.new()
	_parts.name = "Parts"
	_parts.lamp_changed.connect(_on_lamp_changed)
	_add(_parts)
	calm = Settings.get_bool(&"interface", &"reduced_motion")
	Settings.changed.connect(_on_setting_changed)
	apply_tier(Settings.get_int(&"video", &"quality_tier") as Tier)
	Events.quality_changed.connect(_on_quality_changed)
	get_viewport().size_changed.connect(_frame)
	_frame()


func _process(delta: float) -> void:
	_clock += delta
	_lean = _lean.lerp(pointer.limit_length(1.0), 1.0 - exp(-delta * 2.2))
	var still: bool = hold_still or calm
	_camera.position = EYE + (Vector3.ZERO if still else drift_at(_clock) + _leaning())
	_weather.advance(delta)
	_idle += delta
	if _idle > IDLE_LOOK_S and not _looked:
		_looked = true
		_parts.look_round()


## Lets time run for [param seconds]: the rain falls, rings spread, splashes collapse. Emits
## [signal time_ran] at the end; the rain then hangs again.
func run_time(seconds: float) -> void:
	_weather.run_time(seconds)


## The live rain.
func weather() -> TitleWeather:
	return _weather


## The parts that move when touched.
func parts() -> TitleParts:
	return _parts


## The player did something: whoever looks round out of boredom starts waiting again.
func stir() -> void:
	_idle = 0.0
	_looked = false


## The pointer or the focus came to [param spot] ([param here]) or left it.
func attend(spot: Spot, here: bool) -> void:
	stir()
	match spot:
		Spot.LAMP:
			_parts.hold_lamp(here)
		Spot.SHEET:
			_parts.hold_sheet(here)
		Spot.SIGN:
			if here:
				_parts.push_sign(0.7)
		Spot.WATER:
			if here:
				_weather.ring_at(WATER_AT)
		Spot.PERSON:
			if here:
				_parts.look_round(true)
			else:
				_parts.let_go_of_person()
		Spot.RAIN:
			var drop: int = _weather.near_rain.largest(_camera, fallen())
			if here and drop >= 0:
				_weather.near_rain.knock(drop, 1.0)
		Spot.CLOCK:
			if here:
				_parts.strain_clock()


## Enter or a click on [param spot].
func use(spot: Spot) -> void:
	stir()
	match spot:
		Spot.LAMP:
			_parts.toggle_lamp()
		Spot.SIGN:
			_parts.push_sign(-1.0 if _parts.swing() > 0.0 else 1.0)
		Spot.WATER:
			var side: float = 0.5 * sin(float(_weather.next_ring()) * 2.4)
			_weather.ring_at(
				WATER_AT + Vector3(side, 0.0, 0.6 * cos(float(_weather.next_ring()) * 1.7))
			)
		Spot.SHEET:
			_parts.flick_sheet()
		Spot.PERSON:
			_parts.look_round(true)
		_:
			attend(spot, true)


## The pointer moved to [param at] (pixels of this scene's view) with [param velocity]
## in picture heights a second.
func brush(at: Vector2, velocity: Vector2) -> void:
	stir()
	_weather.near_rain.touch(_camera, at, velocity, fallen())


## A finger put on what lies under [param at]: on the wet ground it leaves a ring. Returns
## whether there was ground.
func tap(at: Vector2) -> bool:
	stir()
	var from: Vector3 = _camera.project_ray_origin(at)
	var towards: Vector3 = _camera.project_ray_normal(at)
	if towards.y > -0.02:
		return false
	var road: Vector3 = from + towards * ((ROAD - from.y) / towards.y)
	if road.x < 0.0:
		road = from + towards * (-from.y / towards.y)
	if road.z < -16.0 or (road.x < 0.0 and road.x > -0.4 and road.z > -0.5):
		return false
	# Under the shelter's roof the slabs are dry.
	if road.x < -1.0:
		return false
	_weather.ring_at(road)
	return true


## The rain gives way by a finger's breadth and is caught again.
func slip() -> void:
	_weather.slip()


## True when nothing in the street is moving.
func is_still() -> bool:
	return _weather.is_still() and _parts.is_still()


## Where [param spot] is seen, in parts of the view (0..1).
func spot_rect(spot: Spot) -> Rect2:
	var view: Vector2 = get_viewport().get_visible_rect().size.max(Vector2.ONE)
	if spot == Spot.RAIN:
		var drop: int = _weather.near_rain.largest(_camera, fallen())
		if drop < 0:
			return Rect2()
		var at: Vector3 = _weather.near_rain.place(drop, fallen())
		var middle: Vector2 = _camera.unproject_position(at) / view
		var reach: float = _weather.near_rain.radius(drop) * FOCAL / absf(at.z)
		var half: Vector2 = Vector2(reach * view.y / view.x, reach)
		return Rect2(middle - half, half * 2.0)
	var points: PackedVector3Array = _parts.bounds(spot)
	if spot == Spot.WATER:
		points = [WATER_AT + Vector3(-0.3, 0.0, -0.3), WATER_AT + Vector3(0.3, 0.0, 0.3)]
	var area: Rect2 = Rect2(_camera.unproject_position(points[0]) / view, Vector2.ZERO)
	for point: Vector3 in points:
		area = area.expand(_camera.unproject_position(point) / view)
	return area


## True while the rain falls.
func is_time_running() -> bool:
	return _weather.is_time_running()


## How far the rain has fallen since the scene opened, in metres.
func fallen() -> float:
	return _weather.fallen()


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
	_weather.set_density(index)
	_shaft.set_shader_parameter(&"steps", SHAFT_STEPS[index])
	_environment.environment.glow_enabled = tier != Tier.LOW


## The frame of the picture in the view: its height at [constant NEAR], for a view of
## [param aspect]. Wider views than the plate are cropped above and below.
static func frame_height(aspect: float) -> float:
	var height: float = NEAR / FOCAL
	return height if aspect <= PLATE_ASPECT else height * PLATE_ASPECT / aspect


func _on_lamp_changed(level: float) -> void:
	_weather.set_lamp(level)
	for look: ShaderMaterial in _lit:
		look.set_shader_parameter(&"lamp", level)


func _on_setting_changed(section: StringName, key: StringName) -> void:
	if section == &"interface" and key == &"reduced_motion":
		calm = Settings.get_bool(section, key)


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
		var look: ShaderMaterial = material("plate")
		look.set_shader_parameter(&"plate", texture(plate_name))
		look.set_shader_parameter(&"lamp_plate", texture(plate_name + "_lamp"))
		_lit.append(look)
		part.material_override = look
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Position on a card [param distance] metres in, square to the view, of a point of the plate
## (0..1, from the top left).
static func on_card(plate: Vector2, distance: float) -> Vector3:
	var from_vanish: Vector2 = (plate - Vector2(0.5, 0.5)) * OVERSCAN + Vector2(0.5, 0.5) - VANISH
	var reach: float = distance / FOCAL
	return EYE + Vector3(from_vanish.x * PLATE_ASPECT * reach, -from_vanish.y * reach, -distance)


## Size of the card that covers [param rect] of the plate at [param distance].
static func card_size(rect: Vector4, distance: float) -> Vector2:
	return Vector2(rect.z * PLATE_ASPECT, rect.w) * distance / FOCAL * OVERSCAN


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
	_shaft = material("shaft")
	_shaft.render_priority = 1
	beam.material_override = _shaft
	_add(beam)


func _add(node: Node3D) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)


func _on_quality_changed(tier: int) -> void:
	apply_tier(tier as Tier)


## A new material with a shader of this scene.
static func material(shader_name: String) -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = load("res://ui/title_scene/%s.gdshader" % shader_name) as Shader
	return look


## A picture of the scene by name.
static func texture(texture_name: String) -> Texture2D:
	return load("res://ui/title_scene/%s.exr" % texture_name) as Texture2D
