extends Node3D
## Look-development view of the rendering effects inside the lookdev chamber: the afterimage of
## a fallen cabinet at a younger age (standing), impact flashes on two ports, an object struck
## off the register, the chamber's live conduit and frozen dust, and a glow chart.
##
## The glow chart holds stand-ins for what the glow of the environments is tuned against
## (rendering/environments/README.md): two arcs with the layers, HDR energies, roll-off and
## on-screen width limit of the TimeArc ribbon (rendering/vfx/time_arc/time_arc_ribbon.gdshaderinc
## on wave/time-arc: core 3.3, coloured glow 2.0, haze 0.16, emission limit 2.3, at most 26 px
## half width at 1080 lines) and a strip of barcode bars at the energy of the level display of
## the T-01 (entities/t01_tool/art/barcode.gdshader on wave/t01-art: 4.2). They are test
## geometry only: the real arc is TimeArc (owner decision C22) and the real strips belong to
## the T-01 model.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const ROOM: PackedScene = preload("res://tests/visual/scenes/lookdev_room.tscn")
const FallingCabinet := preload("res://tests/visual/scenes/lookdev_falling_cabinet.gd")
## HDR emission of the stand-in arc: core, coloured glow, outer haze (TimeArc ribbon defaults).
const ARC_ENERGY: Vector3 = Vector3(3.3, 2.0, 0.16)
## Half width of the stand-in arc ribbon out to the edge of its haze, metres.
const ARC_HALF_WIDTH: float = 0.07
## Widest half width of the ribbon on screen, in pixels of a 1080-line image.
const ARC_MAX_HALF_WIDTH_PX: float = 26.0
## HDR emission of a lit barcode bar.
const STRIP_ENERGY: float = 4.2
## Where the muzzle of the T-01 sits in camera space.
const MUZZLE: Vector3 = Vector3(0.2, -0.19, -0.62)
## Where the barcode strip of the T-01 sits in camera space.
const STRIP: Vector3 = Vector3(0.3, -0.2, -0.5)

const _ARC_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 energy = vec3(3.3, 2.0, 0.16);
uniform float core_radius = 0.055;
uniform float glow_radius = 0.36;
uniform float core_whiteness = 0.5;
uniform float halo_saturation = 2.5;
uniform float emission_limit = 2.3;
instance uniform vec4 arc_color : source_color = vec4(0.404, 0.729, 1.0, 1.0);
void fragment() {
	float d = abs(UV.x * 2.0 - 1.0);
	float edge = 1.0 - d;
	float ends = smoothstep(0.0, 0.04, UV.y) * smoothstep(1.0, 0.96, UV.y);
	float flicker = 0.85 + 0.15 * sin(TIME * 47.0 + UV.y * 31.0);
	float core = 1.0 - smoothstep(core_radius * 0.6, core_radius * 1.4, d);
	float glow = exp(-(d * d) / (glow_radius * glow_radius)) * edge;
	float haze = edge * edge;
	vec3 hot = mix(arc_color.rgb, vec3(1.0), core_whiteness);
	float grey = dot(arc_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 deep = max(mix(vec3(grey), arc_color.rgb, halo_saturation), vec3(0.0));
	vec3 light = (hot * core * energy.x + deep * (glow * energy.y + haze * energy.z))
			* ends * flicker;
	float peak = max(light.r, max(light.g, light.b));
	ALBEDO = light * emission_limit / (emission_limit + peak);
}
"""

const _STRIP_SHADER: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform float energy = 4.0;
uniform vec3 past_color : source_color = vec3(0.404, 0.729, 1.0);
uniform vec3 future_color : source_color = vec3(1.0, 0.651, 0.349);
void fragment() {
	float bars = step(0.4, fract(UV.x * 44.0));
	float frame = step(0.14, UV.y) * step(UV.y, 0.86);
	float past = step(0.03, UV.x) * step(UV.x, 0.3);
	float spent = step(0.3, UV.x) * step(UV.x, 0.47);
	float future = step(0.53, UV.x) * step(UV.x, 0.97);
	vec3 lit = (past_color * past + future_color * future) * energy;
	ALBEDO = vec3(0.012) + (lit + vec3(0.05) * spent) * bars * frame;
}
"""

## The camera: 0 the glow chart (arcs, strips, flashes), 1 the afterimage and the struck-off
## object without the chart.
@export_range(0, 1, 1) var view: int = 0
## Seconds between two impact flashes on a port.
@export var flash_period: float = 1.0
## Seconds before the first flash.
@export var flash_offset: float = 0.38

var _room: Node3D
var _camera: Camera3D
var _flashes: Array[ImpactFlash] = []
var _ports: Array[Node3D] = []
var _next_flash: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	_room = ROOM.instantiate() as Node3D
	add_child(_room)
	_camera = _room.get_node(^"Camera") as Camera3D
	_camera.fov = 58.0
	_camera.look_at_from_position(Vector3(-0.75, 1.5, 0.45), Vector3(-1.15, 1.12, -2.2))
	_next_flash = flash_offset
	_ports = [
		_room.get_node(^"Props/Level2/PortFitting") as Node3D,
		_room.get_node(^"Props/Level3/PortFitting") as Node3D,
	]
	if view == 0:
		_build_glow_chart()
	else:
		_camera.fov = 50.0
		_camera.look_at_from_position(Vector3(0.35, 1.45, 0.75), Vector3(0.75, 0.85, -1.9))
	_build_afterimage()
	var struck: ChromaDriver = _room.get_node(^"Props/Level4/ChromaDriver") as ChromaDriver
	struck.set_struck_off(true)


func _process(delta: float) -> void:
	_time += delta
	if _time < _next_flash:
		return
	_next_flash += flash_period
	for i: int in _flashes.size():
		_flashes[i].flash(_port_point(i), i == 0)


func _port_point(index: int) -> Vector3:
	return _ports[index].global_transform * Vector3(0.0, 0.0, 0.065)


func _build_glow_chart() -> void:
	var arc_shader: Shader = Shader.new()
	arc_shader.code = _ARC_SHADER
	var arc_material: ShaderMaterial = ShaderMaterial.new()
	arc_material.shader = arc_shader
	arc_material.set_shader_parameter(&"energy", ARC_ENERGY)
	var muzzle: Vector3 = _camera.global_transform * MUZZLE
	for i: int in 2:
		var past: bool = i == 0
		var arc: MeshInstance3D = MeshInstance3D.new()
		arc.name = "ArcStandIn%d" % i
		arc.mesh = _ribbon(muzzle + Vector3(0.0, 0.03 * float(i), 0.0), _port_point(i), 11 + i)
		arc.material_override = arc_material
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(arc)
		arc.set_instance_shader_parameter(&"arc_color", RenderGlobals.side_color(past))
		var flash: ImpactFlash = ImpactFlash.new()
		flash.name = "Flash%d" % i
		add_child(flash)
		_flashes.append(flash)
	var strip_shader: Shader = Shader.new()
	strip_shader.code = _STRIP_SHADER
	var strip_material: ShaderMaterial = ShaderMaterial.new()
	strip_material.shader = strip_shader
	strip_material.set_shader_parameter(&"energy", STRIP_ENERGY)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.2, 0.034)
	var strip: MeshInstance3D = MeshInstance3D.new()
	strip.name = "StripStandIn"
	strip.mesh = quad
	strip.material_override = strip_material
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)
	var tilt: Basis = Basis.from_euler(Vector3(deg_to_rad(-52.0), deg_to_rad(24.0), 0.0))
	strip.global_transform = _camera.global_transform * Transform3D(tilt, STRIP)


