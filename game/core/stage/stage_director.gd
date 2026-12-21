class_name StageDirector
extends Node
## Autoload [code]Stages[/code]: loads one stage scene at a time on the loader thread.
##
## [method load_stage] looks the id up in [code]Database[/code], requests the stage scene
## from [ResourceLoader] on its loader thread, then instances it on the main thread and adds
## it under the mount node set with [method set_mount] (the app's World node). Success is
## announced with [signal EventBus.stage_loaded]; failure with [signal stage_load_failed].
## Both outcomes arrive on a later frame, never inside the [method load_stage] call.
## [br][br]
## The director owns no game rules: the ledger belongs to the stage root.

## Emitted on a later frame when a requested stage cannot be loaded.
signal stage_load_failed(stage_id: StringName, reason: LoadFailure)
## Emitted after the current stage was removed from the tree.
signal stage_unloaded(stage_id: StringName)

## Why a stage failed to load.
enum LoadFailure { UNKNOWN_STAGE, NO_SCENE, LOAD_FAILED, BAD_ROOT, NO_MOUNT }

var _mount: Node
var _current: Node3D
var _current_id: StringName = &""
var _pending_id: StringName = &""
var _pending_path: String = ""


func _ready() -> void:
	set_process(false)


## Sets the node that stage scenes are added under, or clears it with null. The app sets
## its World node on start-up and clears it when it leaves the tree. Changing the mount
## drops a pending load and forgets the current stage without freeing it: the stage is a
## child of the old mount and goes with it.
func set_mount(mount: Node) -> void:
	if mount == _mount:
		return
	_cancel_pending()
	if _current != null:
		Log.info(&"stage", "mount changed; %s stays with the old mount" % _current_id)
	_current = null
	_current_id = &""
	_mount = mount


## Unloads the current stage and starts loading stage [param id] in the background.
func load_stage(id: StringName) -> void:
	var definition: Resource = Database.stage(id)
	if definition == null:
		_cancel_pending()
		unload()
		_fail(id, LoadFailure.UNKNOWN_STAGE, "no stage definition with this id")
		return
	var raw_path: Variant = definition.get(&"scene_path")
	var scene_path: String = raw_path if raw_path is String else ""
	load_stage_scene(id, scene_path)


## Like [method load_stage], with the scene path given directly instead of looked up in the
## stage definition. Tests and debug tools use it to mount scenes that have no definition.
func load_stage_scene(id: StringName, scene_path: String) -> void:
	_cancel_pending()
	unload()
	if _mount == null:
		_fail(id, LoadFailure.NO_MOUNT, "no mount node set")
		return
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path, "PackedScene"):
		_fail(id, LoadFailure.NO_SCENE, "scene '%s' does not exist" % scene_path)
		return
	var err: Error = ResourceLoader.load_threaded_request(scene_path, "PackedScene")
	if err != OK:
		_fail(
			id, LoadFailure.LOAD_FAILED, "cannot request %s: %s" % [scene_path, error_string(err)]
		)
		return
	_pending_id = id
	_pending_path = scene_path
	Log.info(&"stage", "loading %s from %s" % [id, scene_path])
	set_process(true)


## Root node of the current stage, or null. The stage module narrows this to StageRoot.
func current() -> Node3D:
	return _current


## Id of the current stage, or [code]&""[/code].
func current_id() -> StringName:
	return _current_id


## True while a stage is being loaded.
func is_loading() -> bool:
	return _pending_id != &""


## Removes the current stage, if any, and emits [signal stage_unloaded].
func unload() -> void:
	if _current == null:
		return
	var id: StringName = _current_id
	_current.get_parent().remove_child(_current)
	_current.queue_free()
	_current = null
	_current_id = &""
	Log.info(&"stage", "unloaded %s" % id)
	stage_unloaded.emit(id)


func _process(_delta: float) -> void:
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(
		_pending_path
	)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	set_process(false)
	var id: StringName = _pending_id
	var scene_path: String = _pending_path
	_pending_id = &""
	_pending_path = ""
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		_fail(id, LoadFailure.LOAD_FAILED, "loader thread failed for %s" % scene_path)
		return
	var packed: PackedScene = ResourceLoader.load_threaded_get(scene_path) as PackedScene
	var root: Node = packed.instantiate() if packed != null else null
	if root is not Node3D:
		if root != null:
			root.free()
		_fail(id, LoadFailure.BAD_ROOT, "root of %s is not a Node3D" % scene_path)
		return
	_current = root as Node3D
	_current_id = id
	_mount.add_child(_current)
	_current.reset_physics_interpolation()
	Log.info(&"stage", "loaded %s" % id)
	Events.stage_loaded.emit(id)


func _cancel_pending() -> void:
	if not is_loading():
		return
	# A threaded request cannot be aborted; collect and drop its result.
	ResourceLoader.load_threaded_get(_pending_path)
	Log.info(&"stage", "dropped pending load of %s" % _pending_id)
	_pending_id = &""
	_pending_path = ""
	set_process(false)


func _fail(id: StringName, reason: LoadFailure, detail: String) -> void:
	Log.warn(&"stage", "cannot load stage '%s': %s" % [id, detail])
	stage_load_failed.emit.call_deferred(id, reason)
