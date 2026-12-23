class_name PlaytestIceRoom
extends PlaytestHall
## B1-10, "빙판". The exit shutter is across a frozen basin and needs twelve hours taken off
## it. The ice takes five and the clock one; the only large vessel, a blank tape, is frozen in
## under the floor. Melting the floor gives the tape and loses the way across. With the
## shutter up, the ice has to be given a little of its youth back before anyone can leave.
## [br][br]
## Hours: shutter 30 (opens at 18 or less), ice 2 of 7 (melts at 6), tape 2 of 10.5, clock 11
## of 12. Without the tape 6 < 12. With all of it, 14.5 hours of room for 12 leaves the ice
## between 3.5 and 6 at the end: frozen, with the shutter up. Nothing is destroyed.

const BASIN_NORTH: float = -4.0
const BASIN_SOUTH: float = 3.0
const BASIN_DEPTH: float = 2.4
const STEPS: int = 12

var ice: PlaytestIce
var reel: PlaytestReel
var clock: PlaytestClock


func _build_room() -> void:
	half_size = Vector3(7.0, 9.0, 7.8)
	spawn = Vector3(0.0, 0.0, 6.4)
	room_number = "10"
	next_scene = "res://stages/playtest/playtest_wearer.tscn"
	build_shell()
	_build_basin()
	build_lights([-6.0, 0.0, 6.0])
	build_shutter()
	ice = PlaytestIce.new()
	ice.name = "Ice"
	ice.basin = Vector3(half_size.x * 2.0, BASIN_DEPTH, BASIN_SOUTH - BASIN_NORTH)
	ice.setup(&"ice_floor", "", Vector3(-3.4, 0.03, 2.4))
	ice.port_marker().rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	ice.position = Vector3(0.0, 0.0, (BASIN_SOUTH + BASIN_NORTH) * 0.5)
	add_child(ice)
	ice.set_glow(Vector3(2.6, -1.0, BASIN_NORTH + 0.1), 0.5)
	reel = PlaytestReel.new()
	reel.name = "Reel"
	reel.setup(&"blank_reel", "", Vector3(0.3, 0.62, 0.21))
	reel.position = Vector3(2.6, -BASIN_DEPTH + 0.14, BASIN_NORTH - 0.45)
	add_child(reel)
	clock = PlaytestClock.new()
	clock.name = "Clock"
	clock.setup(&"supply_clock", "", Vector3(0.0, -PlaytestClock.RADIUS - 0.05, 0.03))
	clock.position = Vector3(-half_size.x + 0.01, 2.4, 5.2)
	clock.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(clock)
	PlaytestSets.pump_room(self)


## The two floors, the basin between them with a niche in its north wall, and the steps that
## lead out of it to the south side only.
func _build_basin() -> void:
	var floors: Node3D = group("Floors")
	var slab: ShaderMaterial = PlaytestKit.floor_material()
	var concrete: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.4, 0.4, 0.4), Vector2(1.2, 1.2)
	)
	var width: float = half_size.x * 2.0
	var deep: float = BASIN_DEPTH + WALL
	var south: float = half_size.z - BASIN_SOUTH
	PlaytestKit.box(
		floors,
		"South",
		Vector3(0.0, -deep * 0.5, BASIN_SOUTH + south * 0.5),
		Vector3(width, deep, south),
		slab
	)
	var middle: float = (BASIN_SOUTH + BASIN_NORTH) * 0.5
	PlaytestKit.box(
		floors,
		"Bottom",
		Vector3(0.0, -BASIN_DEPTH - WALL * 0.5, middle - 0.5),
		Vector3(width, WALL, BASIN_SOUTH - BASIN_NORTH + 1.0),
		concrete
	)
	# North side: a slab over the niche, and solid ground on either side and behind it.
	var north: float = half_size.z + BASIN_NORTH
	var roof: float = 0.7
	PlaytestKit.box(
		floors,
		"North",
		Vector3(0.0, -roof * 0.5, BASIN_NORTH - north * 0.5),
		Vector3(width, roof, north),
		slab
	)
	var under: float = deep - roof
	for span: Vector2 in [Vector2(-half_size.x, 1.9), Vector2(3.3, half_size.x)]:
		PlaytestKit.box(
			floors,
			"NorthWall",
			Vector3((span.x + span.y) * 0.5, -roof - under * 0.5, BASIN_NORTH - north * 0.5),
			Vector3(span.y - span.x, under, north),
			concrete
		)
	PlaytestKit.box(
		floors,
		"NicheBack",
		Vector3(2.6, -roof - under * 0.5, BASIN_NORTH - 0.95),
		Vector3(1.4, under, 0.1),
		concrete
	)
	for index: int in STEPS:
		# A little low, so the top step never shares a plane with the ice.
		var height: float = BASIN_DEPTH * (index + 1.0) / STEPS - 0.02
		PlaytestKit.box(
			floors,
			"Step",
			Vector3(-1.5 - index * 0.36, -BASIN_DEPTH + height * 0.5, BASIN_SOUTH - 0.55),
			Vector3(0.36, height, 1.1),
			concrete
		)
	for edge: float in [BASIN_NORTH - 0.06, BASIN_SOUTH + 0.06]:
		PlaytestKit.box(
			floors,
			"Rim",
			Vector3(0.0, 0.004, edge),
			Vector3(width, 0.008, 0.12),
			PlaytestKit.plain_material(PlaytestTone.LINE_PAINT, 0.7),
			PlaytestKit.NO_COLLISION
		)
	# The lamp in the niche glows through the ice: something is down there.
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(2.6, -1.0, BASIN_NORTH + 0.25)
	lamp.light_color = PlaytestTone.WAY_OUT
	lamp.light_energy = 1.3
	lamp.omni_range = 4.0
	floors.add_child(lamp)
	PlaytestKit.box(
		floors,
		"NicheLamp",
		Vector3(2.6, -roof - 0.03, BASIN_NORTH - 0.15),
		Vector3(0.7, 0.04, 0.08),
		PlaytestKit.emissive_material(PlaytestTone.WAY_OUT, 3.0),
		PlaytestKit.NO_COLLISION
	)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if player == null or not ice.is_frozen():
		return
	for prop: LooseProp in things.loose_props():
		var sunk: Vector3 = prop.global_position
		if sunk.y < -0.05 and sunk.z < BASIN_SOUTH and sunk.z > BASIN_NORTH and not prop.freeze:
			prop.linear_velocity = Vector3.ZERO
			prop.global_position = Vector3(sunk.x, 0.04, sunk.z)
	# Water that freezes lifts whoever stands in it up onto the ice.
	var at: Vector3 = player.global_position
	if at.y < -0.05 and at.z < BASIN_SOUTH and at.z > BASIN_NORTH - 1.0:
		var z: float = clampf(at.z, BASIN_NORTH + 0.5, BASIN_SOUTH - 0.5)
		player.teleport(Transform3D(player.global_basis, Vector3(at.x, 0.03, z)))


func _hint_lines() -> PackedStringArray:
	return [
		"안내드립니다. 비품은 보이는 곳에만 있지 않습니다. 얼음 아래 불빛을 확인하십시오.",
		"안내드립니다. 얼음은 네 시간이면 녹습니다. 바닥이 사라져도 계단은 남습니다.",
		"안내드립니다. 물도 비품입니다. 받은 시간은 돌려줄 수 있습니다.",
	]
