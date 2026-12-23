class_name PlanarMirror
extends MeshInstance3D
## A real planar mirror (docs/tech/adr/0003-planar-mirrors.md): the scene is rendered from the
## reflected eye into a [SubViewport] that shares the main [World3D] and shown on a quad
## facing local +Z.
##
## Two techniques sit behind the same node:
## [br]- [constant Technique.FRUSTUM] (default): a frustum camera at the reflected eye whose
## near plane is the mirror rectangle ([method Camera3D.set_frustum],
## docs/tech/research/spike.md appendix A.1). Stable API, exact clipping at the glass, and the
## engine sees an ordinary near and far distance.
## [br]- [constant Technique.OBLIQUE] (experimental, opt-in): the main camera reflected across
## the mirror plane, its projection cropped to the screen rectangle the mirror covers and its
## near plane replaced by the mirror plane (Lengyel) through
## [method RenderingServer.camera_set_xr_projections]. Texture density follows the screen and
## only the covered pixels are rendered, but Godot 4.8 drops whole meshes from such a view
## from some eye positions (measured: the chamber's walls vanish from the reflection, see
## rendering/mirrors/README.md), so it is not the default.
## [br][br]
## Rules: the mirror camera renders [constant RenderLayers.MIRROR_CAMERA_MASK] (the body, but
## no view model, shadow proxy or mirror surface), uses its own linear-tonemap environment and
## [code]use_hdr_2d[/code] so colour is tonemapped once in the main view, the same MSAA as the
## main view, occlusion culling, and stops rendering when the mirror is off screen, seen from
## behind, too far, or not among the [code]max_active_mirrors[/code] largest on screen. A
## mirror that is visible but not active shows a glossy metal stand-in lit by the room's
## reflection probe. Everything is updated in [signal RenderingServer.frame_pre_draw] from the
## main camera's interpolated transform, with [method Node3D.force_update_transform], so the
## reflection never lags the view by a frame.

enum Technique { OBLIQUE, FRUSTUM }

## Group every mirror is in.
const GROUP: StringName = &"mirrors"
## Shader of the mirror surface.
const SURFACE_SHADER: Shader = preload("res://rendering/shaders/mirror.gdshader")
## Environment used when the world has none.
const FALLBACK_ENVIRONMENT: Environment = preload("res://rendering/environments/mirror_linear.tres")
## Render-target sizes are rounded up to this many pixels.
const SIZE_STEP: int = 32
## A render target is kept until it is this many times larger than needed.
const SHRINK_RATIO: float = 1.75
## Extra screen margin around the covered rectangle, in pixels (bilinear filtering).
const EDGE_MARGIN_PX: float = 2.0

## Mirrors on screen and their share of it, by instance id; the largest ones render.
static var _coverage: Dictionary[int, float] = {}
static var _stand_in: ShaderMaterial

## Width and height of the mirror in metres.
@export var size: Vector2 = Vector2(1.0, 2.0):
	set(value):
		size = Vector2(maxf(value.x, 0.01), maxf(value.y, 0.01))
		_rebuild_mesh()
## Highest render-target height in pixels; 0 uses the quality tier's cap only.
@export_range(0, 4096, 1) var max_height_px: int = 0
## How the reflection is projected; see the class description.
@export var technique: Technique = Technique.FRUSTUM
## Environment of the reflection. Empty derives one from the world's environment: same sky,
## ambient light and depth fog, linear tonemap, no glow, SSR, SSIL, volumetric fog or
## colour adjustment (those are applied once, in the main view).
@export var mirror_environment: Environment
## Colour of the silvering (a real mirror loses about 7 %).
@export var tint: Color = Color(0.93, 0.93, 0.92)
## The mirror stops rendering beyond this distance from the eye, in metres.
@export_range(0.5, 500.0, 0.5) var max_distance: float = 40.0
## Far clip of the reflection for the frustum technique, in metres.
@export_range(1.0, 1000.0, 1.0) var far: float = 120.0

## The render target of the reflection.
var viewport: SubViewport
## The reflected camera.
var camera: Camera3D
## True while the reflection is being rendered.
var rendering: bool = false

var _quad: QuadMesh
var _material: ShaderMaterial
var _applied_tier: int = -1
var _environment_source: Environment
var _environment_tier: int = -1
var _uses_xr_projection: bool = false


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	layers = RenderLayers.MIRROR_SURFACE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	viewport = SubViewport.new()
	viewport.name = "MirrorViewport"
	viewport.use_hdr_2d = true
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	viewport.audio_listener_enable_3d = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.size = Vector2i(SIZE_STEP, SIZE_STEP)
	add_child(viewport, false, Node.INTERNAL_MODE_FRONT)
	camera = Camera3D.new()
	camera.name = "MirrorCamera"
	camera.cull_mask = RenderLayers.MIRROR_CAMERA_MASK
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(camera)
	camera.current = true
	_material = ShaderMaterial.new()
	_material.shader = SURFACE_SHADER
	_material.set_shader_parameter(&"mirror_tex", viewport.get_texture())
	_material.set_shader_parameter(&"tint", Vector3(tint.r, tint.g, tint.b))
	_rebuild_mesh()
	_set_rendering(false)


