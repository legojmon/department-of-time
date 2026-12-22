extends Node3D
## Latency bench for the player: sends real input events through the engine's input path
## ([method Input.parse_input_event], so the viewport and the player's own _input and
## _unhandled_input handle them) and counts the rendered frames until the first visible
## answer, per channel: look, select, transfer and jump.
##
## For every sample it records the frames from the event to the frame whose pose holds the
## answer (0: the frame that received the event already shows it), the physics ticks that
## passed, and the milliseconds from the event to that frame having been handed to the GPU
## ([signal RenderingServer.frame_post_draw]). It cannot see the mouse, the operating
## system's queue, the compositor or the display.
##
## Events are sent either as a frame begins its idle step ([code]--inject=process[/code]:
## the physics ticks of that frame have already run, the worst case for a jump) or as a
## physics tick begins ([code]--inject=physics[/code]: like an event the engine reads before
## a frame that has a tick).
##
## Usage (a real GPU is needed; the window stays small and off-screen, DECISIONS C26):
## [codeblock]
## godot --path game --rendering-driver vulkan --position -20000,200 --resolution 640x360 \
##       --disable-vsync --max-fps 60 res://tests/visual/scenes/player_latency.tscn -- \
##       [--samples=40] [--inject=process|physics] [--out=C:/abs/report.txt]
## [/codeblock]
## The mouse is never captured and no key of the real keyboard is read.

signal sample_done

enum Inject { PROCESS, PHYSICS }

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")
const CHANNELS: Array[InputLatencyProbe.Channel] = [
	InputLatencyProbe.Channel.LOOK,
	InputLatencyProbe.Channel.SELECT,
	InputLatencyProbe.Channel.TRANSFER,
	InputLatencyProbe.Channel.JUMP,
]
## Frames a sample may wait for its answer before it is counted as missed.
const PATIENCE_FRAMES: int = 240

var _samples: int = 40
var _inject: Inject = Inject.PROCESS
var _out_path: String = ""
var _stage: StageRoot
var _player: PlayerController
var _cabinet: TimeVessel
var _cake: TimeVessel
var _watching: int = -1
var _count_before: int = 0
var _sent_usec: int = 0
var _sent_frame: int = 0
var _sent_tick: int = 0
var _waited: int = 0
var _frames: Dictionary[int, PackedInt32Array] = {}
var _ticks: Dictionary[int, PackedInt32Array] = {}
var _submit_ms: Dictionary[int, PackedFloat32Array] = {}
var _missed: Dictionary[int, int] = {}
var _started_usec: int = 0
var _started_frame: int = 0


func _ready() -> void:
	# After the player and the view model, so an answer given this frame is seen this frame.
	process_priority = 1000
	if not _parse_arguments(OS.get_cmdline_user_args()):
		printerr("player_latency: -- [--samples=N] [--inject=process|physics] [--out=<abs .txt>]")
		get_tree().quit(2)
		return
	_stage = PlayerRoom.stage()
	_cabinet = PlayerRoom.add_prop(_stage, "Cabinet", &"fallen_cabinet", Vector3(-1.2, 1.0, -4.0))
	_cake = PlayerRoom.add_prop(_stage, "Cake", &"birthday_cake", Vector3(1.2, 1.0, -4.0))
	add_child(_stage)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0.0, 2.6, -1.0)
	lamp.omni_range = 12.0
	_stage.add_child(lamp)
	_player = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	_player.look_requires_capture = false
	_player.latency.enabled = true
	for channel: int in CHANNELS:
		_frames[channel] = PackedInt32Array()
		_ticks[channel] = PackedInt32Array()
		_submit_ms[channel] = PackedFloat32Array()
		_missed[channel] = 0
	@warning_ignore("missing_await")  # Fire and forget: the coroutine ends the process.
	_run()


func _process(_delta: float) -> void:
	if _watching < 0:
		return
	var channel: int = _watching
	if _player.latency.count(channel as InputLatencyProbe.Channel) > _count_before:
		_watching = -1
		_frames[channel].append(Engine.get_process_frames() - _sent_frame)
		_ticks[channel].append(Engine.get_physics_frames() - _sent_tick)
		RenderingServer.frame_post_draw.connect(
			_on_frame_submitted.bind(channel, _sent_usec), CONNECT_ONE_SHOT
		)
		return
	_waited += 1
	if _waited > PATIENCE_FRAMES:
		_watching = -1
		_missed[channel] += 1
		sample_done.emit.call_deferred()


func _parse_arguments(arguments: PackedStringArray) -> bool:
	for argument: String in arguments:
		if argument.begins_with("--samples="):
			var text: String = argument.trim_prefix("--samples=")
			if not text.is_valid_int():
				return false
			_samples = clampi(text.to_int(), 1, InputLatencyProbe.HISTORY)
		elif argument.begins_with("--inject="):
			var where: String = argument.trim_prefix("--inject=")
			if where != "process" and where != "physics":
				return false
			_inject = Inject.PHYSICS if where == "physics" else Inject.PROCESS
		elif argument.begins_with("--out="):
			_out_path = argument.trim_prefix("--out=")
		else:
			return false
	return true


func _run() -> void:
	# Shaders, the first shadow maps and the springs settle before anything is measured.
	await _idle_frames(90)
	_started_usec = Time.get_ticks_usec()
	_started_frame = Engine.get_process_frames()
	for index: int in _samples:
		await _sample_look(index)
	for index: int in _samples:
		await _sample_select(index)
	_player.t01().clear()
	_player.t01().select_past(_cabinet)
	_player.t01().select_future(_cake)
	await _idle_frames(20)
	for index: int in _samples:
		await _sample_transfer(index)
	_player.t01().clear()
	for index: int in ceili(_samples * 0.5):
		await _sample_jump(index)
	_finish()


