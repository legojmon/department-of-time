class_name T01ArtRig
extends Node3D
## The T-01 hero model with everything on it that moves or lights up.
##
## Pure presentation: the rig knows nothing about vessels or transfers. The tool logic (T01Tool)
## and the effects drive it through this API:
## [codeblock]
## rig.set_level(T01ArtRig.Side.PAST, 0.6)      # barcode strip, 0..1
## rig.set_needle(0.8)                          # rear dial, 0..1, damped
## rig.set_tip_glow(T01ArtRig.Side.FUTURE, 1.0) # crystal charge, 0..1
## rig.set_transfer_active(true)                # rotor spins, needle trembles, strips flicker
## rig.play_latch(T01ArtRig.Side.PAST)          # a rod snaps onto its target
## rig.play_recoil()                            # kick when the link breaks or completes
## rig.muzzle(T01ArtRig.Side.PAST)              # Node3D at the crystal apex, -Z points out
## rig.vent(T01ArtRig.Vent.LEFT)                # Node3D on the side vents, -Z points out
## [/codeblock]
## Sides are plain ints so callers need not depend on this class: 0 = past (blue, lower rod,
## front strip), 1 = future (orange, upper rod, rear strip).
##
## The model is unregistered equipment: its textures are near monochrome. Only the two level
## strips and the two crystals carry colour. The printed dial face has its own material with a
## faint white instrument lamp, so the needle stays readable when the tool is in shadow.

## Which half of an exchange a part belongs to.
enum Side { PAST = 0, FUTURE = 1 }
## The two side vents (steam, sparks). Left is the wearer's left, the side the eye sees.
enum Vent { LEFT = 0, RIGHT = 1 }

## Render layer 3 `viewmodel`: drawn by the player camera only.
const VIEWMODEL_LAYER: int = 1 << 2
## Render layer 4 `body`: hidden from the player camera, visible to mirror cameras.
const BODY_LAYER: int = 1 << 3
## Colours of flowing time (docs/art/style-bible.md): past blue, future orange.
const SIDE_COLORS: Array[Color] = [Color("67baff"), Color("ffa659")]
## Needle travel either side of straight up, in radians (46 degrees, as printed on the dial).
const NEEDLE_SWEEP: float = 0.8029
## How far the needle trembles while a transfer runs, as a fraction of the scale.
const NEEDLE_JITTER: float = 0.014
## Rotor speed while a transfer runs, in radians per second, and how fast it spins up and down.
const ROTOR_SPEED: float = 34.0
const ROTOR_ACCELERATION: float = 60.0

const _SIDE_NAMES: Array[StringName] = [&"Past", &"Future"]
const _VENT_NAMES: Array[StringName] = [&"Vent_L", &"Vent_R"]
const _SEEDS: Array[float] = [3.0, 11.0]
const _LATCH_THRUST: float = 0.0045
const _RECOIL_SLIDE: float = 0.007
const _RECOIL_KICK: float = 0.011
const _RECOIL_PITCH: float = 0.035
const _KNOB_CLICK: float = 0.42

## Drawn as a first-person viewmodel: own field of view, depth squeezed towards the camera,
## render layer `viewmodel`. Turn off for a third-person or mirror copy (layer `body`).
@export var first_person: bool = true:
	set = set_first_person
## Field of view the viewmodel is drawn with, in degrees.
@export_range(20.0, 90.0, 0.5) var viewmodel_fov: float = 52.0:
	set = set_viewmodel_fov
## Depth range the viewmodel keeps (1 = untouched, smaller = closer to the near plane).
@export_range(0.05, 1.0, 0.01) var viewmodel_z_clip_scale: float = 0.3:
	set = set_viewmodel_z_clip_scale

@export_group("Materials")
@export var body_material: BaseMaterial3D
@export var arm_material: BaseMaterial3D
@export var dial_material: BaseMaterial3D
@export var glass_material: BaseMaterial3D
@export var barcode_material: ShaderMaterial
@export var crystal_material: ShaderMaterial

var _levels: Array[float] = [0.0, 0.0]
var _glows: Array[float] = [0.0, 0.0]
var _needle_target: float = 0.0
var _needle_spring: T01NeedleSpring = T01NeedleSpring.new()
var _transfer_active: bool = false
var _rotor_speed: float = 0.0
var _time: float = 0.0
var _materials: Dictionary[StringName, Material] = {}
var _rods: Array[Node3D] = []
var _rod_rest: Array[Vector3] = []
var _tips: Array[MeshInstance3D] = []
var _strips: Array[MeshInstance3D] = []
var _muzzles: Array[Node3D] = []
var _vents: Array[Node3D] = []
var _needle: Node3D
var _knob: Node3D
var _rotor: Node3D
var _wrist_port: Node3D
var _model_rest: Transform3D
var _rod_tweens: Array[Tween] = [null, null]
var _knob_tween: Tween
var _recoil_tween: Tween

@onready var _model: Node3D = $Model


