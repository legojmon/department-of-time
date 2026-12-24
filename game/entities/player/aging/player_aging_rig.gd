class_name PlayerAgingRig
extends Node3D
## The protagonist's body with a face that ages from 31 to 90 years.
##
## Wraps [code]res://assets/characters/player_aging/player_aging.gltf[/code] (the child
## [code]Model[/code]): the same skeleton, weights and animations as the player body, plus a
## blend shape per stored age on every mesh and the age maps of the skin. Set
## [member age_years] to show an age; call [method play_rapid_age] when he pays with his own
## time (docs/DECISIONS.md C24, P33). Morph weights, skin, hair and posture all follow from
## the one number through [AgingShapeCurve].
##
## Colour (docs/DECISIONS.md P36): a clone is printed black-and-white, and the years it
## absorbs itself put colour into its skin, lips and eyes. The rig therefore sets the
## per-instance shader parameter [code]chroma[/code] of skin, eyes and teeth to
## [member chroma] times [method AgingShapeCurve.lived_chroma], and that of suit, shoes and hair to
## [member garment_chroma] (grey by default). Do not place a [ChromaDriver] over this rig: it
## would write the same parameter. Two rigs never share age state: the materials are made
## per rig.
##
## During [method play_rapid_age] the face reacts (a stare, a slack jaw, sinking lids and one
## dry blink) and the head dips; see the [code]rapid_*[/code] functions of [AgingShapeCurve].

## The shown age changed to [param years].
signal age_changed(years: float)
## A rapid age-up from [param from_years] to [param to_years] began.
signal rapid_age_started(from_years: float, to_years: float, seconds: float)
## The rapid age-up ended (or was stopped) at [param years].
signal rapid_age_finished(years: float)

const _SKIN_SHADER: Shader = preload("res://entities/player/aging/shaders/aging_skin.gdshader")
const _HAIR_SHADER: Shader = preload("res://entities/player/aging/shaders/aging_hair.gdshader")
const _FINE_HAIR_SHADER: Shader = preload(
	"res://entities/player/aging/shaders/aging_fine_hair.gdshader"
)
const _SURFACE_SHADER: Shader = preload(
	"res://entities/player/aging/shaders/aging_surface.gdshader"
)
const _EYE_SHADER: Shader = preload("res://entities/player/aging/shaders/aging_eye.gdshader")
const _SKIN_MID: Texture2D = preload(
	"res://assets/characters/player_aging/textures/skin_mid_albedo.jpg"
)
const _SKIN_OLD: Texture2D = preload(
	"res://assets/characters/player_aging/textures/skin_old_albedo.jpg"
)
const _SKIN_AGE_NORMAL: Texture2D = preload(
	"res://assets/characters/player_aging/textures/skin_age_normal.jpg"
)
const _SKIN_AGE_MASK: Texture2D = preload(
	"res://assets/characters/player_aging/textures/skin_age_mask.jpg"
)
const _SKIN_ZONE_MASK: Texture2D = preload(
	"res://assets/characters/player_aging/textures/skin_zone_mask.jpg"
)
const _SKIN_FACE_MASK: Texture2D = preload(
	"res://assets/characters/player_aging/textures/skin_face_mask.jpg"
)
const _HAIR_AGE_MASK: Texture2D = preload(
	"res://assets/characters/player_aging/textures/hair_age_mask.jpg"
)
const _BODY: StringName = &"body"
const _HAIR: StringName = &"hair"
const _BROWS: StringName = &"eyebrows"
const _LASHES: StringName = &"eyelashes"
const _EYES: StringName = &"eyes"
const _TEETH: StringName = &"teeth"
const _SUIT: StringName = &"suit"
## Meshes that take the colour of the lived years; the others take [member garment_chroma].
const _LIVED_PARTS: Array[StringName] = [&"body", &"eyes", &"teeth"]
## Blend shapes besides the stored ages, in the order of [member _extra_indices].
const _EXTRA_SHAPES: Array[StringName] = [
	AgingShapeCurve.EXPRESSION_EYES_WIDE,
	AgingShapeCurve.EXPRESSION_EYES_CLOSED,
	AgingShapeCurve.EXPRESSION_JAW_SLACK,
]
## Weight of the slack jaw from which the teeth are drawn.
const _TEETH_SHOWN_FROM: float = 0.03
const _CHROMA: StringName = &"chroma"
## Point between the eyes at the print age, relative to the head bone at rest, in metres of
## skeleton space (the model faces +Z).
const _FACE_FROM_HEAD: Vector3 = Vector3(0.0, 0.045, 0.085)