func _sample_look(index: int) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	var pixels: Vector2 = Vector2(6.0 if index % 2 == 0 else -6.0, 0.0)
	motion.relative = pixels
	motion.screen_relative = pixels
	motion.position = Vector2(get_viewport().get_visible_rect().size * 0.5)
	await _send(InputLatencyProbe.Channel.LOOK, motion)
	await _idle_frames(1 + index % 3)


func _sample_select(index: int) -> void:
	var past: bool = index % 2 == 0
	_player.t01().clear()
	await _idle_frames(2 + index % 4)
	var target: TimeVessel = _cabinet if past else _cake
	PlayerRoom.aim_at(_player, (target.get_parent() as Node3D).global_position)
	var button: MouseButton = MOUSE_BUTTON_LEFT if past else MOUSE_BUTTON_RIGHT
	await _send(InputLatencyProbe.Channel.SELECT, _button(button, true))
	Input.parse_input_event(_button(button, false))
	await _idle_frames(2)


func _sample_transfer(index: int) -> void:
	await _idle_frames(3 + index % 4)
	await _send(InputLatencyProbe.Channel.TRANSFER, _key(KEY_F, true))
	await _idle_frames(6)
	Input.parse_input_event(_key(KEY_F, false))
	for _frame: int in 120:
		await get_tree().process_frame
		if not _player.t01().is_transferring():
			break


func _sample_jump(index: int) -> void:
	await _idle_frames(4 + index % 5)
	await _send(InputLatencyProbe.Channel.JUMP, _key(KEY_SPACE, true))
	await _idle_frames(2)
	Input.parse_input_event(_key(KEY_SPACE, false))
	for _tick: int in 240:
		await get_tree().physics_frame
		if _player.is_on_floor() and _player.air_ticks() == 0:
			break
	await _idle_frames(6)


## Sends [param event] at the injection point and waits until the frame that answers it on
## [param channel] has been handed to the GPU (or the patience runs out).
func _send(channel: InputLatencyProbe.Channel, event: InputEvent) -> void:
	if _inject == Inject.PHYSICS:
		await get_tree().physics_frame
	else:
		await get_tree().process_frame
	_count_before = _player.latency.count(channel)
	_sent_usec = Time.get_ticks_usec()
	_sent_frame = Engine.get_process_frames()
	_sent_tick = Engine.get_physics_frames()
	_waited = 0
	_watching = channel
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await sample_done


func _on_frame_submitted(channel: int, sent_usec: int) -> void:
	_submit_ms[channel].append((Time.get_ticks_usec() - sent_usec) / 1000.0)
	sample_done.emit.call_deferred()


func _idle_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().process_frame


func _finish() -> void:
	var seconds: float = (Time.get_ticks_usec() - _started_usec) / 1000000.0
	var drawn: int = Engine.get_process_frames() - _started_frame
	var lines: PackedStringArray = []
	(
		lines
		. append(
			(
				"player_latency: inject=%s samples=%d mean_fps=%.1f physics_hz=%d max_fps=%d"
				% [
					str(Inject.find_key(_inject)).to_lower(),
					_samples,
					drawn / maxf(seconds, 0.001),
					Engine.physics_ticks_per_second,
					Engine.max_fps,
				]
			)
		)
	)
	for channel: int in CHANNELS:
		lines.append(_line(channel))
	lines.append("probe (as the F4 overlay shows it):")
	lines.append(_player.latency.report())
	var text: String = "\n".join(lines)
	print(text)
	if not _out_path.is_empty():
		var file: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if file != null:
			file.store_string(text + "\n")
	get_tree().quit(1 if Log.engine_error_count() > 0 else 0)


func _line(channel: int) -> String:
	var label: String = str(InputLatencyProbe.Channel.find_key(channel)).to_lower()
	var frames: PackedInt32Array = _frames[channel]
	if frames.is_empty():
		return "%-8s no answers (missed %d)" % [label, _missed[channel]]
	var ticks: PackedInt32Array = _ticks[channel]
	var submit: PackedFloat32Array = _submit_ms[channel]
	var frame_total: int = 0
	var frame_worst: int = 0
	var tick_worst: int = 0
	for index: int in frames.size():
		frame_total += frames[index]
		frame_worst = maxi(frame_worst, frames[index])
		tick_worst = maxi(tick_worst, ticks[index])
	var ms_total: float = 0.0
	var ms_worst: float = 0.0
	for value: float in submit:
		ms_total += value
		ms_worst = maxf(ms_worst, value)
	var counted: String = "%-8s n=%d missed=%d" % [label, frames.size(), _missed[channel]]
	var in_frames: String = (
		"frames mean %.2f worst %d" % [float(frame_total) / frames.size(), frame_worst]
	)
	var in_ms: String = (
		"submitted mean %.2f ms worst %.2f ms" % [ms_total / maxf(submit.size(), 1.0), ms_worst]
	)
	return "%s %s | ticks worst %d | %s" % [counted, in_frames, tick_worst, in_ms]


func _button(button: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = Vector2(get_viewport().get_visible_rect().size * 0.5)
	return event


static func _key(physical: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical
	event.keycode = physical
	event.pressed = pressed
	return event