func _ready() -> void:
	_model_rest = _model.transform
	for side: int in Side.values():
		var suffix: StringName = _SIDE_NAMES[side]
		var rod: Node3D = _part("Rod_%s" % suffix)
		_rods.append(rod)
		_rod_rest.append(rod.position if rod != null else Vector3.ZERO)
		_tips.append(_part("Tip_%s" % suffix) as MeshInstance3D)
		_strips.append(_part("Barcode_%s" % suffix) as MeshInstance3D)
		_muzzles.append(_part("Muzzle_%s" % suffix))
	for vent_name: StringName in _VENT_NAMES:
		_vents.append(_part(vent_name))
	_needle = _part("Dial_Needle")
	_knob = _part("Dial_Knob")
	_rotor = _part("Rotor")
	_wrist_port = _part("WristPort")
	_apply_materials()
	_apply_layers()
	for side: int in Side.values():
		if _strips[side] != null:
			_strips[side].set_instance_shader_parameter(&"seed", _SEEDS[side])
			_strips[side].set_instance_shader_parameter(&"lit_color", SIDE_COLORS[side])
		if _tips[side] != null:
			_tips[side].set_instance_shader_parameter(&"glow_color", SIDE_COLORS[side])
		set_level(side, _levels[side])
		set_tip_glow(side, _glows[side])
	_needle_spring.snap(_needle_target)
	_pose_needle()


func _process(delta: float) -> void:
	_time += delta
	var rotor_target: float = ROTOR_SPEED if _transfer_active else 0.0
	_rotor_speed = move_toward(_rotor_speed, rotor_target, ROTOR_ACCELERATION * delta)
	if _rotor != null and _rotor_speed > 0.0:
		_rotor.rotation.z = fposmod(_rotor.rotation.z + _rotor_speed * delta, TAU)
	var target: float = _needle_target
	if _transfer_active:
		target += needle_jitter(_time)
	_needle_spring.step(target, delta)
	_pose_needle()


## Fill of a level strip, 0 (empty) to 1 (full). Values outside the range are clamped.
func set_level(side: int, fill: float) -> void:
	var index: int = side_index(side)
	_levels[index] = clamp_unit(fill)
	if index < _strips.size() and _strips[index] != null:
		_strips[index].set_instance_shader_parameter(&"fill", _levels[index])


## Last fill given to [method set_level] for [param side], after clamping.
func level(side: int) -> float:
	return _levels[side_index(side)]


## Target reading of the rear dial, 0 (left stop) to 1 (right stop). The needle follows with a
## damped swing; see [T01NeedleSpring].
func set_needle(value: float) -> void:
	_needle_target = clamp_unit(value)


## Where the needle is right now (it lags behind the target), in scale units.
func needle_value() -> float:
	return _needle_spring.value


## Charge of an emitter crystal, 0 (clear quartz) to 1 (full colour, HDR).
func set_tip_glow(side: int, amount: float) -> void:
	var index: int = side_index(side)
	_glows[index] = clamp_unit(amount)
	if index < _tips.size() and _tips[index] != null:
		_tips[index].set_instance_shader_parameter(&"glow", _glows[index])


## Last charge given to [method set_tip_glow] for [param side], after clamping.
func tip_glow(side: int) -> float:
	return _glows[side_index(side)]


## While active the rotor spins, the needle trembles and the lit bars flicker harder.
func set_transfer_active(active: bool) -> void:
	_transfer_active = active
	for strip: MeshInstance3D in _strips:
		if strip != null:
			strip.set_instance_shader_parameter(&"load", 1.0 if active else 0.0)


func is_transfer_active() -> bool:
	return _transfer_active


## A rod snaps onto its target: it thrusts forward and settles, and the knob clicks over.
func play_latch(side: int) -> void:
	var index: int = side_index(side)
	_slide_rod(index, -_LATCH_THRUST, 0.045, 0.22)
	if _knob == null:
		return
	if _knob_tween != null:
		_knob_tween.kill()
	var direction: float = -1.0 if index == Side.PAST else 1.0
	_knob.rotation.z = 0.0
	_knob_tween = create_tween()
	_knob_tween.tween_property(_knob, ^"rotation:z", _KNOB_CLICK * direction, 0.05)
	_knob_tween.tween_property(_knob, ^"rotation:z", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)


