class_name TimeArc
extends Node3D
## The coupling and transfer effect of the T-01 (C22): a crackling electric arc that whips out
## of the tool's muzzle, latches on a target's port and carries time along it. Blue for the
## past side, orange for the future side: the loudest thing in a black-and-white world.
##
## Use one node per side. It may sit anywhere in the scene; everything it draws is placed in
## world space every frame.
## [codeblock]
## arc.attach(muzzle_marker, port_marker, TimeArc.TimeSide.PAST)   # whips out, then holds
## arc.set_transferring(true)                                  # while time is moving
## arc.release()                                               # snaps back and fades
## [/codeblock]
## The arc draws nothing while idle and stops processing. The signals are the hooks for
## sound: this module ships no audio.
##
## Cost per arc: one ribbon of [constant TimeArcRibbon.VERTICES] vertices in one draw call
## (a second one for its reflection when [member floor_reflection] is above 0), two flare
## quads, the particles of [TimeArcContact] and up to two [OmniLight3D] without shadows.
## Every material, particle process and mesh except the ribbon's own vertex buffer is shared
## by all arcs ([TimeArcAssets]); a new bolt is two buffer uploads from the shared
## [TimeArcBoltPool], with no allocation.

## The tip reached the port.
signal latched(side: int)
## A bolt that crackles harder than most was seeded. [param strength] is
## [constant PEAK_STRENGTH]..1; expect about seven a second while latched.
signal crackle_peak(side: int, strength: float)
## A transfer pulse reached the end of the bolt: the tool on the past side, the target on the
## future side.
signal transfer_pulse(side: int)
## The arc let go (at the start of the snap back).
signal released(side: int)

## Which way time flows through the arc. Values match the [code]side[/code] argument of
## [method attach].
enum TimeSide {
	PAST = 0,  ## The target is rewound: time flows from the port into the tool. Blue.
	FUTURE = 1,  ## The target is advanced: time flows from the tool into the port. Orange.
}

## Colour of the past side (#67BAFF).
const PAST_COLOR: Color = Color(0.404, 0.729, 1.0)
## Colour of the future side (#FFA659).
const FUTURE_COLOR: Color = Color(1.0, 0.651, 0.349)
## A bolt at least this strong emits [signal crackle_peak].
const PEAK_STRENGTH: float = 0.7
## How much further the bolt bows at the start of the whip, as a share of [member bow].
const WHIP_BOW: float = 1.6
## Diameter of the flare on the muzzle in metres.
const MUZZLE_FLARE_METRES: float = 0.11
## The bolt's own light rides on the bolt, this share of the way from the muzzle to the port,
## so the floor under the arc is lit by the arc and not only by its two ends.
const BOLT_LIGHT_ALONG: float = 0.38
## Energy of the bolt's light while held, and its reach as a share of the arc's length with
## its bounds in metres. A light whose sphere holds the camera is paid for on every pixel of
## the screen, so the reach stays as short as the look allows.
const BOLT_LIGHT_ENERGY: float = 1.5
const BOLT_LIGHT_REACH: float = 0.5
const BOLT_LIGHT_RANGE_MIN: float = 0.8
const BOLT_LIGHT_RANGE_MAX: float = 1.7
## Share of a light's energy that shows as a mirrored highlight. None: a point light mirrored
## in a polished floor is a round white blob that reads as a lamp, not as light from a bolt
## (measured: still a hot spot at 0.03 on a floor of roughness 0.18). What the floor mirrors
## is the bolt itself, see [member floor_reflection].
const LIGHT_SPECULAR: float = 0.0

const _ARC_COLOR: StringName = &"arc_color"
const _ARC_SHAPE: StringName = &"arc_shape"
const _ARC_ANIM: StringName = &"arc_anim"
const _ARC_FIT: StringName = &"arc_fit"
const _FLARE_COLOR: StringName = &"flare_color"
const _FLARE_ANIM: StringName = &"flare_anim"

