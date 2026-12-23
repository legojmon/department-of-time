class_name PlaytestRoom
extends StageRoot
## The play-test room (B1-07, new-staff training): a tall cast-concrete hall in which the
## player walks, jumps and uses the T-01 on the first lesson's puzzle. The green filing
## cabinet has lain across the exit for two days; rewinding it (left click) into the cake
## (right click) and holding F stands it back up and the door opens. The wall clock only
## has twelve hours of room, which is not enough alone. Everything is built in code from
## [PlaytestKit] so the room needs no imported assets.
## [br][br]
## Run the scene directly to play. With the user argument [code]--autopilot[/code] (after
## [code]--[/code] on the command line) a [PlaytestAutopilot] plays the lesson, saves
## screenshots and a JSON report to [code]--out=<dir>[/code], and quits.

const PLAYER_SCENE: PackedScene = preload("res://entities/player/player.tscn")
const BODY_FONT: Font = preload("res://ui/fonts/body.tres")
const DISPLAY_FONT: Font = preload("res://ui/fonts/display.tres")
const GAUGE_FONT: Font = preload("res://ui/fonts/gauge.tres")

const HALF_WIDTH: float = 9.0
const HALF_LENGTH: float = 12.0
const CEILING: float = 9.0
const WALL: float = 0.5
const DOOR_WIDTH: float = 1.6
const DOOR_HEIGHT: float = 2.6
const CORRIDOR_LENGTH: float = 6.5
const CORRIDOR_HALF_WIDTH: float = 1.5
const CORRIDOR_HEIGHT: float = 3.2
const MEZZANINE_HEIGHT: float = 2.4
const STEP_RISE: float = 0.2
const STEP_RUN: float = 0.35
## Feet position and facing (degrees) where the player starts.
const SPAWN: Vector3 = Vector3(0.0, 0.0, 7.0)
const HINTS: PackedStringArray = [
	"안내드립니다. 서류장은 이틀 전에 넘어졌습니다. 좌클릭하면 시간을 내놓을 쪽으로 정해집니다.",
	"안내드립니다. 나온 시간은 받을 곳이 있어야 합니다. 우클릭으로 받을 쪽을 정하고 F를 누르십시오.",
]
## Heights of the jump-course blocks, in metres.
const JUMP_BLOCKS: Array[float] = [0.3, 0.6, 0.9, 1.4]

var player: PlayerController
var hud: PlaytestHud
var cabinet: PlaytestCabinet
var cake: PlaytestCake
var clock: PlaytestClock
var door: PlaytestDoor
var arcs: T01ArcPresenter
var aging: PlaytestAging
var things: PlaytestThings
## Positions of the jump-course blocks (centre of the top face).
var jump_tops: Array[Vector3] = []

## Walking north past this line (inside the corridor) with the door open marks the
## [code]exit[/code] objective.
var exit_line_z: float = -INF

var _autopilot: bool = false
var _environment: Environment
var _quality: PlaytestDressing.Quality = PlaytestDressing.Quality.BALANCED


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	_environment = PlaytestDressing.build_environment(self)
	_build_shell()
	_build_corridor()
	_build_mezzanine()
	_build_jump_course()
	PlaytestDressing.build_furniture(self)
	PlaytestDressing.build_lights(self)
	_build_props()
	PlaytestDressing.build_reflection(
		self, Vector3.ZERO, Vector3(HALF_WIDTH * 2.0, CEILING, HALF_LENGTH * 2.0)
	)
	_quality = _quality_from_arguments()
	PlaytestDressing.apply_quality(self, _environment, _quality)
	# Props are in the tree now, so the base method takes the baseline with them.
	super._ready()
	track_objective(&"clear_door", cabinet.vessel.state, &"fallen")
	_spawn_player()
	arcs = T01ArcPresenter.new()
	arcs.name = "Arcs"
	add_child(arcs)
	arcs.bind(player.t01())
	aging = PlaytestAging.new()
	aging.name = "Aging"
	add_child(aging)
	aging.bind(player, _stature_from_arguments())
	hud = PlaytestHud.new()
	hud.name = "Hud"
	hud.show_capture_hint = not _autopilot
	add_child(hud)
	hud.bind(player, self)
	things = PlaytestThings.new()
	things.name = "Reactions"
	add_child(things)
	things.bind(self, player, hud)
	var sfx: SfxDirector = PlaytestSound.attach(self, player, aging)
	var door_at: Vector3 = door.global_position + Vector3.UP * DOOR_HEIGHT * 0.5
	sfx.watch_objective(&"clear_door", &"door_open", &"door_close", door_at)
	if _autopilot:
		var pilot: PlaytestAutopilot = PlaytestAutopilot.new()
		pilot.name = "Autopilot"
		add_child(pilot)
		pilot.run(self)
		return
	var hints: PlaytestHints = PlaytestHints.new()
	hints.name = "Hints"
	add_child(hints)
	hints.bind(hud, HINTS)
	var way_on: PlaytestExit = PlaytestExit.new()
	way_on.name = "WayOn"
	add_child(way_on)
	way_on.bind(self, "res://stages/playtest/playtest_ledge.tscn")


