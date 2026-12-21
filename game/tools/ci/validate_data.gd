extends SceneTree
## Loads every resource under res://data, runs validate() on each one that defines it and
## checks that ids are unique within each top-level data folder (archetypes, stages, ...).
## Usage: godot --headless --path game -s res://tools/ci/validate_data.gd
## Exit code 0 = all valid (or no data yet), 1 = problems found.

const _DATA_ROOT: String = "res://data"


func _initialize() -> void:
	var problem_count: int = 0
	var paths: PackedStringArray = _collect(_DATA_ROOT)
	var owners: Dictionary[String, String] = {}  # "<folder>/<id>" -> first path with that id
	for path: String in paths:
		var resource: Resource = ResourceLoader.load(path)
		if resource == null:
			problem_count += 1
			printerr("%s: failed to load" % path)
			continue
		if resource.has_method(&"validate"):
			var problems: PackedStringArray = resource.call(&"validate")
			for problem: String in problems:
				problem_count += 1
				printerr("%s: %s" % [path, problem])
		var raw_id: Variant = resource.get(&"id")
		if raw_id is StringName or raw_id is String:
			var key: String = "%s/%s" % [_top_folder(path), raw_id]
			if owners.has(key):
				problem_count += 1
				printerr("%s: id '%s' is also used by %s" % [path, raw_id, owners[key]])
			else:
				owners[key] = path
	print("validate_data: %d files, %d problems" % [paths.size(), problem_count])
	quit(1 if problem_count > 0 else 0)


func _top_folder(path: String) -> String:
	return path.trim_prefix(_DATA_ROOT + "/").get_slice("/", 0)


func _collect(dir_path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.get_extension() in ["tres", "res"]:
			found.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		found.append_array(_collect(dir_path.path_join(sub_dir)))
	return found