## Shown age in years, kept within [constant AgingShapeCurve.PRINT_AGE]..[constant
## AgingShapeCurve.OLDEST_AGE].
@export_range(31.0, 90.0, 0.1) var age_years: float = AgingShapeCurve.PRINT_AGE:
	set = set_age_years
## Strength of the colour the lived years put into skin, lips and eyes: 0 keeps him grey at
## any age, 1 lets [method AgingShapeCurve.lived_chroma] through unchanged.
@export_range(0.0, 1.5, 0.01) var chroma: float = 1.0:
	set = set_chroma
## Saturation of suit, shoes and hair, which were printed and have lived nothing: 0 grey.
@export_range(0.0, 1.5, 0.01) var garment_chroma: float = 0.0:
	set = set_garment_chroma
## Animation of the model that loops from the start; empty plays none.
@export var idle_animation: StringName = &"idle"
## Strength of the tremble during a rapid age-up, 0 (none) .. 1.
@export_range(0.0, 1.0, 0.01) var tremble_strength: float = 0.6

var _meshes: Array[MeshInstance3D] = []
var _shape_indices: Array[PackedInt32Array] = []
var _extra_indices: Array[PackedInt32Array] = []
var _teeth_material: ShaderMaterial
var _teeth_mesh: MeshInstance3D
var _eyes_wide: float = 0.0
var _lids: float = 0.0
var _jaw: float = 0.0
var _skin_material: ShaderMaterial
var _hair_material: ShaderMaterial
var _brow_material: ShaderMaterial
var _lash_material: ShaderMaterial
var _eye_material: ShaderMaterial
var _skeleton: Skeleton3D
var _head_bone: int = -1
## Point between the eyes in skeleton space, as posed after the skeleton modifiers ran.
var _face_in_skeleton: Vector3 = Vector3.ZERO
var _face_known: bool = false
var _pose: AgingPoseModifier
var _rapid_active: bool = false
var _rapid_from: float = AgingShapeCurve.PRINT_AGE
var _rapid_to: float = AgingShapeCurve.PRINT_AGE
var _rapid_seconds: float = 0.0
var _rapid_elapsed: float = 0.0

@onready var _model: Node3D = $Model


func _ready() -> void:
	_collect_model()
	_apply_age()
	set_process(false)
	var player: AnimationPlayer = _find_animation_player()
	if player != null and idle_animation != &"" and player.has_animation(idle_animation):
		player.play(idle_animation)


func _process(delta: float) -> void:
	if not _rapid_active:
		set_process(false)
		return
	_rapid_elapsed += delta
	var progress: float = minf(_rapid_elapsed / _rapid_seconds, 1.0)
	_eyes_wide = AgingShapeCurve.rapid_eyes_wide(progress)
	_lids = AgingShapeCurve.rapid_lids(progress)
	_jaw = AgingShapeCurve.rapid_jaw(progress)
	var years: float = lerpf(_rapid_from, _rapid_to, AgingShapeCurve.rapid_progress(progress))
	if is_equal_approx(years, age_years):
		_apply_expression()
	else:
		set_age_years(years)
	if _pose != null:
		_pose.tremble = tremble_strength * AgingShapeCurve.tremble_envelope(progress)
		_pose.dip = AgingShapeCurve.rapid_head_dip(progress)
	if progress >= 1.0:
		_end_rapid_age()


## Shows the figure at [param years] (clamped to 31..90): blend shapes, skin, hair and
## posture. Emits [signal age_changed] when the shown age changes.
func set_age_years(years: float) -> void:
	var clamped: float = AgingShapeCurve.clamp_years(years)
	if is_equal_approx(clamped, age_years):
		return
	age_years = clamped
	if is_node_ready():
		_apply_age()
	age_changed.emit(age_years)


## Sets the strength of the colour of the lived years, 0..1.5 (see [member chroma]).
func set_chroma(value: float) -> void:
	chroma = clampf(value, 0.0, 1.5)
	if is_node_ready():
		_apply_chroma()


## Sets the saturation of suit, shoes and hair, 0..1.5 (see [member garment_chroma]).
func set_garment_chroma(value: float) -> void:
	garment_chroma = clampf(value, 0.0, 1.5)
	if is_node_ready():
		_apply_chroma()


