class_name DatabaseService
extends Node
## Autoload [code]Database[/code]: read-only registry of designer-authored definitions.
##
## At start-up it loads every resource in [constant ARCHETYPE_DIR] and [constant STAGE_DIR]
## (subfolders included, when the folders exist) and indexes each by its [code]id[/code]
## property; problems reported by a definition's own [code]validate()[/code] are pushed as
## engine errors. Definitions are typed as [Resource] and read through [method Object.get] so
## this file compiles before the data classes exist; the data module narrows the return
## types to ObjectArchetype and StageDef. Nothing writes to the registry at run time except
## [method reload], which the debug tools call after a definition was edited on disk.

const ARCHETYPE_DIR: String = "res://data/archetypes"
const STAGE_DIR: String = "res://data/stages"
const _RESOURCE_EXTENSIONS: PackedStringArray = ["tres", "res"]

var _archetypes: Dictionary[StringName, Resource] = {}
var _stages: Dictionary[StringName, Resource] = {}


func _ready() -> void:
	reload()


## Re-reads every definition from disk. Instances already held by the game are updated
## in place (cache mode REPLACE), so open references see the new values.
func reload() -> void:
	_archetypes = _index(ARCHETYPE_DIR)
	_stages = _index(STAGE_DIR)
	Log.info(&"data", "%d archetypes, %d stages" % [_archetypes.size(), _stages.size()])


## Returns the object archetype with this id, or null.
func archetype(id: StringName) -> Resource:
	return _archetypes.get(id, null)


## Returns the stage definition with this id, or null.
func stage(id: StringName) -> Resource:
	return _stages.get(id, null)


## Ids of every object archetype, sorted.
func archetype_ids() -> Array[StringName]:
	return _sorted_keys(_archetypes)


## Ids of every stage definition, sorted.
func stage_ids() -> Array[StringName]:
	return _sorted_keys(_stages)


## Returns the resource paths under [param dir_path], recursively. Works in exported builds,
## where text resources are converted and listed through remaps.
static func list_resource_paths(dir_path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return found
	for entry: String in ResourceLoader.list_directory(dir_path):
		if entry.ends_with("/"):
			found.append_array(list_resource_paths(dir_path.path_join(entry.trim_suffix("/"))))
		elif entry.get_extension() in _RESOURCE_EXTENSIONS:
			found.append(dir_path.path_join(entry))
	return found


func _index(dir_path: String) -> Dictionary[StringName, Resource]:
	var table: Dictionary[StringName, Resource] = {}
	for path: String in list_resource_paths(dir_path):
		var resource: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
		if resource == null:
			push_error("Database: cannot load %s" % path)
			continue
		var raw_id: Variant = resource.get(&"id")
		if raw_id is not StringName and raw_id is not String:
			push_error("Database: %s has no id property" % path)
			continue
		var id: StringName = StringName(str(raw_id))
		_report_problems(path, resource)
		if id == &"":
			push_error("Database: %s has an empty id" % path)
		elif table.has(id):
			push_error(
				"Database: duplicate id '%s' in %s and %s" % [id, table[id].resource_path, path]
			)
		else:
			table[id] = resource
	return table


## Pushes an engine error for every problem the definition's own validate() reports, so
## tests and smoke runs fail on bad data. The definition is still indexed.
func _report_problems(path: String, resource: Resource) -> void:
	if not resource.has_method(&"validate"):
		return
	var problems: PackedStringArray = resource.call(&"validate")
	for problem: String in problems:
		push_error("Database: %s: %s" % [path, problem])


static func _sorted_keys(table: Dictionary[StringName, Resource]) -> Array[StringName]:
	var keys: Array[StringName] = table.keys()
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return keys
