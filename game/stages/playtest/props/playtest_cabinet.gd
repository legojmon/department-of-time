class_name PlaytestCabinet
extends PlaytestProp
## The green steel filing cabinet of the first training room (archetype
## [code]fallen_cabinet[/code]). Standing, it leans against the wall beside the exit; once
## its lifeline reaches [code]fallen[/code] it lies on its side across the doorway. At
## [code]rotted[/code] it is struck off and its colour drains (the ChromaDriver's job).
##
## The prop's origin is the bottom-left-front edge it tips over: standing, the body spans
## x 0..[constant WIDTH], y 0..[constant HEIGHT], z -[constant DEPTH]..0; fallen, it is turned
## a quarter about that edge and spans x -[constant HEIGHT]..0, y 0..[constant WIDTH].

const WIDTH: float = 0.9
const HEIGHT: float = 1.32
const DEPTH: float = 0.62
const DRAWERS: int = 4
## Speed of the tipping or righting motion (the state itself changes at once).
const TIP_RATE: float = 7.0

var _tip: float = 1.0
var _tip_target: float = 1.0


func _process(delta: float) -> void:
	_tip = PlaytestProp.approach(_tip, _tip_target, TIP_RATE, delta)
	_pose()


## True while the cabinet lies on its side (its phase, not its motion).
func is_fallen() -> bool:
	return _tip_target > 0.5


func _build_visual() -> void:
	var enamel: ShaderMaterial = PlaytestKit.prop_material(Color(0.24, 0.45, 0.33), 0.42, 0.25)
	var dark: ShaderMaterial = PlaytestKit.prop_material(Color(0.24, 0.45, 0.33), 0.5, 0.2, 0.45)
	var chrome: ShaderMaterial = PlaytestKit.prop_material(Color(0.8, 0.8, 0.78), 0.25, 1.0)
	var label: ShaderMaterial = PlaytestKit.prop_material(Color(0.93, 0.91, 0.84), 0.9)
	var body: MeshInstance3D = PlaytestKit.box(
		visual,
		"Body",
		Vector3(WIDTH * 0.5, HEIGHT * 0.5, -DEPTH * 0.5),
		Vector3(WIDTH, HEIGHT, DEPTH),
		enamel,
		PlaytestKit.LAYER_INTERACTABLE
	)
	body.set_meta(&"surface", &"steel")
	var drawer_height: float = (HEIGHT - 0.08) / DRAWERS
	for index: int in DRAWERS:
		var y: float = 0.04 + drawer_height * (index + 0.5)
		PlaytestKit.box(
			visual,
			"Drawer%d" % index,
			Vector3(WIDTH * 0.5, y, 0.012),
			Vector3(WIDTH - 0.07, drawer_height - 0.025, 0.026),
			enamel,
			PlaytestKit.NO_COLLISION
		)
		PlaytestKit.box(
			visual,
			"Gap%d" % index,
			Vector3(WIDTH * 0.5, y - drawer_height * 0.5 + 0.004, 0.006),
			Vector3(WIDTH - 0.06, 0.008, 0.014),
			dark,
			PlaytestKit.NO_COLLISION
		)
		PlaytestKit.box(
			visual,
			"Handle%d" % index,
			Vector3(WIDTH * 0.5, y + drawer_height * 0.18, 0.034),
			Vector3(0.18, 0.022, 0.022),
			chrome,
			PlaytestKit.NO_COLLISION
		)
		PlaytestKit.box(
			visual,
			"Label%d" % index,
			Vector3(WIDTH * 0.5, y + drawer_height * 0.34, 0.027),
			Vector3(0.12, 0.05, 0.004),
			label,
			PlaytestKit.NO_COLLISION
		)


func _apply_age(_age_ms: int, _level: float, phase: StringName) -> void:
	_tip_target = 1.0 if phase == &"fallen" or phase == &"rotted" else 0.0


func _ready() -> void:
	super._ready()
	_tip = _tip_target
	_pose()


func _pose() -> void:
	if visual == null:
		return
	var angle: float = _tip * PI * 0.5
	visual.transform = Transform3D(Basis(Vector3(0.0, 0.0, 1.0), angle), Vector3.ZERO)