## The kick when a link lets go: the whole tool jumps back and up, both rods slam home.
func play_recoil() -> void:
	for side: int in Side.values():
		_slide_rod(side, _RECOIL_SLIDE, 0.035, 0.3)
	if _recoil_tween != null:
		_recoil_tween.kill()
	_model.transform = _model_rest
	var kicked: Transform3D = _model_rest
	kicked.origin += _model_rest.basis.z * _RECOIL_KICK
	kicked.basis = _model_rest.basis * Basis(Vector3.RIGHT, _RECOIL_PITCH)
	_recoil_tween = create_tween()
	_recoil_tween.tween_property(_model, ^"transform", kicked, 0.04)
	(
		_recoil_tween
		. tween_property(_model, ^"transform", _model_rest, 0.34)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


## Arc origin at the apex of a crystal. Its -Z axis points out of the tip.
func muzzle(side: int) -> Node3D:
	return _muzzles[side_index(side)]


## Marker on a side vent for steam and sparks. Its -Z axis points out of the vent.
func vent(which: int) -> Node3D:
	return _vents[clampi(which, 0, _vents.size() - 1)]


## The brass port in the wearer's wrist (origin at its centre): where a self transfer lands.
func wrist_port() -> Node3D:
	return _wrist_port


func set_first_person(enabled: bool) -> void:
	first_person = enabled
	if is_node_ready():
		_apply_projection()
		_apply_layers()


func set_viewmodel_fov(degrees: float) -> void:
	viewmodel_fov = degrees
	if is_node_ready():
		_apply_projection()


func set_viewmodel_z_clip_scale(scale_factor: float) -> void:
	viewmodel_z_clip_scale = scale_factor
	if is_node_ready():
		_apply_projection()


## Maps any int to a valid [enum Side]: 0 is the past, everything else the future.
static func side_index(side: int) -> int:
	return Side.PAST if side == Side.PAST else Side.FUTURE


## Clamps to 0..1; NaN counts as 0.
static func clamp_unit(value: float) -> float:
	return 0.0 if is_nan(value) else clampf(value, 0.0, 1.0)


## Needle angle in radians for a reading of 0..1: negative left of centre, positive right.
## Readings a little outside the scale are allowed so the swing can overshoot the stops.
static func needle_angle(value: float) -> float:
	return lerpf(-NEEDLE_SWEEP, NEEDLE_SWEEP, clampf(value, -0.04, 1.04))


## The tremble added to the needle target [param time] seconds into a transfer.
static func needle_jitter(time: float) -> float:
	return NEEDLE_JITTER * (0.6 * sin(time * 37.0) + 0.4 * sin(time * 61.3 + 1.7))


func _part(part_name: String) -> Node3D:
	var node: Node3D = _model.find_child(part_name, true, false) as Node3D
	if node == null:
		push_error("T01ArtRig: the model has no node named %s" % part_name)
	return node


func _pose_needle() -> void:
	if _needle != null:
		# The needle turns about the model's Z axis; seen from behind, right is negative.
		_needle.rotation.z = -needle_angle(_needle_spring.value)


func _slide_rod(index: int, offset: float, out_time: float, back_time: float) -> void:
	var rod: Node3D = _rods[index]
	if rod == null:
		return
	if _rod_tweens[index] != null:
		_rod_tweens[index].kill()
	var rest: Vector3 = _rod_rest[index]
	rod.position = rest
	var tween: Tween = create_tween()
	tween.tween_property(rod, ^"position", rest + Vector3(0.0, 0.0, offset), out_time)
	tween.tween_property(rod, ^"position", rest, back_time).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	_rod_tweens[index] = tween


## Gives every surface its own copy of the rig materials, matched by the material names the
## model was exported with, so two rigs (first person and mirror) never share projection state.
func _apply_materials() -> void:
	var sources: Dictionary[StringName, Material] = {
		&"T01_Body": body_material,
		&"T01_Arm": arm_material,
		&"T01_Dial": dial_material,
		&"T01_Glass": glass_material,
		&"T01_Barcode": barcode_material,
		&"T01_Crystal": crystal_material,
	}
	for material_name: StringName in sources:
		if sources[material_name] != null:
			_materials[material_name] = sources[material_name].duplicate() as Material
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface: int in mesh_instance.mesh.get_surface_count():
			var source: Material = mesh_instance.mesh.surface_get_material(surface)
			var key: StringName = StringName(source.resource_name) if source != null else &""
			if _materials.has(key):
				mesh_instance.set_surface_override_material(surface, _materials[key])
	_apply_projection()


func _apply_projection() -> void:
	for material: Material in _materials.values():
		var base: BaseMaterial3D = material as BaseMaterial3D
		var shader: ShaderMaterial = material as ShaderMaterial
		if base != null:
			base.use_fov_override = first_person
			base.fov_override = viewmodel_fov
			base.use_z_clip_scale = first_person
			base.z_clip_scale = viewmodel_z_clip_scale
		elif shader != null:
			shader.set_shader_parameter(&"viewmodel", first_person)
			shader.set_shader_parameter(&"fov_override", viewmodel_fov)
			shader.set_shader_parameter(&"z_clip_scale", viewmodel_z_clip_scale)


func _apply_layers() -> void:
	var layer_mask: int = VIEWMODEL_LAYER if first_person else BODY_LAYER
	for node: Node in _model.find_children("*", "VisualInstance3D", true, false):
		var visual: VisualInstance3D = node as VisualInstance3D
		visual.layers = layer_mask
		var geometry: GeometryInstance3D = node as GeometryInstance3D
		if geometry != null:
			geometry.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if first_person
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			)