## A camera-facing ribbon from [param from] to [param to] with a jagged path, UV.x across and
## UV.y along it.
func _ribbon(from: Vector3, to: Vector3, path_seed: int) -> ArrayMesh:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = path_seed
	var segments: int = 28
	var along: Vector3 = (to - from).normalized()
	var side: Vector3 = along.cross(Vector3.UP).normalized()
	var lift: Vector3 = side.cross(along).normalized()
	var points: PackedVector3Array = []
	for i: int in segments + 1:
		var t: float = float(i) / float(segments)
		var envelope: float = sin(t * PI) * 0.09
		var offset: Vector3 = side * random.randf_range(-1.0, 1.0) * envelope
		offset += lift * random.randf_range(-1.0, 1.0) * envelope
		points.append(from.lerp(to, t) + offset)
	var vertices: PackedVector3Array = []
	var uvs: PackedVector2Array = []
	var indices: PackedInt32Array = []
	var eye: Vector3 = _camera.global_position
	for i: int in points.size():
		var tangent: Vector3 = points[mini(i + 1, segments)] - points[maxi(i - 1, 0)]
		var metres_per_pixel: float = (
			2.0 * eye.distance_to(points[i]) * tan(deg_to_rad(_camera.fov) * 0.5) / 1080.0
		)
		var half_width: float = minf(ARC_HALF_WIDTH, ARC_MAX_HALF_WIDTH_PX * metres_per_pixel)
		var across: Vector3 = tangent.cross(eye - points[i]).normalized() * half_width
		var t: float = float(i) / float(segments)
		vertices.append(points[i] - across)
		vertices.append(points[i] + across)
		uvs.append(Vector2(0.0, t))
		uvs.append(Vector2(1.0, t))
		if i < segments:
			var base: int = i * 2
			indices.append_array(
				PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
			)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A fallen cabinet and the afterimage of what rewinding a year would give: the same cabinet
## standing (the first puzzle of the game). Blue rim: the target is younger than the prop.
func _build_afterimage() -> void:
	var stage: StageRoot = PropFactory.stage()
	add_child(stage)
	var prop: TemporalProp = PropFactory.prop(
		"FallenCabinet", &"fallen_cabinet", "22y", FallingCabinet
	)
	var placeholder: Node = PropFactory.mesh_of(prop)
	prop.remove_child(placeholder)
	placeholder.free()
	prop.call(&"build")
	prop.position = Vector3(1.05, 0.0, -1.7)
	prop.rotation = Vector3(0.0, -0.45, 0.0)
	stage.add_child(prop)
	var afterimage: TimeAfterimage = TimeAfterimage.new()
	afterimage.name = "Afterimage"
	stage.add_child(afterimage)
	afterimage.show_for(prop, TimeUnits.parse("21y"))
