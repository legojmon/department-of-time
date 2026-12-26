class_name BakeManifest
extends RefCounted
## Pure logic of lightmap bake verification, shared by the editor plugin, the command-line
## verifier and the unit tests: which files a bake writes, a snapshot of them, whether they
## changed, and what a bake log says. Godot's exit code after a bake is not trustworthy (it
## exits 0 after script and bake errors), so a bake only counts when its output files changed
## and its log is clean.

## Line the plugin prints when a scene baked.
const OK_TAG: String = "DOT_BAKE OK"
## Line the plugin prints when a scene failed.
const FAILED_TAG: String = "DOT_BAKE FAILED"
## Last line the plugin prints.
const FINISHED_TAG: String = "DOT_BAKE finished failed="
## Log fragments that mean the bake went wrong even when every scene printed OK.
const ERROR_MARKERS: Array[String] = [
	"BAKE_ERROR", "SCRIPT ERROR:", "ERROR: Shader compilation failed"
]


## The files a bake of [param scene_path] writes: the lightmap data next to the scene
## ([code]<scene>.lmbake[/code]) and its texture atlas ([code]<scene>.exr[/code]).
static func expected_outputs(scene_path: String) -> PackedStringArray:
	var base: String = scene_path.get_basename()
	return PackedStringArray([base + ".lmbake", base + ".exr"])


## Every expected output of every scene in [param scenes].
static func outputs_of(scenes: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for scene: String in scenes:
		out.append_array(expected_outputs(scene))
	return out


## The state of [param paths] on disk: path -> {exists, modified, md5}.
static func snapshot(paths: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for path: String in paths:
		var exists: bool = FileAccess.file_exists(path)
		out[path] = {
			"exists": exists,
			"modified": FileAccess.get_modified_time(path) if exists else 0,
			"md5": FileAccess.get_md5(path) if exists else "",
		}
	return out


## The paths of [param after] that are missing or identical to [param before] (content and
## time): the outputs a bake did not write.
static func unchanged(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for path: Variant in after:
		var now: Dictionary = after[path]
		if not now.get("exists", false):
			out.append(str(path))
			continue
		var then: Dictionary = before.get(path, {})
		var same_content: bool = then.get("md5", "") == now.get("md5", "")
		var same_time: bool = then.get("modified", -1) == now.get("modified", -2)
		if then.get("exists", false) and same_content and same_time:
			out.append(str(path))
	return out


## What a bake log says: {"ok": scenes that printed OK, "failed": scenes that printed
## FAILED, "errors": error lines, "finished": the plugin reached its end, "failed_count":
## the count it printed (-1 when missing)}.
static func scan_log(text: String) -> Dictionary:
	var ok: PackedStringArray = []
	var failed: PackedStringArray = []
	var errors: PackedStringArray = []
	var finished: bool = false
	var failed_count: int = -1
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with(OK_TAG):
			ok.append(_scene_of(line))
		elif line.begins_with(FAILED_TAG):
			failed.append(_scene_of(line))
		elif line.begins_with(FINISHED_TAG):
			finished = true
			var count: String = line.trim_prefix(FINISHED_TAG).strip_edges()
			failed_count = count.to_int() if count.is_valid_int() else -1
		for marker: String in ERROR_MARKERS:
			if line.contains(marker):
				errors.append(line)
				break
	return {
		"ok": ok,
		"failed": failed,
		"errors": errors,
		"finished": finished,
		"failed_count": failed_count,
	}


## Problems with a bake of [param scenes] given the [param scan] of its log (see
## [method scan_log]) and the [param unchanged_outputs]; empty when the bake is good.
static func problems(
	scenes: PackedStringArray, scan: Dictionary, unchanged_outputs: PackedStringArray
) -> PackedStringArray:
	var out: PackedStringArray = []
	if not scan.get("finished", false):
		out.append("the bake did not finish (no '%s' line)" % FINISHED_TAG)
	elif scan.get("failed_count", -1) != 0:
		out.append("the plugin reported %d failed scene(s)" % scan.get("failed_count", -1))
	var ok: PackedStringArray = scan.get("ok", PackedStringArray())
	for scene: String in scenes:
		if not ok.has(scene):
			out.append("no OK line for %s" % scene)
	var errors: PackedStringArray = scan.get("errors", PackedStringArray())
	for line: String in errors:
		out.append("log error: %s" % line)
	for path: String in unchanged_outputs:
		out.append("output not written: %s" % path)
	return out


static func _scene_of(line: String) -> String:
	var at: int = line.find("scene=")
	if at < 0:
		return ""
	return line.substr(at + 6).get_slice(" ", 0)