## Shape of the bolts. Null uses the default style every arc shares.
@export var style: TimeArcBoltStyle = null
## Fixes every random choice of this arc. Two arcs with the same seed crackle alike.
@export var arc_seed: int = 1
## Scales the width of the ribbon.
@export_range(0.25, 4.0) var width_scale: float = 1.0
## How far the middle of the arc bows towards the camera, as a share of its length.
@export_range(0.0, 0.3) var bow: float = 0.075
## Cap of the bow in metres.
@export_range(0.0, 2.0) var bow_max_metres: float = 0.4
## Sparks, flare and light on the port.
@export var contact_effects: bool = true
## Light in the side's colour that rides on the bolt, a third of the way out from the muzzle:
## it lights the floor under the arc and makes the tool glint. (The name is historical.)
@export var muzzle_light: bool = true
## Brightness of the bolt's reflection on the floor, 0 (none, nothing is drawn) to 1. The
## reflection is the bolt drawn again, mirrored about [member floor_height] and laid on the
## floor where the eye sees it, so whatever stands on the floor covers it. About 0.2 suits a
## polished floor.
@export_range(0.0, 1.0) var floor_reflection: float = 0.0
## Height of the floor under the arc in the world, in metres, for [member floor_reflection].
@export var floor_height: float = 0.0
## Render layers of everything the arc draws.
@export_flags_3d_render var visual_layers: int = 1
## Render layers the arc's lights reach.
@export_flags_3d_render var light_cull_mask: int = 0xFFFFF

var _timeline: TimeArcTimeline = TimeArcTimeline.new()
var _ribbon: TimeArcRibbon = TimeArcRibbon.new()
var _ribbon_instance: MeshInstance3D = MeshInstance3D.new()
var _mirror_instance: MeshInstance3D = MeshInstance3D.new()
var _muzzle_flare: MeshInstance3D = MeshInstance3D.new()
var _muzzle_lamp: OmniLight3D = OmniLight3D.new()
var _contact: TimeArcContact = TimeArcContact.new()
var _pool: TimeArcBoltPool = null
var _from: Node3D = null
var _to: Node3D = null
var _side: TimeSide = TimeSide.PAST
var _color: Color = PAST_COLOR
var _attach_count: int = 0
var _roll: float = 0.0
var _shown_transfer: bool = false
var _shown_variant: int = -1


func _init() -> void:
	# Everything here is placed in _process, so it must not be interpolated between physics
	# ticks; and it runs late, after the player and the tool moved this frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100
	_ribbon_instance.name = "Ribbon"
	_ribbon_instance.mesh = _ribbon.mesh
	_ribbon_instance.material_override = TimeArcAssets.ribbon_material()
	_mirror_instance.name = "FloorReflection"
	_mirror_instance.mesh = _ribbon.mesh
	_mirror_instance.material_override = TimeArcAssets.ribbon_mirror_material()
	_muzzle_flare.name = "MuzzleFlare"
	_muzzle_flare.mesh = TimeArcAssets.flare_mesh()
	_muzzle_lamp.name = "BoltLight"
	_muzzle_lamp.omni_range = BOLT_LIGHT_RANGE_MAX
	_muzzle_lamp.omni_attenuation = 1.3
	_muzzle_lamp.light_specular = LIGHT_SPECULAR
	_muzzle_lamp.shadow_enabled = false
	_muzzle_lamp.light_bake_mode = Light3D.BAKE_DISABLED
	_contact.name = "Contact"
	var parts: Array[Node3D] = [
		_ribbon_instance, _mirror_instance, _muzzle_flare, _muzzle_lamp, _contact
	]
	for part: Node3D in parts:
		part.top_level = true
		part.visible = false
		add_child(part)
	var drawn: Array[GeometryInstance3D] = [_ribbon_instance, _mirror_instance, _muzzle_flare]
	for instance: GeometryInstance3D in drawn:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_process(false)


func _ready() -> void:
	# Builds the shared pool now, at load, instead of on the first attach.
	_pool = TimeArcBoltPool.for_style(style)
	_apply_layers()
	# The engine switches processing on when a node with _process becomes ready.
	set_process(is_live())


func _process(delta: float) -> void:
	step(delta)


