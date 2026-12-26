class_name PlaytestMirror
extends Node3D
## A true mirror: while [member active], a second camera stands behind the pane where the eye's
## reflection is and draws what it sees onto the pane, the wearer's [PlaytestDouble]
## included. The origin is the middle of the pane, which faces +Z. What lies behind the pane
## belongs on [constant LAYER_BEHIND], or the second camera would look at its back.

const GLASS: Shader = preload("res://stages/playtest/materials/mirror.gdshader")
## Render layer 6 `mirror_surface`: left out by mirrors.
const LAYER_BEHIND: int = 1 << 5
const RESOLUTION: float = 0.6
## The second picture is kept in eight bits; it is taken this much darker so that lamps still
## outshine white.
const EXPOSURE: float = 0.5

var size: Vector2 = Vector2(1.4, 1.2)
## The mirror is drawn and the double is there.
var active: bool = false:
	set = _set_active

var _double: PlaytestDouble
var _viewport: SubViewport
var _camera: Camera3D


## Shows [param player], whose body is [param aging].
func bind(player: PlayerController, aging: PlaytestAging) -> void:
	# After the head has moved for this frame.
	process_priority = 100
	_viewport = SubViewport.new()
	_viewport.name = "Seen"
	_viewport.use_debanding = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.positional_shadow_atlas_size = 0
	_viewport.audio_listener_enable_3d = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.cull_mask = (
		player.camera().cull_mask
		& ~(LAYER_BEHIND | T01ArtRig.VIEWMODEL_LAYER | PlayerBody.LAYER_BODY)
	)
	_camera.cull_mask |= PlaytestDouble.LAYER
	_viewport.add_child(_camera)
	_double = PlaytestDouble.new()
	_double.name = "Double"
	add_child(_double)
	_double.bind(player, aging)
	var pane: QuadMesh = QuadMesh.new()
	pane.size = size
	var glass: ShaderMaterial = ShaderMaterial.new()
	glass.shader = GLASS
	glass.set_shader_parameter(&"seen", _viewport.get_texture())
	glass.set_shader_parameter(&"lattice", PlaytestKit.LATTICE)
	glass.set_shader_parameter(&"pane_size", size)
	glass.set_shader_parameter(&"gain", 0.88 / EXPOSURE)
	var shown: MeshInstance3D = PlaytestKit.mesh_instance(self, "Pane", pane, glass)
	shown.layers = LAYER_BEHIND
	_set_active(false)


func _process(_delta: float) -> void:
	if not active:
		return
	var eye: Camera3D = get_viewport().get_camera_3d()
	if eye == null:
		return
	_double.copy()
	_reflect(eye)


## Puts the second camera where [param eye] is seen in the pane.
func _reflect(eye: Camera3D) -> void:
	var out: Vector3 = global_basis.z.normalized()
	var place: Vector3 = eye.global_position
	place -= 2.0 * out * out.dot(place - global_position)
	var turned: Basis = eye.global_basis.orthonormalized()
	# A reflection is left-handed; turning x round again makes it a camera, and the glass
	# turns the picture back.
	turned = Basis(-turned.x.bounce(out), turned.y.bounce(out), turned.z.bounce(out))
	_camera.global_transform = Transform3D(turned, place)
	_camera.fov = eye.fov
	_camera.keep_aspect = eye.keep_aspect
	var wanted: Vector2i = Vector2i(Vector2(get_viewport().get_visible_rect().size))
	var window: Window = get_window()
	if window != null:
		wanted = window.size
	wanted = Vector2i(Vector2(wanted) * RESOLUTION)
	if _viewport.size != wanted:
		_viewport.size = wanted.max(Vector2i(2, 2))


func _set_active(on: bool) -> void:
	active = on
	if _viewport == null:
		return
	_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	)
	_double.visible = on
	_double.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if on and _camera.environment == null:
		_camera.environment = _plain(get_world_3d())


## The room's surroundings without what the picture gets later anyway (tone, bloom, fog).
static func _plain(world: World3D) -> Environment:
	if world.environment == null:
		return Environment.new()
	var plain: Environment = world.environment.duplicate() as Environment
	plain.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	plain.tonemap_exposure = EXPOSURE
	plain.glow_enabled = false
	plain.adjustment_enabled = false
	plain.volumetric_fog_enabled = false
	plain.ssr_enabled = false
	plain.ssao_enabled = false
	plain.ssil_enabled = false
	return plain
