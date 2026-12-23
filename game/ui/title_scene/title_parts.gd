class_name TitleParts
extends Node3D
## The things in the frozen street that give way when they are touched: the stop sign, the
## shelter's lamp, the minute hand of the tower clock, the form on the bench and the head of
## the person in the raincoat.
##
## Time stands still here, so nothing moves by itself. A touch gives a part a push; it moves
## as its weight would have it, loses the push and stops dead. With [member calm] set the
## movements are small and the lamp fades instead of flickering.

## The light of the shelter's lamp changed, 0..1.
signal lamp_changed(level: float)

const CARD_SHADER: String = "res://ui/title_scene/figure.gdshader"
const SHEET_SHADER: String = "res://ui/title_scene/sheet.gdshader"
const SHEET_SHADOW_SHADER: String = "res://ui/title_scene/sheet_shadow.gdshader"

## Where the plates of the cut-outs lie on the full plate: left, top, width, height, as
## printed by [code]plates.py[/code], and the distance to the card.
const SIGN_RECT: Vector4 = Vector4(0.529830, 0.224747, 0.048295, 0.154040)
const SIGN_AT: Vector3 = Vector3(-0.155, 2.80, -6.1)
const PERSON_RECT: Vector4 = Vector4(0.627841, 0.487374, 0.092330, 0.366162)
const PERSON_DISTANCE: float = 6.8
## Frames of the turning head, and whether the frame after them is the lamp's light.
const PERSON_TURNS: int = 8

## The tower clock's minute hand: the axle, and the plane of the dial.
const CLOCK_AT: Vector3 = Vector3(15.0916, 14.4, -46.79)
const CLOCK_BASIS: Basis = Basis(
	Vector3(0.98769, 0.0, 0.15643), Vector3(0.0, 1.0, 0.0), Vector3(-0.15643, 0.0, 0.98769)
)
const CLOCK_RADIUS: float = 2.15
## 16:47.
const MINUTE: float = 47.0
const TICK: float = TAU / 60.0
## The hand's grey through fifty metres of rain.
const HAND_GREY: float = 0.012

const SHEET_AT: Vector3 = Vector3(-0.775, 0.4552, -4.80)
const SHEET_TURN: float = 0.30

## A sign of this length swings once in about a second and a half.
const SWING_STIFFNESS: float = 17.0
const SWING_DRAG: float = 1.15
## Below this the sign is caught again by the standstill.
const SWING_REST: float = 0.004

## The lamp striking: seconds and levels.
const STRIKE: Array[Vector2] = [
	Vector2(0.00, 0.0),
	Vector2(0.03, 0.55),
	Vector2(0.09, 0.08),
	Vector2(0.24, 0.05),
	Vector2(0.27, 0.80),
	Vector2(0.33, 0.25),
	Vector2(0.52, 0.18),
	Vector2(0.55, 0.92),
	Vector2(0.62, 0.70),
	Vector2(0.95, 1.0),
]
## Seconds the filament takes to go dark.
const FADE_S: float = 0.38
## The hand leans into the next minute, trembles, and drops back.
const STRAIN_S: float = 0.75
const DROP_S: float = 0.22
## How long the person looks round.
const LOOK_HOLD_S: float = 1.8

## Reduced motion.
var calm: bool = false

var _sign: MeshInstance3D
var _sign_material: ShaderMaterial
var _swing: float = 0.0
var _swing_speed: float = 0.0

var _hand: Node3D
var _strain_left: float = 0.0

var _sheet_material: ShaderMaterial
var _sheet_shadow: ShaderMaterial
var _sheet_held: bool = false
var _lift: float = 0.0
var _lift_speed: float = 0.0

var _person_material: ShaderMaterial
var _turn: float = 0.0
var _look_left: float = 0.0
var _person_held: bool = false

var _lamp_held: bool = false
var _lamp_latched: bool = false
var _lamp_time: float = 0.0
var _lamp_level: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_sign()
	_build_person()
	_build_hand()
	_build_sheet()


