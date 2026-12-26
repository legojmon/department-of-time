extends SceneTree
## Headless half of tools/bake/bake.ps1: snapshots the bake outputs before the editor runs
## and verifies them and the bake log afterwards.
## [codeblock]
## godot --headless --path game -s res://addons/dot_bake/bake_cli.gd -- \
##       --prepare --scenes=res://a.tscn,res://b.tscn --state=C:/abs/state.json
## godot --headless --path game -s res://addons/dot_bake/bake_cli.gd -- \
##       --verify --scenes=... --state=C:/abs/state.json --log=C:/abs/bake.log
## [/codeblock]
## Exit codes: 0 good, 1 bake problems (printed one per line as DOT_BAKE PROBLEM), 2 bad
## arguments or unreadable files.


func _initialize() -> void:
	var options: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var scenes: PackedStringArray = str(options.get("scenes", "")).split(",", false)
	var state_path: String = str(options.get("state", ""))
	if scenes.is_empty() or state_path.is_empty():
		printerr("bake_cli: --prepare|--verify --scenes=<res,...> --state=<abs json> [--log=<abs>]")
		quit(2)
		return
	if options.has("prepare"):
		quit(_prepare(scenes, state_path))
	elif options.has("verify"):
		quit(_verify(scenes, state_path, str(options.get("log", ""))))
	else:
		printerr("bake_cli: give --prepare or --verify")
		quit(2)


func _prepare(scenes: PackedStringArray, state_path: String) -> int:
	var state: Dictionary = BakeManifest.snapshot(BakeManifest.outputs_of(scenes))
	var file: FileAccess = FileAccess.open(state_path, FileAccess.WRITE)
	if file == null:
		printerr("bake_cli: cannot write ", state_path)
		return 2
	file.store_string(JSON.stringify(state, "\t"))
	print("bake_cli: snapshot of %d output(s) -> %s" % [state.size(), state_path])
	return 0


func _verify(scenes: PackedStringArray, state_path: String, log_path: String) -> int:
	var before_text: String = FileAccess.get_file_as_string(state_path)
	var parsed: Variant = JSON.parse_string(before_text)
	if not parsed is Dictionary:
		printerr("bake_cli: cannot read ", state_path)
		return 2
	var before: Dictionary = parsed
	var after: Dictionary = BakeManifest.snapshot(BakeManifest.outputs_of(scenes))
	var log_text: String = (
		FileAccess.get_file_as_string(log_path) if not log_path.is_empty() else ""
	)
	if log_text.is_empty():
		printerr("bake_cli: the bake log is empty or missing: ", log_path)
		return 2
	var found: PackedStringArray = BakeManifest.problems(
		scenes, BakeManifest.scan_log(log_text), BakeManifest.unchanged(before, after)
	)
	for problem: String in found:
		print("DOT_BAKE PROBLEM ", problem)
	print("bake_cli: %s" % ("verified" if found.is_empty() else "%d problem(s)" % found.size()))
	return 0 if found.is_empty() else 1
