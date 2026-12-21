class_name DataChecks
## Checks shared by the [code]validate()[/code] methods of the definition resources.

## Extensions of scene files a definition may point at.
const SCENE_EXTENSIONS: PackedStringArray = ["tscn", "scn"]


## True when [param path] is a res:// path of a scene file. Whether the file exists is not
## checked: definitions may name scenes that are built later, and [code]Database[/code]
## reports those separately.
static func is_scene_path(path: String) -> bool:
	return path.begins_with("res://") and path.get_extension() in SCENE_EXTENSIONS
