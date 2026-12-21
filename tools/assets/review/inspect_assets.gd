extends SceneTree
## Headless inspection of imported third-party assets (driven by tools/assets/review.py).
##
## For every texture under res://assets it checks the GPU format and mipmaps that the sidecar presets promise
## (albedo/ORM/data -> DXT1, normal -> RGTC_RG, HDRI -> BPTC_RGBFU). For every glTF it instantiates the scene and
## reports meshes, triangles, UV2, materials (AO slot, culling, transparency) and glass markers.
## Prints one "DOT_INSPECT {json}" line per file and quits with the number of problems as exit code.

const ROOT: String = "res://assets"


func _initialize() -> void:
	var problems: int = 0
	var paths: PackedStringArray = _walk(ROOT)
	for path: String in paths:
		var ext: String = path.get_extension().to_lower()
		if ext in ["jpg", "jpeg", "png", "hdr"]:
			problems += _check_texture(path)
		elif ext == "gltf":
			problems += _check_scene(path)
	print("DOT_INSPECT_DONE problems=%d files=%d" % [problems, paths.size()])
	quit(mini(problems, 100))


func _walk(dir_path: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for sub: String in DirAccess.get_directories_at(dir_path):
		if sub.begins_with(".") or sub == "_review":
			continue
		out.append_array(_walk(dir_path.path_join(sub)))
	for file: String in DirAccess.get_files_at(dir_path):
		out.append(dir_path.path_join(file))
	return out


func _expected_formats(path: String) -> Array[int]:
	var file: String = path.get_file().to_lower()
	if file.ends_with(".hdr"):
		return [Image.FORMAT_BPTC_RGBFU]
	if file.contains("_nor_gl") or file.contains("_normal"):
		return [Image.FORMAT_RGTC_RG]
	return [Image.FORMAT_DXT1, Image.FORMAT_DXT5, Image.FORMAT_BPTC_RGBA]


func _check_texture(path: String) -> int:
	var tex: Texture2D = load(path) as Texture2D
	var report: Dictionary = {"file": path, "type": "texture"}
	var problems: int = 0
	if tex == null:
		report["error"] = "failed to load"
		print("DOT_INSPECT ", JSON.stringify(report))
		return 1
	var img: Image = tex.get_image()
	if img == null:
		report["error"] = "no image data"
		print("DOT_INSPECT ", JSON.stringify(report))
		return 1
	report["format"] = img.get_format()
	report["size"] = [img.get_width(), img.get_height()]
	report["mipmaps"] = img.has_mipmaps()
	report["bytes"] = img.get_data_size()
	var expected: Array[int] = _expected_formats(path)
	if not expected.has(img.get_format()):
		report["error"] = "format %d not in %s" % [img.get_format(), str(expected)]
		problems += 1
	if not img.has_mipmaps():
		report["error"] = str(report.get("error", "")) + " no mipmaps"
		problems += 1
	print("DOT_INSPECT ", JSON.stringify(report))
	return problems


func _check_scene(path: String) -> int:
	var packed: PackedScene = load(path) as PackedScene
	var report: Dictionary = {"file": path, "type": "scene"}
	if packed == null:
		report["error"] = "failed to load"
		print("DOT_INSPECT ", JSON.stringify(report))
		return 1
	var root_node: Node = packed.instantiate()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	var tris: int = 0
	var uv2_meshes: int = 0
	var materials: Dictionary = {}
	var problems: int = 0
	for mi: MeshInstance3D in meshes:
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		var array_mesh: ArrayMesh = mesh as ArrayMesh
		if array_mesh != null and array_mesh.lightmap_size_hint != Vector2i.ZERO:
			uv2_meshes += 1
		for s: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.size() > 0:
				tris += indices.size() / 3
			else:
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				tris += verts.size() / 3
			var mat: Material = mi.get_active_material(s)
			if mat == null:
				continue
			var key: String = mat.resource_name
			if materials.has(key):
				continue
			var info: Dictionary = {"class": mat.get_class()}
			var std: BaseMaterial3D = mat as BaseMaterial3D
			if std != null:
				info["albedo_tex"] = std.albedo_texture != null
				info["normal_tex"] = std.normal_texture != null
				info["rough_tex"] = std.roughness_texture != null
				info["ao"] = std.ao_enabled
				info["cull"] = std.cull_mode
				info["transparency"] = std.transparency
				var meta_extras: Variant = mat.get_meta("extras", {})
				info["extras"] = meta_extras
				if key.to_lower().contains("glass") and std.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					info["error"] = "glass imported opaque"
					problems += 1
			materials[key] = info
	report["meshes"] = meshes.size()
	report["triangles"] = tris
	report["uv2_meshes"] = uv2_meshes
	report["materials"] = materials
	report["aabb"] = _scene_aabb(root_node)
	print("DOT_INSPECT ", JSON.stringify(report))
	root_node.free()
	return problems


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)


func _scene_aabb(root_node: Node) -> Array[float]:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	var box: AABB = AABB()
	var first: bool = true
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var xf: Transform3D = _global_xform(mi)
		var b: AABB = xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return [box.size.x, box.size.y, box.size.z]


func _global_xform(node: Node3D) -> Transform3D:
	var xf: Transform3D = node.transform
	var parent: Node = node.get_parent()
	while parent != null and parent is Node3D:
		xf = (parent as Node3D).transform * xf
		parent = parent.get_parent()
	return xf
