extends Node3D
## Visual test of the HUD. Builds a stand-in training room with three registered props
## (fallen cabinet, birthday cake, wall clock) under a real [StageRoot] for edu_01, puts
## the HUD over it and drives every widget only through [code]Events[/code] on a fixed
## timeline: focus, coupling, a full two-day transfer by a real [TransferDriver], an
## objective, a notice and a subtitle, a struck-off object, an interactable, the clipboard
## (opened with the badge action), a remittance and the cleared stamp. With only the cabinet
## chosen, a stand-in wearer of 51 years takes the meter's empty line (P33).
##
## With [code]-- --shots=<absolute folder>[/code] it saves PNGs at the timeline points named
## in [constant SHOTS] (suffixed with the window size) and quits; without, it loops the
## timeline for watching. Run with a real GPU:
## [codeblock]
## godot --path game --rendering-driver vulkan --resolution 1920x1080 --position -20000,200 \
##       --fixed-fps 60 --disable-vsync res://tests/visual/scenes/ui_hud_demo.tscn \
##       -- --shots=C:/abs/dir --size=1920x1080
## [/codeblock]

const Room := preload("res://tests/visual/scenes/ui_demo_room.gd")
const HUD_SCENE: PackedScene = preload("res://ui/hud/hud.tscn")
const HINT_FILE: String = "user://ui_demo_hints.cfg"
const TRANSFER_MS: int = 2 * TimeUnits.MS_PER_DAY
## Timeline points to capture: seconds -> name.
const SHOTS: Dictionary[float, String] = {
	2.0: "01_focus",
	3.2: "01b_burden",
	4.0: "02_coupled",
	6.4: "03_transfer",
	9.0: "04_stopped",
	11.0: "05_struck_off",
	12.0: "06_interact",
	13.1: "07_papers_orders",
	15.7: "08_remit",
	17.9: "09_clear",
	20.6: "10_papers_record",
}
const END_S: float = 21.2

var _time: float = 0.0
var _steps: Array[Array] = []
var _next_step: int = 0
var _shots_dir: String = ""
var _shot_times: Array[float] = []
var _pending_shots: int = 0
var _stage: StageRoot
var _cabinet: TimeVessel
var _cake: TimeVessel
var _clock: TimeVessel
var _door: Interactable
var _driver: TransferDriver
var _hud: Hud
var _wearer: DemoWearer


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_shots_dir = argument.trim_prefix("--shots=")
	Room.fit_window(get_window())
	Room.build(self)
	_build_stage()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(HINT_FILE))
	_hud = HUD_SCENE.instantiate() as Hud
	_hud.hint_ledger_path = HINT_FILE
	add_child(_hud)
	_wearer = DemoWearer.new()
	_wearer.name = "Wearer"
	add_child(_wearer)
	_hud.set_wearer(_wearer)
	_shot_times.assign(SHOTS.keys())
	_shot_times.sort()
	_plan()


func _process(delta: float) -> void:
	_time += delta
	while _next_step < _steps.size() and _step_time(_next_step) <= _time:
		var action: Callable = _steps[_next_step][1]
		action.call()
		_next_step += 1
	if _driver != null:
		_driver.step(delta)
		if _driver.is_running() and _driver.session.moved_ms >= TRANSFER_MS:
			_driver.release()
		if not _driver.is_running():
			_driver = null
	while not _shot_times.is_empty() and _shot_times[0] <= _time:
		var at: float = _shot_times.pop_front()
		if not _shots_dir.is_empty():
			@warning_ignore("missing_await")  # Each shot finishes on its own frame.
			_shoot(SHOTS[at])
	if _time >= END_S:
		if not _shots_dir.is_empty():
			if _pending_shots == 0:
				get_tree().quit(0)
		else:
			get_tree().reload_current_scene()


func _plan() -> void:
	_at(0.3, Events.stage_loaded.emit.bind(&"edu_01"))
	_at(0.6, Events.subtitle.emit.bind("방송실", "신입 직원은 서류장을 치우고 출구로 나가십시오.", 5.0))
	_at(1.2, _focus.bind(_cabinet))
	_at(2.4, Events.beam_fired.emit.bind(true, Vector3.ZERO, _cabinet))
	_at(2.4, Events.coupling_changed.emit.bind(_cabinet, null))
	_at(3.3, _focus.bind(_cake))
	_at(3.4, Events.beam_fired.emit.bind(false, Vector3.ZERO, _cake))
	_at(3.4, Events.coupling_changed.emit.bind(_cabinet, _cake))
	_at(4.4, _start_transfer)
	_at(9.4, _stage.set_objective.bind(&"clear_door", true))
	_at(9.6, Events.notice.emit.bind("반출 결재.", 2.6))
	_at(10.2, _focus.bind(_clock))
	_at(10.2, _hud.set_vessel_struck_off.bind(true, _clock))
	_at(11.4, Events.coupling_changed.emit.bind(null, null))
	_at(11.4, Events.focus_changed.emit.bind(null, _door))
	_at(12.4, Events.focus_changed.emit.bind(null, null))
	_at(12.5, _press.bind(&"badge"))
	_at(13.5, _press.bind(&"badge"))
	_at(13.8, _stage.set_objective.bind(&"exit", true))
	_at(14.2, _remit)
	_at(19.6, _press.bind(&"badge"))
	_at(19.8, _press_key.bind(KEY_4))


