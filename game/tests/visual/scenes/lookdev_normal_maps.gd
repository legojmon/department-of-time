extends VBoxContainer
## Orientation check of normal mapping in the project's shaders: the same dome normal map on
## boxes with the engine's [StandardMaterial3D] and with [code]world_mono[/code] /
## [code]chroma_object[/code], seen from two opposite corners so all six sides show. The light
## comes from the upper left of each view, so every dome must be lit on its upper left, and
## neighbouring boxes of a pair must look the same. Noise normal maps hide a flipped axis; this
## does not.
## [br][br]
## Left to right (in the upper view; mirrored in the lower): triplanar engine, triplanar
## world_mono, UV engine, UV world_mono, UV chroma_object.

const WORLD_MONO: Shader = preload("res://rendering/shaders/world_mono.gdshader")
const CHROMA_OBJECT: Shader = preload("res://rendering/shaders/chroma_object.gdshader")
const ALBEDO: Color = Color(0.5, 0.5, 0.5)
const ROUGHNESS: float = 0.6
## A [BoxMesh] lays its sides out in 3 x 2 cells; this puts one whole texture on each side.
const BOX_UV: Vector2 = Vector2(3.0, 2.0)
## Middle of the row of boxes.
const MIDDLE: Vector3 = Vector3(0.5, 0.5, 0.5)


func _ready() -> void:
	var dome: Texture2D = _dome_texture()
	var boxes: Node3D = Node3D.new()
	var materials: Array[Material] = [
		_engine_material(dome, true),
		_own_material(WORLD_MONO, dome, true),
		_engine_material(dome, false),
		_own_material(WORLD_MONO, dome, false),
		_own_material(CHROMA_OBJECT, dome, false),
	]
	for i: int in materials.size():
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = Vector3.ONE * 0.98
		var box: MeshInstance3D = MeshInstance3D.new()
		box.mesh = mesh
		box.material_override = materials[i]
		# On half integers, so one 1 m tile of the world-space projection covers one side.
		box.position = MIDDLE + Vector3(float(i - 2) * 2.0, 0.0, 0.0)
		boxes.add_child(box)
	_view(Vector3(3, 5, 9)).add_child(boxes)
	_view(Vector3(-3, -5, -9)).add_child(boxes.duplicate())


func _view(from: Vector3) -> SubViewport:
	var container: SubViewportContainer = SubViewportContainer.new()
	container.stretch = true
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(container)
	var viewport: SubViewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.3
	camera.cull_mask = RenderLayers.WORLD
	viewport.add_child(camera)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.12, 0.12, 0.12)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.15
	camera.environment = environment
	camera.look_at_from_position(MIDDLE + from, MIDDLE)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation = Vector3(-0.6, -0.6, 0.0)
	camera.add_child(light)
	return viewport


func _engine_material(normal_map: Texture2D, triplanar: bool) -> StandardMaterial3D:
	var surface: StandardMaterial3D = StandardMaterial3D.new()
	surface.albedo_color = ALBEDO
	surface.roughness = ROUGHNESS
	surface.normal_enabled = true
	surface.normal_texture = normal_map
	surface.uv1_scale = Vector3.ONE if triplanar else Vector3(BOX_UV.x, BOX_UV.y, 1.0)
	surface.uv1_triplanar = triplanar
	surface.uv1_world_triplanar = triplanar
	return surface


func _own_material(shader: Shader, normal_map: Texture2D, triplanar: bool) -> ShaderMaterial:
	var surface: ShaderMaterial = ShaderMaterial.new()
	surface.shader = shader
	surface.set_shader_parameter(&"albedo_tint", ALBEDO)
	surface.set_shader_parameter(&"roughness_scale", ROUGHNESS)
	surface.set_shader_parameter(&"normal_tex", normal_map)
	surface.set_shader_parameter(&"uv_scale", BOX_UV)
	surface.set_shader_parameter(&"triplanar", triplanar)
	return surface


## The normal map of a dome, Y+ (green is the slope towards the top of the picture).
func _dome_texture() -> Texture2D:
	var side: int = 256
	var image: Image = Image.create(side, side, false, Image.FORMAT_RGB8)
	for y: int in side:
		for x: int in side:
			var at: Vector2 = Vector2(x + 0.5, side - y - 0.5) / float(side) * 2.0 - Vector2.ONE
			at /= 0.86
			var normal: Vector3 = Vector3(0, 0, 1)
			if at.length() < 1.0:
				normal = Vector3(at.x * 0.8, at.y * 0.8, 1.0).normalized()
			var packed: Vector3 = normal * 0.5 + Vector3.ONE * 0.5
			image.set_pixel(x, y, Color(packed.x, packed.y, packed.z))
	return ImageTexture.create_from_image(image)