func _process(_delta: float) -> void:
	if player == null or hud == null:
		return
	var eye: float = player.camera().global_position.y - player.global_position.y
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	(
		hud
		. set_extra_text(
			(
				"나이 %d세   키 %.2f m   눈높이 %.2f m   속도 %.1f m/s   %s"
				% [
					roundi(aging.age_years()),
					aging.senescence.stature_m,
					eye,
					speed,
					"착지" if player.is_on_floor() else "공중",
				]
			)
		)
	)


func _input(event: InputEvent) -> void:
	if _autopilot:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# The click that takes the mouse only takes the mouse; it fires nothing.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F1:
		hud.toggle_controls()
		get_viewport().set_input_as_handled()
		return
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F3:
		_quality = (((_quality + 1) % PlaytestDressing.QUALITY_COUNT) as PlaytestDressing.Quality)
		PlaytestDressing.apply_quality(self, _environment, _quality)
		hud.show_quality(_quality)
		get_viewport().set_input_as_handled()
		return
	# Esc reaches here only when the T-01 had no targets to clear.
	if event.is_action_pressed(&"pause") and not _autopilot:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	super._notification(what)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _autopilot:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The preset named by the user argument [code]--quality=low|balanced|high[/code].
static func _quality_from_arguments() -> PlaytestDressing.Quality:
	for argument: String in OS.get_cmdline_user_args():
		match argument:
			"--quality=low":
				return PlaytestDressing.Quality.LOW
			"--quality=high":
				return PlaytestDressing.Quality.HIGH
	return PlaytestDressing.Quality.BALANCED


## The stature named by the user argument [code]--stature=<metres>[/code], or the default.
static func _stature_from_arguments() -> float:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--stature="):
			return clampf(argument.substr(10).to_float(), 1.5, 2.0)
	return BodyMetrics.DEFAULT_STATURE_M


## World-space point the cabinet's body is centred on, in its current pose.
func cabinet_centre() -> Vector3:
	return (
		cabinet.visual.global_transform
		* Vector3(
			PlaytestCabinet.WIDTH * 0.5, PlaytestCabinet.HEIGHT * 0.5, -PlaytestCabinet.DEPTH * 0.5
		)
	)


## World-space point at the middle of the cake.
func cake_centre() -> Vector3:
	return cake.global_position + Vector3(0.0, 0.12, 0.0)


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as PlayerController
	player.name = "Player"
	add_child(player)
	player.teleport(Transform3D(Basis.IDENTITY, SPAWN))
	player.set_look(0.0, 4.0)


