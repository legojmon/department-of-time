@tool
extends EditorPlugin
## Command-line lightmap baking (LightmapGI.bake() is not exposed to scripts in Godot 4.8 and
## headless baking fails, docs/tech/research/spike.md section 5). Run by tools/bake/bake.ps1:
## [codeblock]
## godot --editor --language en --path game -- --bake=res://a.tscn,res://b.tscn
## [/codeblock]
## For every scene: open it, check its LightmapGI, make sure its .lmbake exists (else the editor
## opens a save dialog and blocks), select the node, emit [code]pressed[/code] on the editor's
## own "Bake Lightmaps" button (the bake is synchronous), save, then quit. Prints
## [constant BakeManifest.OK_TAG] / [constant BakeManifest.FAILED_TAG] per scene and
## [constant BakeManifest.FINISHED_TAG] at the end. Without [code]--bake=[/code] it does
## nothing, so it is safe to leave enabled.

## Text of the editor's button; needs the English editor UI ([code]--language en[/code]).
const BUTTON_TEXT: String = "Bake Lightmaps"
## Frames the file system must stay idle before each step (baking during an import fails with
## "reimport_files() recursively").
const IDLE_FRAMES: int = 30


func _enter_tree() -> void:
	var scenes: PackedStringArray = []
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--bake="):
			scenes = argument.trim_prefix("--bake=").split(",", false)
	if scenes.is_empty():
		return
	_run.call_deferred(scenes)


func _run(scenes: PackedStringArray) -> void:
	var fs: EditorFileSystem = EditorInterface.get_resource_filesystem()
	await _idle(fs)
	var failed: int = 0
	for path: String in scenes:
		var ok: bool = await _bake(path, fs)
		if not ok:
			failed += 1
	print("%s%d" % [BakeManifest.FINISHED_TAG, failed])
	get_tree().quit(1 if failed > 0 else 0)


func _bake(path: String, fs: EditorFileSystem) -> bool:
	EditorInterface.open_scene_from_path(path)
	await _frames(15)
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null or root.scene_file_path != path:
		return _fail(path, "cannot open the scene")
	var found: Array[Node] = root.find_children("*", "LightmapGI", true, true)
	if root is LightmapGI:
		found.push_front(root)
	if found.is_empty():
		return _fail(path, "no LightmapGI node")
	var lightmap: LightmapGI = found[0] as LightmapGI
	if lightmap.environment_mode != LightmapGI.ENVIRONMENT_MODE_DISABLED:
		return _fail(path, "LightmapGI.environment_mode must be Disabled (rendering.md 2.4)")
	var data_path: String = BakeManifest.expected_outputs(path)[0]
	if lightmap.light_data == null or lightmap.light_data.resource_path != data_path:
		var data: LightmapGIData = LightmapGIData.new()
		if ResourceSaver.save(data, data_path) != OK:
			return _fail(path, "cannot create %s" % data_path)
		lightmap.light_data = load(data_path) as LightmapGIData
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(lightmap)
	EditorInterface.edit_node(lightmap)
	await _idle(fs)
	var button: Button = _find_button(EditorInterface.get_base_control())
	if button == null:
		return _fail(
			path, "button '%s' not found (run the editor with --language en)" % BUTTON_TEXT
		)
	if button.disabled:
		return _fail(path, "button disabled: %s" % button.tooltip_text)
	var before: int = FileAccess.get_modified_time(data_path)
	var started: int = Time.get_ticks_msec()
	button.pressed.emit()
	var seconds: float = float(Time.get_ticks_msec() - started) / 1000.0
	await _frames(5)
	var dialogs: PackedStringArray = []
	_visible_dialogs(EditorInterface.get_base_control(), dialogs)
	if not dialogs.is_empty():
		return _fail(path, "dialog: %s" % " | ".join(dialogs))
	if FileAccess.get_modified_time(data_path) <= before and seconds < 1.0:
		return _fail(path, "%s was not written" % data_path)
	EditorInterface.save_scene()
	await _idle(fs)
	print("%s scene=%s seconds=%.1f" % [BakeManifest.OK_TAG, path, seconds])
	return true


func _fail(path: String, reason: String) -> bool:
	printerr("%s scene=%s reason=%s" % [BakeManifest.FAILED_TAG, path, reason])
	print("%s scene=%s reason=%s" % [BakeManifest.FAILED_TAG, path, reason])
	return false


func _find_button(node: Node) -> Button:
	if node is Button and (node as Button).text == BUTTON_TEXT:
		return node as Button
	for child: Node in node.get_children(true):
		var found: Button = _find_button(child)
		if found != null:
			return found
	return null


func _visible_dialogs(node: Node, out: PackedStringArray) -> void:
	if node is AcceptDialog and (node as AcceptDialog).visible:
		out.append((node as AcceptDialog).dialog_text)
	for child: Node in node.get_children(true):
		_visible_dialogs(child, out)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _idle(fs: EditorFileSystem) -> void:
	var calm: int = 0
	while calm < IDLE_FRAMES:
		await get_tree().process_frame
		calm = 0 if (fs.is_scanning() or fs.is_importing()) else calm + 1
