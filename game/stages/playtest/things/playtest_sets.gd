class_name PlaytestSets
extends RefCounted
## Dresses each play-test room as a place somebody works in: what is there, where it stands
## and what it says about whoever used it. The rule for placing things: furniture never
## stands where it would help or hinder the puzzle, and everything in reach of a hand answers
## it.


## B1-07: a records office under the gallery, a birthday nobody came to, a store behind.
static func records_room(room: Node3D) -> void:
	var set_root: Node3D = _root(room)
	# The clerk's desk under the gallery, lamp on.
	var desk: Node3D = ThingKit.desk(set_root, Vector3(-8.35, 0.0, -2.9), 90.0)
	ThingKit.desk_lamp(set_root, _on(desk, -0.72, -0.2), 65.0)
	ThingKit.telephone(set_root, _on(desk, 0.62, -0.12), 78.0)
	ThingKit.note(set_root, "thing.note.self", _on(desk, -0.22, 0.12), 84.0)
	ThingKit.loose(set_root, &"cup", _on(desk, 0.24, 0.2), 200.0)
	ThingKit.loose(set_root, &"stamp", _on(desk, 0.05, -0.18), 80.0)
	ThingKit.loose(set_root, &"stickies", _on(desk, 0.22, -0.2), 100.0)
	ThingKit.letter_tray(set_root, _on(desk, 0.22, -0.02) + Vector3(-0.42, 0.0, 0.5), 90.0)
	ThingKit.loose(set_root, &"chair", Vector3(-7.35, 0.0, -2.7), 250.0)
	_in_drawer(desk, 1, "thing.note.plant")
	var index: Node3D = ThingKit.index_cabinet(set_root, Vector3(-8.5, 0.0, 0.4), 90.0)
	var top: Vector3 = index.position + Vector3.UP * ThingKit.CABINET_TOP
	for volume: int in 6:
		ThingKit.book(set_root, volume, top + Vector3(-0.08, 0.0, -0.62 + volume * 0.052), 90.0)
	ThingKit.book(set_root, 7, top + Vector3(0.0, 0.0, 0.25), 63.0, true)
	ThingKit.loose(set_root, &"box", top + Vector3(-0.05, 0.0, 0.6), 84.0)
	# The cake's table: laid for two, one chair pushed back.
	ThingKit.loose(set_root, &"saucer", Vector3(-3.42, 0.775, -5.8))
	ThingKit.loose(set_root, &"cup", Vector3(-3.42, 0.79, -5.8), 40.0)
	ThingKit.loose(set_root, &"teapot", Vector3(-3.5, 0.775, -6.22), 130.0)
	ThingKit.note(set_root, "thing.note.birthday", Vector3(-2.5, 0.775, -5.88), -14.0)
	ThingKit.loose(set_root, &"chair", Vector3(-3.5, 0.0, -5.15), 172.0)
	ThingKit.loose(set_root, &"chair", Vector3(-2.1, 0.0, -7.1), -40.0)
	# The store: racks along the east wall, pipes and a valve on the north one.
	_stocked_rack(set_root, Vector3(8.62, 0.0, -9.0), -90.0, 0)
	_stocked_rack(set_root, Vector3(8.62, 0.0, -10.0), -90.0, 2)
	_pipe_wall(set_root, Vector3(5.6, 0.0, -11.86), 0.0)
	_pipe_run(set_root, Vector3(1.8, 3.3, -12.0), Vector3(8.9, 3.3, -12.0), Vector3.BACK)
	_pipe_run(set_root, Vector3(-1.8, 3.3, -12.0), Vector3(-8.9, 3.3, -12.0), Vector3.BACK)
	_pipe_run(set_root, Vector3(8.7, 3.6, -11.6), Vector3(8.7, 3.6, 11.6), Vector3.LEFT)
	ThingKit.loose(set_root, &"bin", Vector3(3.6, 0.0, -11.3), 30.0)
	ThingKit.loose(set_root, &"stool", Vector3(7.3, 0.0, -10.9), 10.0)
	ThingKit.loose(set_root, &"box", Vector3(7.4, 0.0, -9.2), 24.0)
	# Behind the player: a second desk by the south wall and the switch for its lamps.
	var back: Node3D = ThingKit.desk(set_root, Vector3(3.4, 0.0, 11.4), 180.0)
	ThingKit.loose(set_root, &"clipboard", _on(back, 0.3, 0.1), 170.0)
	ThingKit.loose(set_root, &"ream", _on(back, -0.5, 0.0), 184.0)
	ThingKit.loose(set_root, &"pad", _on(back, -0.1, 0.16), 160.0)
	ThingKit.loose(set_root, &"cup", _on(back, 0.72, -0.1), 20.0)
	ThingKit.loose(set_root, &"chair", Vector3(3.5, 0.0, 10.4), 12.0)
	_stocked_rack(set_root, Vector3(6.0, 0.0, 11.62), 180.0, 1)
	_stocked_rack(set_root, Vector3(7.0, 0.0, 11.62), 180.0, 3)
	var lamps: Array[OmniLight3D] = [
		ThingKit.caged_lamp(set_root, Vector3(3.4, 3.9, 10.2), PlaytestRoom.CEILING),
		ThingKit.caged_lamp(set_root, Vector3(6.6, 3.9, 10.2), PlaytestRoom.CEILING),
	]
	ThingKit.wall_switch(set_root, Vector3(1.6, 1.35, 11.99), 180.0, lamps)
	# Tubes under the gallery, with their own switch by the clerk's desk.
	var under: float = PlaytestRoom.MEZZANINE_HEIGHT - 0.3
	var trays: Array[OmniLight3D] = [
		ThingKit.tray_lamp(set_root, Vector3(-7.7, under, -3.0), 90.0),
		ThingKit.tray_lamp(set_root, Vector3(-7.7, under, 0.4), 90.0),
	]
	ThingKit.wall_switch(set_root, Vector3(-8.99, 1.35, -1.35), 90.0, trays)
	# Somebody keeps watch up on the gallery.
	var deck: float = PlaytestRoom.MEZZANINE_HEIGHT
	ThingKit.loose(set_root, &"stool", Vector3(-6.7, deck, -2.6), 15.0)
	ThingKit.loose(set_root, &"cup", Vector3(-6.45, deck, -3.1), 75.0)
	ThingKit.note(set_root, "thing.note.clock", Vector3(-7.0, deck, -3.2), 110.0)
	ThingKit.loose(set_root, &"box", Vector3(-8.5, deck, -5.3), 95.0)
	ThingKit.loose(set_root, &"box", Vector3(-8.52, deck + 0.35, -5.28), 82.0)