## Whips the arc from [param from_node] (the muzzle) to [param to_node] (the target's port)
## and holds it there. [param side] is 0 for the past (blue) and 1 for the future (orange),
## see [enum TimeSide]. Both nodes must be in the tree; the arc follows them. Calling it again
## with the same arguments while the arc is live does nothing; anything else starts a new
## whip.
func attach(from_node: Node3D, to_node: Node3D, side: int) -> void:
	if not _usable(from_node) or not _usable(to_node):
		push_warning("TimeArc.attach: both nodes must be valid and inside the tree")
		return
	var new_side: TimeSide = TimeSide.FUTURE if side == TimeSide.FUTURE else TimeSide.PAST
	if is_attached() and from_node == _from and to_node == _to and new_side == _side:
		return
	if _pool == null or _pool.style != _style():
		_pool = TimeArcBoltPool.for_style(style)
	_from = from_node
	_to = to_node
	_side = new_side
	_color = color_of(new_side)
	_attach_count += 1
	_shown_variant = -1
	_apply_layers()
	_contact.stop()
	_contact.set_look(_color, _unit(arc_seed * 31 + _attach_count))
	_timeline.begin(arc_seed * 7919 + _attach_count)
	# Nothing of an earlier arc stays on screen; the first step draws the new one.
	_ribbon_instance.visible = false
	_mirror_instance.visible = false
	_muzzle_flare.visible = false
	_muzzle_lamp.visible = false
	set_process(true)


## Switches the transfer look on or off: thicker, brighter, more branches, and pulses that
## run the way time flows. Asked for during the whip, it starts on contact.
func set_transferring(active: bool) -> void:
	if _timeline.is_active():
		_timeline.set_transferring(active)


## Lets go: the arc snaps back to the muzzle and fades in about 120 ms, with a few dying
## sparks at the port. Does nothing when the arc is idle or already letting go.
func release() -> void:
	if not is_attached():
		return
	var touching: bool = _timeline.state != TimeArcTimeline.State.LATCHING
	_timeline.release()
	if contact_effects and touching:
		_contact.fizzle()
	else:
		_contact.stop()
	released.emit(_side)


## Removes the arc at once, with no release and no signal.
func cut() -> void:
	_timeline.cut()
	_hide()


## True from [method attach] until [method release] or [method cut].
func is_attached() -> bool:
	return _timeline.is_active() and _timeline.state != TimeArcTimeline.State.RELEASE


## True while anything is drawn, the fading release included.
func is_live() -> bool:
	return _timeline.is_active()


## Current state.
func state() -> TimeArcTimeline.State:
	return _timeline.state


## The side given to the last [method attach].
func current_side() -> TimeSide:
	return _side


## The timing of the arc (read-only for callers; tests and tools inspect it).
func timeline() -> TimeArcTimeline:
	return _timeline


## The node that draws the bolt (for tests).
func ribbon_instance() -> MeshInstance3D:
	return _ribbon_instance


## The node that draws the bolt's reflection on the floor (for tests).
func mirror_instance() -> MeshInstance3D:
	return _mirror_instance


## The light that rides on the bolt (for tests).
func bolt_light() -> OmniLight3D:
	return _muzzle_lamp


## The effects on the port (for tests).
func contact() -> TimeArcContact:
	return _contact


## Moves the arc [param delta] seconds on. [method Node._process] calls it; call it yourself
## only where frames must be exact (tests, captures) after [code]set_process(false)[/code].
func step(delta: float) -> void:
	if not _timeline.is_active():
		_hide()
		return
	if not _usable(_from) or not _usable(_to):
		cut()
		return
	var events: int = _timeline.advance(delta)
	if events & TimeArcTimeline.EVENT_ENDED:
		_hide()
		return
	if events & TimeArcTimeline.EVENT_RESEED:
		_show_bolt()
		if _timeline.strength >= PEAK_STRENGTH and is_attached():
			crackle_peak.emit(_side, _timeline.strength)
	if events & TimeArcTimeline.EVENT_LATCHED:
		if contact_effects:
			_contact.strike()
		latched.emit(_side)
	if events & TimeArcTimeline.EVENT_PULSE:
		transfer_pulse.emit(_side)
	_place()


## The colour of [param side]: [constant PAST_COLOR] or [constant FUTURE_COLOR].
static func color_of(side: int) -> Color:
	return FUTURE_COLOR if side == TimeSide.FUTURE else PAST_COLOR


