class_name TimeArcAssets
extends RefCounted
## The materials, particle processes and meshes of the time-arc effects. Each one is built on
## first use and then shared by every [TimeArc], [TimeArcContact] and [ToolSpew] in the game:
## whatever differs between two effects (colour, brightness, phase) is an instance uniform or
## a node property, never a copy of a resource.

## Budget of one emitter of continuous contact sparks: particles and trail sections each.
const SPARK_AMOUNT: int = 28
const SPARK_SECTIONS: int = 4
## Budget of the one-shot burst on contact and on release.
const BURST_AMOUNT: int = 26
const BURST_SECTIONS: int = 4
## Budget of one muzzle's crackle on the tool.
const MUZZLE_SPARK_AMOUNT: int = 5
const MUZZLE_SPARK_SECTIONS: int = 3
## Budget of one vent's steam puff.
const STEAM_AMOUNT: int = 8

## Seconds a continuous spark lives.
const SPARK_LIFETIME: float = 0.36
## Seconds a burst spark lives.
const BURST_LIFETIME: float = 0.45
## Seconds a muzzle spark lives.
const MUZZLE_SPARK_LIFETIME: float = 0.11
## Seconds a steam puff lives.
const STEAM_LIFETIME: float = 1.1

const _RIBBON_SHADER: Shader = preload("res://rendering/vfx/time_arc/time_arc_ribbon.gdshader")
const _RIBBON_MIRROR_SHADER: Shader = preload(
	"res://rendering/vfx/time_arc/time_arc_ribbon_mirror.gdshader"
)
const _FLARE_SHADER: Shader = preload("res://rendering/vfx/time_arc/time_arc_flare.gdshader")
const _SPARK_SHADER: Shader = preload("res://rendering/vfx/time_arc/time_arc_spark.gdshader")
const _STEAM_SHADER: Shader = preload("res://rendering/vfx/time_arc/tool_spew_steam.gdshader")

static var _ribbon_material: ShaderMaterial = null
static var _ribbon_mirror_material: ShaderMaterial = null
static var _flare_material: ShaderMaterial = null
static var _spark_material: ShaderMaterial = null
static var _steam_material: ShaderMaterial = null
static var _flare_mesh: QuadMesh = null
static var _steam_mesh: QuadMesh = null
static var _spark_mesh: RibbonTrailMesh = null
static var _muzzle_spark_mesh: RibbonTrailMesh = null
static var _spark_process: ParticleProcessMaterial = null
static var _burst_process: ParticleProcessMaterial = null
static var _muzzle_spark_process: ParticleProcessMaterial = null
static var _steam_process: ParticleProcessMaterial = null


## Material of every bolt ribbon.
static func ribbon_material() -> ShaderMaterial:
	if _ribbon_material == null:
		_ribbon_material = _material(_RIBBON_SHADER)
	return _ribbon_material


## Material of every bolt's reflection on the floor.
static func ribbon_mirror_material() -> ShaderMaterial:
	if _ribbon_mirror_material == null:
		_ribbon_mirror_material = _material(_RIBBON_MIRROR_SHADER)
	return _ribbon_mirror_material


## Material of every contact and muzzle flare.
static func flare_material() -> ShaderMaterial:
	if _flare_material == null:
		_flare_material = _material(_FLARE_SHADER)
	return _flare_material


## Material of every spark trail.
static func spark_material() -> ShaderMaterial:
	if _spark_material == null:
		_spark_material = _material(_SPARK_SHADER)
	return _spark_material


## Material of every steam puff.
static func steam_material() -> ShaderMaterial:
	if _steam_material == null:
		_steam_material = _material(_STEAM_SHADER)
	return _steam_material


## Unit quad of the flares; the node's scale is the flare's diameter.
static func flare_mesh() -> QuadMesh:
	if _flare_mesh == null:
		_flare_mesh = QuadMesh.new()
		_flare_mesh.size = Vector2.ONE
		_flare_mesh.material = flare_material()
		# The shader moves the quad to face the camera; the box must hold it at any angle.
		_flare_mesh.custom_aabb = AABB(Vector3(-0.75, -0.75, -0.75), Vector3(1.5, 1.5, 1.5))
	return _flare_mesh


## Unit quad of the steam puffs; the particle's scale is the puff's diameter.
static func steam_mesh() -> QuadMesh:
	if _steam_mesh == null:
		_steam_mesh = QuadMesh.new()
		_steam_mesh.size = Vector2.ONE
		_steam_mesh.material = steam_material()
	return _steam_mesh


