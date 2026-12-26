class_name PlaytestHall
extends StageRoot
## Base of the play-test rooms that hold a longer puzzle (B1-08, B1-10). It builds the hall's
## shell, the lights and the lift lobby behind the exit shutter, and wires the player, the
## arcs, the display, the hints and the way on. A room overrides [method _build_room] and
## [method _hint_lines].

const PLAYER_SCENE: PackedScene = preload("res://entities/player/player.tscn")
const WALL: float = 0.5
const LOBBY_LENGTH: float = 4.6

var player: PlayerController
var hud: PlaytestHud
var shutter: PlaytestShutter
var arcs: T01ArcPresenter
var aging: PlaytestAging
var things: PlaytestThings
## The way out; riding it marks the [code]exit[/code] objective.
var lift: PlaytestLift
## Inner size of the hall: half width, height, half length.
var half_size: Vector3 = Vector3(8.0, 8.0, 9.0)
## Where the player starts (feet) and the height the exit stands at.
var spawn: Vector3 = Vector3(0.0, 0.0, 6.0)
var exit_height: float = 0.0
var room_number: String = "00"
var next_scene: String = ""

var _scripted: bool = false
var _environment: Environment
var _quality: PlaytestDressing.Quality = PlaytestDressing.Quality.BALANCED


func _ready() -> void:
	_scripted = OS.get_cmdline_user_args().has("--autopilot")
	_environment = PlaytestDressing.build_environment(self)
	_build_room()
	PlaytestDressing.build_reflection(
		self, Vector3.ZERO, Vector3(half_size.x, half_size.y, half_size.z) * Vector3(2.0, 1.0, 2.0)
	)
	_quality = PlaytestRoom._quality_from_arguments()
	PlaytestDressing.apply_quality(self, _environment, _quality)
	super._ready()
	track_objective(&"open_shutter", shutter.vessel.state, &"jammed")
	player = PLAYER_SCENE.instantiate() as PlayerController
	player.name = "Player"
	add_child(player)
	player.teleport(Transform3D(Basis.IDENTITY, spawn))
	player.set_look(0.0, 2.0)
	arcs = T01ArcPresenter.new()
	arcs.name = "Arcs"
	add_child(arcs)
	arcs.bind(player.t01())
	aging = PlaytestAging.new()
	aging.name = "Aging"
	add_child(aging)
	aging.bind(player, PlaytestRoom._stature_from_arguments())
	lift.watch(player, aging)
	lift.boarded.connect(set_objective.bind(&"exit", true))
	lift.boarded.connect(player.run_command.bind(PlayerInput.Command.CLEAR))
	hud = PlaytestHud.new()
	hud.name = "Hud"
	hud.show_capture_hint = not _scripted
	add_child(hud)
	hud.bind(player, self)
	hud.hide_basics()
	things = PlaytestThings.new()
	things.name = "Reactions"
	add_child(things)
	things.bind(self, player, hud)
	var sfx: SfxDirector = PlaytestSound.attach(self, player, aging)
	PlaytestShell.attach(self, hud, sfx.ui, _apply_tier)
	if _scripted:
		var pilot: PlaytestHallAutopilot = PlaytestHallAutopilot.new()
		pilot.name = "Autopilot"
		add_child(pilot)
		pilot.run(self)
		return
	var hints: PlaytestHints = PlaytestHints.new()
	hints.name = "Hints"
	add_child(hints)
	hints.bind(hud, _hint_lines())
	var way_on: PlaytestExit = PlaytestExit.new()
	way_on.name = "WayOn"
	add_child(way_on)
	way_on.bind(self, next_scene)


## Override: set the sizes, then build the shell, the lights and the props.
func _build_room() -> void:
	pass


## Override: the room's hints, gentlest first.
func _hint_lines() -> PackedStringArray:
	return []


## Middle of the shutter's curtain in its current pose.
func shutter_centre() -> Vector3:
	return shutter.curtain.global_position + Vector3(0.0, PlaytestShutter.HEIGHT * 0.5, 0.0)