func _process(delta: float) -> void:
	# A long frame must not throw the springs.
	var step: float = minf(delta, 0.05)
	_move_sign(step)
	_move_lamp(step)
	_move_hand(step)
	_move_sheet(step)
	_move_person(step)


## Pushes the stop sign; [param push] -1..1 is the side and strength.
func push_sign(push: float) -> void:
	_swing_speed += clampf(push, -1.0, 1.0) * (0.12 if calm else 0.62)


## Lights the lamp while [param held]; see also [method toggle_lamp].
func hold_lamp(held: bool) -> void:
	var was: bool = is_lamp_wanted()
	_lamp_held = held
	if is_lamp_wanted() and not was:
		_lamp_time = 0.0


## Leaves the lamp burning, or puts it out.
func toggle_lamp() -> void:
	var was: bool = is_lamp_wanted()
	_lamp_latched = not _lamp_latched
	if is_lamp_wanted() and not was:
		_lamp_time = 0.0


## True while the lamp is held or left on.
func is_lamp_wanted() -> bool:
	return _lamp_held or _lamp_latched


## Light of the lamp, 0..1.
func lamp_level() -> float:
	return _lamp_level


## The clock strains towards 16:48 and falls back.
func strain_clock() -> void:
	if _strain_left <= 0.0:
		_strain_left = STRAIN_S + DROP_S


## Lifts the free corner of the form on the bench while [param held].
func hold_sheet(held: bool) -> void:
	_sheet_held = held


## Flicks the free corner of the form.
func flick_sheet() -> void:
	_lift_speed += 1.2 if calm else 5.0


## The person looks round a little, then away again. While [param held] they keep looking.
func look_round(held: bool = false) -> void:
	_person_held = held
	_look_left = LOOK_HOLD_S


## Lets go of the person.
func let_go_of_person() -> void:
	_person_held = false


## Angle of the sign in radians.
func swing() -> float:
	return _swing


## 0..1 how far the head has turned.
func turned() -> float:
	return _turn


## 0..1 how far the corner of the form has lifted.
func lifted() -> float:
	return _lift


## Part of a minute the hand has moved.
func strained() -> float:
	return (_hand_angle(MINUTE) - _hand.rotation.z) / TICK


## True when nothing here is moving.
func is_still() -> bool:
	return (
		_swing == 0.0
		and _swing_speed == 0.0
		and _strain_left <= 0.0
		and is_zero_approx(_lift)
		and is_zero_approx(_turn)
		and (is_zero_approx(_lamp_level) or _lamp_level >= 1.0)
	)


## Points that bound a part, for finding it on the screen.
func bounds(part: TitleScene.Spot) -> PackedVector3Array:
	match part:
		TitleScene.Spot.SIGN:
			return [SIGN_AT + Vector3(-0.18, 0.04, 0.0), SIGN_AT + Vector3(0.18, -0.68, 0.0)]
		TitleScene.Spot.LAMP:
			return [Vector3(-1.48, 2.26, -6.3), Vector3(-1.10, 1.98, -6.3)]
		TitleScene.Spot.CLOCK:
			return [CLOCK_AT + Vector3(-2.4, 2.4, 0.0), CLOCK_AT + Vector3(2.4, -2.4, 0.0)]
		TitleScene.Spot.SHEET:
			return [Vector3(-0.94, 0.56, -4.95), Vector3(-0.58, 0.42, -4.62)]
		TitleScene.Spot.PERSON:
			return [
				TitleScene.on_card(_corner(PERSON_RECT, 0.12, 0.0), PERSON_DISTANCE),
				TitleScene.on_card(_corner(PERSON_RECT, 0.9, 1.0), PERSON_DISTANCE)
			]
	return []


func _move_sign(step: float) -> void:
	if _swing == 0.0 and _swing_speed == 0.0:
		return
	_swing_speed += (-_swing * SWING_STIFFNESS - _swing_speed * SWING_DRAG) * step
	_swing += _swing_speed * step
	if absf(_swing) < SWING_REST and absf(_swing_speed) < SWING_REST * 5.0:
		_swing = 0.0
		_swing_speed = 0.0
	# It hangs from two links: mostly it swings, a little it twists.
	_sign.transform = _sign_pose(_swing)