## Uploads the pooled bolt the timeline's seed picks.
func _show_bolt() -> void:
	var bolt_seed: int = _timeline.bolt_seed
	var transfer: bool = _timeline.charge >= 0.5
	var variant: int = bolt_seed % TimeArcBoltPool.VARIANTS
	if variant == _shown_variant and transfer == _shown_transfer:
		# Never the same bolt twice in a row: the crackle must not stall.
		variant = (variant + 1) % TimeArcBoltPool.VARIANTS
	_shown_variant = variant
	_shown_transfer = transfer
	_roll = float((bolt_seed >> 8) & 0xFFFF) / 65536.0 * TAU
	_ribbon.show_encoded(
		_pool.positions_of(transfer, variant), _pool.attributes_of(transfer, variant)
	)


## Puts the ribbon, the flares, the lights and the contact where the muzzle and the port are
## now, and sets what the shaders need for this frame.
func _place() -> void:
	var from: Vector3 = _from.get_global_transform_interpolated().origin
	var to: Vector3 = _to.get_global_transform_interpolated().origin
	var tip: Vector3 = from.lerp(to, _timeline.reach)
	var length: float = maxf(from.distance_to(tip), TimeArcBolt.MIN_LENGTH)
	var energy: float = _timeline.energy
	var charge: float = _timeline.charge
	var tick: float = _timeline.flicker_tick
	var bolt_style: TimeArcBoltStyle = _pool.style
	var axes: Basis = TimeArcBolt.frame_basis(from, tip)
	var frame: Transform3D = Transform3D(axes.scaled(Vector3(length, length, length)), from)
	var bend: Vector2 = _bow_in_frame(axes, from, tip, length)
	var color: Color = Color(_color.r, _color.g, _color.b, energy)
	var shape: Vector4 = Vector4(bend.x, bend.y, width_scale, charge)
	# Pulses run the way time flows: out of a past target, into a future one.
	var flow: float = 1.0 if _side == TimeSide.FUTURE else -1.0
	var anim: Vector4 = Vector4(_timeline.pulse_phase * flow, tick, _roll, flow)
	var fit: Vector4 = Vector4(
		bolt_style.lateral_fit(length), bolt_style.grip_fit(length), floor_height, floor_reflection
	)
	_ribbon_instance.visible = true
	_ribbon_instance.global_transform = frame
	_set_ribbon_parameters(_ribbon_instance, color, shape, anim, fit)
	_mirror_instance.visible = floor_reflection > 0.0
	if _mirror_instance.visible:
		# The same bolt, upside down under the floor.
		_mirror_instance.global_transform = _mirrored(frame, floor_height)
		_set_ribbon_parameters(_mirror_instance, color, shape, anim, fit)
	_place_muzzle(from, energy, tick)
	_place_bolt_light(axes, from, tip, bend, energy, charge, tick)
	_place_contact(from, to, energy, charge, tick)


func _place_muzzle(from: Vector3, energy: float, tick: float) -> void:
	var size: float = MUZZLE_FLARE_METRES * (0.75 + 0.25 * energy)
	_muzzle_flare.visible = true
	_muzzle_flare.global_transform = Transform3D(Basis.from_scale(Vector3(size, size, size)), from)
	_muzzle_flare.set_instance_shader_parameter(
		_FLARE_COLOR, Color(_color.r, _color.g, _color.b, energy * 0.55)
	)
	_muzzle_flare.set_instance_shader_parameter(_FLARE_ANIM, Vector4(tick, 0.37, 0.0, 0.0))


## Puts the bolt's light on the bowed arc and lets it stutter with the bolt.
# gdlint:ignore=function-arguments-number
func _place_bolt_light(
	frame: Basis,
	from: Vector3,
	tip: Vector3,
	bend: Vector2,
	energy: float,
	charge: float,
	tick: float
) -> void:
	_muzzle_lamp.visible = muzzle_light
	if not muzzle_light:
		return
	var length: float = from.distance_to(tip)
	var bulge: float = 4.0 * BOLT_LIGHT_ALONG * (1.0 - BOLT_LIGHT_ALONG) * length
	_muzzle_lamp.global_position = (
		from.lerp(tip, BOLT_LIGHT_ALONG) + (frame.y * bend.x + frame.z * bend.y) * bulge
	)
	_muzzle_lamp.omni_range = clampf(
		length * BOLT_LIGHT_REACH, BOLT_LIGHT_RANGE_MIN, BOLT_LIGHT_RANGE_MAX
	)
	_muzzle_lamp.light_color = _color
	var stutter: float = 0.8 + 0.2 * sin(floorf(tick) * 7.13 + _roll)
	_muzzle_lamp.light_energy = BOLT_LIGHT_ENERGY * energy * stutter * (1.0 + 0.3 * charge)