## Saturation a mesh named [param part] is shown with: skin, eyes and teeth take the colour
## of the lived years, everything else [member garment_chroma].
func get_part_chroma(part: StringName) -> float:
	if _LIVED_PARTS.has(part):
		return chroma * AgingShapeCurve.lived_chroma(age_years)
	return garment_chroma


## Ages the figure from [param from_years] to [param to_years] over [param seconds] with a
## slight tremble, then emits [signal rapid_age_finished]. Ages are clamped to 31..90; a
## run already in progress is replaced without its finish signal. With [param seconds] at or
## below zero the figure jumps to the target age and the signal is emitted at once.
func play_rapid_age(from_years: float, to_years: float, seconds: float) -> void:
	_rapid_from = AgingShapeCurve.clamp_years(from_years)
	_rapid_to = AgingShapeCurve.clamp_years(to_years)
	rapid_age_started.emit(_rapid_from, _rapid_to, maxf(seconds, 0.0))
	if seconds <= 0.0:
		set_age_years(_rapid_to)
		_end_rapid_age()
		return
	_rapid_seconds = seconds
	_rapid_elapsed = 0.0
	_rapid_active = true
	set_age_years(_rapid_from)
	set_process(true)


## The face of someone whose years are running: [param amount] 0 (at rest) .. 1. For ageing
## that follows a transfer as it goes instead of [method play_rapid_age]: the eyes open, the
## jaw goes slack, the head sinks and shakes. [param time] in seconds lets the lids flutter.
func set_strain(amount: float, time: float) -> void:
	if _rapid_active:
		return
	var level: float = clampf(amount, 0.0, 1.0)
	_eyes_wide = level * 0.55
	_jaw = level * (0.15 + 0.05 * sin(time * 3.1))
	_lids = level * 0.5 * maxf(sin(time * 1.7) - 0.6, 0.0)
	if is_node_ready():
		_apply_expression()
	if _pose != null:
		_pose.tremble = tremble_strength * level
		_pose.dip = level * 0.45


## Stops a rapid age-up where it is and emits [signal rapid_age_finished]. Does nothing when
## none is running.
func stop_rapid_age() -> void:
	if _rapid_active:
		_end_rapid_age()


## True while a rapid age-up runs.
func is_rapid_aging() -> bool:
	return _rapid_active


## Fraction of the running rapid age-up that has elapsed, 0..1; 1 when none runs.
func get_rapid_progress() -> float:
	if not _rapid_active or _rapid_seconds <= 0.0:
		return 1.0
	return clampf(_rapid_elapsed / _rapid_seconds, 0.0, 1.0)


## World position of the point between the eyes, following the head as it is drawn: the
## animation plus the stoop, dip and tremble [AgingPoseModifier] adds (as of the last
## skeleton update). The origin of this node when the model has no head bone.
func get_face_position() -> Vector3:
	if _skeleton == null or _head_bone < 0:
		return global_position
	if not _face_known:
		_face_in_skeleton = _face_point(_skeleton.get_bone_global_pose(_head_bone))
	return _skeleton.global_transform * _face_in_skeleton


## A camera transform for a head-and-shoulders close-up: [param distance] metres from the
## face, turned [param yaw_degrees] around the figure from straight ahead (positive towards
## his left) and raised [param pitch_degrees] above eye level, looking at a point
## [param drop] metres below the eyes so the shoulders are in frame.
func get_closeup_transform(
	distance: float = 1.3, yaw_degrees: float = 14.0, pitch_degrees: float = 2.0, drop: float = 0.06
) -> Transform3D:
	var target: Vector3 = get_face_position() - global_basis.y.normalized() * drop
	var forward: Vector3 = global_basis.z.normalized()
	var up: Vector3 = global_basis.y.normalized()
	var offset: Vector3 = forward.rotated(up, deg_to_rad(yaw_degrees))
	var side: Vector3 = up.cross(offset).normalized()
	offset = offset.rotated(side, -deg_to_rad(pitch_degrees))
	return Transform3D(Basis.IDENTITY, target + offset * distance).looking_at(target, up)


## The point between the eyes in skeleton space for the head bone posed at [param pose].
func _face_point(pose: Transform3D) -> Vector3:
	var rest: Transform3D = _skeleton.get_bone_global_rest(_head_bone)
	return pose * (rest.affine_inverse() * (rest.origin + _FACE_FROM_HEAD))