## Floor, ceiling and four walls; the north wall has the exit opening.
func _build_shell() -> void:
	var shell: Node3D = _group("Shell")
	var floor_material: ShaderMaterial = PlaytestKit.floor_material()
	var wall_material: ShaderMaterial = PlaytestKit.wall_material(Color(0.62, 0.62, 0.6))
	var ceiling_material: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.32, 0.32, 0.32), Vector2(2.4, 2.4)
	)
	var span_x: float = HALF_WIDTH * 2.0 + WALL * 2.0
	var span_z: float = HALF_LENGTH * 2.0
	PlaytestKit.box(
		shell, "Floor", Vector3(0, -WALL * 0.5, 0), Vector3(span_x, WALL, span_z), floor_material
	)
	PlaytestKit.box(
		shell,
		"Ceiling",
		Vector3(0, CEILING + WALL * 0.5, 0),
		Vector3(span_x, WALL, span_z),
		ceiling_material
	)
	for sign_x: float in [-1.0, 1.0]:
		PlaytestKit.box(
			shell,
			"WallX%+d" % int(sign_x),
			Vector3(sign_x * (HALF_WIDTH + WALL * 0.5), CEILING * 0.5, 0),
			Vector3(WALL, CEILING, span_z),
			wall_material
		)
	PlaytestKit.box(
		shell,
		"WallSouth",
		Vector3(0, CEILING * 0.5, HALF_LENGTH + WALL * 0.5),
		Vector3(span_x, CEILING, WALL),
		wall_material
	)
	# North wall: two pieces beside the opening and a lintel over it.
	var north_z: float = -HALF_LENGTH - WALL * 0.5
	var side_width: float = HALF_WIDTH + WALL - DOOR_WIDTH * 0.5
	for sign_x: float in [-1.0, 1.0]:
		PlaytestKit.box(
			shell,
			"WallNorth%+d" % int(sign_x),
			Vector3(sign_x * (DOOR_WIDTH * 0.5 + side_width * 0.5), CEILING * 0.5, north_z),
			Vector3(side_width, CEILING, WALL),
			wall_material
		)
	PlaytestKit.box(
		shell,
		"Lintel",
		Vector3(0, (DOOR_HEIGHT + CEILING) * 0.5, north_z),
		Vector3(DOOR_WIDTH, CEILING - DOOR_HEIGHT, WALL),
		wall_material
	)
	# Pilasters give the long walls a rhythm.
	var pilaster: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.55, 0.55, 0.53), Vector2(0.6, 1.2)
	)
	for sign_x: float in [-1.0, 1.0]:
		for z: float in [-8.0, -4.0, 0.0, 4.0, 8.0]:
			if sign_x < 0.0 and z > -7.0 and z < 7.0:
				continue  # the mezzanine and its stair stand there
			PlaytestKit.box(
				shell,
				"Pilaster",
				Vector3(sign_x * (HALF_WIDTH - 0.15), CEILING * 0.5, z),
				Vector3(0.3, CEILING, 0.7),
				pilaster
			)
	# A dark skirting band and a painted waist line.
	var skirting: StandardMaterial3D = PlaytestKit.plain_material(Color(0.08, 0.08, 0.08), 0.6)
	var paint: StandardMaterial3D = PlaytestKit.plain_material(PlaytestTone.DARK_STEEL, 0.4)
	for sign_x: float in [-1.0, 1.0]:
		PlaytestKit.box(
			shell,
			"Skirting",
			Vector3(sign_x * (HALF_WIDTH - 0.01), 0.1, 0),
			Vector3(0.03, 0.2, span_z),
			skirting,
			PlaytestKit.NO_COLLISION
		)
		PlaytestKit.box(
			shell,
			"Waist",
			Vector3(sign_x * (HALF_WIDTH - 0.01), 1.2, 0),
			Vector3(0.025, 0.06, span_z),
			paint,
			PlaytestKit.NO_COLLISION
		)
	PlaytestDressing.build_signage(shell)
	PlaytestDressing.build_observation_window(shell)


