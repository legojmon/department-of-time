class_name ExteriorSurface
extends Node3D
## 지상 · The frozen surface: the avenue in front of the Bureau, stopped at 16:47.
##
## The scene builds itself in [method _ready] from the surface kit
## ([code]kit/surface/*.glb[/code]): about 180 m of walkable street between a stopped tram
## and a roadworks hoarding, a crowd frozen on the zebra crossing, traffic, the hanging rain
## and a skyline that fades over kilometres. Everything is greyscale. The one optional
## colour is a registered brass port on a lamppost ([method set_colour_hint_enabled]).
## [br][br]
## Spawn points are the [Marker3D] children of [code]Spawns[/code]; see
## [method spawn_transform]. Dimensions are in [SurfacePlan]. Documentation:
## [code]docs/design/45-exterior-world.md[/code].

const KIT_FILES: PackedStringArray = [
	"res://stages/exterior/kit/surface/buildings.glb",
	"res://stages/exterior/kit/surface/street.glb",
	"res://stages/exterior/kit/surface/vehicles.glb",
	"res://stages/exterior/kit/surface/figures.glb",
]
const SKYLINE_SHADER: String = "res://stages/exterior/shaders/exterior_skyline.gdshader"
## Budgets the tests hold the scene to.
const MAX_DRAW_NODES: int = 700
const MAX_TRIANGLES: int = 900000
## Distance at which figures and vehicles switch to their low-detail meshes.
const FIGURE_LOD_DISTANCE: float = 16.0
const VEHICLE_LOD_DISTANCE: float = 34.0
const _BRASS: Color = Color(1.0, 0.72, 0.3)
const _TAG: Color = Color(1.0, 0.9, 0.62)

## Create this scene's own [WorldEnvironment] and sun. Turn off when the street is shown
## inside another scene that already has them.
@export var own_environment: bool = true
## Build static collision (ground, buildings, vehicles, figures, limits).
@export var build_collision: bool = true
## Show the single coloured object: the registered port and its tag on a lamppost.
@export var colour_hint_enabled: bool = false:
	set = set_colour_hint_enabled
## Scale of the number of raindrops, 0..2.
@export_range(0.0, 2.0, 0.01) var rain_density: float = 1.0:
	set = set_rain_density

var _kit: ExteriorKit = ExteriorKit.new()
var _layout: SurfaceLayout = SurfaceLayout.new()
var _crowd: SurfaceCrowd = SurfaceCrowd.new()
var _rain: FrozenRain
var _hint_materials: Array[ShaderMaterial] = []
var _hint_tints: Array[Color] = [_BRASS, _TAG]
var _stats: Dictionary[StringName, int] = {}
var _shelter_image: Image


func _ready() -> void:
	for path: String in KIT_FILES:
		_kit.load_file(path)
	_layout.generate()
	_crowd.generate()
	var shared: Dictionary = {
		&"sun_dir": SurfacePlan.SUN_DIRECTION, &"sun_pool_a": Vector4(6.0, -1.0, 36.0, 15.0)
	}
	shared[&"sun_pool_b"] = Vector4(66.0, -3.0, 18.0, 9.0)
	var mono: ShaderMaterial = ExteriorKit.mono_material()
	var mirrored: ShaderMaterial = ExteriorKit.mono_material(true)
	var paving: ShaderMaterial = ExteriorKit.mono_material()
	paving.set_shader_parameter(&"paver_size", 0.5)
	paving.set_shader_parameter(&"wetness", 0.8)
	for material: ShaderMaterial in [mono, mirrored, paving]:
		for key: StringName in shared:
			material.set_shader_parameter(key, shared[key])
	var world: Node3D = _group("World", Vector3.ONE)
	var mirror: Node3D = _group("Mirror", Vector3(1.0, -1.0, 1.0))
	_queue_dynamic_pieces()
	_layout.batcher.build(world, _kit, mono, mirror, mirrored)
	var pavements: MeshInstance3D = SurfaceGround.pavements(paving)
	world.add_child(pavements)
	var pavement_twin: MeshInstance3D = pavements.duplicate()
	pavement_twin.material_override = mirrored
	pavement_twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mirror.add_child(pavement_twin)
	add_child(SurfaceGround.road(shared))
	_build_skyline(world, mirror)
	_build_rain(shared)
	_build_colour_hint(world, mono)
	_build_spawns()
	if build_collision:
		_build_collision()
	if own_environment:
		var holder: WorldEnvironment = WorldEnvironment.new()
		holder.name = "WorldEnvironment"
		holder.environment = SurfaceAtmosphere.environment()
		add_child(holder)
		add_child(SurfaceAtmosphere.sun())
	var pool: Vector4 = shared[&"sun_pool_a"]
	add_child(SurfaceAtmosphere.light_shafts(pool, 10, 1647))
	_stats[&"draw_nodes"] = _layout.batcher.draw_count() + 8
	_stats[&"instances"] = _layout.batcher.instance_count()
	_stats[&"triangles"] = _layout.batcher.triangle_count(_kit)
	_stats[&"figures"] = _crowd.figures.size()
	_stats[&"figures_on_crossing"] = _crowd.on_main_crossing
	_stats[&"vehicles"] = _crowd.vehicles.size()
	set_colour_hint_enabled(colour_hint_enabled)
	set_rain_density(rain_density)