## Walls, ceiling and the painted room number; the floor is the room's own.
func build_shell() -> void:
	var shell: Node3D = group("Shell")
	var wall: ShaderMaterial = PlaytestKit.wall_material(Color(0.6, 0.6, 0.58))
	var roof: ShaderMaterial = PlaytestKit.panel_material(Color(0.3, 0.3, 0.3), Vector2(2.4, 2.4))
	var pilaster: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.52, 0.52, 0.5), Vector2(0.6, 1.2)
	)
	var low: float = -3.0
	var tall: float = half_size.y - low
	var middle: float = (half_size.y + low) * 0.5
	var span_x: float = half_size.x * 2.0 + WALL * 2.0
	var span_z: float = half_size.z * 2.0
	PlaytestKit.box(
		shell,
		"Ceiling",
		Vector3(0.0, half_size.y + WALL * 0.5, 0.0),
		Vector3(span_x, WALL, span_z + WALL * 2.0),
		roof
	)
	for side: float in [-1.0, 1.0]:
		PlaytestKit.box(
			shell,
			"WallSide",
			Vector3(side * (half_size.x + WALL * 0.5), middle, 0.0),
			Vector3(WALL, tall, span_z),
			wall
		)
		for index: int in 4:
			var z: float = lerpf(-half_size.z + 1.8, half_size.z - 1.8, index / 3.0)
			PlaytestKit.box(
				shell,
				"Pilaster",
				Vector3(side * (half_size.x - 0.14), half_size.y * 0.5, z),
				Vector3(0.28, half_size.y, 0.6),
				pilaster
			)
	PlaytestKit.box(
		shell,
		"WallSouth",
		Vector3(0.0, middle, half_size.z + WALL * 0.5),
		Vector3(span_x, tall, WALL),
		wall
	)
	_build_exit_wall(shell, wall, low)
	PlaytestDressing.room_number(
		shell, room_number, Vector3(half_size.x - 0.012, half_size.y * 0.56, half_size.z * 0.3)
	)


## The north wall with the shutter's opening, and the lift lobby behind it.
func _build_exit_wall(shell: Node3D, wall: ShaderMaterial, low: float) -> void:
	var north: float = -half_size.z - WALL * 0.5
	var opening: float = PlaytestShutter.WIDTH + 0.2
	var side_width: float = half_size.x + WALL - opening * 0.5
	for side: float in [-1.0, 1.0]:
		PlaytestKit.box(
			shell,
			"WallNorth",
			Vector3(side * (opening + side_width) * 0.5, (half_size.y + low) * 0.5, north),
			Vector3(side_width, half_size.y - low, WALL),
			wall
		)
	var top: float = exit_height + PlaytestShutter.HEIGHT
	PlaytestKit.box(
		shell,
		"Lintel",
		Vector3(0.0, (top + half_size.y) * 0.5, north),
		Vector3(opening, half_size.y - top, WALL),
		wall
	)
	PlaytestKit.box(
		shell,
		"Threshold",
		Vector3(0.0, (exit_height + low) * 0.5, north),
		Vector3(opening, exit_height - low, WALL),
		wall
	)
	lift = PlaytestLobby.build(
		self,
		Vector3(0.0, exit_height, -half_size.z - WALL),
		Vector3(4.0, PlaytestShutter.HEIGHT + 0.6, LOBBY_LENGTH)
	)


## Hanging lamps in [param rows] along the hall, the steel above them, and a lamp on the exit.
func build_lights(rows: Array[float]) -> void:
	var lights: Node3D = group("Lights")
	PlaytestAir.roof(lights, Vector2(half_size.x, half_size.z), half_size.y, half_size.x * 0.62)
	var spots: Array[Vector4] = []
	for index: int in rows.size():
		for side: float in [-1.0, 1.0]:
			var energy: float = 16.0 if (side > 0.0) == (index % 2 == 0) else 10.0
			if index == rows.size() - 1 and side < 0.0:
				energy = 0.0  # one lamp of every hall has gone out
			spots.append(Vector4(side * half_size.x * 0.46, half_size.y - 2.3, rows[index], energy))
	PlaytestAir.lamps(lights, half_size.y, spots, 50.0)
	var lamp: SpotLight3D = spot_light(
		lights, Vector3(0.0, exit_height + 5.0, -half_size.z + 3.0), -57.0, PlaytestTone.WAY_OUT
	)
	lamp.light_energy = 4.5
	lamp.spot_range = 9.0
	lamp.spot_angle = 32.0


func build_shutter() -> void:
	shutter = PlaytestShutter.new()
	shutter.name = "Shutter"
	shutter.rusts = false
	shutter.setup(&"jammed_shutter", "", Vector3(PlaytestShutter.WIDTH * 0.5 + 0.05, 1.15, 0.09))
	shutter.position = Vector3(0.0, exit_height, -half_size.z - WALL * 0.5)
	add_child(shutter)


func group(group_name: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = group_name
	add_child(node)
	return node


static func spot_light(
	parent: Node3D, at: Vector3, pitch_degrees: float, color: Color
) -> SpotLight3D:
	var spot: SpotLight3D = SpotLight3D.new()
	spot.position = at
	spot.rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	spot.light_color = color
	spot.spot_angle_attenuation = 0.8
	spot.shadow_enabled = true
	parent.add_child(spot)
	return spot


func _apply_tier(tier: int) -> void:
	_quality = tier as PlaytestDressing.Quality
	PlaytestDressing.apply_quality(self, _environment, _quality)
