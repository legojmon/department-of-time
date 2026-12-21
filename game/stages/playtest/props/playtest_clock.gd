class_name PlaytestClock
extends PlaytestProp
## The wall clock (archetype [code]wall_clock[/code]): only its hands turn. Its 18-hour
## line is a storage dial, shown as a ring of ticks around the face that fill with its age;
## the hands show the age on a 12-hour face. The origin is the centre of the back, on the
## wall, with the face towards +Z.

const RADIUS: float = 0.24
const DEPTH: float = 0.06
const RING_TICKS: int = 36

var _hour: Node3D
var _minute: Node3D
var _ticks: Array[MeshInstance3D] = []
var _lit: ShaderMaterial
var _unlit: ShaderMaterial


func _build_visual() -> void:
	var rim: ShaderMaterial = PlaytestKit.prop_material(Color(0.16, 0.15, 0.14), 0.35, 0.6)
	var face: ShaderMaterial = PlaytestKit.prop_material(Color(0.93, 0.87, 0.64), 0.7)
	var hand: ShaderMaterial = PlaytestKit.prop_material(Color(0.08, 0.08, 0.09), 0.4, 0.3)
	_lit = PlaytestKit.prop_material(Color(0.93, 0.6, 0.24), 0.5)
	_lit.set_shader_parameter(&"emission_color", Color(1.0, 0.6, 0.25))
	_lit.set_shader_parameter(&"emission_energy", 0.6)
	_unlit = PlaytestKit.prop_material(Color(0.4, 0.38, 0.33), 0.6)
	var body: MeshInstance3D = PlaytestKit.cylinder(
		visual,
		"Rim",
		Vector3(0.0, 0.0, DEPTH * 0.5),
		RADIUS,
		DEPTH,
		rim,
		PlaytestKit.LAYER_INTERACTABLE,
		48
	)
	body.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var dial: MeshInstance3D = PlaytestKit.cylinder(
		visual,
		"Face",
		Vector3(0.0, 0.0, DEPTH + 0.002),
		RADIUS - 0.02,
		0.004,
		face,
		PlaytestKit.NO_COLLISION,
		48
	)
	dial.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	for index: int in 12:
		var angle: float = TAU * index / 12.0
		var mark: MeshInstance3D = PlaytestKit.box(
			visual,
			"Hour%d" % index,
			Vector3(sin(angle), cos(angle), 0.0) * (RADIUS - 0.05) + Vector3(0, 0, DEPTH + 0.006),
			Vector3(0.008, 0.03 if index % 3 == 0 else 0.018, 0.004),
			hand,
			PlaytestKit.NO_COLLISION
		)
		mark.rotation = Vector3(0.0, 0.0, -angle)
	for index: int in RING_TICKS:
		var angle: float = TAU * (index + 0.5) / RING_TICKS
		var tick: MeshInstance3D = PlaytestKit.box(
			visual,
			"Store%d" % index,
			Vector3(sin(angle), cos(angle), 0.0) * (RADIUS + 0.018) + Vector3(0, 0, DEPTH * 0.6),
			Vector3(0.022, 0.012, 0.01),
			_unlit,
			PlaytestKit.NO_COLLISION
		)
		tick.rotation = Vector3(0.0, 0.0, -angle)
		_ticks.append(tick)
	_hour = _add_hand("HourHand", 0.11, 0.014, hand, DEPTH + 0.012)
	_minute = _add_hand("MinuteHand", 0.17, 0.009, hand, DEPTH + 0.018)


func _add_hand(
	hand_name: String, length: float, width: float, material: Material, depth: float
) -> Node3D:
	var pivot: Node3D = Node3D.new()
	pivot.name = hand_name
	pivot.position = Vector3(0.0, 0.0, depth)
	visual.add_child(pivot)
	PlaytestKit.box(
		pivot,
		"Blade",
		Vector3(0.0, length * 0.4, 0.0),
		Vector3(width, length, 0.004),
		material,
		PlaytestKit.NO_COLLISION
	)
	return pivot


func _apply_age(age_ms: int, level: float, _phase: StringName) -> void:
	if _hour == null:
		return
	var hours: float = float(age_ms % (12 * TimeUnits.MS_PER_HOUR)) / TimeUnits.MS_PER_HOUR
	var minutes: float = float(age_ms % TimeUnits.MS_PER_HOUR) / TimeUnits.MS_PER_MINUTE
	_hour.rotation = Vector3(0.0, 0.0, -TAU * hours / 12.0)
	_minute.rotation = Vector3(0.0, 0.0, -TAU * minutes / 60.0)
	var lit_count: int = roundi(level * RING_TICKS)
	for index: int in _ticks.size():
		_ticks[index].material_override = _lit if index < lit_count else _unlit