## B1-08: a supply store; the overseer's desk stands up on the ledge.
static func supply_store(room: Node3D) -> void:
	var set_root: Node3D = _root(room)
	for row: int in 3:
		_stocked_rack(set_root, Vector3(-7.62, 0.0, 3.3 + row * 1.0), 90.0, row)
	_stocked_rack(set_root, Vector3(7.62, 0.0, 3.6), -90.0, 1)
	_stocked_rack(set_root, Vector3(7.62, 0.0, 4.6), -90.0, 3)
	var index: Node3D = ThingKit.index_cabinet(set_root, Vector3(7.5, 0.0, 0.6), -90.0)
	var top: Vector3 = index.position + Vector3.UP * ThingKit.CABINET_TOP
	for volume: int in 5:
		ThingKit.book(set_root, volume + 4, top + Vector3(0.05, 0.0, 0.3 + volume * 0.055), -90.0)
	ThingKit.loose(set_root, &"clipboard", top + Vector3(-0.05, 0.0, -0.4), 60.0)
	_in_drawer(index, 2, "thing.note.box")
	ThingKit.loose(set_root, &"bin", Vector3(6.9, 0.0, -3.9), 70.0)
	ThingKit.loose(set_root, &"stool", Vector3(4.6, 0.0, 2.2), 30.0)
	ThingKit.loose(set_root, &"box", Vector3(-6.5, 0.0, 1.5), 20.0)
	ThingKit.loose(set_root, &"box", Vector3(-5.9, 0.0, 6.4), 62.0)
	ThingKit.loose(set_root, &"box", Vector3(6.6, 0.0, 5.9), -20.0)
	ThingKit.note(set_root, "thing.note.ladder", Vector3(2.3, 0.0, 3.2), 24.0)
	_pipe_wall(set_root, Vector3(-4.6, 0.0, 8.86), 180.0)
	_pipe_run(set_root, Vector3(-7.72, 4.2, -8.8), Vector3(-7.72, 4.2, 8.8), Vector3.RIGHT)
	_pipe_run(set_root, Vector3(7.72, 5.0, -8.8), Vector3(7.72, 5.0, 8.8), Vector3.LEFT)
	_pipe_wall(set_root, Vector3(3.4, 1.75, -8.86), 0.0)
	var ledge: float = PlaytestLedgeRoom.LEDGE_HEIGHT
	# The store runs on under the ledge; all that shows of it is what it breathes through.
	for x: float in [-6.4, -4.3, 3.4, 5.5]:
		var face: Vector3 = Vector3(x, 0.62, PlaytestLedgeRoom.LEDGE_EDGE)
		PlaytestKit.grille(set_root, face, 0.0, Vector2(1.3, 0.55))
	var desk: Node3D = ThingKit.desk(set_root, Vector3(-5.6, ledge, -8.35), 0.0)
	ThingKit.desk_lamp(set_root, _on(desk, 0.7, -0.2), 20.0)
	ThingKit.telephone(set_root, _on(desk, -0.6, -0.05), 10.0)
	ThingKit.loose(set_root, &"cup", _on(desk, -0.15, 0.1), 80.0)
	ThingKit.loose(set_root, &"ream", _on(desk, 0.22, 0.06), 8.0)
	ThingKit.loose(set_root, &"stamp", _on(desk, 0.42, 0.18), 0.0)
	ThingKit.loose(set_root, &"chair", Vector3(-5.4, ledge, -7.3), 160.0)
	ThingKit.loose(set_root, &"stool", Vector3(4.3, ledge, -8.2), 5.0)
	var lamps: Array[OmniLight3D] = [
		ThingKit.caged_lamp(set_root, Vector3(-5.8, 3.9, 4.0), 8.5, 90.0),
		ThingKit.caged_lamp(set_root, Vector3(5.8, 3.9, 4.0), 8.5, 90.0),
	]
	ThingKit.wall_switch(set_root, Vector3(2.4, 1.35, 8.99), 180.0, lamps)


