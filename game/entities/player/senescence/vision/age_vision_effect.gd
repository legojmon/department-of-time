class_name AgeVisionEffect
extends CompositorEffect
## Draws the view through old eyes: a compositor effect on the player's camera that runs
## after the transparent pass, on the 3D image only.
##
## Nine small compute passes: the scene at half and quarter resolution (the blur stack,
## with the near blur level of each pixel from the depth buffer), the scattered light at an
## eighth and below (halo, veil, starburst), one pixel that remembers the brightness the
## eye is used to, and a full-resolution pass that writes the result back into the scene
## colour. Everything is measured in shares of the view height, so the look does not
## change with the render resolution or the 3D scale.
## [br][br]
## The HUD is not touched: canvas layers are drawn after the 3D image. The effect belongs
## to one [Camera3D] (through its [member Camera3D.compositor]), so mirror cameras and
## other viewports stay sharp. Set [member CompositorEffect.enabled] to false at the print
## age: a disabled effect is never called and costs nothing.
## [br][br]
## Needs the Forward+ renderer; without a [RenderingDevice] (headless runs, the
## Compatibility renderer) it does nothing.

const CONTEXT: StringName = &"age_vision"
const SHADER_DIR: String = "res://entities/player/senescence/vision/"
const SHADERS: Array[StringName] = [&"downsample", &"blur", &"adapt", &"stray", &"composite"]
## Bytes of the uniform block: twelve vec4.
const BLOCK_FLOATS: int = 48
## Brightness above which a source throws a halo, in scene-linear units.
const GLARE_THRESHOLD: float = 1.1
## Brightness above which a source throws spikes.
const STREAK_THRESHOLD: float = 2.0
## Length of the spikes at full strength, as a share of the view height.
const STREAK_LENGTH: float = 0.13
## Darkening of the view under a floater at full visibility.
const FLOATER_DARKNESS: float = 0.09
## The view never gets darker than this share while the eye adapts.
const ADAPT_MIN_GAIN: float = 0.45
## Seconds the eye needs to get used to a brighter view, at any age.
const ADAPT_UP_S: float = 0.25

## Marks the start of every pass with a GPU timestamp named "age_vision/<pass>" and the
## end of the effect with "age_vision/end". For measuring only.
var profile_passes: bool = false

var _rd: RenderingDevice
var _mutex: Mutex = Mutex.new()
var _params: AgeVisionParams = AgeVisionParams.new()
var _shaders: Dictionary[StringName, RID] = {}
var _pipelines: Dictionary[StringName, RID] = {}
var _failed: bool = false
var _block: RID
var _linear: RID
var _nearest: RID
var _last_time: float = 0.0
var _floaters: AgeFloaters = AgeFloaters.new()


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	enabled = false
	_rd = RenderingServer.get_rendering_device()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		# Freeing a shader frees the pipelines that depend on it.
		for shader: RID in _shaders.values():
			if shader.is_valid():
				_rd.free_rid(shader)
		for rid: RID in [_block, _linear, _nearest]:
			if rid.is_valid():
				_rd.free_rid(rid)


## Sets what the eyes do from the next frame on and switches the effect on or off to
## match. Call from the main thread; the snapshot is copied.
func set_params(params: AgeVisionParams) -> void:
	var copy: AgeVisionParams = params.duplicate_params()
	_mutex.lock()
	_params = copy
	_mutex.unlock()
	enabled = can_render() and not copy.is_neutral()


## True when this process can run the effect at all.
func can_render() -> bool:
	return _rd != null and not _failed


func _render_callback(callback_type: int, render_data: RenderData) -> void:
	if _rd == null or callback_type != CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT:
		return
	if not _ensure_pipelines():
		return
	var buffers: RenderSceneBuffersRD = (
		render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	)
	var scene_data: RenderSceneData = render_data.get_render_scene_data()
	if buffers == null or scene_data == null:
		return
	var size: Vector2i = buffers.get_internal_size()
	if size.x < 64 or size.y < 64:
		return
	_mutex.lock()
	var params: AgeVisionParams = _params
	_mutex.unlock()
	var delta: float = clampf(params.time_s - _last_time, 0.0, 0.1)
	_last_time = params.time_s
	var projection: Projection = scene_data.get_cam_projection()
	_floaters.step(delta, scene_data.get_cam_transform().basis, projection.get_fov())
	_update_block(params, projection, size, delta)
	var fresh: bool = _ensure_textures(buffers, size)
	for view: int in buffers.get_view_count():
		_render_view(buffers, view, size, fresh)
	if profile_passes:
		_rd.capture_timestamp("age_vision/end")


