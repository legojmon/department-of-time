extends Node3D
## Measures how smoothly the drawn eye climbs stairs, from the rendered frames themselves:
## the player walks up five 0.18 m steps facing a far wall with a bright horizontal line at
## eye level, and every rendered frame the screen row of that line in the middle column is
## read back. Head bob is off, so the row moves only with the eye height. Run windowed with
## a frame rate above the 60 Hz physics rate so frames fall between ticks:
## godot --path game --fixed-fps 144 --position -20000,200 --resolution 640x360
##   res://tests/visual/eye_trace.tscn -- --out=<file.json>
## Writes per-frame rows, feet heights and the physics tick, then quits.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const FRAMES: int = 260
const LINE_Y: float = 1.9
const WALL_Z: float = -14.0

var _player: PlayerController
var _rows: PackedInt32Array = PackedInt32Array()
var _feet: PackedFloat32Array = PackedFloat32Array()
var _ticks: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	var env: WorldEnvironment = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	add_child(env)
	PlayerRoom.add_box(self, "Floor", Vector3(0, -0.25, -20), Vector3(10, 0.5, 44))
	for index: int in 5:
		var top: float = 0.18 * (index + 1)
		PlayerRoom.add_box(
			self,
			"Step%d" % index,
			Vector3(0.0, top * 0.5, -6.0),
			Vector3(3.0, top, 8.0 - 0.6 * index)
		)
	var line: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(20.0, 0.12, 0.02)
	var glow: StandardMaterial3D = StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color.WHITE
	mesh.material = glow
	line.mesh = mesh
	line.position = Vector3(0.0, LINE_Y, WALL_Z)
	add_child(line)
	_player = PlayerRoom.spawn_player(self, Vector3(0, 0, 0))
	_player.camera_feel().bob_scale = 0.0
	_player.camera_feel().shake_scale = 0.0
	_player.set_look(0.0, 0.0)
	_run.call_deferred()


func _run() -> void:
	for _frame: int in 30:
		await get_tree().process_frame
	Input.action_press(&"move_forward")
	for _frame: int in FRAMES:
		if not Input.is_action_pressed(&"move_forward"):
			Input.action_press(&"move_forward")
		await RenderingServer.frame_post_draw
		_rows.append(_line_row(get_viewport().get_texture().get_image()))
		_feet.append(_player.global_position.y)
		_ticks.append(Engine.get_physics_frames())
	Input.action_release(&"move_forward")
	var out: String = "user://eye_trace.json"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.substr(6)
	var file: FileAccess = FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify({"rows": _rows, "feet": _feet, "ticks": _ticks}))
	file.close()
	get_tree().quit()


## Row of the brightest pixel in the middle column, weighted to a sub-pixel centre (x 100).
static func _line_row(image: Image) -> int:
	var x: int = image.get_width() >> 1
	var total: float = 0.0
	var weighted: float = 0.0
	for y: int in image.get_height():
		var value: float = image.get_pixel(x, y).get_luminance()
		if value > 0.2:
			total += value
			weighted += value * y
	return roundi(weighted / total * 100.0) if total > 0.0 else -1