## Shows or hides the colour of the registered port (brass) and its tag. The fitting itself
## is always there; disabled, it is as grey as the rest of the street.
func set_colour_hint_enabled(enabled: bool) -> void:
	colour_hint_enabled = enabled
	for index: int in _hint_materials.size():
		var tint: Color = _hint_tints[index] if enabled else Color.WHITE
		_hint_materials[index].set_shader_parameter(&"tint", Vector3(tint.r, tint.g, tint.b))


## Scales the number of hanging raindrops: 0 none, 1 the default, 2 a downpour. Clamped.
func set_rain_density(scale_factor: float) -> void:
	rain_density = clampf(scale_factor, 0.0, FrozenRain.MAX_DENSITY)
	if _rain != null:
		_rain.set_density(rain_density)


## The rain node (for a player controller that wants to be the wake source).
func rain() -> FrozenRain:
	return _rain


## Names of the spawn markers, in the order of the [code]Spawns[/code] node.
func spawn_names() -> Array[StringName]:
	var names: Array[StringName] = []
	var holder: Node = get_node_or_null(^"Spawns")
	if holder != null:
		for child: Node in holder.get_children():
			names.append(StringName(child.name))
	return names


## Global transform of the spawn marker [param marker] (feet on the ground, -Z forward).
## Falls back to the first marker when the name is unknown.
func spawn_transform(marker: StringName = &"BureauSteps") -> Transform3D:
	var holder: Node = get_node_or_null(^"Spawns")
	if holder == null or holder.get_child_count() == 0:
		return global_transform
	var found: Node3D = holder.get_node_or_null(NodePath(marker)) as Node3D
	if found == null:
		found = holder.get_child(0) as Node3D
	return found.global_transform


## Counts for budgets and reports: draw_nodes, instances, triangles (full detail, without
## mirrored twins), figures, figures_on_crossing, vehicles, raindrops, skyline_boxes.
func stats() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = _stats.duplicate()
	out[&"raindrops"] = _rain.visible_drop_count() if _rain != null else 0
	return out


## Height of the lowest roof over a point of the street, 0 under open sky (metres).
func shelter_height_at(x: float, z: float) -> float:
	if _shelter_image == null:
		return 0.0
	return RainShelterMap.height_at(
		_shelter_image, SurfacePlan.SHELTER_RECT, SurfacePlan.SHELTER_HEIGHT, Vector2(x, z)
	)


func _group(group_name: String, group_scale: Vector3) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = group_name
	node.scale = group_scale
	add_child(node)
	return node


## Figures, vehicles and birds go through the same batcher as the static street.
func _queue_dynamic_pieces() -> void:
	var batcher: ExteriorBatcher = _layout.batcher
	for figure: Dictionary in _crowd.figures:
		var piece: StringName = figure[&"piece"]
		var xform: Transform3D = figure[&"xform"]
		batcher.add_single(piece, xform, 0.0, FIGURE_LOD_DISTANCE, false)
		batcher.add_single(StringName(piece + "_lod1"), xform, FIGURE_LOD_DISTANCE, 0.0, true)
	for vehicle: Dictionary in _crowd.vehicles:
		var piece: StringName = vehicle[&"piece"]
		var xform: Transform3D = vehicle[&"xform"]
		batcher.add_single(piece, xform, 0.0, VEHICLE_LOD_DISTANCE, false)
		batcher.add_single(StringName(piece + "_lod1"), xform, VEHICLE_LOD_DISTANCE, 0.0, true)
	for pigeon: Dictionary in _crowd.pigeons:
		var piece: StringName = pigeon[&"piece"]
		var xform: Transform3D = pigeon[&"xform"]
		batcher.add(piece, xform)


func _build_skyline(world: Node3D, mirror: Node3D) -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(SKYLINE_SHADER) as Shader
	material.set_shader_parameter(&"haze_grey", SurfaceAtmosphere.HAZE_GREY)
	material.set_shader_parameter(&"sun_dir", SurfacePlan.SUN_DIRECTION)
	var ridge_material: ShaderMaterial = material.duplicate()
	ridge_material.set_shader_parameter(&"wall_grey", 0.2)
	ridge_material.set_shader_parameter(&"haze_length", 2600.0)
	var boxes: Array[Transform3D] = SurfaceSkyline.boxes()
	_stats[&"skyline_boxes"] = boxes.size()
	world.add_child(SurfaceSkyline.node(boxes, material))
	mirror.add_child(SurfaceSkyline.node(boxes, material))
	world.add_child(SurfaceSkyline.ridges(ridge_material))


