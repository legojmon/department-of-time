extends SceneTree
## Compiles every GDScript in the project with the project's warning levels.
## Usage: godot --headless --path game -s res://tools/ci/check_scripts.gd
## Exit code 0 = every script compiles, 1 = at least one failed.
##
## Works in _initialize(), not _init(): autoload singletons are registered only after
## _init() returns, and scripts that name them fail to compile before that.

const _SKIP_DIRS: PackedStringArray = ["res://addons", "res://.godot"]


func _initialize() -> void:
	var self_script: Script = get_script()
	var failed: PackedStringArray = []
	var paths: PackedStringArray = _collect("res://")
	for path: String in paths:
		if path == self_script.resource_path:
			continue  # Reloading the running script corrupts the VM state.
		var script: GDScript = ResourceLoader.load(path, "GDScript") as GDScript
		if script == null or not (script.can_instantiate() or script.is_abstract()):
			failed.append(path)
	for path: String in failed:
		printerr("COMPILE FAIL: ", path)
	print("check_scripts: %d checked, %d failed" % [paths.size(), failed.size()])
	quit(1 if not failed.is_empty() else 0)


func _collect(dir_path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	if dir_path in _SKIP_DIRS:
		return found
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.get_extension() == "gd":
			found.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		found.append_array(_collect(dir_path.path_join(sub_dir)))
	return found