func _move_lamp(step: float) -> void:
	var before: float = _lamp_level
	if is_lamp_wanted():
		_lamp_time += step
		if calm:
			_lamp_level = move_toward(_lamp_level, 1.0, step / 0.5)
		else:
			_lamp_level = strike_level(_lamp_time)
	else:
		_lamp_level = move_toward(_lamp_level, 0.0, step / FADE_S)
	if _lamp_level == before:
		return
	_person_material.set_shader_parameter(&"lamp", _lamp_level)
	_sheet_material.set_shader_parameter(&"lamp", _lamp_level)
	lamp_changed.emit(_lamp_level)


## Light of a lamp struck [param seconds] ago, 0..1.
static func strike_level(seconds: float) -> float:
	for index: int in range(1, STRIKE.size()):
		if seconds < STRIKE[index].x:
			var from: Vector2 = STRIKE[index - 1]
			var to: Vector2 = STRIKE[index]
			return lerpf(from.y, to.y, (seconds - from.x) / (to.x - from.x))
	return 1.0


func _move_hand(step: float) -> void:
	if _strain_left <= 0.0:
		return
	_strain_left = maxf(_strain_left - step, 0.0)
	var reach: float = 0.25 if calm else 0.72
	var part: float = 0.0
	if _strain_left > DROP_S:
		var through: float = 1.0 - (_strain_left - DROP_S) / STRAIN_S
		part = reach * (1.0 - pow(1.0 - through, 2.2))
		if not calm:
			part += 0.045 * sin(through * 95.0) * through
	elif _strain_left > 0.0:
		# Back with a rebound against the stop.
		var fall: float = 1.0 - _strain_left / DROP_S
		part = reach * absf(cos(fall * PI * 1.5)) * (1.0 - fall)
	_hand.rotation.z = _hand_angle(MINUTE + part)


func _move_sheet(step: float) -> void:
	var goal: float = (0.35 if calm else 1.0) if _sheet_held else 0.0
	if _lift == goal and _lift_speed == 0.0:
		return
	# Quick to rise, slow to settle: air is under it.
	var stiffness: float = 46.0 if _sheet_held else 16.0
	var drag: float = 7.0 if _sheet_held else 6.2
	_lift_speed += ((goal - _lift) * stiffness - _lift_speed * drag) * step
	_lift += _lift_speed * step
	if absf(goal - _lift) < 0.003 and absf(_lift_speed) < 0.01:
		_lift = goal
		_lift_speed = 0.0
	var flutter: float = 0.0 if calm else clampf(absf(_lift_speed) * 0.16, 0.0, 1.0)
	_sheet_material.set_shader_parameter(&"lift", _lift)
	_sheet_material.set_shader_parameter(&"flutter", flutter)
	_sheet_shadow.set_shader_parameter(&"lift", clampf(_lift, 0.0, 1.0))


func _move_person(step: float) -> void:
	if _look_left > 0.0 and not _person_held:
		_look_left -= step
	var goal: float = (0.45 if calm else 1.0) if _look_left > 0.0 else 0.0
	if is_equal_approx(_turn, goal):
		return
	# Never quick: a head under a wet hood.
	_turn = move_toward(_turn, goal, step / 1.5)
	var eased: float = _turn * _turn * (3.0 - 2.0 * _turn)
	_person_material.set_shader_parameter(&"step_shown", eased * (PERSON_TURNS - 1.0))


func _build_sign() -> void:
	_sign_material = _card_material("plate_sign", SIGN_RECT, 1)
	_sign = MeshInstance3D.new()
	_sign.name = "StopSign"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = TitleScene.card_size(SIGN_RECT, -SIGN_AT.z) * 1.02
	var centre: Vector3 = TitleScene.on_card(_corner(SIGN_RECT, 0.5, 0.5), -SIGN_AT.z)
	# The node sits at the arm, so turning it swings the plate.
	quad.center_offset = centre - SIGN_AT
	_sign.mesh = quad
	_sign.material_override = _sign_material
	add_child(_sign)
	_sign.transform = _sign_pose(0.0)
	_sign_material.set_shader_parameter(&"rest_pose", _sign_pose(0.0))


