extends SceneTree
## Look-dev review scene for third-party assets (driven by tools/assets/review.py, rendered in a window).
##
## Builds a neutral stage (grey 1 m grid, one white key light with shadows, one fill, neutral grey sky for
## reflections), lays out every model under res://assets/models and every material under res://assets/materials,
## and saves PNG captures: an overview, a close-up of every model, the material board, and one look-dev shot per
## HDRI. Overview and board shots are also saved through a luminance post shader ("_gray") to check that assets
## still read without colour, as the monochrome world requires.
##
## Usage: godot --rendering-driver vulkan --resolution 1600x900 --script review_scene.gd -- --out <dir>

const ROOT: String = "res://assets"
const SETTLE_FRAMES: int = 24
const ROW_WIDTH: float = 9.0
const GAP: float = 0.9

const GRAY_SHADER: String = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(vec3(l), 1.0);
}
"""

var out_dir: String = ""
var shots: Array[Dictionary] = []
var shot_index: int = -1
var wait: int = 0
var pending_gray: bool = false
var camera: Camera3D
var env: Environment
var neutral_sky: Sky
var gray_layer: CanvasLayer
var stage: Node3D
var model_boxes: Dictionary = {}
var models_front_z: float = 0.0
var model_nodes: Dictionary = {}
var labels: Array[Label3D] = []
var hdri_set: Node3D
var characters: Dictionary = {}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = args.find("--out")
	out_dir = args[i + 1] if i >= 0 and i + 1 < args.size() else "user://review"
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.msaa_3d = Viewport.MSAA_4X
	_build_stage()
	var models_center: Vector3 = _place_models(Vector3(0.0, 0.0, 0.0))
	var board_origin: Vector3 = Vector3(models_center.x + 16.0, 0.0, models_center.z - 2.0)
	var board_center: Vector3 = _place_materials(board_origin)
	_plan_shots(models_center, board_center)
	_place_characters(Vector3(models_center.x - 8.0, 0.0, models_center.z))


func _build_stage() -> void:
	stage = Node3D.new()
	stage.name = "Stage"
	root.add_child(stage)

	env = Environment.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.62, 0.62, 0.62)
	sky_mat.sky_horizon_color = Color(0.5, 0.5, 0.5)
	sky_mat.ground_horizon_color = Color(0.34, 0.34, 0.34)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.2)
	sky_mat.sun_angle_max = 0.0
	neutral_sky = Sky.new()
	neutral_sky.sky_material = sky_mat
	env.sky = neutral_sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.3, 0.3)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = env
	stage.add_child(world_env)

	var key: DirectionalLight3D = DirectionalLight3D.new()
	key.light_color = Color.WHITE
	key.light_energy = 2.2
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 40.0
	key.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	stage.add_child(key)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.light_color = Color.WHITE
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(-25.0, 150.0, 0.0)
	stage.add_child(fill)

	var floor_mesh: PlaneMesh = PlaneMesh.new()
	floor_mesh.size = Vector2(80.0, 80.0)
	var floor_mat: StandardMaterial3D = StandardMaterial3D.new()
	floor_mat.albedo_texture = _grid_texture()
	floor_mat.uv1_triplanar = true
	floor_mat.uv1_world_triplanar = true
	floor_mat.roughness = 0.85
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var floor_node: MeshInstance3D = MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.material_override = floor_mat
	stage.add_child(floor_node)

	camera = Camera3D.new()
	camera.fov = 50.0
	camera.near = 0.02
	stage.add_child(camera)
	camera.make_current()

	gray_layer = CanvasLayer.new()
	var rect: ColorRect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shader: Shader = Shader.new()
	shader.code = GRAY_SHADER
	var smat: ShaderMaterial = ShaderMaterial.new()
	smat.shader = shader
	rect.material = smat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gray_layer.add_child(rect)
	gray_layer.visible = false
	root.add_child(gray_layer)


func _grid_texture() -> ImageTexture:
	var size: int = 512
	var img: Image = Image.create(size, size, true, Image.FORMAT_RGB8)
	img.fill(Color(0.46, 0.46, 0.46))
	for a: int in size:
		for t: int in 3:
			img.set_pixel(a, t, Color(0.3, 0.3, 0.3))
			img.set_pixel(t, a, Color(0.3, 0.3, 0.3))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _label(text: String, pos: Vector3) -> void:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = 32
	label.pixel_size = 0.0025
	label.outline_size = 8
	label.modulate = Color(0.95, 0.95, 0.95)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	stage.add_child(label)
	labels.append(label)


func _ids(kind_dir: String) -> PackedStringArray:
	var dir_path: String = ROOT.path_join(kind_dir)
	if not DirAccess.dir_exists_absolute(dir_path):
		return PackedStringArray()
	var ids: PackedStringArray = DirAccess.get_directories_at(dir_path)
	ids.sort()
	return ids


func _merged_aabb(node: Node, parent_xf: Transform3D, box: Array[AABB]) -> void:
	var xf: Transform3D = parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var b: AABB = xf * (node as MeshInstance3D).mesh.get_aabb()
		if box.is_empty():
			box.append(b)
		else:
			box[0] = box[0].merge(b)
	for child: Node in node.get_children():
		_merged_aabb(child, xf, box)


func _place_models(origin: Vector3) -> Vector3:
	var x: float = origin.x
	var z: float = origin.z
	var row_depth: float = 0.0
	var min_corner: Vector3 = Vector3(INF, 0.0, INF)
	var max_corner: Vector3 = Vector3(-INF, 0.0, -INF)
	for id: String in _ids("models"):
		var path: String = ROOT.path_join("models").path_join(id).path_join(id + ".gltf")
		var packed: PackedScene = load(path) as PackedScene
		if packed == null:
			push_error("review: cannot load " + path)
			continue
		var inst: Node3D = packed.instantiate() as Node3D
		var boxes: Array[AABB] = []
		_merged_aabb(inst, Transform3D.IDENTITY, boxes)
		var box: AABB = boxes[0] if not boxes.is_empty() else AABB(Vector3.ZERO, Vector3.ONE)
		if x > origin.x and x + box.size.x > origin.x + ROW_WIDTH:
			x = origin.x
			z += row_depth + GAP + 0.6
			row_depth = 0.0
		var slot: Vector3 = Vector3(x + box.size.x * 0.5, 0.0, z + box.size.z * 0.5)
		inst.position = slot - Vector3(box.get_center().x, box.position.y, box.get_center().z)
		stage.add_child(inst)
		model_nodes[id] = inst
		model_boxes[id] = AABB(Vector3(x, 0.0, z), box.size)
		_label(id, Vector3(slot.x, 0.06, z + box.size.z + 0.25))
		min_corner = min_corner.min(Vector3(x, 0.0, z))
		max_corner = max_corner.max(Vector3(x + box.size.x, box.size.y, z + box.size.z))
		x += box.size.x + GAP
		row_depth = maxf(row_depth, box.size.z)
	models_front_z = max_corner.z
	return (min_corner + max_corner) * 0.5 if not model_boxes.is_empty() else origin


func _place_materials(origin: Vector3) -> Vector3:
	var ids: PackedStringArray = _ids("materials")
	var i: int = 0
	for id: String in ids:
		var mat: Material = load(ROOT.path_join("materials").path_join(id).path_join(id + ".tres")) as Material
		if mat == null:
			push_error("review: cannot load material " + id)
			continue
		var col: int = i % 7
		var row: int = i / 7
		var base: Vector3 = origin + Vector3(col * 1.4, 0.0, row * 3.0)
		var sphere: SphereMesh = SphereMesh.new()
		sphere.radius = 0.4
		sphere.height = 0.8
		sphere.radial_segments = 96
		sphere.rings = 48
		var s: MeshInstance3D = MeshInstance3D.new()
		s.mesh = sphere
		s.material_override = mat
		s.position = base + Vector3(0.0, 0.4, 0.0)
		stage.add_child(s)
		var box_mesh: BoxMesh = BoxMesh.new()
		box_mesh.size = Vector3(1.0, 0.06, 1.0)
		var b: MeshInstance3D = MeshInstance3D.new()
		b.mesh = box_mesh
		b.material_override = mat
		b.position = base + Vector3(0.0, 0.03, 1.0)
		stage.add_child(b)
		_label(id, base + Vector3(0.0, 0.08, 1.65))
		i += 1
	var rows: int = int(ceil(ids.size() / 7.0))
	return origin + Vector3(3 * 1.4, 0.4, rows * 1.5)


func _plan_shots(models_center: Vector3, board_center: Vector3) -> void:
	shots.append({"name": "models_overview", "pos": Vector3(models_center.x, 3.9, models_front_z + 3.6),
		"look": models_center + Vector3(0.0, 0.0, 0.6), "fov": 60.0, "gray": true})
	shots.append({"name": "materials_board", "pos": board_center + Vector3(0.0, 3.4, 6.0),
		"look": board_center + Vector3(0.0, -0.3, 0.2), "fov": 56.0, "gray": true})
	var last_row: Vector3 = board_center + Vector3(-4.2, -0.4, 1.5)
	shots.append({"name": "materials_closeup", "pos": last_row + Vector3(1.4, 1.5, 2.9),
		"look": last_row + Vector3(1.4, 0.3, 0.4), "fov": 44.0, "gray": true})
	for id: String in model_boxes:
		var box: AABB = model_boxes[id]
		var center: Vector3 = box.position + box.size * 0.5
		var radius: float = maxf(box.size.length() * 0.5, 0.12)
		var dir: Vector3 = Vector3(0.45, 0.42, 1.0).normalized()
		var dist: float = radius / sin(deg_to_rad(40.0) * 0.5) * 1.08
		shots.append({"name": "model_" + id, "pos": center + dir * dist, "look": center,
			"fov": 40.0, "gray": true, "solo": id})
	var spot: Vector3 = Vector3(models_center.x - 18.0, 0.0, models_center.z)
	for hdri: String in _ids("hdri"):
		shots.append({"name": "hdri_" + hdri, "hdri": hdri, "pos": spot + Vector3(0.0, 1.4, 4.2),
			"look": spot + Vector3(0.0, 1.0, 0.0), "fov": 60.0, "gray": false})


func _place_characters(origin: Vector3) -> void:
	var i: int = 0
	for id: String in _ids("characters"):
		var path: String = ROOT.path_join("characters").path_join(id).path_join(id + ".gltf")
		var packed: PackedScene = load(path) as PackedScene
		if packed == null:
			push_error("review: cannot load " + path)
			continue
		var inst: Node3D = packed.instantiate() as Node3D
		inst.position = origin + Vector3(i * 2.5, 0.0, 0.0)
		stage.add_child(inst)
		characters[id] = inst
		var c: Vector3 = inst.position
		var views: Array[Dictionary] = [
			{"name": "idle_front", "anim": "idle", "time": 0.0, "pos": Vector3(0.0, 1.1, 3.2), "look": Vector3(0.0, 0.9, 0.0)},
			{"name": "idle_side", "anim": "idle", "time": 1.0, "pos": Vector3(3.2, 1.1, 0.0), "look": Vector3(0.0, 0.9, 0.0)},
			{"name": "walk_side_a", "anim": "walk", "time": 0.0, "pos": Vector3(3.2, 1.0, 0.2), "look": Vector3(0.0, 0.9, 0.0)},
			{"name": "walk_side_b", "anim": "walk", "time": 0.25, "pos": Vector3(3.2, 1.0, 0.2), "look": Vector3(0.0, 0.9, 0.0)},
			{"name": "walk_front", "anim": "walk", "time": 0.25, "pos": Vector3(0.4, 1.2, 3.0), "look": Vector3(0.0, 0.9, 0.0)},
			{"name": "walk_back", "anim": "walk", "time": 0.75, "pos": Vector3(-0.6, 1.3, -3.0), "look": Vector3(0.0, 0.9, 0.0)},
			{"name": "face", "anim": "idle", "time": 0.0, "pos": Vector3(0.25, 1.55, 0.75), "look": Vector3(0.0, 1.5, 0.0)},
			{"name": "hands", "anim": "idle", "time": 0.0, "pos": Vector3(0.9, 1.0, 0.9), "look": Vector3(0.15, 0.8, 0.0)},
		]
		for v: Dictionary in views:
			shots.append({"name": "character_%s_%s" % [id, v["name"]], "pos": c + (v["pos"] as Vector3),
				"look": c + (v["look"] as Vector3), "fov": 40.0, "gray": v["name"] == "idle_front",
				"char": id, "anim": v["anim"], "time": v["time"]})
		i += 1


func _pose_character(shot: Dictionary) -> void:
	if not shot.has("char"):
		return
	var inst: Node3D = characters[shot["char"]]
	var players: Array[Node] = inst.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("review: no AnimationPlayer in " + str(shot["char"]))
		return
	var player: AnimationPlayer = players[0] as AnimationPlayer
	var anim: String = str(shot["anim"])
	if not player.has_animation(anim):
		push_error("review: animation %s missing (have %s)" % [anim, str(player.get_animation_list())])
		return
	player.play(anim)
	player.seek(float(shot["time"]), true)
	player.pause()


func _set_hdri(hdri: String) -> void:
	if hdri == "":
		env.sky = neutral_sky
		env.background_mode = Environment.BG_COLOR
		if hdri_set != null:
			hdri_set.visible = false
		return
	var tex: Texture2D = load(ROOT.path_join("hdri").path_join(hdri).path_join(hdri + ".hdr")) as Texture2D
	var pano: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
	pano.panorama = tex
	var sky: Sky = Sky.new()
	sky.sky_material = pano
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	if hdri_set == null:
		hdri_set = Node3D.new()
		stage.add_child(hdri_set)
		var chrome: StandardMaterial3D = StandardMaterial3D.new()
		chrome.metallic = 1.0
		chrome.roughness = 0.04
		var grey: StandardMaterial3D = StandardMaterial3D.new()
		grey.albedo_color = Color(0.5, 0.5, 0.5)
		grey.roughness = 0.7
		var mats: Array[Material] = [chrome, grey]
		for k: int in mats.size():
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			sm.radial_segments = 96
			sm.rings = 48
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = sm
			mi.material_override = mats[k]
			mi.position = Vector3(-0.7 + k * 1.4, 1.2, 0.0)
			hdri_set.add_child(mi)
	var c: Vector3 = (shots[shot_index]["look"] as Vector3)
	hdri_set.position = Vector3(c.x, 0.0, c.z)
	hdri_set.visible = true


func _process(_delta: float) -> bool:
	if wait > 0:
		wait -= 1
		return false
	if shot_index >= 0:
		var current: Dictionary = shots[shot_index]
		if pending_gray:
			_capture(str(current["name"]) + "_gray")
			pending_gray = false
			gray_layer.visible = false
		else:
			_capture(str(current["name"]))
			if bool(current["gray"]):
				pending_gray = true
				gray_layer.visible = true
				wait = 4
				return false
	shot_index += 1
	if shot_index >= shots.size():
		print("DOT_REVIEW_DONE shots=%d out=%s" % [shots.size(), out_dir])
		return true
	var shot: Dictionary = shots[shot_index]
	_set_hdri(str(shot.get("hdri", "")))
	var solo: String = str(shot.get("solo", ""))
	for id: String in model_nodes:
		(model_nodes[id] as Node3D).visible = solo == "" or solo == id
	for label: Label3D in labels:
		label.visible = solo == ""
	_pose_character(shot)
	camera.fov = float(shot["fov"])
	camera.position = shot["pos"] as Vector3
	camera.look_at(shot["look"] as Vector3, Vector3.UP)
	wait = SETTLE_FRAMES
	return false


func _capture(name: String) -> void:
	var img: Image = root.get_texture().get_image()
	var path: String = out_dir.path_join(name + ".png")
	img.save_png(path)
	print("DOT_REVIEW_SHOT ", path)