## Skeleton modifiers only hold their result while the skeleton updates, so the face is read
## here, where the stoop is still in the pose.
func _on_skeleton_updated() -> void:
	_face_in_skeleton = _face_point(_skeleton.get_bone_global_pose(_head_bone))
	_face_known = true


func _end_rapid_age() -> void:
	_rapid_active = false
	_eyes_wide = 0.0
	_lids = 0.0
	_jaw = 0.0
	if is_node_ready():
		_apply_expression()
	if _pose != null:
		_pose.tremble = 0.0
		_pose.dip = 0.0
	rapid_age_finished.emit(age_years)


func _collect_model() -> void:
	for node: Node in _model.find_children("*", "Skeleton3D", true, false):
		_skeleton = node as Skeleton3D
		break
	if _skeleton != null:
		_head_bone = _skeleton.find_bone("head")
		if _head_bone >= 0:
			_skeleton.skeleton_updated.connect(_on_skeleton_updated)
		_pose = AgingPoseModifier.new()
		_pose.name = "AgingPose"
		_skeleton.add_child(_pose)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		_meshes.append(mesh_instance)
		var indices: PackedInt32Array = PackedInt32Array()
		for morph: StringName in AgingShapeCurve.MORPH_NAMES:
			indices.append(mesh_instance.find_blend_shape_by_name(morph))
		_shape_indices.append(indices)
		var extras: PackedInt32Array = PackedInt32Array()
		for shape: StringName in _EXTRA_SHAPES:
			extras.append(mesh_instance.find_blend_shape_by_name(shape))
		_extra_indices.append(extras)
		_assign_material(mesh_instance)