## B1-10: the pump room of a basin that froze over.
static func pump_room(room: Node3D) -> void:
	var set_root: Node3D = _root(room)
	_pipe_wall(set_root, Vector3(6.86, 0.0, 4.6), -90.0)
	_pipe_wall(set_root, Vector3(-3.2, 0.0, 7.66), 180.0)
	_pipe_wall(set_root, Vector3(4.4, 0.0, -7.66), 0.0)
	_pipe_wall(set_root, Vector3(3.0, 0.0, -7.66), 0.0)
	_pipe_wall(set_root, Vector3(-3.4, 0.0, -7.66), 0.0)
	_pipe_run(set_root, Vector3(2.0, 3.1, -7.8), Vector3(6.9, 3.1, -7.8), Vector3.BACK)
	_pipe_run(set_root, Vector3(-2.0, 3.1, -7.8), Vector3(-6.9, 3.1, -7.8), Vector3.BACK)
	_pipe_run(set_root, Vector3(6.72, 3.4, -7.6), Vector3(6.72, 3.4, 7.6), Vector3.LEFT)
	_pipe_run(set_root, Vector3(-6.72, 4.0, -7.6), Vector3(-6.72, 4.0, 7.6), Vector3.RIGHT)
	ThingKit.loose(set_root, &"bin", Vector3(6.3, 0.0, 7.1), 100.0)
	ThingKit.loose(set_root, &"stool", Vector3(4.6, 0.0, 5.0), 40.0)
	ThingKit.loose(set_root, &"cup", Vector3(4.6, 0.465, 5.0), 10.0)
	ThingKit.loose(set_root, &"clipboard", Vector3(-1.9, 0.0, 4.4), -35.0)
	ThingKit.loose(set_root, &"bin", Vector3(-3.6, 0.0, 4.3), 100.0)
	ThingKit.loose(set_root, &"box", Vector3(-4.5, 0.0, 4.0), 33.0)
	ThingKit.loose(set_root, &"chair", Vector3(2.7, 0.0, 4.1), -130.0)
	ThingKit.note(set_root, "thing.note.floor", Vector3(1.2, 0.0, 4.9), 12.0)
	ThingKit.loose(set_root, &"box", Vector3(-6.2, 0.0, 6.9), 15.0)
	ThingKit.loose(set_root, &"box", Vector3(-5.5, 0.0, 7.2), 70.0)
	_stocked_rack(set_root, Vector3(-6.62, 0.0, -5.1), 90.0, 2)
	_stocked_rack(set_root, Vector3(-6.62, 0.0, -6.85), 90.0, 0)
	ThingKit.loose(set_root, &"stool", Vector3(5.6, 0.0, -6.3), 0.0)
	ThingKit.loose(set_root, &"teapot", Vector3(5.6, 0.465, -6.3), 200.0)
	ThingKit.loose(set_root, &"chair", Vector3(4.6, 0.0, -6.9), 30.0)
	var lamps: Array[OmniLight3D] = [
		ThingKit.caged_lamp(set_root, Vector3(4.4, 3.9, 5.6), 9.0),
		ThingKit.caged_lamp(set_root, Vector3(-4.4, 3.9, 5.6), 9.0),
	]
	ThingKit.wall_switch(set_root, Vector3(1.6, 1.35, 7.79), 180.0, lamps)