func _sign_pose(angle: float) -> Transform3D:
	var turned_by: Basis = Basis(Vector3.BACK, angle) * Basis(Vector3.UP, angle * 0.9)
	return Transform3D(turned_by, SIGN_AT)


func _build_person() -> void:
	_person_material = _card_material("plate_figure", PERSON_RECT, PERSON_TURNS + 1)
	_person_material.set_shader_parameter(&"has_lamp", true)
	var card: MeshInstance3D = MeshInstance3D.new()
	card.name = "Person"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = TitleScene.card_size(PERSON_RECT, PERSON_DISTANCE)
	card.mesh = quad
	card.position = TitleScene.on_card(_corner(PERSON_RECT, 0.5, 0.5), PERSON_DISTANCE)
	card.material_override = _person_material
	add_child(card)
	_person_material.set_shader_parameter(&"rest_pose", card.transform)


func _build_hand() -> void:
	var axle: Node3D = Node3D.new()
	axle.name = "Clock"
	axle.transform = Transform3D(CLOCK_BASIS, CLOCK_AT)
	add_child(axle)
	_hand = MeshInstance3D.new()
	_hand.name = "MinuteHand"
	var outline: PackedVector3Array = [
		Vector3(-0.095, -0.5, 0.0),
		Vector3(0.095, -0.5, 0.0),
		Vector3(0.055, CLOCK_RADIUS * 0.86, 0.0),
		Vector3(0.0, CLOCK_RADIUS * 0.90, 0.0),
		Vector3(-0.055, CLOCK_RADIUS * 0.86, 0.0),
	]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = outline
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3, 0, 3, 4])
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	(_hand as MeshInstance3D).mesh = mesh
	var ink: StandardMaterial3D = StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	var grey: float = Color(HAND_GREY, HAND_GREY, HAND_GREY).linear_to_srgb().r
	ink.albedo_color = Color(grey, grey, grey) * TitleScene.EXPOSURE
	(_hand as MeshInstance3D).material_override = ink
	_hand.rotation.z = _hand_angle(MINUTE)
	axle.add_child(_hand)


static func _hand_angle(minute: float) -> float:
	return -minute * TICK


func _build_sheet() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(0.21, 0.297)
	plane.subdivide_width = 12
	plane.subdivide_depth = 16
	var pose: Transform3D = Transform3D(Basis(Vector3.UP, SHEET_TURN), SHEET_AT)
	_sheet_shadow = ShaderMaterial.new()
	_sheet_shadow.shader = load(SHEET_SHADOW_SHADER) as Shader
	_sheet_material = ShaderMaterial.new()
	_sheet_material.shader = load(SHEET_SHADER) as Shader
	_sheet_material.set_shader_parameter(&"panorama", TitleScene.texture("env"))
	_sheet_material.set_shader_parameter(&"exposure", TitleScene.EXPOSURE)
	var shadow: MeshInstance3D = MeshInstance3D.new()
	shadow.name = "SheetShadow"
	shadow.mesh = plane
	shadow.material_override = _sheet_shadow
	shadow.transform = pose.translated(Vector3(-0.006, 0.0004, 0.005))
	add_child(shadow)
	var sheet: MeshInstance3D = MeshInstance3D.new()
	sheet.name = "Sheet"
	sheet.mesh = plane
	sheet.material_override = _sheet_material
	sheet.transform = pose
	add_child(sheet)


func _card_material(plate: String, rect: Vector4, frames: int) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(CARD_SHADER) as Shader
	material.set_shader_parameter(&"plate", TitleScene.texture(plate))
	material.set_shader_parameter(&"plate_rect", rect)
	material.set_shader_parameter(&"frames", float(frames))
	material.set_shader_parameter(&"exposure", TitleScene.EXPOSURE)
	return material


static func _corner(rect: Vector4, x: float, y: float) -> Vector2:
	return Vector2(rect.x + rect.z * x, rect.y + rect.w * y)
