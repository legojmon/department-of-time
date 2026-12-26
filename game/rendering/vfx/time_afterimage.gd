class_name TimeAfterimage
extends Node3D
## The afterimage (잔상): a translucent copy of a prop showing the state it would reach after
## a transfer, drawn in place over the real prop. One per player is enough; showing another
## prop replaces the current copy.
## [br][br]
## The copy is a duplicate of the prop with its [TimeVessel] swapped for an
## [AfterimageVessel] at the target age, so the prop's own [TemporalProp] script poses it.
## Colliders, interactables and groups are stripped, and every surface gets a ghost material
## (cached per source material) that keeps the source's albedo texture and mapping.
## [br][br]
## [method Node3D.hide] (or any other way of making the node invisible) removes the copy.

## Seconds the copy takes to fade in.
const FADE_SECONDS: float = 0.25

const _GHOST_SHADER: Shader = preload("res://rendering/shaders/ghost.gdshader")
const _COPIED: Array[StringName] = [
	&"albedo_tint",
	&"albedo_tex",
	&"uv_scale",
	&"uv_offset",
	&"triplanar",
	&"triplanar_tile",
	&"triplanar_sharpness",
]
const _STRIPPED_GROUPS: Array[StringName] = [
	&"time_vessels",
	&"interactables",
	&"mirrors",
	&"player",
	&"stage_root",
]

static var _ghosts: Dictionary[Material, ShaderMaterial] = {}

var _copy: Node3D
var _source: Node3D
var _fade: float = 0.0


## Shows [param prop] at [param age_ms] (clamped to its lifeline). The rim is orange when the
## target is older than the prop's current age, blue when younger.
func show_for(prop: TemporalProp, age_ms: int) -> void:
	_clear()
	if prop == null or prop.vessel == null:
		return
	show()
	_source = prop
	var copy: Node3D = prop.duplicate() as Node3D
	var past: bool = prop.vessel.state != null and age_ms < prop.vessel.state.age_ms
	_swap_vessel(copy, age_ms)
	_strip(copy)
	_ghost_materials(copy, past)
	_copy = copy
	add_child(copy)
	copy.global_transform = prop.global_transform
	_fade = 0.0
	_push_fade()
	set_process(true)


## The prop shown, or null.
func shown_prop() -> Node3D:
	return _source if _copy != null else null


## The ghost copy, or null.
func ghost_node() -> Node3D:
	return _copy


## The ghost material for [param source]: a [ShaderMaterial] of the ghost shader with the
## source's surface parameters, shared by every surface with the same source.
static func ghost_material(source: Material) -> ShaderMaterial:
	if source != null and _ghosts.has(source):
		return _ghosts[source]
	var ghost: ShaderMaterial = ShaderMaterial.new()
	ghost.shader = _GHOST_SHADER
	if source is ShaderMaterial:
		var shader_source: ShaderMaterial = source as ShaderMaterial
		for parameter: StringName in _COPIED:
			var value: Variant = shader_source.get_shader_parameter(parameter)
			if value != null:
				ghost.set_shader_parameter(parameter, value)
	elif source is BaseMaterial3D:
		var base: BaseMaterial3D = source as BaseMaterial3D
		ghost.set_shader_parameter(&"albedo_tint", base.albedo_color)
		ghost.set_shader_parameter(&"albedo_tex", base.albedo_texture)
	if source != null:
		_ghosts[source] = ghost
	return ghost


func _ready() -> void:
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_clear()


func _clear() -> void:
	if _copy != null:
		_copy.queue_free()
	_copy = null
	_source = null
	set_process(false)


func _process(delta: float) -> void:
	if _copy == null or not is_instance_valid(_source):
		_clear()
		return
	_copy.global_transform = _source.global_transform
	if _fade < 1.0:
		_fade = minf(_fade + delta / FADE_SECONDS, 1.0)
		_push_fade()


func _push_fade() -> void:
	for geometry: Node in _copy.find_children("*", "GeometryInstance3D", true, false):
		(geometry as GeometryInstance3D).set_instance_shader_parameter(&"ghost_fade", _fade)


func _swap_vessel(copy: Node3D, age_ms: int) -> void:
	for child: Node in copy.get_children():
		if child is TimeVessel:
			var old: TimeVessel = child as TimeVessel
			var ghost: AfterimageVessel = AfterimageVessel.new()
			ghost.name = old.name
			ghost.archetype_id = old.archetype_id
			ghost.port = old.port
			ghost.target_age_ms = maxi(age_ms, 0)
			var index: int = old.get_index()
			copy.remove_child(old)
			old.free()
			copy.add_child(ghost)
			copy.move_child(ghost, index)
			return


func _strip(node: Node) -> void:
	for group: StringName in _STRIPPED_GROUPS:
		if node.is_in_group(group):
			node.remove_from_group(group)
	if node is CollisionObject3D:
		var body: CollisionObject3D = node as CollisionObject3D
		body.collision_layer = 0
		body.collision_mask = 0
	if node is RigidBody3D:
		(node as RigidBody3D).freeze = true
	if node is Interactable:
		(node as Interactable).enabled = false
	if node is Label3D or node is Sprite3D or node is Light3D or node is GPUParticles3D:
		(node as Node3D).visible = false
	if node is AudioStreamPlayer3D:
		(node as AudioStreamPlayer3D).autoplay = false
	for child: Node in node.get_children():
		_strip(child)


func _ghost_materials(copy: Node3D, past: bool) -> void:
	var color: Color = RenderGlobals.side_color(past)
	for found: Node in copy.find_children("*", "GeometryInstance3D", true, false):
		var geometry: GeometryInstance3D = found as GeometryInstance3D
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		geometry.set_instance_shader_parameter(&"ghost_color", color)
		if geometry is MeshInstance3D:
			var mesh_instance: MeshInstance3D = geometry as MeshInstance3D
			if mesh_instance.material_override != null:
				mesh_instance.material_override = ghost_material(mesh_instance.material_override)
				continue
			if mesh_instance.mesh == null:
				continue
			for surface: int in mesh_instance.mesh.get_surface_count():
				var source: Material = mesh_instance.get_active_material(surface)
				mesh_instance.set_surface_override_material(surface, ghost_material(source))
		else:
			geometry.material_override = ghost_material(geometry.material_override)
