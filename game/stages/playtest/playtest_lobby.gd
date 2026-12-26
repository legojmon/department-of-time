class_name PlaytestLobby
extends RefCounted
## The lift lobby behind the exit of every room: the bureau's waxed floor and enamel band, a
## tube lamp, conduits, a bin, and the lift at its end.

const SHELL: float = 0.5
## Render layer 2 `props`: what the lobby's own lamps light. A lamp that lights only its lobby
## cannot shine through the wall into the hall, so it needs no shadow (1.8 ms on the laptop).
const LAYER_LIT: int = 1 << 1


## Builds a lobby of [param size] (width, height, length) under [param parent], from the floor
## point [param start] towards -Z, and returns its lift.
static func build(parent: Node3D, start: Vector3, size: Vector3) -> PlaytestLift:
	var lobby: Node3D = Node3D.new()
	lobby.name = "Lobby"
	lobby.position = start
	parent.add_child(lobby)
	var wall: ShaderMaterial = PlaytestKit.wall_material(Color(0.6, 0.6, 0.58), start.y)
	var roof: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.36, 0.36, 0.36), Vector2(1.2, 1.2)
	)
	var skirting: StandardMaterial3D = PlaytestKit.plain_material(Color(0.05, 0.05, 0.05), 0.5)
	var half: float = size.x * 0.5
	var middle: float = -size.z * 0.5
	var across: float = size.x + SHELL * 2.0
	PlaytestKit.box(
		lobby,
		"Floor",
		Vector3(0.0, -SHELL * 0.5, middle),
		Vector3(size.x, SHELL, size.z),
		PlaytestKit.floor_material(Color(0.3, 0.3, 0.297))
	)
	PlaytestKit.box(
		lobby,
		"Ceiling",
		Vector3(0.0, size.y + SHELL * 0.5, middle),
		Vector3(across, SHELL, size.z),
		roof
	)
	var beside: float = half + SHELL - PlaytestLift.WIDTH * 0.5
	var end: float = -size.z - PlaytestLift.WALL * 0.5
	for side: float in [-1.0, 1.0]:
		var x: float = side * (half + SHELL * 0.5)
		PlaytestKit.box(
			lobby, "Wall", Vector3(x, size.y * 0.5, middle), Vector3(SHELL, size.y, size.z), wall
		)
		PlaytestKit.box(
			lobby,
			"Skirting",
			Vector3(side * (half - 0.01), 0.07, middle),
			Vector3(0.02, 0.14, size.z),
			skirting,
			PlaytestKit.NO_COLLISION
		)
		PlaytestKit.box(
			lobby,
			"EndWall",
			Vector3(side * (PlaytestLift.WIDTH + beside) * 0.5, size.y * 0.5, end),
			Vector3(beside, size.y, PlaytestLift.WALL),
			wall
		)
	var over: float = size.y - PlaytestLift.HEIGHT
	PlaytestKit.box(
		lobby,
		"Over",
		Vector3(0.0, PlaytestLift.HEIGHT + over * 0.5, end),
		Vector3(PlaytestLift.WIDTH, over, PlaytestLift.WALL),
		wall
	)
	_conduits(lobby, size)
	_lamp(lobby, size)
	ThingKit.loose(lobby, &"bin", Vector3(-half + 0.45, 0.0, -size.z + 0.45), 20.0)
	var lift: PlaytestLift = PlaytestLift.new()
	lift.name = "Lift"
	lift.position = Vector3(0.0, 0.0, -size.z)
	lobby.add_child(lift)
	_keep_light_in(lobby)
	return lift


static func _keep_light_in(lobby: Node3D) -> void:
	for node: Node in lobby.find_children("*", "GeometryInstance3D", true, false):
		var piece: GeometryInstance3D = node as GeometryInstance3D
		if piece.layers & PlaytestMirror.LAYER_BEHIND == 0:
			piece.layers |= LAYER_LIT
	var shown: int = PlaytestMirror.LAYER_BEHIND | PlaytestDouble.LAYER | PlayerBody.LAYER_BODY
	for lamp: Light3D in _lamps(lobby):
		if lamp.light_cull_mask != PlaytestDouble.LAYER:
			lamp.light_cull_mask = LAYER_LIT | T01ArtRig.VIEWMODEL_LAYER | shown


static func _lamps(lobby: Node3D) -> Array[Light3D]:
	var found: Array[Light3D] = []
	for node: Node in lobby.find_children("*", "OmniLight3D", true, false):
		found.append(node as Light3D)
	return found


## Two pipes under the ceiling on the right, on clips.
static func _conduits(lobby: Node3D, size: Vector3) -> void:
	var paint: StandardMaterial3D = PlaytestKit.plain_material(Color(0.22, 0.22, 0.22), 0.45, 0.4)
	for index: int in 2:
		var at: Vector3 = Vector3(size.x * 0.5 - 0.07 - index * 0.1, size.y - 0.14, -size.z * 0.5)
		var pipe: MeshInstance3D = PlaytestKit.cylinder(
			lobby, "Conduit", at, 0.03 - index * 0.009, size.z, paint
		)
		pipe.rotation.x = PI * 0.5
	for index: int in 4:
		var z: float = -size.z * (index + 0.5) / 4.0
		PlaytestKit.box(
			lobby,
			"Clip",
			Vector3(size.x * 0.5 - 0.11, size.y - 0.09, z),
			Vector3(0.2, 0.03, 0.04),
			paint,
			PlaytestKit.NO_COLLISION
		)


## A steel tray with two tubes, across the way.
static func _lamp(lobby: Node3D, size: Vector3) -> void:
	var tray: StandardMaterial3D = PlaytestKit.plain_material(Color(0.5, 0.5, 0.5), 0.5, 0.2)
	var tube: StandardMaterial3D = PlaytestKit.emissive_material(PlaytestTone.WAY_OUT, 3.0)
	var z: float = -size.z * 0.55
	PlaytestKit.box(
		lobby,
		"Tray",
		Vector3(0.0, size.y - 0.04, z),
		Vector3(1.6, 0.08, 0.34),
		tray,
		PlaytestKit.NO_COLLISION
	)
	for side: float in [-1.0, 1.0]:
		PlaytestKit.box(
			lobby,
			"Tube",
			Vector3(0.0, size.y - 0.1, z + side * 0.09),
			Vector3(1.5, 0.035, 0.035),
			tube,
			PlaytestKit.NO_COLLISION
		)
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "LobbyLight"
	light.position = Vector3(0.0, size.y - 0.45, z)
	light.light_color = PlaytestTone.WAY_OUT
	light.light_energy = 2.2
	light.omni_range = 7.0
	lobby.add_child(light)