func _render_view(buffers: RenderSceneBuffersRD, view: int, size: Vector2i, fresh: bool) -> void:
	var color: RID = buffers.get_color_layer(view)
	var depth: RID = buffers.get_depth_layer(view)
	var half: RID = buffers.get_texture(CONTEXT, &"half")
	var quarter: RID = buffers.get_texture(CONTEXT, &"quarter")
	var smooth: RID = buffers.get_texture(CONTEXT, &"smooth")
	var stray_8: RID = buffers.get_texture(CONTEXT, &"stray_8")
	var stray_16: RID = buffers.get_texture(CONTEXT, &"stray_16")
	var stray_32: RID = buffers.get_texture(CONTEXT, &"stray_32")
	var stray: RID = buffers.get_texture(CONTEXT, &"stray")
	var state: RID = buffers.get_texture(CONTEXT, &"state")
	var half_size: Vector2i = _scaled(size, 2)
	var quarter_size: Vector2i = _scaled(size, 4)
	var eighth_size: Vector2i = _scaled(size, 8)

	_dispatch(
		&"downsample",
		[
			_block_uniform(),
			_sampler(1, _linear, color),
			_sampler(2, _nearest, depth),
			_image(3, half)
		],
		_downsample_constants(half_size, size),
		half_size
	)
	_blur(half, quarter, half_size, quarter_size, 1.0, false)
	_blur(quarter, smooth, quarter_size, quarter_size, 0.5, false)
	_blur(smooth, stray_8, quarter_size, eighth_size, 1.0, true)
	_blur(stray_8, stray_16, eighth_size, _scaled(size, 16), 1.0, false)
	_blur(stray_16, stray_32, _scaled(size, 16), _scaled(size, 32), 1.0, false)
	_dispatch(
		&"adapt",
		[_block_uniform(), _sampler(1, _linear, stray_32), _image(2, state)],
		PackedFloat32Array([1.0 if fresh else 0.0, 0.0, 0.0, 0.0]).to_byte_array(),
		Vector2i.ONE,
		1
	)
	_dispatch(
		&"stray",
		[
			_block_uniform(),
			_sampler(1, _linear, stray_8),
			_sampler(2, _linear, stray_16),
			_sampler(3, _linear, stray_32),
			_image(4, stray),
		],
		_size_constants(eighth_size),
		eighth_size
	)
	_dispatch(
		&"composite",
		[
			_block_uniform(),
			_image(1, color),
			_sampler(2, _nearest, depth),
			_sampler(3, _linear, half),
			_sampler(4, _linear, smooth),
			_sampler(5, _linear, stray),
			_sampler(6, _nearest, state),
		],
		_size_constants(size),
		size
	)


func _blur(
	from: RID, to: RID, from_size: Vector2i, to_size: Vector2i, spread: float, boost: bool
) -> void:
	# Four bilinear taps [param spread] source texels from the centre: 1.0 when halving (the
	# centre sits on a texel corner, so that is a 4 x 4 box), 0.5 to smooth at the same size
	# (a 3 x 3 tent).
	var constants: PackedByteArray = PackedInt32Array([to_size.x, to_size.y]).to_byte_array()
	var numbers: PackedFloat32Array = PackedFloat32Array(
		[
			1.0 / float(to_size.x),
			1.0 / float(to_size.y),
			spread / float(from_size.x),
			spread / float(from_size.y),
			1.0 if boost else 0.0,
			0.0,
		]
	)
	constants.append_array(numbers.to_byte_array())
	_dispatch(
		&"blur", [_block_uniform(), _sampler(1, _linear, from), _image(2, to)], constants, to_size
	)


func _dispatch(
	pass_name: StringName,
	uniforms: Array[RDUniform],
	constants: PackedByteArray,
	size: Vector2i,
	group: int = 8
) -> void:
	if profile_passes:
		_rd.capture_timestamp("age_vision/%s" % pass_name)
	var uniform_set: RID = UniformSetCacheRD.get_cache(_shaders[pass_name], 0, uniforms)
	var list: int = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipelines[pass_name])
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, constants, constants.size())
	@warning_ignore("integer_division")
	_rd.compute_list_dispatch(list, (size.x - 1) / group + 1, (size.y - 1) / group + 1, 1)
	_rd.compute_list_end()


