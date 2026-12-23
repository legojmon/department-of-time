extends Node
## Plays a play-test room through by its own autopilot with an [SfxDirector] in it and writes
## down every sound with its time and place. Run under the movie writer, which also renders
## the mix in step with the picture, this checks wiring and balance without ears:
## [codeblock]
## powershell -NoProfile -ExecutionPolicy Bypass -File tools/hidden.ps1 \
##     .tools/godot/Godot_v4.8-stable_win64_console.exe --path game --windowed \
##     --resolution 640x360 --fixed-fps 30 --write-movie <folder>/ledge.avi \
##     res://audio/debug/sfx_room_probe.tscn -- \
##     --autopilot --quality=low --room=ledge --out=<folder>
## [/codeblock]
## Leaves [code]sfx_<room>.json[/code] in the folder. The autopilot takes pictures, so it needs
## a window; tools/hidden.ps1 keeps that window off the desktop of whoever is at the machine, and
## the movie writer sends nothing to the speakers.

var _room: String = "ledge"
var _out: String = ""
var _heard: Array[Dictionary] = []
var _seconds: float = 0.0


func _ready() -> void:
	_out = ProjectSettings.globalize_path("res://../build/sfx_probe")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--room="):
			_room = argument.trim_prefix("--room=")
		elif argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var scene: PackedScene = load("res://stages/playtest/playtest_%s.tscn" % _room)
	var stage: StageRoot = scene.instantiate() as StageRoot
	add_child(stage)
	var player: PlayerController = _find_player(stage)
	var sfx: SfxDirector = SfxDirector.new()
	stage.add_child(sfx)
	sfx.bind(player, stage)
	sfx.played.connect(_on_played)


func _process(delta: float) -> void:
	_seconds += delta


func _exit_tree() -> void:
	var path: String = _out.path_join("sfx_%s.json" % _room)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"room": _room, "sounds": _heard}, " "))


func _on_played(id: StringName, position: Vector3) -> void:
	var place: Array[float] = [position.x, position.y, position.z]
	_heard.append({"t": snappedf(_seconds, 0.001), "id": String(id), "at": place})


func _find_player(root: Node) -> PlayerController:
	for child: Node in root.get_children():
		if child is PlayerController:
			return child as PlayerController
	return null
