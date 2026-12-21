class_name PlaytestWearerRoom
extends StageRoot
## The third training room (B1-09, "직원 부담"): a tall, bare hall with nothing in it to pay
## with. The only way out is a steel roll-up shutter that rusted shut twenty-seven years ago.
## Selecting just the shutter as the past side and holding F rewinds it with the wearer's own
## time (docs/DECISIONS.md P33): the shutter's years go into the body through the wrist port,
## the view sinks and blurs with age, and the room's relay camera cuts in on the face (C24).
## R gives the room, and the years, back.
## [br][br]
## Run the scene directly to play. With the user argument [code]--autopilot[/code] a
## [PlaytestWearerAutopilot] plays the lesson, saves screenshots and a JSON report to
## [code]--out=<dir>[/code], and quits.

const PLAYER_SCENE: PackedScene = preload("res://entities/player/player.tscn")
const ROOM_LABEL: String = "B1-09"
const HALF_WIDTH: float = 6.5
const HALF_LENGTH: float = 8.0
const CEILING: float = 10.0
const WALL: float = 0.5
const CORRIDOR_LENGTH: float = 6.0
const CORRIDOR_HALF_WIDTH: float = 2.0
const CORRIDOR_HEIGHT: float = 3.8
const SPAWN: Vector3 = Vector3(0.0, 0.0, 1.5)
## Seconds between dying of age and the next clone walking in (P37).
const REASSIGN_DELAY_S: float = 2.5

var player: PlayerController
var hud: PlaytestHud
var shutter: PlaytestShutter
var wearer: WearerVessel
var arcs: T01ArcPresenter
var aging: PlaytestAging
var face_cut: PlaytestFaceCut
## Walking north past this line with the shutter open marks the [code]exit[/code] objective.
var exit_line_z: float = -INF
## Clones assigned to this desk so far, the badge's count (P37).
var attendance: int = 1848

var _autopilot: bool = false
var _environment: Environment
var _quality: PlaytestDressing.Quality = PlaytestDressing.Quality.BALANCED


func _ready() -> void:
	_autopilot = OS.get_cmdline_user_args().has("--autopilot")
	_environment = PlaytestDressing.build_environment(self)
	_build_shell()
	_build_corridor()
	_build_signage()
	_build_lights()
	_build_props()
	_quality = PlaytestRoom._quality_from_arguments()
	PlaytestDressing.apply_quality(self, _environment, _quality)
	super._ready()
	track_objective(&"open_shutter", shutter.vessel.state, &"seized")
	_spawn_player()
	arcs = T01ArcPresenter.new()
	arcs.name = "Arcs"
	add_child(arcs)
	arcs.bind(player.t01())
	aging = PlaytestAging.new()
	aging.name = "Aging"
	add_child(aging)
	aging.bind(player, PlaytestRoom._stature_from_arguments())
	aging.follow(wearer)
	face_cut = PlaytestFaceCut.new()
	face_cut.name = "FaceCut"
	add_child(face_cut)
	face_cut.bind(player, wearer, player.t01(), ROOM_LABEL)
	hud = PlaytestHud.new()
	hud.name = "Hud"
	hud.show_capture_hint = not _autopilot
	add_child(hud)
	hud.bind(player, self)
	wearer.struck_off_changed.connect(_on_wearer_struck_off)
	if _autopilot:
		var pilot: PlaytestWearerAutopilot = PlaytestWearerAutopilot.new()
		pilot.name = "Autopilot"
		add_child(pilot)
		pilot.run(self)


func _process(_delta: float) -> void:
	if player == null or hud == null:
		return
	var eye: float = player.camera().global_position.y - player.global_position.y
	hud.set_extra_text(
		(
			"착용자 %.1f세 (찍힌 나이 31 · 수명선 90)   눈높이 %.2f m   %d번째 출근"
			% [wearer.age_years(), eye, attendance]
		)
	)


func _physics_process(_delta: float) -> void:
	if player == null or is_objective_done(&"exit") or not is_objective_done(&"open_shutter"):
		return
	if player.global_position.z < exit_line_z:
		set_objective(&"exit", true)


