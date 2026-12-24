class_name PlaytestTour
extends Node
## Looks round a play-test room and touches what is in it, with the keys a person would use
## ([code]--tour[/code], off-screen). Photographs every view of [constant VIEWS] and, in the
## records room, opens a drawer, reads a sheet, telephones, switches the lamps, turns the
## valve, picks a cup up and throws it. Pictures and a JSON report go to
## [code]--out=<dir>[/code]; quits with 0 when every check passed.

## Where to stand and what to look at, by stage.
const VIEWS: Dictionary[StringName, Array] = {
	&"edu_01":
	[
		[Vector3(0.0, 0.0, 7.0), Vector3(0.0, 1.9, -12.0)],
		[Vector3(-5.6, 0.0, -1.2), Vector3(-8.4, 0.9, -2.9)],
		[Vector3(-2.2, 0.0, -4.2), Vector3(-3.1, 0.8, -6.0)],
		[Vector3(4.2, 0.0, -7.4), Vector3(8.0, 1.1, -10.6)],
		[Vector3(2.2, 0.0, 7.4), Vector3(5.0, 1.2, 12.0)],
	],
	&"playtest_ledge":
	[
		[Vector3(0.0, 0.0, 6.0), Vector3(0.0, 2.2, -9.0)],
		[Vector3(-3.6, 0.0, 6.6), Vector3(-7.6, 1.2, 3.0)],
		[Vector3(-3.6, 1.75, -6.2), Vector3(-5.9, 2.4, -8.6)],
		[Vector3(3.6, 0.0, 3.6), Vector3(7.6, 0.9, 0.9)],
	],
	&"playtest_ice":
	[
		[Vector3(0.0, 0.0, 6.4), Vector3(0.0, 1.6, -7.8)],
		[Vector3(0.0, 0.0, 6.6), Vector3(-4.6, 0.9, 3.2)],
		[Vector3(2.0, 0.0, -4.6), Vector3(5.2, 1.3, -7.8)],
		[Vector3(1.6, 0.0, 1.8), Vector3(2.6, -1.2, -4.4)],
		[Vector3(-2.0, 0.0, 0.5), Vector3(-3.0, 0.0, -1.2)],
	],
	&"playtest_wearer":
	[
		[Vector3(0.0, 0.0, 1.5), Vector3(0.0, 1.8, -8.0)],
		[Vector3(3.2, 0.0, 1.8), Vector3(5.9, 0.8, 0.0)],
		[Vector3(-2.2, 0.0, 0.8), Vector3(-6.2, 1.0, 3.4)],
	],
}

var _room: StageRoot
var _player: PlayerController
var _hud: PlaytestHud
var _out_dir: String = ""
var _checks: Array[Dictionary] = []


## Starts the tour of [param room]; it goes on over the next frames.
func run(room: StageRoot, player: PlayerController, hud: PlaytestHud) -> void:
	_room = room
	_player = player
	_hud = hud
	_hud.show_capture_hint = false
	_out_dir = PlaytestHallAutopilot._argument(
		"--out=", ProjectSettings.globalize_path("res://../build/playtest/tour")
	)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_go.call_deferred()


func _go() -> void:
	var total: int = _room.ledger.total_ms()
	await _seconds(0.8)
	var views: Array = VIEWS[_room.stage_id]
	for index: int in views.size():
		var view: Array = views[index]
		var at: Vector3 = view[0]
		var target: Vector3 = view[1]
		await _stand(at)
		_look_at(target)
		await _seconds(0.25)
		await _shot("view_%d" % index)
	if _room is PlaytestRoom:
		await _touch_everything()
	elif _room is PlaytestIceRoom:
		await _wade((_room as PlaytestIceRoom).ice)
	_check("no time moved", _room.ledger.total_ms() == total)
	await _show_display()
	_check("the ledger still balances", _room.ledger.total_ms() == total)
	_finish()