## Trail mesh of the contact sparks and bursts.
static func spark_mesh() -> RibbonTrailMesh:
	if _spark_mesh == null:
		_spark_mesh = _trail_mesh(0.014, SPARK_SECTIONS)
	return _spark_mesh


## Trail mesh of the sparks that crackle off the tool's muzzle (close to the camera: thinner).
static func muzzle_spark_mesh() -> RibbonTrailMesh:
	if _muzzle_spark_mesh == null:
		_muzzle_spark_mesh = _trail_mesh(0.0025, MUZZLE_SPARK_SECTIONS)
	return _muzzle_spark_mesh


## Process of the sparks that spray from the port while the arc is latched. They leave along
## the emitter's -Z, which [TimeArcContact] points back along the arc.
static func spark_process() -> ParticleProcessMaterial:
	if _spark_process == null:
		_spark_process = _spark_base(Vector2(0.9, 3.0), 72.0, 0.03)
	return _spark_process


## Process of the burst on contact and of the dying sparks on release.
static func burst_process() -> ParticleProcessMaterial:
	if _burst_process == null:
		_burst_process = _spark_base(Vector2(1.6, 4.8), 86.0, 0.04)
	return _burst_process


## Process of the sparks at the tool's muzzle.
static func muzzle_spark_process() -> ParticleProcessMaterial:
	if _muzzle_spark_process == null:
		_muzzle_spark_process = _spark_base(Vector2(0.4, 1.4), 80.0, 0.006)
		_muzzle_spark_process.gravity = Vector3(0.0, -3.0, 0.0)
	return _muzzle_spark_process


## Process of a steam puff: out along the vent's -Z, slowing, rising and swelling as it thins.
static func steam_process() -> ParticleProcessMaterial:
	if _steam_process == null:
		var process: ParticleProcessMaterial = ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = 0.012
		process.direction = Vector3(0.0, 0.0, -1.0)
		process.spread = 22.0
		process.initial_velocity_min = 0.35
		process.initial_velocity_max = 1.0
		process.gravity = Vector3(0.0, 0.35, 0.0)
		process.damping_min = 1.6
		process.damping_max = 2.6
		process.angle_min = 0.0
		process.angle_max = 360.0
		process.scale_min = 0.07
		process.scale_max = 0.13
		process.scale_curve = _curve_texture(
			[Vector2(0.0, 0.25), Vector2(0.25, 0.7), Vector2(1.0, 1.0)]
		)
		process.color_ramp = _gradient_texture(
			[0.0, 0.12, 0.45, 1.0],
			[Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)]
		)
		_steam_process = process
	return _steam_process


static func _material(shader: Shader) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	return material


static func _trail_mesh(width: float, sections: int) -> RibbonTrailMesh:
	var mesh: RibbonTrailMesh = RibbonTrailMesh.new()
	mesh.shape = RibbonTrailMesh.SHAPE_CROSS
	mesh.size = width
	mesh.sections = sections
	mesh.section_length = 0.05
	mesh.section_segments = 1
	mesh.material = spark_material()
	return mesh


## Sparks: [param speed] is (slowest, fastest) in metres per second, [param spread] the half
## angle of the cone in degrees, [param radius] the size of the emission sphere in metres.
static func _spark_base(speed: Vector2, spread: float, radius: float) -> ParticleProcessMaterial:
	var process: ParticleProcessMaterial = ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = radius
	process.direction = Vector3(0.0, 0.0, -1.0)
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	# Gravity and drag bend the streaks and stop them short: a spark is a hot grain, not a ray.
	process.gravity = Vector3(0.0, -9.8, 0.0)
	process.damping_min = 2.5
	process.damping_max = 5.5
	process.scale_min = 0.55
	process.scale_max = 1.25
	process.lifetime_randomness = 0.55
	# Red is the heat the spark shader turns into white; alpha is the brightness.
	process.color_ramp = _gradient_texture(
		[0.0, 0.3, 1.0], [Color(1, 1, 1, 1), Color(0.35, 0.35, 0.35, 0.8), Color(0, 0, 0, 0)]
	)
	return process


static func _gradient_texture(offsets: Array[float], colors: Array[Color]) -> GradientTexture1D:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	var texture: GradientTexture1D = GradientTexture1D.new()
	texture.gradient = gradient
	texture.width = 64
	return texture


static func _curve_texture(points: Array[Vector2]) -> CurveTexture:
	var curve: Curve = Curve.new()
	for point: Vector2 in points:
		curve.add_point(point)
	var texture: CurveTexture = CurveTexture.new()
	texture.curve = curve
	texture.width = 64
	return texture