func _input(event: InputEvent) -> void:
	if _autopilot:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F1:
		hud.toggle_controls()
		get_viewport().set_input_as_handled()
		return
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F3:
		_quality = (
			((_quality + 1) % PlaytestDressing.QUALITY_NAMES.size()) as PlaytestDressing.Quality
		)
		PlaytestDressing.apply_quality(self, _environment, _quality)
		hud.show_notice("그래픽 품질: %s" % PlaytestDressing.QUALITY_NAMES[_quality], 1.5)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"pause") and not _autopilot:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	super._notification(what)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _autopilot:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## World-space point in the middle of the shutter's curtain, in its current pose.
func shutter_centre() -> Vector3:
	return shutter.curtain.global_position + Vector3(0.0, PlaytestShutter.HEIGHT * 0.5, 0.0)


## The wrist port as the player sees it: behind and below the two emitters, where the cable
## of the forearm-docked T-01 plugs in.
func wrist_position() -> Vector3:
	var tool: T01Tool = player.t01()
	var eye: Vector3 = player.camera().global_position
	var past: Node3D = tool.muzzle(T01Tool.SIDE_PAST)
	var future: Node3D = tool.muzzle(T01Tool.SIDE_FUTURE)
	if past == null or future == null:
		return eye + player.camera().global_basis * Vector3(0.18, -0.3, -0.35)
	var middle: Vector3 = (past.global_position + future.global_position) * 0.5
	return eye + (middle - eye) * 0.55 + player.camera().global_basis.y * -0.1


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as PlayerController
	player.name = "Player"
	add_child(player)
	player.teleport(Transform3D(Basis.IDENTITY, SPAWN))
	player.set_look(0.0, 2.0)
	wearer = WearerVessel.new()
	wearer.name = "Wearer"
	wearer.wrist_provider = wrist_position
	player.add_child(wearer)
	player.t01().wearer = wearer


## Dying of age at 90 is reassignment (P37): the body is struck off, the room goes back to its
## books and the next clone walks in at the print age.
func _on_wearer_struck_off(struck: bool) -> void:
	if not struck:
		return
	player.t01().stop_transfer()
	hud.show_notice(tr("t01.notice.wearer_expired"), REASSIGN_DELAY_S + 1.0)
	await get_tree().create_timer(REASSIGN_DELAY_S).timeout
	attendance += 1
	reset_room()
	player.teleport(Transform3D(Basis.IDENTITY, SPAWN))
	player.set_look(0.0, 2.0)
	aging.set_age(wearer.age_years(), true)
	hud.show_notice("새 직원이 배정되었습니다 — %d번째 첫 출근" % attendance, 3.0)


func _build_shell() -> void:
	var shell: Node3D = _group("Shell")
	var floor_material: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.25, 0.25, 0.25), Vector2(1.2, 1.2), 0.78
	)
	var wall_material: ShaderMaterial = PlaytestKit.panel_material(Color(0.6, 0.6, 0.58))
	var ceiling_material: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.3, 0.3, 0.3), Vector2(2.4, 2.4)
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
	var north_z: float = -HALF_LENGTH - WALL * 0.5
	var opening: float = PlaytestShutter.WIDTH + 0.2
	var side_width: float = HALF_WIDTH + WALL - opening * 0.5
	for sign_x: float in [-1.0, 1.0]:
		PlaytestKit.box(
			shell,
			"WallNorth%+d" % int(sign_x),
			Vector3(sign_x * (opening * 0.5 + side_width * 0.5), CEILING * 0.5, north_z),
			Vector3(side_width, CEILING, WALL),
			wall_material
		)
	var lintel_bottom: float = PlaytestShutter.HEIGHT
	PlaytestKit.box(
		shell,
		"Lintel",
		Vector3(0, (lintel_bottom + CEILING) * 0.5, north_z),
		Vector3(opening, CEILING - lintel_bottom, WALL),
		wall_material
	)
	var pilaster: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.53, 0.53, 0.51), Vector2(0.6, 1.2)
	)
	for sign_x: float in [-1.0, 1.0]:
		for z: float in [-5.0, 0.0, 5.0]:
			PlaytestKit.box(
				shell,
				"Pilaster",
				Vector3(sign_x * (HALF_WIDTH - 0.15), CEILING * 0.5, z),
				Vector3(0.3, CEILING, 0.7),
				pilaster
			)
	var skirting: StandardMaterial3D = PlaytestKit.plain_material(Color(0.08, 0.08, 0.08), 0.6)
	var paint: StandardMaterial3D = PlaytestKit.plain_material(Color(0.3, 0.2, 0.12), 0.55)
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