## The short corridor behind the exit, ending at the lift lobby; walking down it marks the
## [code]exit[/code] objective (see [member exit_line_z]).
func _build_corridor() -> void:
	var corridor: Node3D = _group("Corridor")
	var concrete: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.5, 0.5, 0.48), Vector2(1.2, 1.2)
	)
	var start_z: float = -HALF_LENGTH - WALL
	var centre_z: float = start_z - CORRIDOR_LENGTH * 0.5
	var width: float = CORRIDOR_HALF_WIDTH * 2.0
	PlaytestKit.box(
		corridor,
		"Floor",
		Vector3(0, -WALL * 0.5, centre_z),
		Vector3(width, WALL, CORRIDOR_LENGTH + WALL * 2.0),
		concrete
	)
	PlaytestKit.box(
		corridor,
		"Ceiling",
		Vector3(0, CORRIDOR_HEIGHT + WALL * 0.5, centre_z),
		Vector3(width + WALL * 2.0, WALL, CORRIDOR_LENGTH),
		concrete
	)
	for sign_x: float in [-1.0, 1.0]:
		PlaytestKit.box(
			corridor,
			"Wall",
			Vector3(sign_x * (CORRIDOR_HALF_WIDTH + WALL * 0.5), CORRIDOR_HEIGHT * 0.5, centre_z),
			Vector3(WALL, CORRIDOR_HEIGHT, CORRIDOR_LENGTH),
			concrete
		)
	var end_z: float = start_z - CORRIDOR_LENGTH
	PlaytestKit.box(
		corridor,
		"EndWall",
		Vector3(0, CORRIDOR_HEIGHT * 0.5, end_z - WALL * 0.5),
		Vector3(width + WALL * 2.0, CORRIDOR_HEIGHT, WALL),
		concrete
	)
	var lift: StandardMaterial3D = PlaytestKit.plain_material(Color(0.42, 0.42, 0.41), 0.3, 0.9)
	PlaytestKit.box(
		corridor,
		"LiftDoor",
		Vector3(0, 1.15, end_z + 0.03),
		Vector3(1.4, 2.3, 0.06),
		lift,
		PlaytestKit.NO_COLLISION
	)
	var strip: StandardMaterial3D = PlaytestKit.emissive_material(PlaytestTone.WAY_OUT, 3.0)
	PlaytestKit.box(
		corridor,
		"LightStrip",
		Vector3(0, CORRIDOR_HEIGHT - 0.02, centre_z),
		Vector3(0.18, 0.03, CORRIDOR_LENGTH - 1.0),
		strip,
		PlaytestKit.NO_COLLISION
	)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "CorridorLight"
	lamp.light_color = PlaytestTone.WAY_OUT
	lamp.light_energy = 2.2
	lamp.omni_range = 7.0
	lamp.shadow_enabled = true
	lamp.position = Vector3(0, CORRIDOR_HEIGHT - 0.4, centre_z)
	corridor.add_child(lamp)
	exit_line_z = end_z + 3.0


## A steel gallery along the west wall, reached by a stair: a place to look down on the room
## and a test of stepping up and of the eye following the steps smoothly.
func _build_mezzanine() -> void:
	var gallery: Node3D = _group("Mezzanine")
	var steel: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.2, 0.2, 0.2), Vector2(0.6, 0.6), 0.5, &"steel"
	)
	var rail: StandardMaterial3D = PlaytestKit.plain_material(PlaytestTone.DARK_STEEL, 0.4, 0.7)
	var x_min: float = -HALF_WIDTH
	var x_max: float = -6.0
	var z_min: float = -6.0
	var z_max: float = 2.0
	PlaytestKit.box(
		gallery,
		"Deck",
		Vector3((x_min + x_max) * 0.5, MEZZANINE_HEIGHT - 0.15, (z_min + z_max) * 0.5),
		Vector3(x_max - x_min, 0.3, z_max - z_min),
		steel
	)
	for z: float in [z_min + 0.2, (z_min + z_max) * 0.5, z_max - 0.2]:
		PlaytestKit.cylinder(
			gallery,
			"Post",
			Vector3(x_max - 0.2, (MEZZANINE_HEIGHT - 0.3) * 0.5, z),
			0.09,
			MEZZANINE_HEIGHT - 0.3,
			steel,
			PlaytestKit.LAYER_WORLD,
			16
		)
	_railing(
		gallery,
		Vector3(x_max - 0.04, MEZZANINE_HEIGHT, z_min),
		Vector3(x_max - 0.04, MEZZANINE_HEIGHT, z_max),
		rail
	)
	_railing(
		gallery,
		Vector3(-7.4, MEZZANINE_HEIGHT, z_max - 0.04),
		Vector3(x_max, MEZZANINE_HEIGHT, z_max - 0.04),
		rail
	)
	_railing(
		gallery,
		Vector3(x_min, MEZZANINE_HEIGHT, z_min + 0.04),
		Vector3(x_max, MEZZANINE_HEIGHT, z_min + 0.04),
		rail
	)
	var steps: int = roundi(MEZZANINE_HEIGHT / STEP_RISE) - 1
	for index: int in steps:
		var top: float = MEZZANINE_HEIGHT - (index + 1) * STEP_RISE
		PlaytestKit.box(
			gallery,
			"Step%02d" % index,
			Vector3(-8.2, top * 0.5, z_max + STEP_RUN * (index + 0.5)),
			Vector3(1.6, top, STEP_RUN),
			steel
		)
	PlaytestKit.box(
		gallery,
		"StairRail",
		Vector3(-7.37, MEZZANINE_HEIGHT * 0.5 + 0.5, z_max + STEP_RUN * steps * 0.5),
		Vector3(0.05, 0.06, STEP_RUN * steps + 0.2),
		rail,
		PlaytestKit.NO_COLLISION
	)


