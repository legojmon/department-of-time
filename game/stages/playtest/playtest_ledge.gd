class_name PlaytestLedgeRoom
extends PlaytestHall
## B1-08, "발판". The exit shutter stands on a ledge too high to jump to, and needs twelve
## hours taken off it. On the floor there is room for only five: one in the clock, four in a
## locker that is leaning but upright. Spending its four hours brings the locker down, and
## the wreck is the step up. From the ledge a blank tape comes into view that takes the rest.
## [br][br]
## Hours: shutter 30 (opens at 18 or less), locker 20 of 24 (falls at 23), clock 11 of 12,
## tape 2 of 10.5. Without the tape 5 < 12, so the ledge cannot be skipped; nothing here is
## destroyed by a transfer, so every state can be undone.

const LEDGE_HEIGHT: float = 1.75
const LEDGE_EDGE: float = -5.0
const PARAPET: float = 0.95
## The break in the parapet, over the place the locker falls to.
const GAP_FROM: float = -3.05
const GAP_TO: float = -0.9
## The locker's left edge, which it tips over; it stands to the right of this and falls left.
const LOCKER_X: float = -1.05

var locker: PlaytestLocker
var reel: PlaytestReel
var clock: PlaytestClock


func _build_room() -> void:
	half_size = Vector3(8.0, 8.5, 9.0)
	spawn = Vector3(0.0, 0.0, 6.0)
	exit_height = LEDGE_HEIGHT
	room_number = "08"
	next_scene = "res://stages/playtest/playtest_ice.tscn"
	build_shell()
	_build_floors()
	build_lights([-6.5, 0.5, 6.0])
	build_shutter()
	locker = PlaytestLocker.new()
	locker.name = "Locker"
	locker.setup(&"leaning_locker", "", Vector3(PlaytestLocker.WIDTH * 0.5, 1.25, 0.024))
	locker.position = Vector3(LOCKER_X, 0.0, LEDGE_EDGE + PlaytestLocker.DEPTH + 0.03)
	add_child(locker)
	reel = PlaytestReel.new()
	reel.name = "Reel"
	reel.setup(&"blank_reel", "", Vector3(0.3, 0.62, 0.21))
	reel.position = Vector3(5.6, LEDGE_HEIGHT, -7.2)
	reel.rotation_degrees = Vector3(0.0, -55.0, 0.0)
	add_child(reel)
	clock = PlaytestClock.new()
	clock.name = "Clock"
	clock.setup(&"supply_clock", "", Vector3(0.0, -PlaytestClock.RADIUS - 0.05, 0.03))
	clock.position = Vector3(-half_size.x + 0.01, 2.5, -1.5)
	clock.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(clock)
	PlaytestSets.supply_store(self)


func _build_floors() -> void:
	var floors: Node3D = group("Floors")
	var slab: ShaderMaterial = PlaytestKit.floor_material()
	var concrete: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.46, 0.46, 0.45), Vector2(1.6, 0.875)
	)
	var steel: StandardMaterial3D = PlaytestKit.plain_material(PlaytestTone.DARK_STEEL, 0.42, 0.6)
	var width: float = half_size.x * 2.0
	PlaytestKit.box(
		floors,
		"Floor",
		Vector3(0.0, -WALL * 0.5, 0.0),
		Vector3(width, WALL, half_size.z * 2.0),
		slab
	)
	var depth: float = half_size.z + LEDGE_EDGE
	PlaytestKit.box(
		floors,
		"Ledge",
		Vector3(0.0, LEDGE_HEIGHT * 0.5, LEDGE_EDGE - depth * 0.5),
		Vector3(width, LEDGE_HEIGHT, depth),
		concrete
	)
	for span: Vector2 in [Vector2(-half_size.x, GAP_FROM), Vector2(GAP_TO, half_size.x)]:
		PlaytestKit.box(
			floors,
			"Parapet",
			Vector3((span.x + span.y) * 0.5, LEDGE_HEIGHT + PARAPET * 0.5, LEDGE_EDGE - 0.1),
			Vector3(span.y - span.x, PARAPET, 0.2),
			concrete
		)
		var middle: float = (span.x + span.y) * 0.5
		var long: float = span.y - span.x
		var top: float = LEDGE_HEIGHT + PARAPET
		for part: Vector4 in [
			Vector4(top + 0.012, 0.0, 0.024, 0.26), Vector4(top - 0.04, 0.03, 0.08, 0.012)
		]:
			PlaytestKit.box(
				floors,
				"Coping",
				Vector3(middle, part.x, LEDGE_EDGE - 0.1 + part.y * 4.6),
				Vector3(long, part.z, part.w),
				steel,
				PlaytestKit.NO_COLLISION
			)
		PlaytestKit.box(
			floors,
			"Skirting",
			Vector3(middle, 0.08, LEDGE_EDGE + 0.01),
			Vector3(long, 0.16, 0.02),
			steel,
			PlaytestKit.NO_COLLISION
		)
	# White paint on the lip of the gap: the one edge worth looking at.
	PlaytestKit.box(
		floors,
		"Lip",
		Vector3((GAP_FROM + GAP_TO) * 0.5, LEDGE_HEIGHT - 0.05, LEDGE_EDGE + 0.006),
		Vector3(GAP_TO - GAP_FROM, 0.1, 0.012),
		PlaytestKit.plain_material(PlaytestTone.LINE_PAINT, 0.7),
		PlaytestKit.NO_COLLISION
	)


func _physics_process(_delta: float) -> void:
	if player == null:
		return
	# Nobody is left standing inside the locker when it comes down or stands up again.
	var at: Vector3 = player.global_position
	var fallen: bool = locker.is_fallen()
	var from_x: float = LOCKER_X - PlaytestLocker.HEIGHT if fallen else LOCKER_X
	var to_x: float = LOCKER_X if fallen else LOCKER_X + PlaytestLocker.WIDTH
	var top: float = PlaytestLocker.WIDTH if fallen else PlaytestLocker.HEIGHT
	if at.x > from_x - 0.2 and at.x < to_x + 0.2 and at.y < top - 0.15 and at.z < -4.3:
		player.teleport(Transform3D(player.global_basis, Vector3(at.x, 0.0, -3.7)))


func _hint_lines() -> PackedStringArray:
	return [
		"안내드립니다. 셔터가 내놓을 시간은 열두 시간입니다. 받을 그릇을 먼저 확인하십시오.",
		"안내드립니다. 비치 물품은 파손된 상태로도 비품입니다.",
		"안내드립니다. 기울어진 보관함은 세 시간 뒤에 넘어집니다. 단 위에도 비품이 있습니다.",
	]
