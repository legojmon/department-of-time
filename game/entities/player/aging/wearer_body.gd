class_name WearerBody
extends Node3D
## The wearer seen from outside, from the print age of 31 to 90 (docs/DECISIONS.md C24, P33):
## the CC0 MakeHuman body of [code]assets/characters/player_aging[/code] with its age shapes,
## skin, hair and posture driven by [AgingShapeCurve] from one number, [member years].
##
## Every mesh carries the blend shapes [code]age_40[/code] ... [code]age_90[/code]; the skin
## blends three photographs and brings in wrinkles, spots and colour; the hair greys and
## recedes; an [AgingPoseModifier] rounds the back and makes the body tremble while it ages
## fast. All meshes go on [member render_layers] and cast no shadow, so a close-up camera can
## show the body without the first-person view ever seeing it.

const SCENE_PATH: String = "res://assets/characters/player_aging/player_aging.gltf"
const TEXTURE_DIR: String = "res://assets/characters/player_aging/textures/"
const SKIN_SHADER: Shader = preload("res://entities/player/aging/shaders/aging_skin.gdshader")
const HAIR_SHADER: Shader = preload("res://entities/player/aging/shaders/aging_hair.gdshader")
## Height of the model's crown at the print age, in metres.
const MODEL_STATURE_M: float = 1.72
## Saturation of the face at [constant AgingShapeCurve.OLDEST_AGE] (P36: lived time is colour).
const FULL_CHROMA: float = 1.0
## Saturation the clone is printed with.
const PRINT_CHROMA: float = 0.06

## Age shown, in years (31..90).
var years: float = AgingShapeCurve.PRINT_AGE:
	set(value):
		years = AgingShapeCurve.clamp_years(value)
		_apply()
## Tremble of a rapid age-up, 0..1.
var tremble: float = 0.0:
	set(value):
		tremble = clampf(value, 0.0, 1.0)
		if _pose != null:
			_pose.tremble = tremble
## Glow of time flowing through the wrist, 0..1, and its colour.
var flow_glow: float = 0.0:
	set(value):
		flow_glow = clampf(value, 0.0, 1.0)
		if _skin != null:
			_skin.set_shader_parameter(&"flow_glow", flow_glow)
var flow_color: Color = Color("FFA659"):
	set(value):
		flow_color = value
		if _skin != null:
			_skin.set_shader_parameter(&"flow_color", flow_color)
## Render layers of every mesh.
var render_layers: int = 1:
	set(value):
		render_layers = value
		_apply_layers()

var _model: Node3D
var _skeleton: Skeleton3D
var _pose: AgingPoseModifier
var _meshes: Array[MeshInstance3D] = []
## Per mesh, the blend shape index of each entry of [constant AgingShapeCurve.MORPH_NAMES] (-1 when
## the mesh lacks it).
var _shape_indices: Array[PackedInt32Array] = []
var _skin: ShaderMaterial
var _hair: ShaderMaterial
var _brows: Array[ShaderMaterial] = []


func _ready() -> void:
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	if scene == null:
		Log.error(&"player", "WearerBody: cannot load %s" % SCENE_PATH)
		return
	_model = scene.instantiate() as Node3D
	_model.name = "Model"
	add_child(_model)
	for found: Node in _model.find_children("*", "Skeleton3D", true, false):
		_skeleton = found as Skeleton3D
	for found: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = found as MeshInstance3D
		_meshes.append(mesh_node)
		_shape_indices.append(_find_shapes(mesh_node))
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dress(mesh_node)
	if _skeleton != null:
		_pose = AgingPoseModifier.new()
		_pose.name = "AgingPose"
		_skeleton.add_child(_pose)
	_play_idle()
	_apply_layers()
	_apply()


## World position of the middle of the head (between the eyes, a little behind them).
func head_position() -> Vector3:
	if _skeleton == null:
		return global_position + Vector3.UP * 1.6
	var bone: int = _skeleton.find_bone(&"head")
	var head: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
	return head.origin + global_basis.y.normalized() * 0.08 * global_basis.get_scale().y


## Direction the face looks, in world space.
func face_direction() -> Vector3:
	return global_basis.z.normalized()