func _enter_tree() -> void:
	if not RenderingServer.frame_pre_draw.is_connected(_update):
		RenderingServer.frame_pre_draw.connect(_update)


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_update):
		RenderingServer.frame_pre_draw.disconnect(_update)
	_coverage.erase(get_instance_id())


## Mirror size in metres including the node's scale.
func world_size() -> Vector2:
	var s: Vector3 = global_transform.basis.get_scale()
	return Vector2(size.x * s.x, size.y * s.y)


## The four corners of the mirror in world space, counter-clockwise from bottom left.
func corners() -> Array[Vector3]:
	var h: Vector2 = size * 0.5
	var xf: Transform3D = global_transform
	return [
		xf * Vector3(-h.x, -h.y, 0.0),
		xf * Vector3(h.x, -h.y, 0.0),
		xf * Vector3(h.x, h.y, 0.0),
		xf * Vector3(-h.x, h.y, 0.0),
	]


## True when this mirror is among the largest [code]max_active_mirrors[/code] on screen.
func is_active() -> bool:
	var own: float = _coverage.get(get_instance_id(), 0.0)
	if own <= 0.0:
		return false
	var limit: int = Quality.settings(Quality.current_tier)[&"max_active_mirrors"]
	var larger: int = 0
	for id: int in _coverage:
		var other: float = _coverage[id]
		if id != get_instance_id() and (other > own or (other == own and id < get_instance_id())):
			larger += 1
	return larger < limit


func _rebuild_mesh() -> void:
	if not is_node_ready() and _material == null:
		return
	if _quad == null:
		_quad = QuadMesh.new()
		mesh = _quad
	_quad.size = size
	_quad.material = _material if rendering else _stand_in_material()


func _set_rendering(on: bool) -> void:
	if viewport == null:
		return
	var mode: SubViewport.UpdateMode = (
		SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	)
	if viewport.render_target_update_mode != mode:
		viewport.render_target_update_mode = mode
	if rendering != on or _quad.material == null:
		rendering = on
		_quad.material = _material if on else _stand_in_material()


func _update() -> void:
	if camera == null or not is_inside_tree():
		return
	var main: Camera3D = get_viewport().get_camera_3d()
	if main == null or not is_visible_in_tree() or main == camera:
		_coverage.erase(get_instance_id())
		_set_rendering(false)
		return
	var eye: Transform3D = main.get_global_transform_interpolated()
	var xf: Transform3D = global_transform
	var normal: Vector3 = xf.basis.z.normalized()
	var distance: float = MirrorMath.signed_distance(eye.origin, xf.origin, normal)
	var projection: Projection = main.get_camera_projection()
	var screen: Vector2 = Vector2(get_viewport().get_texture().get_size())
	var margin: float = 2.0 * EDGE_MARGIN_PX / maxf(screen.y, 1.0)
	var rect: Rect2 = MirrorMath.screen_rect(projection, eye, corners(), margin)
	var near_enough: bool = eye.origin.distance_to(xf.origin) <= max_distance + size.length()
	var on_screen: bool = distance > MirrorMath.MIN_EYE_DISTANCE and rect.has_area() and near_enough
	_coverage[get_instance_id()] = rect.get_area() * 0.25 if on_screen else 0.0
	if not on_screen or not is_active():
		_set_rendering(false)
		return
	_apply_tier()
	_apply_environment(main)
	var density: float = Quality.settings(Quality.current_tier)[&"mirror_density"]
	density *= get_viewport().scaling_3d_scale
	if technique == Technique.OBLIQUE:
		_update_oblique(eye, xf.origin, normal, projection, rect, screen * density)
	else:
		_update_frustum(eye, xf, normal, distance, rect, screen * density)
	_set_rendering(true)


func _update_oblique(
	eye: Transform3D,
	centre: Vector3,
	normal: Vector3,
	projection: Projection,
	rect: Rect2,
	pixels: Vector2
) -> void:
	var reflected: Transform3D = MirrorMath.reflected_camera(eye, centre, normal)
	camera.global_transform = reflected
	camera.force_update_transform()
	var cropped: Projection = MirrorMath.crop(projection, MirrorMath.mirrored_rect(rect))
	var plane: Vector4 = MirrorMath.view_space_plane(reflected, centre, normal)
	var projections: Array[Projection] = [MirrorMath.oblique(cropped, plane)]
	RenderingServer.camera_set_xr_projections(camera.get_camera_rid(), projections)
	_uses_xr_projection = true
	_material.set_shader_parameter(&"use_screen_uv", true)
	_material.set_shader_parameter(&"screen_rect", MirrorMath.ndc_to_uv_rect(rect))
	_resize(MirrorMath.target_size(rect, pixels, 1.0, _height_cap()))