## B1-09: the desk where new employees sign for what they are about to pay.
static func intake_room(room: Node3D) -> void:
	var set_root: Node3D = _root(room)
	var desk: Node3D = ThingKit.desk(set_root, Vector3(5.7, 0.0, 0.2), -90.0)
	ThingKit.desk_lamp(set_root, _on(desk, 0.72, -0.2), -60.0)
	ThingKit.telephone(set_root, _on(desk, -0.6, -0.12), -80.0)
	ThingKit.note(set_root, "thing.note.wearer", _on(desk, 0.18, 0.12), -84.0)
	ThingKit.loose(set_root, &"stamp", _on(desk, -0.12, -0.1), -90.0)
	ThingKit.loose(set_root, &"clipboard", _on(desk, -0.2, 0.2), -70.0)
	ThingKit.loose(set_root, &"cup", _on(desk, 0.5, 0.22), 30.0)
	ThingKit.loose(set_root, &"chair", Vector3(4.6, 0.0, 0.4), 80.0)
	for seat: int in 4:
		ThingKit.loose(set_root, &"chair", Vector3(-5.86, 0.0, -2.4 + seat * 0.75), 90.0 - seat * 3)
	var index: Node3D = ThingKit.index_cabinet(set_root, Vector3(-5.95, 0.0, 3.4), 90.0)
	var top: Vector3 = index.position + Vector3.UP * ThingKit.CABINET_TOP
	for volume: int in 8:
		ThingKit.book(set_root, volume + 3, top + Vector3(-0.05, 0.0, -0.5 + volume * 0.054), 90.0)
	ThingKit.loose(set_root, &"teapot", top + Vector3(0.05, 0.0, 0.45), 100.0)
	_in_drawer(index, 4, "thing.note.box")
	_stocked_rack(set_root, Vector3(-2.6, 0.0, 7.62), 180.0, 1)
	_stocked_rack(set_root, Vector3(-3.6, 0.0, 7.62), 180.0, 2)
	_pipe_wall(set_root, Vector3(3.4, 0.0, 7.86), 180.0)
	_pipe_run(set_root, Vector3(6.2, 4.4, -7.8), Vector3(6.2, 4.4, 7.8), Vector3.LEFT)
	_pipe_run(set_root, Vector3(-1.9, 3.4, -8.0), Vector3(-6.4, 3.4, -8.0), Vector3.BACK)
	_stocked_rack(set_root, Vector3(-5.6, 0.0, -7.66), 0.0, 3)
	_stocked_rack(set_root, Vector3(-4.6, 0.0, -7.66), 0.0, 0)
	_pipe_wall(set_root, Vector3(4.6, 0.0, -7.86), 0.0)
	ThingKit.loose(set_root, &"stool", Vector3(3.6, 0.0, -6.6), 0.0)
	ThingKit.loose(set_root, &"box", Vector3(3.0, 0.0, -7.4), 12.0)
	ThingKit.loose(set_root, &"bin", Vector3(5.8, 0.0, 2.0), 0.0)
	ThingKit.loose(set_root, &"box", Vector3(-1.5, 0.0, 7.2), 30.0)
	var lamps: Array[OmniLight3D] = [
		ThingKit.caged_lamp(set_root, Vector3(4.2, 3.9, 0.2), PlaytestWearerRoom.CEILING, 90.0),
		ThingKit.caged_lamp(set_root, Vector3(-4.4, 3.9, 0.2), PlaytestWearerRoom.CEILING, 90.0),
	]
	ThingKit.wall_switch(set_root, Vector3(0.0, 1.35, 7.99), 180.0, lamps)


static func _root(room: Node3D) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Things"
	room.add_child(node)
	return node


## The point on [param desk]'s top at [param x], [param z] of the desk's own space.
static func _on(desk: Node3D, x: float, z: float) -> Vector3:
	return desk.transform * Vector3(x, ThingKit.DESK_TOP, z)