func _assign_material(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null or mesh_instance.mesh.get_surface_count() == 0:
		return
	var source: BaseMaterial3D = mesh_instance.mesh.surface_get_material(0) as BaseMaterial3D
	if source == null:
		return
	var material: ShaderMaterial = ShaderMaterial.new()
	var part: StringName = mesh_instance.name
	if part == _BODY:
		material.shader = _SKIN_SHADER
		material.set_shader_parameter(&"albedo_young", source.albedo_texture)
		material.set_shader_parameter(&"albedo_mid", _SKIN_MID)
		material.set_shader_parameter(&"albedo_old", _SKIN_OLD)
		material.set_shader_parameter(&"normal_young", source.normal_texture)
		material.set_shader_parameter(&"normal_old", _SKIN_AGE_NORMAL)
		material.set_shader_parameter(&"age_mask", _SKIN_AGE_MASK)
		material.set_shader_parameter(&"zone_mask", _SKIN_ZONE_MASK)
		material.set_shader_parameter(&"face_mask", _SKIN_FACE_MASK)
		_skin_material = material
	elif part == _HAIR:
		material.shader = _HAIR_SHADER
		material.set_shader_parameter(&"albedo", source.albedo_texture)
		material.set_shader_parameter(&"age_mask", _HAIR_AGE_MASK)
		_hair_material = material
	elif part == _BROWS or part == _LASHES:
		material.shader = _FINE_HAIR_SHADER
		material.set_shader_parameter(&"albedo", source.albedo_texture)
		material.set_shader_parameter(&"use_rank", false)
		material.set_shader_parameter(&"use_age_mask", false)
		if part == _BROWS:
			# Brows are a soft dark grey, never a drawn black line.
			material.set_shader_parameter(&"darkness", 1.0)
			material.set_shader_parameter(&"lift", 0.05)
			material.set_shader_parameter(&"alpha_gain", 1.7)
			# Old brows are iron grey, not white, and thin out softly.
			material.set_shader_parameter(&"grey_tint", Color(0.4, 0.4, 0.4))
			material.set_shader_parameter(&"strand_softness", 0.6)
			material.set_shader_parameter(&"noise_scale", Vector2(40.0, 260.0))
			# The two rows of the eyebrow012 photograph; see aging_fine_hair.gdshader.
			material.set_shader_parameter(&"fullness", 1.6)
			material.set_shader_parameter(&"row_split", 0.69)
			material.set_shader_parameter(&"row_centres", Vector2(0.556, 0.838))
			_brow_material = material
		else:
			material.set_shader_parameter(&"darkness", 1.3)
			_lash_material = material
	elif part == _EYES:
		material.shader = _EYE_SHADER
		material.set_shader_parameter(&"albedo", source.albedo_texture)
		_eye_material = material
	else:
		material.shader = _SURFACE_SHADER
		material.set_shader_parameter(&"albedo", source.albedo_texture)
		material.set_shader_parameter(&"normal_map", source.normal_texture)
		material.set_shader_parameter(&"roughness", source.roughness)
		if source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			material.set_shader_parameter(&"alpha_cutoff", 0.5)
		if part == _SUIT:
			material.set_shader_parameter(&"weave_scale", 500.0)
		elif part == _TEETH:
			_teeth_material = material
			_teeth_mesh = mesh_instance
	mesh_instance.set_surface_override_material(0, material)


func _apply_age() -> void:
	var weights: PackedFloat32Array = AgingShapeCurve.morph_weights(age_years)
	for mesh_index: int in _meshes.size():
		var indices: PackedInt32Array = _shape_indices[mesh_index]
		for shape: int in indices.size():
			if indices[shape] >= 0:
				_meshes[mesh_index].set_blend_shape_value(indices[shape], weights[shape])
	_apply_expression()
	var fraction: float = AgingShapeCurve.age_fraction(age_years)
	var grey: float = AgingShapeCurve.hair_grey(age_years)
	var thin: float = AgingShapeCurve.hair_thin(age_years)
	var recede: float = AgingShapeCurve.hair_recede(age_years)
	if _skin_material != null:
		_skin_material.set_shader_parameter(&"age", fraction)
		_skin_material.set_shader_parameter(
			&"skin_weights", AgingShapeCurve.skin_weights(age_years)
		)
		_skin_material.set_shader_parameter(&"hair_thin", thin)
		_skin_material.set_shader_parameter(&"hair_recede", recede)
		_skin_material.set_shader_parameter(&"hair_grey", grey)
	if _hair_material != null:
		_hair_material.set_shader_parameter(&"grey", grey)
		_hair_material.set_shader_parameter(&"thin", thin)
		_hair_material.set_shader_parameter(&"recede", recede)
	if _brow_material != null:
		_brow_material.set_shader_parameter(&"grey", AgingShapeCurve.brow_grey(age_years))
		# Brows lose single hairs: a fully thinned card keeps about four fifths of them.
		var brow_loss: float = 1.0 - AgingShapeCurve.brow_density(age_years)
		_brow_material.set_shader_parameter(&"thin", clampf(brow_loss / 0.22, 0.0, 1.0))
		_brow_material.set_shader_parameter(&"opacity", lerpf(1.0, 0.75, brow_loss / 0.5))
	if _lash_material != null:
		_lash_material.set_shader_parameter(
			&"opacity", 0.8 * AgingShapeCurve.lash_density(age_years)
		)
	if _eye_material != null:
		_eye_material.set_shader_parameter(&"age", fraction)
	if _teeth_material != null:
		# Teeth yellow and darken.
		var worn: Color = Color(0.5, 0.5, 0.48).lerp(Color(0.42, 0.38, 0.28), fraction)
		_teeth_material.set_shader_parameter(&"tint", worn)
	if _pose != null:
		_pose.stoop = AgingShapeCurve.stoop(age_years)
	# The colour of the lived years follows the age.
	_apply_chroma()


## Writes the blend shapes besides the stored ages: the expression of the face.
func _apply_expression() -> void:
	var values: PackedFloat32Array = [
		_eyes_wide,
		clampf(AgingShapeCurve.lid_droop(age_years) + _lids, 0.0, 1.0),
		_jaw,
	]
	# Behind closed lips the teeth are not drawn: thin old lips would let them show through.
	if _teeth_mesh != null:
		_teeth_mesh.visible = _jaw > _TEETH_SHOWN_FROM
	for mesh_index: int in _meshes.size():
		var extras: PackedInt32Array = _extra_indices[mesh_index]
		for shape: int in extras.size():
			if extras[shape] >= 0:
				_meshes[mesh_index].set_blend_shape_value(extras[shape], values[shape])


func _apply_chroma() -> void:
	for mesh_instance: MeshInstance3D in _meshes:
		mesh_instance.set_instance_shader_parameter(_CHROMA, get_part_chroma(mesh_instance.name))


func _find_animation_player() -> AnimationPlayer:
	for node: Node in _model.find_children("*", "AnimationPlayer", true, false):
		return node as AnimationPlayer
	return null