func _touch_everything() -> void:
	var desk: Node3D = _room.get_node(^"Things/Desk") as Node3D
	await _stand(Vector3(-6.9, 0.0, -2.2))
	var drawer: FixtureDrawer = ThingKit.drawer_of(desk, 1)
	await _use(desk.to_global(Vector3(-0.71, 0.63, 0.46)), "verb.open")
	_check("E opens a drawer", _opened(desk) == 1)
	await _use(desk.to_global(Vector3(-0.2, 0.8, 0.12)), "verb.read")
	_check("E holds a sheet up", _hud.is_sheet_up())
	await _shot("touch_1_sheet")
	_player.run_command(PlayerInput.Command.INTERACT)
	await _seconds(0.2)
	await _stand(Vector3(-5.0, 0.0, 1.2))
	await _seconds(0.2)
	_check("walking away puts it back", not _hud.is_sheet_up())
	await _stand(Vector3(-7.1, 0.0, -3.7))
	var phone: FixturePhone = _find(FixturePhone) as FixturePhone
	await _use(phone.global_position + Vector3.UP * 0.08, "verb.lift")
	_check("E lifts the receiver", phone.is_lifted())
	await _seconds(1.0)
	await _shot("touch_2_telephone")
	if drawer.is_open():
		await _shot("touch_3_drawer")
	await _cup()
	await _stand(Vector3(1.6, 0.0, 10.6))
	var plate: FixtureSwitch = _room.get_node(^"Things/WallSwitch") as FixtureSwitch
	await _use(plate.global_position, "verb.switch_off")
	_check("E switches the lamps off", not plate.is_on)
	await _stand(Vector3(5.7, 0.0, -10.6))
	var valve: FixtureValve = _find(FixtureValve) as FixtureValve
	for _turn: int in FixtureValve.TURNS_TO_TOP:
		await _use(valve.global_position + Vector3(0.0, 0.05, 0.1), "verb.turn")
		await _seconds(0.75)
	await _seconds(0.45)
	await _shot("touch_5_steam")
	_check("a full valve blows off", valve.pressure() < 0.1)
	await _walk_into_chair()


## Photographs the display in use: a label, one side chosen, both, moving, stopped, F1.
func _show_display() -> void:
	var things: Array[TimeVessel] = []
	for node: Node in _room.find_children("*", "", true, false):
		if node is TimeVessel and not node is WearerVessel:
			things.append(node as TimeVessel)
	if things.size() < 2:
		return
	var from: TimeVessel = things[0]
	var to: TimeVessel = things[1]
	for vessel: TimeVessel in things:
		if vessel.state.rewindable_ms() > from.state.rewindable_ms():
			from = vessel
	for vessel: TimeVessel in things:
		if vessel != from and vessel.state.headroom_ms() > 0:
			to = vessel
			break
	var tool: T01Tool = _player.t01()
	tool.clear()
	var views: Array = VIEWS[_room.stage_id]
	var view: Array = views[2 if _room is PlaytestRoom else 0]
	var at: Vector3 = view[0]
	await _stand(at)
	var target: Vector3 = view[1]
	_look_at(target if _room is PlaytestRoom else to.port_global_position())
	await _seconds(0.5)
	await _shot("ui_1_label")
	tool.select_future(to)
	await _seconds(0.5)
	await _shot("ui_2_one_side")
	tool.select_past(from)
	await _seconds(0.5)
	await _shot("ui_3_both")
	Input.action_press(&"transfer")
	await _seconds(0.9)
	await _shot("ui_4_moving")
	Input.action_release(&"transfer")
	await _seconds(0.3)
	await _shot("ui_5_moved")
	_hud.toggle_controls()
	await _seconds(0.2)
	await _shot("ui_6_controls")
	_hud.toggle_controls()
	var shell: PlaytestShell = _room.get_node(^"PlayShell") as PlaytestShell
	shell.open()
	await _seconds(0.8)
	await _shot("ui_7_pause")
	_check("the pause slip stops the room", get_tree().paused)
	shell.menu().choose(PauseMenu.Item.SETTINGS)
	await _seconds(0.9)
	await _shot("ui_8_settings")
	shell.close()
	_check("the room goes on", not get_tree().paused)


## Shows the water without moving any time: only the picture and the footing change.
func _wade(ice: PlaytestIce) -> void:
	ice._apply_age(6 * TimeUnits.MS_PER_HOUR, 1.0, &"melted")
	await _stand(Vector3(1.0, 0.0, 3.7))
	_look_at(Vector3(2.0, -2.3, -2.0))
	await _seconds(2.6)
	await _shot("water_1_from_the_edge")
	await _stand(Vector3(0.5, -PlaytestIceRoom.BASIN_DEPTH + 0.13, 1.6))
	_player.set_look(8.0, -24.0)
	Input.action_press(&"move_forward")
	await _seconds(0.9)
	await _shot("water_2_wading")
	Input.action_release(&"move_forward")
	_player.set_look(-20.0, -4.0)
	await _seconds(0.5)
	await _shot("water_3_eye_level")