## Fills the uniform block (the layout is in age_vision_params.inc).
func _update_block(
	params: AgeVisionParams, projection: Projection, size: Vector2i, delta: float
) -> void:
	var fov_vertical: float = AgeVisionParams.vertical_fov_degrees(projection)
	var aspect: float = float(size.x) / float(size.y)
	var tint: Color = Color.WHITE.lerp(AgeVisionParams.LENS_TINT, params.lens_tint)
	var sepia: Color = AgeVisionParams.SEPIA_TONE
	var data: PackedFloat32Array = PackedFloat32Array()
	(
		data
		. append_array(
			[
				projection.w.z,
				projection.z.z,
				params.near_focus_d,
				params.blur_per_dioptre(fov_vertical),
			]
		)
	)
	(
		data
		. append_array(
			[
				params.far_blur,
				params.near_blur_limit,
				1.0 if params.has_blur() else 0.0,
				params.debug_view,
			]
		)
	)
	data.append_array([params.haze, params.contrast_veil, params.glare, GLARE_THRESHOLD])
	data.append_array([params.starburst, STREAK_LENGTH, aspect, STREAK_THRESHOLD])
	data.append_array([tint.r, tint.g, tint.b, 0.0])
	data.append_array([sepia.r, sepia.g, sepia.b, params.sepia])
	data.append_array([params.vignette, 0.32, 0.95, params.floaters * FLOATER_DARKNESS])
	(
		data
		. append_array(
			[
				1.0 - exp(-delta / ADAPT_UP_S),
				1.0 - exp(-delta / maxf(params.dark_adapt_s, 0.01)),
				params.dark_adapt_strength,
				ADAPT_MIN_GAIN,
			]
		)
	)
	data.append_array(_floaters.packed())
	var bytes: PackedByteArray = data.to_byte_array()
	_rd.buffer_update(_block, 0, bytes.size(), bytes)


## Creates the working textures when they are missing or the view changed size. Returns
## true when they are new (the adaptation memory then starts from the view in front of it).
func _ensure_textures(buffers: RenderSceneBuffersRD, size: Vector2i) -> bool:
	var half_size: Vector2i = _scaled(size, 2)
	if buffers.has_texture(CONTEXT, &"half"):
		var format: RDTextureFormat = buffers.get_texture_format(CONTEXT, &"half")
		if int(format.width) == half_size.x and int(format.height) == half_size.y:
			return false
		buffers.clear_context(CONTEXT)
	var sizes: Dictionary[StringName, Vector2i] = {
		&"half": half_size,
		&"quarter": _scaled(size, 4),
		&"smooth": _scaled(size, 4),
		&"stray_8": _scaled(size, 8),
		&"stray_16": _scaled(size, 16),
		&"stray_32": _scaled(size, 32),
		&"stray": _scaled(size, 8),
		&"state": Vector2i.ONE,
	}
	var usage: int = (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	)
	for texture_name: StringName in sizes:
		buffers.create_texture(
			CONTEXT,
			texture_name,
			RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
			usage,
			RenderingDevice.TEXTURE_SAMPLES_1,
			sizes[texture_name],
			1,
			1,
			true,
			false
		)
	return true


## Loads the shaders and builds the pipelines, the samplers and the uniform block once.
func _ensure_pipelines() -> bool:
	if _failed:
		return false
	if not _pipelines.is_empty():
		return true
	for pass_name: StringName in SHADERS:
		var file: RDShaderFile = load(SHADER_DIR + "age_vision_%s.glsl" % pass_name) as RDShaderFile
		var spirv: RDShaderSPIRV = file.get_spirv() if file != null else null
		if spirv == null or not spirv.compile_error_compute.is_empty():
			push_error("AgeVisionEffect: shader %s did not compile" % pass_name)
			_failed = true
			return false
		var shader: RID = _rd.shader_create_from_spirv(spirv)
		_shaders[pass_name] = shader
		_pipelines[pass_name] = _rd.compute_pipeline_create(shader)
	var linear_state: RDSamplerState = RDSamplerState.new()
	linear_state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear_state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear_state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	linear_state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_linear = _rd.sampler_create(linear_state)
	var nearest_state: RDSamplerState = RDSamplerState.new()
	nearest_state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	nearest_state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_nearest = _rd.sampler_create(nearest_state)
	var zeros: PackedByteArray = PackedByteArray()
	zeros.resize(BLOCK_FLOATS * 4)
	_block = _rd.uniform_buffer_create(zeros.size(), zeros)
	return true


func _block_uniform() -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	uniform.binding = 0
	uniform.add_id(_block)
	return uniform


func _sampler(binding: int, sampler: RID, texture: RID) -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	uniform.binding = binding
	uniform.add_id(sampler)
	uniform.add_id(texture)
	return uniform


func _image(binding: int, texture: RID) -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform


static func _size_constants(size: Vector2i) -> PackedByteArray:
	var constants: PackedByteArray = PackedInt32Array([size.x, size.y]).to_byte_array()
	constants.append_array(
		PackedFloat32Array([1.0 / float(size.x), 1.0 / float(size.y)]).to_byte_array()
	)
	return constants


static func _downsample_constants(size: Vector2i, source_size: Vector2i) -> PackedByteArray:
	var constants: PackedByteArray = _size_constants(size)
	constants.append_array(PackedInt32Array([source_size.x, source_size.y, 0, 0]).to_byte_array())
	return constants


static func _scaled(size: Vector2i, divisor: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(
		maxi((size.x + divisor - 1) / divisor, 1), maxi((size.y + divisor - 1) / divisor, 1)
	)
