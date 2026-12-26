class_name PlaytestLift
extends Node3D
## The lift at the end of every lobby: the way out of a room. It comes when somebody walks up
## to it or presses the button, opens, and leaves with them once they stand inside. The origin
## is the bottom centre of its doorway, on the face of the lobby's end wall; it faces +Z.

## The doors begin to open or to close.
signal opening
signal closing
## Somebody is inside and the doors are shut: the lift is on its way.
signal boarded

const GROUP: StringName = &"lifts"
const GLASS_SHADER: Shader = preload("res://stages/playtest/materials/lift_glass.gdshader")
const WIDTH: float = 1.3
const HEIGHT: float = 2.2
## Thickness of the wall it stands behind, and the inside of the cab.
const WALL: float = 0.3
const CAB: Vector3 = Vector3(1.9, 2.45, 1.7)
const DOOR_S: float = 0.9
const ARRIVE_S: float = 0.8
## How near one has to come for it to be called, and how long it waits with one inside.
const CALL_FROM: float = 3.6
const DWELL_S: float = 0.5
const LAMP_ENERGY: float = 2.6
## Floors on the dial, left to right, with the needle's angle for each.
const FLOORS: PackedStringArray = ["B3", "B2", "B1", "1", "2"]
const FLOOR_STEP: float = 0.62
const HERE: float = 2.0

var _player: PlayerController
var _leaves: Array[Node3D] = []
var _needles: Array[Node3D] = []
var _glass: ShaderMaterial
var _light: OmniLight3D
var _call: FixtureButton
var _mirror: PlaytestMirror
var _open: float = 0.0
var _arrived: float = 0.0
var _floor: float = 4.0
var _inside_s: float = 0.0
var _riding: float = 0.0
var _travelled: float = 0.0
var _called: bool = false
var _leaving: bool = false
var _gone: bool = false
var _was_opening: bool = false


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	var steel: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.5, 0.5, 0.49), Vector2(0.475, 6.0), 0.5, &"steel"
	)
	var dark: StandardMaterial3D = PlaytestKit.plain_material(Color(0.05, 0.05, 0.05), 0.5, 0.4)
	_build_frame(steel)
	_build_doors(dark)
	_build_cab(steel, dark)
	_needles.append(_build_dial(Vector3(0.0, HEIGHT + 0.42, 0.03), 0.0, dark))
	_needles.append(_build_dial(Vector3(0.0, HEIGHT + 0.125, -WALL - 0.05), PI, dark, 0.55))
	_build_buttons(steel)
	_pose()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	var at: Vector3 = to_local(_player.global_position)
	var here: bool = absf(at.x) < 2.4 and absf(at.y) < 1.6 and at.z > -WALL - CAB.z - 0.5
	var near: bool = here and at.z < CALL_FROM
	var inside: bool = near and at.z < -WALL - 0.3
	_called = (_called or near) and here and at.z < CALL_FROM * 3.0
	_call.lit = _called and _open < 1.0
	_arrived = move_toward(_arrived, 1.0 if _called else 0.0, delta / ARRIVE_S)
	_inside_s = _inside_s + delta if inside else 0.0
	if not inside:
		_leaving = false
		_gone = false
	elif _inside_s > DWELL_S:
		_leaving = true
	_move_doors(near and _arrived >= 1.0 and not _leaving, delta)
	if _leaving and _open <= 0.0 and not _gone:
		_gone = true
		boarded.emit()
	_ride(inside, delta)
	_mirror.active = near and (inside or _open > 0.0)
	_pose()


## Serves [param player], whose body is [param aging], from now on.
func watch(player: PlayerController, aging: PlaytestAging) -> void:
	_player = player
	_mirror.bind(player, aging)


## True once the doors stand fully open.
func is_open() -> bool:
	return _open >= 1.0


func _move_doors(wanted: bool, delta: float) -> void:
	if wanted != _was_opening:
		_was_opening = wanted
		if wanted:
			opening.emit()
		elif _open > 0.0:
			closing.emit()
	_open = move_toward(_open, 1.0 if wanted else 0.0, delta / DOOR_S)