func _update_frustum(
	eye: Transform3D,
	xf: Transform3D,
	normal: Vector3,
	distance: float,
	rect: Rect2,
	pixels: Vector2
) -> void:
	if _uses_xr_projection:
		var none: Array[Projection] = []
		RenderingServer.camera_set_xr_projections(camera.get_camera_rid(), none)
		_uses_xr_projection = false
	var x_axis: Vector3 = xf.basis.x.normalized()
	var y_axis: Vector3 = xf.basis.y.normalized()
	var eye_reflected: Vector3 = MirrorMath.reflect_point(eye.origin, xf.origin, normal)
	camera.global_transform = Transform3D(Basis(-x_axis, y_axis, -normal), eye_reflected)
	camera.force_update_transform()
	var to_centre: Vector3 = xf.origin - eye_reflected
	var offset: Vector2 = Vector2(to_centre.dot(-x_axis), to_centre.dot(y_axis))
	var quad: Vector2 = world_size()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.set_frustum(quad.y, offset, maxf(distance, MirrorMath.MIN_EYE_DISTANCE), far)
	_material.set_shader_parameter(&"use_screen_uv", false)
	var on_screen_height: float = rect.size.y * 0.5 * pixels.y
	var height: int = clampi(ceili(on_screen_height), SIZE_STEP, _height_cap())
	_resize(Vector2i(maxi(2, roundi(height * quad.x / quad.y)), height))


func _resize(wanted: Vector2i) -> void:
	var next: Vector2i = MirrorMath.settle_size(viewport.size, wanted, SIZE_STEP, SHRINK_RATIO)
	if next != viewport.size:
		viewport.size = next


func _height_cap() -> int:
	var cap: int = Quality.settings(Quality.current_tier)[&"mirror_max_height"]
	return mini(cap, max_height_px) if max_height_px > 0 else cap


func _apply_tier() -> void:
	var root: Viewport = get_viewport()
	if _applied_tier == Quality.current_tier and viewport.msaa_3d == root.msaa_3d:
		return
	_applied_tier = Quality.current_tier
	var s: Dictionary[StringName, Variant] = Quality.settings(Quality.current_tier)
	# Same MSAA as the main view: mixed levels defeat pipeline precompilation (rendering.md 3.4).
	viewport.msaa_3d = root.msaa_3d
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_taa = false
	viewport.use_debanding = false
	viewport.positional_shadow_atlas_size = s[&"mirror_shadow_atlas"]
	viewport.mesh_lod_threshold = s[&"mirror_lod_threshold"]
	viewport.anisotropic_filtering_level = s[&"anisotropy"]
	viewport.use_occlusion_culling = ProjectSettings.get_setting(
		"rendering/occlusion_culling/use_occlusion_culling", false
	)


func _apply_environment(main: Camera3D) -> void:
	if mirror_environment != null:
		camera.environment = mirror_environment
		return
	var source: Environment = main.environment
	if source == null and get_world_3d() != null:
		source = get_world_3d().environment
	if source == null:
		camera.environment = FALLBACK_ENVIRONMENT
		return
	if source == _environment_source and _environment_tier == Quality.current_tier:
		return
	_environment_source = source
	_environment_tier = Quality.current_tier
	camera.environment = derive_environment(source, Quality.current_tier)


## A copy of [param source] for mirror cameras at [param tier]: linear tonemap with exposure
## and white at 1, no glow, SSR, SSIL, SDFGI, volumetric fog or colour adjustment; SSAO only
## when the tier keeps it in mirrors.
static func derive_environment(source: Environment, tier: Quality.Tier) -> Environment:
	var env: Environment = source.duplicate() as Environment
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.0
	env.glow_enabled = false
	env.ssr_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	env.adjustment_enabled = false
	var keep_ssao: bool = Quality.settings(tier)[&"mirror_ssao"]
	env.ssao_enabled = source.ssao_enabled and keep_ssao
	return env


static func _stand_in_material() -> ShaderMaterial:
	if _stand_in == null:
		_stand_in = ShaderMaterial.new()
		_stand_in.shader = preload("res://rendering/shaders/world_mono.gdshader")
		_stand_in.set_shader_parameter(&"albedo_tint", Color(0.82, 0.82, 0.82))
		_stand_in.set_shader_parameter(&"roughness_scale", 0.04)
		_stand_in.set_shader_parameter(&"metallic_scale", 1.0)
	return _stand_in