func _place_contact(from: Vector3, to: Vector3, energy: float, charge: float, tick: float) -> void:
	var touching: bool = (
		contact_effects
		and _timeline.state != TimeArcTimeline.State.LATCHING
		and _timeline.state != TimeArcTimeline.State.RELEASE
	)
	_contact.visible = contact_effects
	if not touching:
		return
	var back: Vector3 = from - to
	if back.length_squared() < 1e-8:
		back = Vector3.BACK
	# -Z of the contact points back along the arc: sparks spray towards the tool.
	var facing: Basis = Basis.looking_at(back, _up_for(back))
	_contact.global_transform = Transform3D(facing, to)
	_contact.drive(energy, charge, tick, _timeline.flash)


## The bow of the arc in its own frame, as a share of its length: towards the camera, so the
## bolt reads as a curve in first person instead of a line seen end on.
func _bow_in_frame(frame: Basis, from: Vector3, tip: Vector3, length: float) -> Vector2:
	var amount: float = minf(bow, bow_max_metres / length) * (1.0 + WHIP_BOW * _timeline.whip)
	if amount <= 0.0:
		return Vector2.ZERO
	var pull: Vector3 = frame.z
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		var to_camera: Vector3 = camera.global_position - (from + tip) * 0.5
		var sideways: Vector3 = to_camera - frame.x * frame.x.dot(to_camera)
		# A little of the frame's own up keeps the direction steady when the camera looks
		# straight down the arc.
		pull = (sideways + frame.z * (0.05 * length)).normalized()
	return Vector2(pull.dot(frame.y), pull.dot(frame.z)) * amount


func _hide() -> void:
	_ribbon_instance.visible = false
	_mirror_instance.visible = false
	_muzzle_flare.visible = false
	_muzzle_lamp.visible = false
	_contact.stop()
	set_process(false)


func _apply_layers() -> void:
	_ribbon_instance.layers = visual_layers
	_mirror_instance.layers = visual_layers
	_muzzle_flare.layers = visual_layers
	_muzzle_lamp.light_cull_mask = light_cull_mask
	_contact.set_layers(visual_layers, light_cull_mask)


func _set_ribbon_parameters(
	instance: MeshInstance3D, color: Color, shape: Vector4, anim: Vector4, fit: Vector4
) -> void:
	instance.set_instance_shader_parameter(_ARC_COLOR, color)
	instance.set_instance_shader_parameter(_ARC_SHAPE, shape)
	instance.set_instance_shader_parameter(_ARC_ANIM, anim)
	instance.set_instance_shader_parameter(_ARC_FIT, fit)


## [param frame] mirrored about the horizontal plane at [param height].
static func _mirrored(frame: Transform3D, height: float) -> Transform3D:
	var flip: Transform3D = Transform3D(
		Basis.from_scale(Vector3(1.0, -1.0, 1.0)), Vector3(0.0, 2.0 * height, 0.0)
	)
	return flip * frame


func _style() -> TimeArcBoltStyle:
	return style if style != null else TimeArcBoltPool.default_style()


## True for a node that still exists and is in the tree. Takes a Variant because a freed node
## cannot be passed as a typed argument.
static func _usable(node: Variant) -> bool:
	if not is_instance_valid(node):
		return false
	var live: Node3D = node
	return live.is_inside_tree()


static func _up_for(direction: Vector3) -> Vector3:
	return Vector3.RIGHT if absf(direction.normalized().y) > 0.98 else Vector3.UP


## A number in [0, 1) from [param value], the same on every run.
static func _unit(value: int) -> float:
	return float(posmod(value * 2654435761, 65536)) / 65536.0