## The needles, the cab's lamp and what passes behind the panes.
func _ride(inside: bool, delta: float) -> void:
	_riding = move_toward(_riding, 1.0 if _gone else 0.0, delta * 1.6)
	_travelled += delta * _riding * 0.55
	_glass.set_shader_parameter(&"riding", _riding)
	_glass.set_shader_parameter(&"travelled", _travelled)
	if _gone:
		_floor = move_toward(_floor, HERE - 1.0, delta * 0.4)
	else:
		_floor = lerpf(FLOORS.size() - 1.0, HERE, smoothstep(0.0, 1.0, _arrived))
	# The lamp has no shadow, so it must not shine through shut doors into the lobby.
	_light.light_energy = LAMP_ENERGY if inside else LAMP_ENERGY * _open
	if _gone:
		_light.light_energy *= 0.86 + 0.14 * sin(_travelled * 23.0) * sin(_travelled * 7.0)


func _pose() -> void:
	var eased: float = smoothstep(0.0, 1.0, _open)
	for side: int in _leaves.size():
		_leaves[side].position.x = (-1.0 if side == 0 else 1.0) * eased * (WIDTH * 0.5 - 0.04)
	for needle: Node3D in _needles:
		needle.rotation.z = (HERE - _floor) * FLOOR_STEP


## A steel architrave, proud of the wall, and the sill.
func _build_frame(steel: Material) -> void:
	for side: float in [-1.0, 1.0]:
		_part(
			"Jamb",
			Vector3(side * (WIDTH * 0.5 + 0.06), HEIGHT * 0.5, -0.13),
			Vector3(0.12, HEIGHT, 0.34),
			steel
		)
	_part("Head", Vector3(0.0, HEIGHT + 0.06, -0.13), Vector3(WIDTH + 0.24, 0.12, 0.34), steel)
	PlaytestKit.box(
		self, "Sill", Vector3(0.0, -0.05, -WALL * 0.5), Vector3(WIDTH, 0.1, WALL), steel
	)


func _build_doors(dark: Material) -> void:
	var skin: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.52, 0.52, 0.51), Vector2(6.0, 6.0), 0.42, &"steel"
	)
	_glass = ShaderMaterial.new()
	_glass.shader = GLASS_SHADER
	var wide: float = WIDTH * 0.5
	for side: float in [-1.0, 1.0]:
		var leaf: Node3D = Node3D.new()
		leaf.name = "Leaf"
		leaf.position.z = -WALL * 0.5
		add_child(leaf)
		_leaves.append(leaf)
		var middle: Vector3 = Vector3(side * wide * 0.5, HEIGHT * 0.5, 0.0)
		PlaytestKit.box(leaf, "Skin", middle, Vector3(wide - 0.004, HEIGHT, 0.05), skin)
		var pieces: Array[AABB] = [
			AABB(Vector3(side * 0.007, HEIGHT * 0.5, 0.0), Vector3(0.012, HEIGHT, 0.06)),
			AABB(Vector3(middle.x, 0.12, 0.0), Vector3(wide - 0.02, 0.24, 0.056)),
			AABB(Vector3(middle.x, 1.5, 0.0), Vector3(0.13, 0.84, 0.056)),
		]
		for piece: AABB in pieces:
			PlaytestKit.box(leaf, "Trim", piece.position, piece.size, dark, 0)
		PlaytestKit.box(
			leaf, "Pane", Vector3(middle.x, 1.5, 0.0), Vector3(0.09, 0.8, 0.062), _glass, 0
		)