func _at(seconds: float, action: Callable) -> void:
	_steps.append([seconds, action])
	_steps.sort_custom(_step_before)


func _step_time(index: int) -> float:
	var seconds: float = _steps[index][0]
	return seconds


static func _step_before(a: Array, b: Array) -> bool:
	var a_s: float = a[0]
	var b_s: float = b[0]
	return a_s < b_s


func _focus(vessel: TimeVessel) -> void:
	Events.focus_changed.emit(vessel, null)


func _start_transfer() -> void:
	_driver = TransferDriver.new(_cabinet, _cake)


func _remit() -> void:
	_stage.remit()


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var release: InputEventAction = InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _press_key(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)


func _shoot(shot_name: String) -> void:
	_pending_shots += 1
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = (
		"%s/hud_%dx%d_%s.png" % [_shots_dir, image.get_width(), image.get_height(), shot_name]
	)
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	if image.save_png(path) != OK:
		printerr("ui_hud_demo: cannot write ", path)
	else:
		print("ui_hud_demo: saved ", path)
	_pending_shots -= 1


func _build_stage() -> void:
	_stage = StageRoot.new()
	_stage.name = "Stage"
	_stage.stage_id = &"edu_01"
	_cabinet = _prop("FallenCabinet", &"fallen_cabinet", "", Vector3(2.1, 0.45, -4.1))
	var cabinet_body: MeshInstance3D = Room.box(
		_cabinet.get_parent() as Node3D,
		Vector3(1.8, 0.9, 0.5),
		Vector3.ZERO,
		0.42,
		0.45,
		Color(0.92, 1.0, 0.94)
	)
	cabinet_body.rotation_degrees = Vector3(0.0, -12.0, 0.0)
	_cake = _prop("BirthdayCake", &"birthday_cake", "2h", Vector3(-1.3, 0.87, -2.6))
	var cake_mesh: CylinderMesh = CylinderMesh.new()
	cake_mesh.top_radius = 0.15
	cake_mesh.bottom_radius = 0.15
	cake_mesh.height = 0.12
	var cake_body: MeshInstance3D = MeshInstance3D.new()
	cake_body.mesh = cake_mesh
	cake_body.material_override = Room.material(0.95, 0.6, Color(1.0, 0.78, 0.84))
	(_cake.get_parent() as Node3D).add_child(cake_body)
	_clock = _prop("WallClock", &"wall_clock", "", Vector3(-1.4, 2.35, -4.84))
	var face_mesh: CylinderMesh = CylinderMesh.new()
	face_mesh.top_radius = 0.2
	face_mesh.bottom_radius = 0.2
	face_mesh.height = 0.05
	var face: MeshInstance3D = MeshInstance3D.new()
	face.mesh = face_mesh
	face.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	face.material_override = Room.material(0.85, 0.4)
	(_clock.get_parent() as Node3D).add_child(face)
	_door = Interactable.new()
	_door.name = "DoorHandle"
	_stage.add_child(_door)
	add_child(_stage)


func _prop(prop_name: String, archetype: StringName, age: String, where: Vector3) -> TimeVessel:
	var root: Node3D = Node3D.new()
	root.name = prop_name
	root.position = where
	var vessel: TimeVessel = TimeVessel.new()
	vessel.name = "TimeVessel"
	vessel.archetype_id = archetype
	vessel.initial_age = age
	vessel.port = ^"../Port"
	root.add_child(vessel)
	var port: Marker3D = Marker3D.new()
	port.name = "Port"
	root.add_child(port)
	_stage.add_child(root)
	return vessel


## A stand-in for the wearer's own port: a person of 51 printed at 31, on a line of 90 years.
## It keeps off the stage's ledger so the demo's remittance stays the three props'.
class DemoWearer:
	extends TimeVessel

	func _ready() -> void:
		var line: Lifeline = Lifeline.new()
		line.life_ms = 90 * TimeUnits.MS_PER_YEAR
		state = VesselState.new(
			&"wearer", ObjectClass.Kind.PERSON, line, 51 * TimeUnits.MS_PER_YEAR
		)
		state.locked = false
		state.rewind_floor_ms = 31 * TimeUnits.MS_PER_YEAR

	func display_name() -> String:
		return "직원 000001"

	func dominant_color() -> Color:
		return Color(0.86, 0.64, 0.52)