## Blocks of rising height along the east wall: 0.3 m steps up, 0.6 m and 0.9 m need a jump,
## 1.4 m is out of reach.
## A guard rail from [param from] to [param to] (both on the deck): posts, a hand rail and a
## knee rail, with one invisible wall-high collider so nobody falls through the gaps.
func _railing(parent: Node3D, from: Vector3, to: Vector3, material: Material) -> void:
	var run: Vector3 = to - from
	var length: float = run.length()
	var along: Basis = Basis(Vector3.UP, atan2(run.x, run.z))
	var rail: Node3D = Node3D.new()
	rail.name = "Railing"
	rail.transform = Transform3D(along, from)
	parent.add_child(rail)
	for height: float in [1.0, 0.5]:
		PlaytestKit.box(
			rail,
			"Rail",
			Vector3(0, height, length * 0.5),
			Vector3(0.05, 0.05, length),
			material,
			PlaytestKit.NO_COLLISION
		)
	var posts: int = maxi(2, ceili(length / 1.2) + 1)
	for index: int in posts:
		PlaytestKit.box(
			rail,
			"Post",
			Vector3(0, 0.5, length * index / float(posts - 1)),
			Vector3(0.04, 1.0, 0.04),
			material,
			PlaytestKit.NO_COLLISION
		)
	var guard: BoxShape3D = BoxShape3D.new()
	guard.size = Vector3(0.08, 1.1, length)
	var collider: StaticBody3D = PlaytestKit.add_collider(rail, guard, PlaytestKit.LAYER_WORLD)
	collider.position = Vector3(0, 0.55, length * 0.5)


func _build_jump_course() -> void:
	var course: Node3D = _group("JumpCourse")
	var concrete: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.44, 0.44, 0.43), Vector2(1.6, 0.3)
	)
	for index: int in JUMP_BLOCKS.size():
		var height: float = JUMP_BLOCKS[index]
		var centre: Vector3 = Vector3(6.2, height * 0.5, 4.0 - index * 2.6)
		PlaytestKit.box(course, "Block%d" % index, centre, Vector3(1.8, height, 1.8), concrete)
		jump_tops.append(Vector3(centre.x, height, centre.z))


func _build_props() -> void:
	var exit_z: float = -HALF_LENGTH
	door = PlaytestDoor.new()
	door.name = "ExitDoor"
	door.width = DOOR_WIDTH
	door.height = DOOR_HEIGHT
	door.position = Vector3(0.0, 0.0, exit_z - WALL * 0.5)
	add_child(door)
	cabinet = PlaytestCabinet.new()
	cabinet.name = "Cabinet"
	cabinet.setup(&"fallen_cabinet", "", Vector3(PlaytestCabinet.WIDTH * 0.5, 1.12, 0.012))
	cabinet.position = Vector3(DOOR_WIDTH * 0.5, 0.0, exit_z + PlaytestCabinet.DEPTH + 0.02)
	add_child(cabinet)
	cake = PlaytestCake.new()
	cake.name = "Cake"
	cake.setup(&"birthday_cake", "", Vector3(0.2, 0.012, 0.0))
	cake.position = Vector3(-3.0, 0.775, -6.0)
	add_child(cake)
	clock = PlaytestClock.new()
	clock.name = "Clock"
	clock.setup(&"wall_clock", "", Vector3(0.0, -PlaytestClock.RADIUS - 0.03, PlaytestClock.DEPTH))
	clock.position = Vector3(-2.8, 2.3, exit_z)
	add_child(clock)
	PlaytestSets.records_room(self)


func _physics_process(_delta: float) -> void:
	if player == null or is_objective_done(&"exit") or not is_objective_done(&"clear_door"):
		return
	if player.global_position.z < exit_line_z:
		set_objective(&"exit", true)


func _group(group_name: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = group_name
	add_child(node)
	return node