func _build_cab(steel: Material, dark: Material) -> void:
	var middle: float = -WALL - CAB.z * 0.5
	var ribbed: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.075, 0.075, 0.075), Vector2(0.06, 8.0), 0.7, &"plaster"
	)
	var solids: Array[AABB] = [
		AABB(Vector3(0.0, CAB.y + 0.05, middle), Vector3(CAB.x + 0.2, 0.1, CAB.z)),
		AABB(Vector3(-CAB.x * 0.5 - 0.05, CAB.y * 0.5, middle), Vector3(0.1, CAB.y, CAB.z)),
		AABB(Vector3(CAB.x * 0.5 + 0.05, CAB.y * 0.5, middle), Vector3(0.1, CAB.y, CAB.z)),
		AABB(Vector3(0.0, CAB.y * 0.5, -WALL - CAB.z - 0.05), Vector3(CAB.x + 0.2, CAB.y, 0.1)),
	]
	var back: MeshInstance3D
	for solid: AABB in solids:
		back = PlaytestKit.box(self, "Cab", solid.position, solid.size, steel)
	back.layers = PlaytestMirror.LAYER_BEHIND
	PlaytestKit.box(
		self, "CabFloor", Vector3(0.0, -0.05, middle), Vector3(CAB.x, 0.1, CAB.z), ribbed
	)
	# The returns beside and above the doorway.
	var beside: float = (CAB.x - WIDTH) * 0.5
	for side: float in [-1.0, 1.0]:
		var x: float = side * (WIDTH + beside) * 0.5
		_part("Return", Vector3(x, CAB.y * 0.5, -WALL - 0.02), Vector3(beside, CAB.y, 0.04), steel)
		_rail(Vector3(side * (CAB.x * 0.5 - 0.06), 0.88, middle), CAB.z - 0.3, 0.0)
		_part(
			"Skirt",
			Vector3(side * (CAB.x * 0.5 - 0.006), 0.09, middle),
			Vector3(0.012, 0.18, CAB.z),
			dark
		)
	var over: float = CAB.y - HEIGHT
	_part(
		"Over", Vector3(0.0, HEIGHT + over * 0.5, -WALL - 0.02), Vector3(WIDTH, over, 0.04), steel
	)
	_part("Skirt", Vector3(0.0, 0.09, -WALL - CAB.z + 0.006), Vector3(CAB.x, 0.18, 0.012), dark)
	_rail(Vector3(0.0, 0.88, -WALL - CAB.z + 0.06), CAB.x - 0.3, PI * 0.5)
	_build_mirror(steel)
	_build_cab_lamp(middle, dark)


## The mirror over the back rail, in a thin steel frame.
func _build_mirror(steel: Material) -> void:
	var back: float = -WALL - CAB.z
	_mirror = PlaytestMirror.new()
	_mirror.name = "Mirror"
	_mirror.size = Vector2(1.44, 1.2)
	_mirror.position = Vector3(0.0, 1.58, back + 0.02)
	add_child(_mirror)
	var half: Vector2 = _mirror.size * 0.5
	for side: float in [-1.0, 1.0]:
		var upright: Vector3 = Vector3(side * (half.x + 0.008), 1.58, back + 0.014)
		_part("Frame", upright, Vector3(0.016, half.y * 2.0 + 0.032, 0.028), steel)
		var across: Vector3 = Vector3(0.0, 1.58 + side * (half.y + 0.008), back + 0.014)
		_part("Frame", across, Vector3(half.x * 2.0, 0.016, 0.028), steel)
	# A tube over the glass, so that a face close to it is lit from the front.
	var over: Vector3 = Vector3(0.0, 1.58 + half.y + 0.05, back + 0.03)
	var glow: StandardMaterial3D = PlaytestKit.emissive_material(PlaytestTone.WAY_OUT, 1.2)
	_part("MirrorTube", over, Vector3(0.9, 0.026, 0.026), glow)
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "MirrorLight"
	light.position = over + Vector3(0.0, -0.12, 0.1)
	light.light_color = PlaytestTone.WAY_OUT
	light.light_energy = 0.55
	light.light_size = 0.4
	light.omni_range = 1.9
	light.omni_attenuation = 0.7
	# The steel of the tool, a hand away from it, would only burn out.
	light.light_cull_mask = PlaytestDouble.LAYER
	add_child(light)


## A lit ceiling behind a steel egg-crate.
func _build_cab_lamp(middle: float, dark: Material) -> void:
	var glow: StandardMaterial3D = PlaytestKit.emissive_material(PlaytestTone.WAY_OUT, 2.4)
	_part("Lamp", Vector3(0.0, CAB.y - 0.01, middle), Vector3(1.3, 0.02, 1.0), glow)
	for index: int in 9:
		var x: float = lerpf(-0.65, 0.65, index / 8.0)
		_part("Louvre", Vector3(x, CAB.y - 0.045, middle), Vector3(0.012, 0.06, 1.0), dark)
	for index: int in 7:
		var z: float = middle + lerpf(-0.5, 0.5, index / 6.0)
		_part("Louvre", Vector3(0.0, CAB.y - 0.045, z), Vector3(1.3, 0.06, 0.012), dark)
	_light = OmniLight3D.new()
	_light.name = "CabLight"
	_light.position = Vector3(0.0, CAB.y - 0.35, middle)
	_light.light_color = PlaytestTone.WAY_OUT
	_light.light_energy = 0.0
	_light.omni_range = 3.6
	add_child(_light)


