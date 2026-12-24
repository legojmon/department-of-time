class_name TimeArcContact
extends Node3D
## What a [TimeArc] does to the port it latches on: a flickering flare on the brass, sparks
## that spray back along the bolt, a burst on contact and a few dying sparks on release, and a
## small light in the side's colour that spills on the floor and the nearby surfaces.
##
## The owner places the node on the port with -Z pointing back along the arc and calls
## [method drive] every frame. Budget: [constant TimeArcAssets.SPARK_AMOUNT] continuous and
## [constant TimeArcAssets.BURST_AMOUNT] burst particles with 4 trail sections each, one
## flare quad and one [OmniLight3D] without shadows.

## Diameter of the flare in metres while the arc is held, and what the contact flash adds at
## its peak. The flare has a real size, so it shrinks with distance and never hides the
## object the port is on: the player has to watch that object change.
const FLARE_METRES: float = 0.26
const FLARE_FLASH_METRES: float = 0.24
## Brightness of the flare while held, and what the contact flash adds at its peak.
const FLARE_HELD: float = 0.34
const FLARE_FLASH: float = 0.7
## Metres the flare sits off the port, back along the arc: in front of the brass, not over
## the object.
const FLARE_STANDOFF: float = 0.05
## Energy of the light at brightness 1.
const LIGHT_ENERGY: float = 1.3
## Reach of the light in metres.
const LIGHT_RANGE: float = 2.4
## Metres the light sits off the port towards the muzzle, so it also lights the port's face.
const LIGHT_STANDOFF: float = 0.14
## Share of the sparks that keep spraying while the arc is only held.
const HELD_SPARK_RATIO: float = 0.45
## Share of the burst used for the dying sparks of a release.
const FIZZLE_RATIO: float = 0.3

const _FLARE_COLOR: StringName = &"flare_color"
const _FLARE_ANIM: StringName = &"flare_anim"
const _SPARK_COLOR: StringName = &"spark_color"

var _flare: MeshInstance3D = MeshInstance3D.new()
var _sparks: GPUParticles3D = GPUParticles3D.new()
var _burst: GPUParticles3D = GPUParticles3D.new()
var _light: OmniLight3D = OmniLight3D.new()
var _color: Color = Color.WHITE
var _phase: float = 0.0


func _init() -> void:
	_flare.name = "Flare"
	_flare.mesh = TimeArcAssets.flare_mesh()
	_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flare.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_flare.position = Vector3(0.0, 0.0, -FLARE_STANDOFF)
	_flare.visible = false
	add_child(_flare)
	_configure_emitter(_sparks, "Sparks", TimeArcAssets.SPARK_AMOUNT, TimeArcAssets.SPARK_LIFETIME)
	_sparks.process_material = TimeArcAssets.spark_process()
	_sparks.trail_lifetime = 0.06
	add_child(_sparks)
	_configure_emitter(_burst, "Burst", TimeArcAssets.BURST_AMOUNT, TimeArcAssets.BURST_LIFETIME)
	_burst.process_material = TimeArcAssets.burst_process()
	_burst.trail_lifetime = 0.07
	_burst.one_shot = true
	_burst.explosiveness = 0.94
	add_child(_burst)
	_light.name = "Light"
	_light.position = Vector3(0.0, 0.0, -LIGHT_STANDOFF)
	_light.omni_range = LIGHT_RANGE
	_light.omni_attenuation = 1.2
	_light.light_specular = TimeArc.LIGHT_SPECULAR
	_light.shadow_enabled = false
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_light.light_energy = 0.0
	_light.visible = false
	add_child(_light)


## Sets the side's colour and the random phase of the flare's rays.
func set_look(color: Color, phase: float) -> void:
	_color = color
	_phase = phase
	_light.light_color = color
	_sparks.set_instance_shader_parameter(_SPARK_COLOR, color)
	_burst.set_instance_shader_parameter(_SPARK_COLOR, color)


## Sets the render layers of the flare and the sparks, and the layers the light reaches.
func set_layers(visual_layers: int, light_cull_mask: int) -> void:
	_flare.layers = visual_layers
	_sparks.layers = visual_layers
	_burst.layers = visual_layers
	_light.light_cull_mask = light_cull_mask


## Called every frame while the arc touches the port. [param brightness] is the arc's energy
## (0 off, 1 held, more in a flash or a transfer), [param charge] its charge, [param tick]
## its flicker tick and [param flash] the contact flash (1 on the frame the tip lands, fading
## after it).
func drive(brightness: float, charge: float, tick: float, flash: float = 0.0) -> void:
	var lit: bool = brightness > 0.01
	_flare.visible = lit
	_light.visible = lit
	_sparks.emitting = lit
	if not lit:
		return
	# The flare and the light stutter with the tick, like the bolt that feeds them.
	var stutter: float = 0.78 + 0.22 * sin(floorf(tick) * 12.9898 + _phase * 78.233)
	var level: float = brightness * stutter
	var size: float = FLARE_METRES * (0.85 + 0.15 * stutter) + FLARE_FLASH_METRES * flash
	var glare: float = (FLARE_HELD * (1.0 + 0.3 * charge) + FLARE_FLASH * flash) * stutter
	_flare.scale = Vector3(size, size, size)
	_flare.set_instance_shader_parameter(_FLARE_COLOR, Color(_color.r, _color.g, _color.b, glare))
	_flare.set_instance_shader_parameter(_FLARE_ANIM, Vector4(tick, _phase, 0.0, 0.0))
	_light.light_energy = LIGHT_ENERGY * level * (1.0 + 0.25 * charge)
	_sparks.amount_ratio = lerpf(HELD_SPARK_RATIO, 1.0, charge)


## The burst of sparks on contact.
func strike() -> void:
	_burst.amount_ratio = 1.0
	_burst.restart()


## A few dying sparks when the arc lets go; flare, light and spray go out.
func fizzle() -> void:
	_burst.amount_ratio = FIZZLE_RATIO
	_burst.restart()
	drive(0.0, 0.0, 0.0)


## Switches everything off at once. Sparks already in the air finish their flight.
func stop() -> void:
	drive(0.0, 0.0, 0.0)
	_burst.emitting = false


## Current energy of the light (for tests).
func light_energy() -> float:
	return _light.light_energy if _light.visible else 0.0


## The nodes that draw with a shared resource (for tests).
func drawn_nodes() -> Array[GeometryInstance3D]:
	return [_flare, _sparks, _burst]


static func _configure_emitter(
	emitter: GPUParticles3D, node_name: String, amount: int, lifetime: float
) -> void:
	emitter.name = node_name
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.emitting = false
	emitter.local_coords = false
	emitter.fixed_fps = 60
	emitter.trail_enabled = true
	emitter.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	emitter.draw_pass_1 = TimeArcAssets.spark_mesh()
	emitter.visibility_aabb = AABB(Vector3(-3.0, -3.0, -3.0), Vector3(6.0, 6.0, 6.0))
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