## The corridor behind the shutter, ending in a lit lift lobby.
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
		Vector3(width, WALL, CORRIDOR_LENGTH),
		concrete
	)
	PlaytestKit.box(
		corridor,
		"Ceiling",
		Vector3(0, CORRIDOR_HEIGHT + WALL * 0.5, centre_z),
		Vector3(width, WALL, CORRIDOR_LENGTH),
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
		"End",
		Vector3(0, CORRIDOR_HEIGHT * 0.5, end_z - WALL * 0.5),
		Vector3(width + WALL * 2.0, CORRIDOR_HEIGHT, WALL),
		concrete
	)
	var lamp: StandardMaterial3D = PlaytestKit.emissive_material(Color(1.0, 0.86, 0.66), 3.0)
	PlaytestKit.box(
		corridor,
		"LobbyLamp",
		Vector3(0, CORRIDOR_HEIGHT - 0.03, end_z + 1.0),
		Vector3(1.6, 0.04, 0.3),
		lamp,
		PlaytestKit.NO_COLLISION
	)
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "LobbyLight"
	light.position = Vector3(0, CORRIDOR_HEIGHT - 0.4, end_z + 1.2)
	light.light_color = Color(1.0, 0.86, 0.66)
	light.light_energy = 2.2
	light.omni_range = 7.0
	corridor.add_child(light)
	var sign_label: Label3D = PlaytestDressing.text_label(
		corridor, "승강기 →  B1 로비", PlaytestRoom.BODY_FONT, 110, Color(0.25, 0.25, 0.25)
	)
	sign_label.position = Vector3(0, 2.2, end_z + 0.02)
	exit_line_z = start_z - 2.5


func _build_signage() -> void:
	var signs: Node3D = _group("Signage")
	var number: Label3D = PlaytestDressing.text_label(
		signs, ROOM_LABEL, PlaytestRoom.DISPLAY_FONT, 900, Color(0.2, 0.2, 0.2)
	)
	number.position = Vector3(HALF_WIDTH - 0.02, 6.0, -1.0)
	number.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	var title: Label3D = PlaytestDressing.text_label(
		signs, "제3교육실  ·  직원 부담", PlaytestRoom.BODY_FONT, 130, Color(0.2, 0.2, 0.2)
	)
	title.position = Vector3(HALF_WIDTH - 0.02, 4.1, -1.0)
	title.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	var rule: Label3D = PlaytestDressing.text_label(
		signs, "비치 물품이 없는 방의 값은 직원 부담이다.", PlaytestRoom.BODY_FONT, 96, Color(0.22, 0.22, 0.22)
	)
	rule.position = Vector3(-HALF_WIDTH + 0.02, 4.4, 0.0)
	rule.rotation = Vector3(0.0, PI * 0.5, 0.0)
	# The stock-item checklist beside the shutter: every line empty.
	var board: StandardMaterial3D = PlaytestKit.plain_material(Color(0.86, 0.84, 0.78), 0.9)
	PlaytestKit.box(
		signs,
		"Checklist",
		Vector3(-3.1, 1.55, -HALF_LENGTH + 0.02),
		Vector3(0.9, 1.1, 0.02),
		board,
		PlaytestKit.NO_COLLISION
	)
	var checklist: Label3D = (
		PlaytestDressing
		. text_label(
			signs,
			"표준 비치 물품 점검표\n\n화분 ······ 없음\n시계 ······ 없음\n얼음 ······ 없음\n양초 ······ 없음\n\n이 방의 값은 직원 부담입니다",
			PlaytestRoom.BODY_FONT,
			30,
			Color(0.12, 0.12, 0.12)
		)
	)
	checklist.position = Vector3(-3.1, 1.55, -HALF_LENGTH + 0.04)
	var yellow: StandardMaterial3D = PlaytestKit.plain_material(Color(0.78, 0.6, 0.1), 0.7)
	for index: int in 11:
		var stripe: MeshInstance3D = PlaytestKit.box(
			signs,
			"Hatch%d" % index,
			Vector3(-2.0 + index * 0.4, 0.004, -HALF_LENGTH + 1.0),
			Vector3(0.12, 0.008, 0.8),
			yellow,
			PlaytestKit.NO_COLLISION
		)
		stripe.rotation = Vector3(0.0, 0.6, 0.0)
	# The relay in the ceiling corner whose eye the close-up shows.
	var housing: StandardMaterial3D = PlaytestKit.plain_material(Color(0.14, 0.14, 0.15), 0.4, 0.6)
	PlaytestKit.box(
		signs,
		"Relay",
		Vector3(HALF_WIDTH - 0.35, CEILING - 0.6, -HALF_LENGTH + 0.35),
		Vector3(0.4, 0.3, 0.4),
		housing,
		PlaytestKit.NO_COLLISION
	)
	PlaytestKit.box(
		signs,
		"RelayLamp",
		Vector3(HALF_WIDTH - 0.5, CEILING - 0.68, -HALF_LENGTH + 0.56),
		Vector3(0.05, 0.05, 0.02),
		PlaytestKit.emissive_material(Color(1.0, 0.15, 0.1), 4.0),
		PlaytestKit.NO_COLLISION
	)


