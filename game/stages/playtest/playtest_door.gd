class_name PlaytestDoor
extends Node3D
## A heavy two-leaf steel exit door that slides apart when the stage objective it waits for
## is done, and closes again when it is undone (R brings the cabinet back down). The origin
## is the bottom centre of the opening, the door faces +Z.

## Objective that opens the door.
@export var objective_id: StringName = &"clear_door"
@export var width: float = 1.6
@export var height: float = 2.6

var _leaves: Array[Node3D] = []
var _open: float = 0.0
var _open_target: float = 0.0
var _lamp: MeshInstance3D
var _lamp_closed: StandardMaterial3D
var _lamp_open: StandardMaterial3D


func _ready() -> void:
	var steel: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.36, 0.36, 0.35), Vector2(0.4, 0.4), 0.5
	)
	var frame: StandardMaterial3D = PlaytestKit.plain_material(Color(0.12, 0.12, 0.12), 0.45, 0.6)
	for side: int in 2:
		var leaf: Node3D = Node3D.new()
		leaf.name = "Leaf%d" % side
		add_child(leaf)
		var sign_x: float = -1.0 if side == 0 else 1.0
		PlaytestKit.box(
			leaf,
			"Panel",
			Vector3(sign_x * width * 0.25, height * 0.5, 0.0),
			Vector3(width * 0.5 - 0.01, height, 0.12),
			steel
		)
		PlaytestKit.box(
			leaf,
			"Stripe",
			Vector3(sign_x * width * 0.25, height * 0.5, 0.065),
			Vector3(width * 0.5 - 0.1, 0.08, 0.01),
			frame,
			PlaytestKit.NO_COLLISION
		)
		_leaves.append(leaf)
	_lamp_closed = PlaytestKit.emissive_material(Color(0.9, 0.9, 0.9), 0.35)
	_lamp_open = PlaytestKit.emissive_material(Color(1.0, 1.0, 1.0), 2.4)
	_lamp = PlaytestKit.box(
		self,
		"Lamp",
		Vector3(0.0, height + 0.22, 0.09),
		Vector3(0.5, 0.06, 0.03),
		_lamp_closed,
		PlaytestKit.NO_COLLISION
	)
	var sign_label: Label3D = Label3D.new()
	sign_label.name = "Sign"
	sign_label.text = "출구  EXIT  B1-07"
	sign_label.font = load("res://ui/fonts/display.tres") as Font
	sign_label.font_size = 64
	sign_label.pixel_size = 0.0025
	sign_label.modulate = Color(0.9, 0.9, 0.88)
	sign_label.position = Vector3(0.0, height + 0.42, 0.08)
	add_child(sign_label)
	Events.objective_changed.connect(_on_objective_changed)
	var stage: StageRoot = StageRoot.find(self)
	if stage != null and stage.is_objective_done(objective_id):
		_open_target = 1.0
		_open = 1.0
	_pose()


func _process(delta: float) -> void:
	_open = move_toward(_open, _open_target, delta * 0.9)
	_pose()


## True once the door has slid fully open.
func is_open() -> bool:
	return _open >= 0.999


func _pose() -> void:
	for side: int in _leaves.size():
		var sign_x: float = -1.0 if side == 0 else 1.0
		var eased: float = smoothstep(0.0, 1.0, _open)
		_leaves[side].position = Vector3(sign_x * eased * (width * 0.5 - 0.05), 0.0, 0.0)
	if _lamp != null:
		_lamp.material_override = _lamp_open if _open_target > 0.5 else _lamp_closed


func _on_objective_changed(_stage_id: StringName, changed_id: StringName, done: bool) -> void:
	if changed_id == objective_id:
		_open_target = 1.0 if done else 0.0
