extends Node3D
## Runtime of the look-development chamber (built by lookdev_builder.gd): sets the six plinth
## objects to their levels, loops a colour flow out of the filing cabinet and into the level-0
## cake, and applies the quality tier [member tier]. The arc between the two ports belongs to
## TimeArc (owner decision C22) and is not drawn here.

## Quality tier of this view: 0 Low, 1 Default, 2 High.
@export_range(0, 2, 1) var tier: int = 1
## The camera: 0 the whole chamber, 1 the exhibit row.
@export_range(0, 1, 1) var view: int = 0
## Seconds of one flow cycle of the cabinet (level 1.0 down to 0.1 and back).
@export var flow_period: float = 6.0

var _time: float = 0.0
var _cabinet_driver: ChromaDriver
var _cabinet_port: PortFitting


func _ready() -> void:
	var applier: QualityApplier = get_node(^"QualityApplier") as QualityApplier
	applier.tier_override = tier
	applier.apply_tier(QualityApplier.to_tier(tier))
	if view == 1:
		(get_node(^"CameraExhibits") as Camera3D).make_current()
	for prop: Node in get_node(^"Props").get_children():
		var level_value: Variant = prop.get_meta(&"lookdev_level", -1.0)
		var level: float = level_value if level_value is float else -1.0
		if level >= 0.0:
			_show(prop, level)
	var cabinet: Node3D = get_node(^"Props/FlowCabinet") as Node3D
	_cabinet_driver = cabinet.get_node(^"ChromaDriver") as ChromaDriver
	_cabinet_port = cabinet.get_node(^"PortFitting") as PortFitting
	var cake: Node3D = get_node(^"Props/Level0") as Node3D
	var cake_port: Node3D = cake.get_node(^"PortFitting") as Node3D
	var green: Color = Color("#3E7A4C")
	_show(cabinet, 1.0)
	_cabinet_driver.begin_flow(true, _cabinet_port.global_position, green)
	_cabinet_driver.set_flow_amount(1.0)
	var cake_driver: ChromaDriver = cake.get_node(^"ChromaDriver") as ChromaDriver
	cake_driver.begin_flow(false, cake_port.global_position, green)
	cake_driver.set_flow_amount(0.8)


func _process(delta: float) -> void:
	_time += delta
	var phase: float = 0.5 + 0.5 * cos(_time * TAU / flow_period)
	var level: float = lerpf(0.1, 1.0, phase)
	_cabinet_driver.set_chroma(chroma_for_level(level))
	_cabinet_port.show_level(level, chroma_for_level(level), Color("#3E7A4C"))


## Saturation of a time level, as the simulation maps it (sim/time_exchange/lifeline.gd):
## grey at 0, then from 0.15 up to 1 at the full level and beyond.
static func chroma_for_level(level: float) -> float:
	if level <= 0.0:
		return 0.0
	return lerpf(0.15, 1.0, pow(level, 0.6))


func _show(prop: Node, level: float) -> void:
	var colour: Color = _prop_colour(prop)
	var driver: ChromaDriver = prop.get_node_or_null(^"ChromaDriver") as ChromaDriver
	if driver != null:
		driver.set_chroma(chroma_for_level(level))
	var port: PortFitting = prop.get_node_or_null(^"PortFitting") as PortFitting
	if port != null:
		port.show_level(level, chroma_for_level(level), colour)


func _prop_colour(prop: Node) -> Color:
	for child: Node in prop.get_children():
		if child is MeshInstance3D:
			var material: ShaderMaterial = (
				(child as MeshInstance3D).material_override as ShaderMaterial
			)
			if (
				material != null
				and material.shader.resource_path.ends_with("chroma_object.gdshader")
			):
				var tint: Variant = material.get_shader_parameter(&"albedo_tint")
				if tint is Color:
					return tint
	return Color.WHITE