func _find_shapes(mesh_node: MeshInstance3D) -> PackedInt32Array:
	var indices: PackedInt32Array = PackedInt32Array()
	for morph: StringName in AgingShapeCurve.MORPH_NAMES:
		indices.append(mesh_node.find_blend_shape_by_name(morph))
	return indices


## Gives the skin, the hair, the brows and the lashes the ageing shaders; the suit, shoes and
## eyes keep their imported materials.
func _dress(mesh_node: MeshInstance3D) -> void:
	var original: BaseMaterial3D = mesh_node.mesh.surface_get_material(0) as BaseMaterial3D
	match String(mesh_node.name):
		"body":
			_skin = ShaderMaterial.new()
			_skin.shader = SKIN_SHADER
			_skin.set_shader_parameter(&"albedo_young", _texture("skin_albedo.jpg"))
			_skin.set_shader_parameter(&"albedo_mid", _texture("skin_mid_albedo.jpg"))
			_skin.set_shader_parameter(&"albedo_old", _texture("skin_old_albedo.jpg"))
			_skin.set_shader_parameter(&"normal_young", _texture("skin_normal.jpg"))
			_skin.set_shader_parameter(&"normal_age", _texture("skin_age_normal.jpg"))
			_skin.set_shader_parameter(&"age_mask", _texture("skin_age_mask.jpg"))
			mesh_node.material_override = _skin
		"hair":
			_hair = _hair_material(original, 0.5, 0.72)
			mesh_node.material_override = _hair
		"eyebrows", "eyelashes":
			var brow: ShaderMaterial = _hair_material(original, 0.3, 0.8)
			_brows.append(brow)
			mesh_node.material_override = brow


func _hair_material(original: BaseMaterial3D, cutoff: float, roughness: float) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = HAIR_SHADER
	if original != null:
		material.set_shader_parameter(&"albedo", original.albedo_texture)
	material.set_shader_parameter(&"cutoff", cutoff)
	material.set_shader_parameter(&"roughness_value", roughness)
	return material


func _texture(file: String) -> Texture2D:
	return load(TEXTURE_DIR + file) as Texture2D


func _play_idle() -> void:
	var player: AnimationPlayer = null
	for found: Node in _model.find_children("*", "AnimationPlayer", true, false):
		player = found as AnimationPlayer
	if player == null or not player.has_animation(&"idle"):
		return
	var idle: Animation = player.get_animation(&"idle")
	idle.loop_mode = Animation.LOOP_LINEAR
	player.play(&"idle")


func _apply() -> void:
	if _model == null:
		return
	var weights: PackedFloat32Array = AgingShapeCurve.morph_weights(years)
	for slot: int in _meshes.size():
		var indices: PackedInt32Array = _shape_indices[slot]
		for morph: int in indices.size():
			if indices[morph] >= 0:
				_meshes[slot].set_blend_shape_value(indices[morph], weights[morph])
	var fraction: float = AgingShapeCurve.age_fraction(years)
	var chroma: float = lerpf(PRINT_CHROMA, FULL_CHROMA, pow(fraction, 0.6))
	if _skin != null:
		_skin.set_shader_parameter(&"skin_weights", AgingShapeCurve.skin_weights(years))
		_skin.set_shader_parameter(&"age_fraction", fraction)
		_skin.set_shader_parameter(&"hair_loss", AgingShapeCurve.hair_loss(years))
		_skin.set_shader_parameter(&"chroma", chroma)
	if _hair != null:
		_hair.set_shader_parameter(&"grey", AgingShapeCurve.hair_grey(years))
		_hair.set_shader_parameter(&"loss", AgingShapeCurve.hair_loss(years))
		_hair.set_shader_parameter(&"chroma", chroma)
	for brow: ShaderMaterial in _brows:
		brow.set_shader_parameter(&"grey", AgingShapeCurve.brow_grey(years))
		brow.set_shader_parameter(&"chroma", chroma)
	if _pose != null:
		_pose.stoop = AgingShapeCurve.stoop(years)


func _apply_layers() -> void:
	for mesh_node: MeshInstance3D in _meshes:
		mesh_node.layers = render_layers
