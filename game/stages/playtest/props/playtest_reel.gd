class_name PlaytestReel
extends PlaytestProp
## An open-reel recorder with a nearly blank tape (archetype [code]blank_reel[/code]): a large
## empty vessel for hours. The hours it receives wind tape from the left spool to the right
## one, so how much room is left can be read from across a room. The origin is the floor
## under the middle of its stand; the deck faces +Z.

const DECK_TILT_DEGREES: float = -24.0
const HUB: float = 0.05
const FULL: float = 0.155
## Turns of a spool per hour of time received.
const TURNS_PER_HOUR: float = 1.5

var _spools: Array[Node3D] = []
var _tapes: Array[MeshInstance3D] = []


func _build_visual() -> void:
	var case_paint: ShaderMaterial = PlaytestKit.prop_material(Color(0.6, 0.22, 0.14), 0.45, 0.2)
	var plate: ShaderMaterial = PlaytestKit.prop_material(Color(0.78, 0.76, 0.7), 0.35, 0.7)
	var dark: ShaderMaterial = PlaytestKit.prop_material(Color(0.14, 0.1, 0.09), 0.5, 0.2)
	var lamp: ShaderMaterial = PlaytestKit.prop_material(Color(1.0, 0.62, 0.3), 0.5)
	lamp.set_shader_parameter(&"emission_color", Color(1.0, 0.55, 0.22))
	lamp.set_shader_parameter(&"emission_energy", 2.0)
	PlaytestKit.box(
		visual,
		"Stand",
		Vector3(0.0, 0.3, 0.0),
		Vector3(0.62, 0.6, 0.42),
		case_paint,
		PlaytestKit.LAYER_INTERACTABLE
	)
	var deck: Node3D = Node3D.new()
	deck.name = "Deck"
	deck.position = Vector3(0.0, 0.84, 0.02)
	deck.rotation_degrees = Vector3(DECK_TILT_DEGREES, 0.0, 0.0)
	visual.add_child(deck)
	PlaytestKit.box(
		deck,
		"Case",
		Vector3.ZERO,
		Vector3(0.74, 0.5, 0.18),
		case_paint,
		PlaytestKit.LAYER_INTERACTABLE
	)
	_part(deck, "Plate", Vector3(0.0, 0.0, 0.094), Vector3(0.7, 0.46, 0.008), plate)
	_part(deck, "Heads", Vector3(0.0, -0.16, 0.115), Vector3(0.16, 0.05, 0.04), dark)
	_part(deck, "Lamp", Vector3(0.28, -0.18, 0.102), Vector3(0.03, 0.03, 0.012), lamp)
	for side: float in [-1.0, 1.0]:
		var spool: Node3D = Node3D.new()
		spool.position = Vector3(side * 0.17, 0.045, 0.11)
		deck.add_child(spool)
		_spools.append(spool)
		_tapes.append(_disc(spool, FULL, 0.018, dark, 0.0))
		_disc(spool, HUB, 0.03, plate, 0.004)
		for spoke: int in 3:
			var arm: MeshInstance3D = PlaytestKit.box(
				spool,
				"Spoke",
				Vector3.ZERO,
				Vector3(0.016, 0.31, 0.004),
				plate,
				PlaytestKit.NO_COLLISION
			)
			arm.position = Vector3(0.0, 0.0, 0.015)
			arm.rotation = Vector3(0.0, 0.0, TAU * spoke / 6.0)


func _part(parent: Node3D, part: String, at: Vector3, size: Vector3, material: Material) -> void:
	PlaytestKit.box(parent, part, at, size, material, PlaytestKit.NO_COLLISION)


static func _disc(
	parent: Node3D, radius: float, depth: float, material: Material, z: float
) -> MeshInstance3D:
	var disc: MeshInstance3D = PlaytestKit.cylinder(
		parent, "Disc", Vector3(0.0, 0.0, z), radius, depth, material
	)
	disc.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	return disc


func _apply_age(age_ms: int, level: float, _phase: StringName) -> void:
	if _tapes.size() < 2:
		return
	# Tape area is conserved between the spools, as it is on a real machine.
	for index: int in 2:
		var share: float = level if index == 1 else 1.0 - level
		var radius: float = sqrt(lerpf(HUB * HUB, FULL * FULL, clampf(share, 0.02, 1.0)))
		var scale_xz: float = radius / FULL
		_tapes[index].scale = Vector3(scale_xz, 1.0, scale_xz)
		var hours: float = float(age_ms) / float(TimeUnits.MS_PER_HOUR)
		_spools[index].rotation = Vector3(0.0, 0.0, -fposmod(hours * TURNS_PER_HOUR, 1.0) * TAU)