static func _in_drawer(piece: Node3D, index: int, text_key: String) -> void:
	var tray: Node3D = ThingKit.drawer_of(piece, index).get_node(^"Tray") as Node3D
	ThingKit.note(tray, text_key, Vector3.ZERO, 6.0)


## A rack with a mix of boxes, books and paper that depends on [param mix].
static func _stocked_rack(parent: Node3D, at: Vector3, yaw: float, mix: int) -> void:
	var rack: Node3D = ThingKit.rack(parent, at, yaw)
	for level: int in ThingKit.SHELVES.size():
		var shelf: Vector3 = Vector3(0.0, ThingKit.SHELVES[level], 0.0)
		match (level + mix) % 4:
			0:
				ThingKit.loose(
					parent, &"box", rack.transform * (shelf + Vector3(-0.2, 0, 0)), yaw + 4.0
				)
				ThingKit.loose(
					parent, &"ream", rack.transform * (shelf + Vector3(0.26, 0, 0.08)), yaw
				)
			1:
				for volume: int in 5:
					var spot: Vector3 = shelf + Vector3(-0.36 + volume * 0.056, 0.0, 0.06)
					ThingKit.book(parent, volume + mix * 3, rack.transform * spot, yaw)
			2:
				ThingKit.loose(
					parent, &"box", rack.transform * (shelf + Vector3(0.2, 0, 0)), yaw - 7.0
				)
			_:
				ThingKit.loose(
					parent, &"pad", rack.transform * (shelf + Vector3(-0.25, 0, 0.1)), yaw
				)
				ThingKit.loose(
					parent,
					&"clipboard",
					rack.transform * (shelf + Vector3(0.18, 0, 0.05)),
					yaw + 20.0
				)


## A pair of pipes along a wall from [param from] to [param to] (both on the wall's face),
## one thin over one thick, on brackets. [param out] points into the room.
static func _pipe_run(parent: Node3D, from: Vector3, to: Vector3, out: Vector3) -> void:
	var length: float = from.distance_to(to)
	var yaw: float = rad_to_deg(atan2(out.x, out.z))
	var along: float = signf((to - from).dot(Basis(Vector3.UP, deg_to_rad(yaw)).x))
	var pieces: Array = []
	var count: int = floori(length / 1.96)
	for index: int in count:
		pieces.append([2, Vector3(along * (0.98 + index * 1.96), 0.0, 0.0), 90.0])
	ThingKit.pipes(parent, from + out * 0.2, yaw, pieces)
	var steel: StandardMaterial3D = PlaytestKit.plain_material(Color(0.16, 0.16, 0.16), 0.4, 0.8)
	var middle: Vector3 = (from + to) * 0.5
	var conduit: MeshInstance3D = PlaytestKit.cylinder(
		parent, "Conduit", middle + out * 0.06 + Vector3.UP * 0.3, 0.022, length, steel, 0, 12
	)
	conduit.rotation = Vector3(PI * 0.5, atan2((to - from).x, (to - from).z), 0.0)
	for index: int in count + 1:
		var at: Vector3 = from.lerp(to, minf((index + 0.12) * 1.96 / length, 0.99))
		var arm: Vector3 = out.abs() * 0.3 + (to - from).abs().normalized() * 0.05
		PlaytestKit.box(
			parent,
			"Bracket",
			at + out * 0.15 - Vector3.UP * 0.12,
			arm + Vector3.UP * 0.05,
			steel,
			0
		)


## Pipes down a wall with a handwheel and its gauge at chest height.
static func _pipe_wall(parent: Node3D, at: Vector3, yaw: float) -> void:
	var runs: Array = [
		[2, Vector3(-0.8, 0.98, 0.0), 0.0],
		[2, Vector3(-0.8, 2.94, 0.0), 0.0],
		[2, Vector3(-0.8, 4.9, 0.0), 0.0],
		[2, Vector3(-0.45, 0.98, 0.0), 0.0],
		[7, Vector3(-0.45, 2.17, 0.0), 0.0],
		[2, Vector3(-0.45, 3.36, 0.0), 0.0],
		[2, Vector3(-0.45, 5.32, 0.0), 0.0],
		[1, Vector3(0.16, 2.17, 0.0), 90.0],
	]
	ThingKit.pipes(parent, at, yaw, runs)
	var facing: Basis = Basis(Vector3.UP, deg_to_rad(yaw))
	ThingKit.valve(parent, at + facing * Vector3(0.25, 1.2, -0.12), yaw)
