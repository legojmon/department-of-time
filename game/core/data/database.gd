class_name DatabaseService
extends Node
## Autoload [code]Database[/code]: read-only registry of designer-authored definitions.
##
## At start-up it loads every resource under [member archetype_dir] ([ObjectArchetype]) and
## [member stage_dir] ([StageDef]), subfolders included, and indexes each by its id. Loading
## also validates: each definition's own [code]validate()[/code], the resource type, unique
## ids and links between stages. Every problem is logged with [method LogService.error] and
## kept in [method problems]; a definition with problems is left out of the index, so a
## lookup returns null rather than something half-defined. Scene files that do not exist
## yet are logged as warnings only: content is built after its definition.
## [br][br]
## Nothing writes to the registry at run time except [method reload], which the debug tools
## call after a definition was edited on disk.

const ARCHETYPE_DIR: String = "res://data/archetypes"
const STAGE_DIR: String = "res://data/stages"
const _RESOURCE_EXTENSIONS: PackedStringArray = ["tres", "res"]

## Folder of [ObjectArchetype] files. Tests point it at fixtures before [method reload].
var archetype_dir: String = ARCHETYPE_DIR
## Folder of [StageDef] files. Tests point it at fixtures before [method reload].
var stage_dir: String = STAGE_DIR

var _archetypes: Dictionary[StringName, ObjectArchetype] = {}
var _stages: Dictionary[StringName, StageDef] = {}
var _problems: PackedStringArray = []


func _ready() -> void:
	reload()


## Re-reads and re-validates every definition from disk. Instances already held by the game
## are updated in place (cache mode REPLACE), so open references see the new values.
func reload() -> void:
	_problems.clear()
	_archetypes.clear()
	_stages.clear()
	for resource: Resource in _load_all(archetype_dir, ObjectArchetype):
		var archetype_def: ObjectArchetype = resource as ObjectArchetype
		if _accept(resource.resource_path, archetype_def.id, archetype_def.validate(), _archetypes):
			_archetypes[archetype_def.id] = archetype_def
			_warn_missing_scene(resource.resource_path, archetype_def.scene_path)
	for resource: Resource in _load_all(stage_dir, StageDef):
		var stage_def: StageDef = resource as StageDef
		if _accept(resource.resource_path, stage_def.id, stage_def.validate(), _stages):
			_stages[stage_def.id] = stage_def
			_warn_missing_scene(resource.resource_path, stage_def.scene_path)
	_check_stage_links()
	Log.info(
		&"data",
		(
			"%d archetypes, %d stages, %d problems"
			% [_archetypes.size(), _stages.size(), _problems.size()]
		)
	)


## Returns the object archetype with this id, or null.
func archetype(id: StringName) -> ObjectArchetype:
	return _archetypes.get(id, null)


## Returns the stage definition with this id, or null.
func stage(id: StringName) -> StageDef:
	return _stages.get(id, null)


## Ids of every object archetype, sorted.
func archetype_ids() -> Array[StringName]:
	return _sorted_ids(_archetypes.keys())


## Ids of every stage definition, sorted.
func stage_ids() -> Array[StringName]:
	return _sorted_ids(_stages.keys())


## Problems found by the last [method reload], one line each ("<path>: <problem>").
## Empty when all data is valid.
func problems() -> PackedStringArray:
	return _problems.duplicate()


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


## Loads every resource under [param dir_path] and returns those of class [param type];
## files that fail to load or have another class are recorded as problems.
func _load_all(dir_path: String, type: Script) -> Array[Resource]:
	var loaded: Array[Resource] = []
	for path: String in list_resource_paths(dir_path):
		var resource: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
		if resource == null:
			_add_problem(path, "cannot be loaded")
		elif not is_instance_of(resource, type):
			_add_problem(path, "is not a resource of class %s" % type.get_global_name())
		else:
			loaded.append(resource)
	return loaded


## Records the definition's own problems and an id already in [param index]. True when the
## definition is valid and may be indexed.
func _accept(
	path: String, id: StringName, own_problems: PackedStringArray, index: Dictionary
) -> bool:
	for problem: String in own_problems:
		_add_problem(path, problem)
	var taken: bool = index.has(id)
	if taken:
		_add_problem(path, "id '%s' is already used by another definition" % id)
	return own_problems.is_empty() and not taken


func _check_stage_links() -> void:
	for stage_def: StageDef in _stages.values():
		if stage_def.next_stage_id != &"" and not _stages.has(stage_def.next_stage_id):
			_add_problem(
				stage_def.resource_path,
				"next_stage_id '%s' is not a known stage" % stage_def.next_stage_id
			)


func _add_problem(path: String, problem: String) -> void:
	var line: String = "%s: %s" % [path, problem]
	_problems.append(line)
	Log.error(&"data", line)


func _warn_missing_scene(path: String, scene_path: String) -> void:
	if not ResourceLoader.exists(scene_path, "PackedScene"):
		Log.warn(&"data", "%s: scene %s does not exist yet" % [path, scene_path])


static func _sorted_ids(ids: Array) -> Array[StringName]:
	var sorted: Array[StringName] = []
	sorted.assign(ids)
	sorted.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return sorted
