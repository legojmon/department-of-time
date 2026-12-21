extends SceneTree
## Gives every text scene and resource under res:// a UID when its header has none.
## Files written by scripts or by hand have no UID, and --import does not add one.
## Usage: godot --headless --path game -s res://tools/ci/assign_uids.gd [-- --check]
## With --check nothing is written. Exit code 0 = every file has a UID (or was given one),
## 1 = --check found files without a UID, or stamping a file failed.

const _SKIP_DIRS: PackedStringArray = ["res://addons", "res://.godot"]
const _EXTENSIONS: PackedStringArray = ["tscn", "tres"]


func _initialize() -> void:
	var check_only: bool = OS.get_cmdline_user_args().has("--check")
	var missing: PackedStringArray = []
	var failed: int = 0
	for path: String in _collect("res://"):
		if _has_uid(path):
			continue
		missing.append(path)
		if check_only:
			printerr("NO UID: ", path)
			continue
		var err: Error = ResourceSaver.set_uid(path, ResourceUID.create_id())
		if err == OK:
			print("stamped ", path)
		else:
			failed += 1
			printerr("cannot stamp %s: %s" % [path, error_string(err)])
	print("assign_uids: %d without uid, %d failed" % [missing.size(), failed])
	quit(1 if failed > 0 or (check_only and not missing.is_empty()) else 0)


func _has_uid(path: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_line().contains(' uid="uid://')


func _collect(dir_path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	if dir_path in _SKIP_DIRS:
		return found
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.get_extension() in _EXTENSIONS:
			found.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		found.append_array(_collect(dir_path.path_join(sub_dir)))
	return found
