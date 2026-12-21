class_name TimeArc
extends Node3D
## One crackling arc of time between a muzzle of the T-01 and a port (C22): the bolt mesh
## ([TimeArcRibbon] with [code]time_arc_ribbon.gdshader[/code]), a contact flare on the port, a
## small flare on the muzzle and a light that throws the side's colour on the room.
##
## The timing is [TimeArcTimeline]: [method latch] whips the tip out to the port, the arc
## crackles while held, [method set_transferring] thickens it and runs pulses along it, and
## [method release] snaps it back. Every frame the arc follows [member origin] (a node, the
## muzzle anchor as drawn on screen) and [member target_point] (set by its owner, the port of
## the vessel). The node itself stays at the world origin; the ribbon carries the bolt frame.

const RIBBON_SHADER: Shader = preload("res://rendering/vfx/time_arc/time_arc_ribbon.gdshader")
const FLARE_SHADER: Shader = preload("res://rendering/vfx/time_arc/time_arc_flare.gdshader")
## Diameter in metres of the port flare and of the muzzle flare.
const PORT_FLARE_M: float = 0.55
const MUZZLE_FLARE_M: float = 0.16
## Sag of the arc's middle as a share of its length (a live cable hangs a little).
const SAG: float = 0.05
## Light at the port at full brightness.
const LIGHT_ENERGY: float = 1.6

static var _ribbon_material: ShaderMaterial
static var _flare_material: ShaderMaterial

## Colour of the side (past blue or future orange).
@export var color: Color = Color("67BAFF")
## Shape of the bolts.
@export var style: TimeArcBoltStyle

## The node the arc leaves from.
var origin: Node3D
## Where the arc ends, in world space.
var target_point: Vector3 = Vector3.ZERO

var timeline: TimeArcTimeline = TimeArcTimeline.new()

var _bolt: TimeArcBolt = TimeArcBolt.new()
var _generator: TimeArcBoltGenerator = TimeArcBoltGenerator.new()
var _ribbon: TimeArcRibbon = TimeArcRibbon.new()
var _ribbon_instance: MeshInstance3D
var _port_flare: MeshInstance3D
var _muzzle_flare: MeshInstance3D
var _light: OmniLight3D
var _flicker_tick: float = 0.0
var _seed_counter: int = 0


func _ready() -> void:
	if style == null:
		style = TimeArcBoltStyle.new()
	top_level = true
	global_transform = Transform3D.IDENTITY
	_ribbon_instance = MeshInstance3D.new()
	_ribbon_instance.name = "Bolt"
	_ribbon_instance.mesh = _ribbon.mesh
	_ribbon_instance.material_override = _shared_ribbon_material()
	_ribbon_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ribbon_instance.top_level = true
	add_child(_ribbon_instance)
	_port_flare = _flare("PortFlare")
	_muzzle_flare = _flare("MuzzleFlare")
	_light = OmniLight3D.new()
	_light.name = "PortLight"
	_light.light_color = color
	_light.omni_range = 3.5
	_light.light_energy = 0.0
	_light.top_level = true
	add_child(_light)
	_hide()


func _process(delta: float) -> void:
	if not timeline.is_active():
		return
	var events: int = timeline.advance(delta)
	if events & TimeArcTimeline.EVENT_ENDED:
		_hide()
		return
	var from: Vector3 = origin.global_position if is_instance_valid(origin) else global_position
	var length: float = from.distance_to(target_point)
	if events & TimeArcTimeline.EVENT_RESEED:
		_generator.generate(_bolt, style, timeline.bolt_seed, length, timeline.charge)
		_ribbon.write(_bolt)
		_flicker_tick += 1.0
	var tip: Vector3 = from.lerp(target_point, timeline.reach)
	_ribbon_instance.global_transform = TimeArcBolt.frame_transform(from, tip)
	var frame: Basis = TimeArcBolt.frame_basis(from, tip)
	var sag: Vector2 = Vector2(Vector3.DOWN.dot(frame.y), Vector3.DOWN.dot(frame.z)) * SAG
	var energy: float = timeline.energy
	_ribbon_instance.visible = true
	_ribbon_instance.set_instance_shader_parameter(&"arc_color", Color(color, energy))
	_ribbon_instance.set_instance_shader_parameter(
		&"arc_shape", Vector4(sag.x, sag.y, 1.0 + 0.35 * timeline.charge, timeline.charge)
	)
	_ribbon_instance.set_instance_shader_parameter(
		&"arc_anim", Vector4(timeline.pulse_phase, _flicker_tick, 0.0, 0.0)
	)
	var touching: float = 1.0 if timeline.reach >= 0.98 else 0.0
	_place_flare(
		_port_flare,
		tip,
		PORT_FLARE_M * (0.7 + 0.6 * timeline.flash + 0.3 * timeline.charge),
		energy * touching
	)
	_place_flare(_muzzle_flare, from, MUZZLE_FLARE_M * (1.0 + 0.5 * timeline.charge), energy)
	_light.global_position = tip
	_light.light_color = color
	_light.light_energy = LIGHT_ENERGY * energy * (0.6 + 0.4 * touching)


## Whips a new arc out from [member origin] to [param point].
func latch(point: Vector3) -> void:
	target_point = point
	_seed_counter += 1
	timeline.begin(hash(Vector2i(get_instance_id(), _seed_counter)))


## Asks for the transfer look (thicker, brighter, pulses) or back to the held crackle.
func set_transferring(active: bool) -> void:
	timeline.set_transferring(active)


## Snaps the arc back to the muzzle.
func release() -> void:
	timeline.release()


## True while the arc shows (from the whip to the end of the release).
func is_active() -> bool:
	return timeline.is_active()


## True while the arc is whipping out, held or transferring (not releasing).
func is_holding() -> bool:
	return timeline.is_active() and timeline.state != TimeArcTimeline.State.RELEASE


func _hide() -> void:
	_ribbon_instance.visible = false
	_port_flare.visible = false
	_muzzle_flare.visible = false
	_light.light_energy = 0.0


func _flare(flare_name: String) -> MeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = flare_name
	instance.mesh = quad
	instance.material_override = _shared_flare_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.top_level = true
	instance.set_instance_shader_parameter(&"flare_anim", Vector4(0.0, randf(), 0.0, 0.0))
	add_child(instance)
	return instance


func _place_flare(flare: MeshInstance3D, at: Vector3, diameter: float, energy: float) -> void:
	flare.visible = energy > 0.01
	flare.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * diameter), at)
	flare.set_instance_shader_parameter(&"flare_color", Color(color, energy))
	flare.set_instance_shader_parameter(&"flare_anim", Vector4(_flicker_tick, 0.37, 0.0, 0.0))


static func _shared_ribbon_material() -> ShaderMaterial:
	if _ribbon_material == null:
		_ribbon_material = ShaderMaterial.new()
		_ribbon_material.shader = RIBBON_SHADER
	return _ribbon_material


static func _shared_flare_material() -> ShaderMaterial:
	if _flare_material == null:
		_flare_material = ShaderMaterial.new()
		_flare_material.shader = FLARE_SHADER
	return _flare_material