func _build_lights() -> void:
	var lights: Node3D = _group("Lights")
	var strip: StandardMaterial3D = PlaytestKit.emissive_material(Color(0.92, 0.95, 1.0), 2.6)
	for x: float in [-3.5, 3.5]:
		PlaytestKit.box(
			lights,
			"Strip",
			Vector3(x, CEILING - 0.03, 0.0),
			Vector3(0.35, 0.05, HALF_LENGTH * 2.0 - 3.0),
			strip,
			PlaytestKit.NO_COLLISION
		)
	for x: float in [-3.5, 3.5]:
		for z: float in [-5.0, 2.0]:
			var spot: SpotLight3D = SpotLight3D.new()
			spot.name = "Spot"
			spot.position = Vector3(x, CEILING - 0.4, z)
			spot.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
			spot.light_color = Color(0.9, 0.94, 1.0)
			spot.light_energy = 6.0
			spot.spot_range = 15.0
			spot.spot_angle = 50.0
			spot.spot_angle_attenuation = 0.8
			spot.shadow_enabled = true
			spot.light_volumetric_fog_energy = 0.6
			spot.add_to_group(PlaytestDressing.SPOT_GROUP)
			lights.add_child(spot)
	var shutter_lamp: SpotLight3D = SpotLight3D.new()
	shutter_lamp.name = "ShutterLamp"
	shutter_lamp.position = Vector3(0.0, 5.0, -HALF_LENGTH + 3.0)
	shutter_lamp.rotation = Vector3(-1.0, 0.0, 0.0)
	shutter_lamp.light_color = Color(1.0, 0.82, 0.6)
	shutter_lamp.light_energy = 4.5
	shutter_lamp.spot_range = 9.0
	shutter_lamp.spot_angle = 32.0
	shutter_lamp.shadow_enabled = true
	lights.add_child(shutter_lamp)


func _build_props() -> void:
	shutter = PlaytestShutter.new()
	shutter.name = "Shutter"
	shutter.setup(&"seized_shutter", "", Vector3(PlaytestShutter.WIDTH * 0.5 + 0.05, 1.15, 0.09))
	shutter.position = Vector3(0.0, 0.0, -HALF_LENGTH - WALL * 0.5)
	add_child(shutter)


func _group(group_name: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = group_name
	add_child(node)
	return node