## The dial over the doorway: five floors on an arc and a needle. Returns the needle.
func _build_dial(at: Vector3, yaw: float, dark: Material, size: float = 1.0) -> Node3D:
	var dial: Node3D = Node3D.new()
	dial.name = "Dial"
	dial.position = at
	dial.rotation.y = yaw
	dial.scale = Vector3.ONE * size
	add_child(dial)
	var rim: StandardMaterial3D = PlaytestKit.plain_material(Color(0.42, 0.42, 0.42), 0.35, 0.8)
	PlaytestKit.box(dial, "Rim", Vector3.ZERO, Vector3(0.68, 0.36, 0.04), rim, 0)
	PlaytestKit.box(dial, "Face", Vector3(0.0, 0.0, 0.004), Vector3(0.65, 0.33, 0.04), dark, 0)
	var pivot: Vector3 = Vector3(0.0, -0.12, 0.0)
	for index: int in FLOORS.size():
		var angle: float = (HERE - index) * FLOOR_STEP
		var out: Vector3 = Vector3(-sin(angle), cos(angle), 0.0)
		var label: Label3D = PlaytestDressing.text_label(
			dial, FLOORS[index], PlaytestRoom.DISPLAY_FONT, 30, Color(0.85, 0.85, 0.84)
		)
		label.shaded = false
		label.position = pivot + out * 0.235 + Vector3(0.0, 0.0, 0.026)
	var needle: Node3D = Node3D.new()
	needle.name = "Needle"
	needle.position = pivot + Vector3(0.0, 0.0, 0.03)
	dial.add_child(needle)
	var ivory: StandardMaterial3D = PlaytestKit.emissive_material(Color(0.9, 0.9, 0.88), 1.0)
	PlaytestKit.box(needle, "Hand", Vector3(0.0, 0.08, 0.0), Vector3(0.009, 0.19, 0.004), ivory, 0)
	var hub: MeshInstance3D = PlaytestKit.cylinder(needle, "Hub", Vector3.ZERO, 0.02, 0.012, rim)
	hub.rotation.x = PI * 0.5
	return needle


## The call button in the lobby and the column of buttons inside.
func _build_buttons(steel: Material) -> void:
	var beside: float = WIDTH * 0.5 + 0.42
	_part("CallPlate", Vector3(beside, 1.12, 0.008), Vector3(0.13, 0.26, 0.016), steel)
	_call = _button(Vector3(beside, 1.12, 0.022), 0.0)
	_call.pressed.connect(func() -> void: _called = true)
	var column: float = -(WIDTH * 0.5 + (CAB.x - WIDTH) * 0.25)
	var back: float = -WALL - 0.04
	_part("Panel", Vector3(column, 1.2, back - 0.008), Vector3(0.13, 0.62, 0.016), steel)
	for index: int in FLOORS.size():
		var button: FixtureButton = _button(Vector3(column, 0.98 + index * 0.11, back - 0.022), PI)
		button.lit = index == int(HERE) - 1
		# Every button shuts the doors at once; the lift knows where it is going.
		button.pressed.connect(_hurry)


func _hurry() -> void:
	if _inside_s > 0.0:
		_inside_s = maxf(_inside_s, DWELL_S)


func _button(at: Vector3, yaw: float) -> FixtureButton:
	var button: FixtureButton = FixtureButton.new()
	button.name = "Button"
	button.position = at
	button.rotation.y = yaw
	add_child(button)
	return button


func _rail(centre: Vector3, length: float, yaw: float) -> void:
	var steel: StandardMaterial3D = PlaytestKit.plain_material(Color(0.6, 0.6, 0.6), 0.25, 0.9)
	var rail: MeshInstance3D = PlaytestKit.cylinder(self, "Rail", centre, 0.017, length, steel)
	rail.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)


func _part(part_name: String, centre: Vector3, size: Vector3, material: Material) -> void:
	PlaytestKit.box(self, part_name, centre, size, material, PlaytestKit.NO_COLLISION)