func _build_rain(shared: Dictionary) -> void:
	var roofs: Array[Dictionary] = []
	roofs.append_array(_layout.roofs)
	roofs.append_array(_crowd.roofs)
	var bureau: Vector3 = SurfacePlan.BUREAU_ORIGIN
	roofs.append(
		{
			&"centre": Vector2(bureau.x, bureau.z - 5.0),
			&"half": Vector2(SurfacePlan.BUREAU_WIDTH * 0.5, 5.2),
			&"yaw": 0.0,
			&"height": SurfacePlan.SHELTER_HEIGHT
		}
	)
	_shelter_image = RainShelterMap.build(
		roofs, SurfacePlan.SHELTER_RECT, SurfacePlan.SHELTER_HEIGHT
	)
	_rain = FrozenRain.new()
	_rain.name = "Rain"
	add_child(_rain)
	var rain_shared: Dictionary = shared.duplicate()
	rain_shared[&"fog_density"] = 0.012
	_rain.configure(
		ImageTexture.create_from_image(_shelter_image),
		SurfacePlan.SHELTER_RECT,
		SurfacePlan.SHELTER_HEIGHT,
		rain_shared
	)


## The registered port, bolted to the lamppost east of the Bureau's steps at chest height.
func _build_colour_hint(world: Node3D, mono: ShaderMaterial) -> void:
	var source: Mesh = _kit.mesh(&"port_fitting")
	if source == null:
		return
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "RegisteredPort"
	node.mesh = source
	var at: Vector3 = SurfacePlan.HINT_LAMPPOST + Vector3(0.0, SurfacePlan.KERB_HEIGHT + 1.32, 0.0)
	node.transform = Transform3D(Basis(Vector3.UP, PI * 0.75), at)
	for surface: int in source.get_surface_count():
		var surface_name: String = source.surface_get_material(surface).resource_name
		if surface_name == "ext_mono":
			node.set_surface_override_material(surface, mono)
			continue
		var material: ShaderMaterial = mono.duplicate()
		material.set_shader_parameter(&"wetness", 0.15)
		node.set_surface_override_material(surface, material)
		_hint_materials.append(material)
		if surface_name == "ext_tag":
			_hint_tints[_hint_materials.size() - 1] = _TAG
		else:
			_hint_tints[_hint_materials.size() - 1] = _BRASS
	world.add_child(node)


## Markers come with the scene file; a bare script instance gets the same defaults.
func _build_spawns() -> void:
	if has_node(^"Spawns"):
		return
	var holder: Node3D = Node3D.new()
	holder.name = "Spawns"
	add_child(holder)
	var bureau: Vector3 = SurfacePlan.BUREAU_ORIGIN
	var kerb: float = SurfacePlan.KERB_HEIGHT
	var defaults: Dictionary[StringName, Transform3D] = {
		&"BureauSteps": Transform3D(Basis(Vector3.UP, PI), bureau + Vector3(0.0, 0.9, 1.8)),
		&"Crossing": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(4.0, 0.0, 2.0)),
		&"EastEnd": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(80.0, 0.0, -1.5)),
		&"WestEnd": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-88.0, kerb, 12.5)),
	}
	for marker_name: StringName in defaults:
		var marker: Marker3D = Marker3D.new()
		marker.name = marker_name
		marker.transform = defaults[marker_name]
		holder.add_child(marker)


func _build_collision() -> void:
	var solids: Array[Dictionary] = []
	solids.append_array(_layout.solids)
	for vehicle: Dictionary in _crowd.vehicles:
		var piece: StringName = vehicle[&"piece"]
		var xform: Transform3D = vehicle[&"xform"]
		var roof: Vector3 = SurfaceCrowd.VEHICLE_ROOFS[piece]
		solids.append(
			{
				&"centre": xform.origin + Vector3(0.0, roof.y * 0.5, 0.0),
				&"size": Vector3(roof.x * 2.0, roof.y, roof.z * 2.0),
				&"yaw": xform.basis.get_euler().y
			}
		)
	for figure: Dictionary in _crowd.figures:
		var xform: Transform3D = figure[&"xform"]
		solids.append(
			{&"centre": xform.origin + Vector3(0.0, 0.9, 0.0), &"radius": 0.3, &"height": 1.8}
		)
	var body: StaticBody3D = SurfaceGround.collision(solids)
	var portal: Shape3D = _kit.shape(&"bureau_portal_col")
	if portal != null:
		var node: CollisionShape3D = CollisionShape3D.new()
		node.shape = portal
		node.position = SurfacePlan.BUREAU_ORIGIN
		body.add_child(node)
	add_child(body)