func _cup() -> void:
	# The one on the table: nothing stands between it and the eye.
	var cup: LooseProp = _nearest(Vector3(-3.42, 0.8, -5.8), "cup")
	await _stand(Vector3(-4.7, 0.0, -5.7))
	var noises: Array[float] = []
	cup.knocked.connect(func(speed: float, _at: Vector3) -> void: noises.append(speed))
	await _use(cup.global_position + Vector3.UP * 0.035, "verb.take")
	_check("E picks a cup up", _player.held_item() == cup)
	await _stand(Vector3(-3.0, 0.0, 0.0))
	_player.set_look(180.0, 12.0)
	await _seconds(0.2)
	_check("the prompt offers to throw it", _hud.hand_prompt() == "G " + tr("verb.toss"))
	var from: Vector3 = _player.global_position
	_player.run_command(PlayerInput.Command.DROP)
	await _seconds(0.3)
	await _shot("touch_4_thrown_cup")
	await _seconds(1.4)
	_check("G throws it across the room", cup.global_position.distance_to(from) > 2.0)
	_check("it clatters", not noises.is_empty())


func _walk_into_chair() -> void:
	# The one beside the table, which has the open floor behind it.
	var chair: LooseProp = _nearest(Vector3(-3.5, 0.0, -5.15), "chair")
	var before: Vector3 = chair.global_position
	await _stand(before + Vector3(1.5, 0.0, 0.0))
	_player.set_look(90.0, 0.0)
	Input.action_press(&"move_forward")
	await _seconds(1.0)
	Input.action_release(&"move_forward")
	await _seconds(0.3)
	_check("walking into a chair shoves it", chair.global_position.distance_to(before) > 0.2)


## Aims at [param point], checks that the prompt shows [param verb_key], and presses E.
func _use(point: Vector3, verb_key: String) -> void:
	_look_at(point)
	await _frames(3)
	await get_tree().process_frame
	var wanted: String = "E " + tr(verb_key)
	_check("%s is offered (got '%s')" % [wanted, _hud.hand_prompt()], _hud.hand_prompt() == wanted)
	_player.run_command(PlayerInput.Command.INTERACT)
	await _seconds(0.5)


static func _opened(piece: Node3D) -> int:
	var count: int = 0
	for child: Node in piece.get_children():
		if child is FixtureDrawer and (child as FixtureDrawer).is_open():
			count += 1
	return count


## The loose prop closest to [param at]; its [param what] is only for the log.
func _nearest(at: Vector3, what: String) -> LooseProp:
	var best: LooseProp = null
	for node: Node in get_tree().get_nodes_in_group(LooseProp.GROUP):
		var prop: LooseProp = node as LooseProp
		if (
			best == null
			or prop.global_position.distance_to(at) < best.global_position.distance_to(at)
		):
			best = prop
	_check("the %s is where it was put" % what, best.global_position.distance_to(at) < 0.4)
	return best


func _find(type: Script) -> Node:
	for node: Node in get_tree().get_nodes_in_group(Fixture.GROUP):
		if is_instance_of(node, type):
			return node
	return null


func _stand(at: Vector3) -> void:
	_player.teleport(Transform3D(Basis.IDENTITY, at))
	await _seconds(0.25)


func _look_at(point: Vector3) -> void:
	var direction: Vector3 = point - _player.camera().global_position
	var flat: float = Vector2(direction.x, direction.z).length()
	_player.set_look(
		rad_to_deg(atan2(-direction.x, -direction.z)), rad_to_deg(atan2(direction.y, flat))
	)


func _check(label: String, passed: bool) -> void:
	_checks.append({"check": label, "passed": passed})
	Log.info(&"playtest", "%s %s" % ["PASS" if passed else "FAIL", label])


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		image.save_png(_out_dir.path_join(shot_name + ".png"))


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _finish() -> void:
	var failed: int = 0
	for check: Dictionary in _checks:
		var passed: bool = check["passed"]
		failed += 0 if passed else 1
	var file: FileAccess = FileAccess.open(_out_dir.path_join("tour_report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"checks": _checks, "failed": failed}, "  "))
		file.close()
	Log.info(&"playtest", "tour done: %d checks, %d failed" % [_checks.size(), failed])
	get_tree().quit(0 if failed == 0 else 1)
