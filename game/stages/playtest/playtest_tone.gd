class_name PlaytestTone
extends RefCounted
## The one place the rooms take their tone from (docs/art/tone.md). The world is a black and
## white photograph: walls, props, paint, lamps and signs are grey, with at most a trace of
## warmth or cold. Colour belongs to registered objects, through [ChromaDriver], and to the
## T-01. [method offenders] finds whatever breaks that, and a test runs it on every room.

## The most colour (HSV saturation) something that holds no time may have.
const MAX_SATURATION: float = 0.07

## Ceiling lamps of a room in use, the lamp over the way out, and the corridor behind it.
const LAMP: Color = Color(0.985, 0.99, 1.0)
const WAY_OUT: Color = Color(1.0, 0.975, 0.945)
const FLOOR: Color = Color(0.2, 0.2, 0.198)
## Safety paint: worn white, never yellow.
const LINE_PAINT: Color = Color(0.66, 0.66, 0.65)
const DARK_STEEL: Color = Color(0.1, 0.1, 0.1)
## The enamel band on the walls: height in metres and brightness.
const BAND_HEIGHT: float = 1.25
const BAND_VALUE: float = 0.14


## Paths of the visible surfaces and lamps under [param root] that show colour without being
## a registered object or the player.
static func offenders(root: Node) -> PackedStringArray:
	var found: PackedStringArray = []
	_search(root, root, found)
	return found


static func _search(root: Node, node: Node, found: PackedStringArray) -> void:
	if node is TemporalProp or node is PlayerController or node is T01ArcPresenter:
		return
	if node is PlaytestFaceCut or node is PlaytestDouble:
		return  # the wearer holds time too: their face in full screen, and in a mirror
	var light: Light3D = node as Light3D
	if light != null and light.light_color.s > MAX_SATURATION:
		found.append("%s lamp %s" % [root.get_path_to(node), light.light_color.to_html(false)])
	var visual: GeometryInstance3D = node as GeometryInstance3D
	if visual != null:
		for material: Material in _materials(visual):
			var colour: Color = _colour(material)
			if colour.s > MAX_SATURATION:
				found.append("%s %s" % [root.get_path_to(node), colour.to_html(false)])
	for child: Node in node.get_children():
		_search(root, child, found)


static func _materials(visual: GeometryInstance3D) -> Array[Material]:
	if visual.material_override != null:
		return [visual.material_override]
	var list: Array[Material] = []
	var instance: MeshInstance3D = visual as MeshInstance3D
	if instance != null and instance.mesh != null:
		for surface: int in instance.mesh.get_surface_count():
			list.append(instance.get_active_material(surface))
	return list


## The flat colour of [param material]. A scan with its colours left in counts as pure
## colour, because nothing takes them out.
static func _colour(material: Material) -> Color:
	var base: BaseMaterial3D = material as BaseMaterial3D
	if base != null:
		return Color.RED if base.albedo_texture != null else base.albedo_color
	var shader: ShaderMaterial = material as ShaderMaterial
	if shader != null:
		for parameter: StringName in [&"base_color", &"albedo_color"]:
			var value: Variant = shader.get_shader_parameter(parameter)
			if value is Color:
				var colour: Color = value
				return colour
	return Color.WHITE
