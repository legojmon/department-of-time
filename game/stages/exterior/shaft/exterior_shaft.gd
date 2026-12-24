class_name ExteriorShaft
extends Node3D
## 수직 갱 · The shaft under the Bureau: sixty metres across, eight levels of thirty-six metres
## ringed with office floors, and at the bottom the reactor reservoir, the only colour.
##
## The scene builds itself in [method _ready] from the shaft kit
## ([code]kit/shaft/*.glb[/code]). The walls are four planes whose shader draws every office
## with depth; rings, risers, lifts, level marks and spans are instanced kit pieces. The
## vista point is a walkable bridge of 40 m with a railing, between two landings.
## [br][br]
## Spawn points are the [Marker3D] children of [code]Spawns[/code]; see
## [method spawn_transform]. Dimensions are in [ShaftPlan]. Documentation:
## [code]docs/design/45-exterior-world.md[/code].

const KIT_FILES: PackedStringArray = [
	"res://stages/exterior/kit/shaft/structure.glb",
	"res://stages/exterior/kit/shaft/plant.glb",
	"res://stages/exterior/kit/shaft/bridges.glb",
]
const WALL_SHADER: String = "res://stages/exterior/shaders/exterior_shaft_wall.gdshader"
const RESERVOIR_SHADER: String = "res://stages/exterior/shaders/exterior_reservoir.gdshader"
const HAZE_SHADER: String = "res://stages/exterior/shaders/exterior_haze.gdshader"
const DUST_SHADER: String = "res://stages/exterior/shaders/exterior_dust.gdshader"
const CARD_SHADER: String = "res://stages/exterior/shaders/exterior_card.gdshader"
const GRATING_SHADER: String = "res://stages/exterior/shaders/exterior_grating.gdshader"
## Budgets the tests hold the scene to.
const MAX_DRAW_NODES: int = 160
const MAX_TRIANGLES: int = 600000
const MAX_DUST: int = 6000
## Sheets of lit haze above the reservoir and the height they span.
const HAZE_SHEETS: int = 6
const HAZE_SPAN: float = 150.0
const DUST_COUNT: int = 4000
## Seconds a lift takes for one trip down and back, and how far it travels.
const LIFT_PERIOD: float = 150.0
const LIFT_TRAVEL: float = 52.0

## Create this scene's own [WorldEnvironment] and lights.
@export var own_environment: bool = true
## Build static collision (bridge, landings, walls, invisible guards).
@export var build_collision: bool = true
## How full the reservoir is, 0..1. It lifts the surface, the haze and the coloured light.
@export_range(0.0, 1.0, 0.001) var reservoir_level: float = 0.5:
	set = set_reservoir_level
## Lifts move and lamps blink. Off for still pictures that must be repeatable.
@export var animated: bool = true

var _kit: ExteriorKit = ExteriorKit.new()
var _layout: ShaftLayout = ShaftLayout.new()
var _glow_materials: Array[ShaderMaterial] = []
var _reservoir: MeshInstance3D
var _haze: MeshInstance3D
var _lifts: Array[Node3D] = []
var _weights: Array[Node3D] = []
var _clock: float = 0.0
var _stats: Dictionary[StringName, int] = {}


func _ready() -> void:
	for path: String in KIT_FILES:
		_kit.load_file(path)
	_layout.generate()
	var mono: ShaderMaterial = _mono_material()
	var blinking: ShaderMaterial = _mono_material()
	blinking.set_shader_parameter(&"blink_rate", 0.45 if animated else 0.0)
	blinking.set_shader_parameter(&"emission_energy", 5.0)
	var world: Node3D = Node3D.new()
	world.name = "World"
	add_child(world)
	_layout.batcher.build(world, _kit, mono, null, null)
	_layout.lamps.build(world, _kit, blinking, null, null)
	world.add_child(_walls())
	world.add_child(_deck())
	_build_lifts(world, mono)
	_build_reservoir()
	_build_air()
	_build_spawns()
	if build_collision:
		_build_collision()
	if own_environment:
		_build_environment()
	_stats[&"draw_nodes"] = _layout.batcher.draw_count() + _layout.lamps.draw_count() + 12
	_stats[&"instances"] = _layout.batcher.instance_count() + _layout.lamps.instance_count()
	_stats[&"triangles"] = (
		_layout.batcher.triangle_count(_kit) + _layout.lamps.triangle_count(_kit)
	)
	_stats[&"dust"] = DUST_COUNT
	_stats[&"haze_sheets"] = HAZE_SHEETS
	set_reservoir_level(reservoir_level)
	set_process(animated)


func _process(delta: float) -> void:
	_clock += delta
	for index: int in _lifts.size():
		var phase: float = _clock / LIFT_PERIOD * TAU + index * 2.1
		var travel: float = sin(phase) * LIFT_TRAVEL
		_lifts[index].position.y = _lift_rest(index) + travel
		_weights[index].position.y = _lift_rest(index) - travel


## Sets how full the reservoir is: 0 is the lowest surface and the faintest light, 1 the
## highest and the strongest. Clamped to 0..1.
func set_reservoir_level(level: float) -> void:
	reservoir_level = clampf(level, 0.0, 1.0)
	if _reservoir == null:
		return
	var height: float = ShaftPlan.reservoir_height(reservoir_level)
	_reservoir.position.y = height
	_haze.position.y = height
	var strength: float = lerpf(0.45, 1.5, reservoir_level)
	var surface: ShaderMaterial = _reservoir.material_override as ShaderMaterial
	surface.set_shader_parameter(&"energy", 1.25 * strength)
	var sheets: ShaderMaterial = _haze.material_override as ShaderMaterial
	sheets.set_shader_parameter(&"energy", 0.3 * strength)
	for material: ShaderMaterial in _glow_materials:
		material.set_shader_parameter(&"glow_origin", Vector4(0.0, height, 0.0, 62.0))
		material.set_shader_parameter(&"glow_energy", 1.15 * strength)


## The current reservoir level, 0..1.
func get_reservoir_level() -> float:
	return reservoir_level


## World height of the reservoir surface.
func reservoir_height() -> float:
	return ShaftPlan.reservoir_height(reservoir_level)


## Names of the spawn markers, in the order of the [code]Spawns[/code] node.
func spawn_names() -> Array[StringName]:
	var names: Array[StringName] = []
	var holder: Node = get_node_or_null(^"Spawns")
	if holder != null:
		for child: Node in holder.get_children():
			names.append(StringName(child.name))
	return names


## Global transform of the spawn marker [param marker] (feet on the deck, -Z forward).
## Falls back to the first marker when the name is unknown.
func spawn_transform(marker: StringName = &"BridgeNorth") -> Transform3D:
	var holder: Node = get_node_or_null(^"Spawns")
	if holder == null or holder.get_child_count() == 0:
		return global_transform
	var found: Node3D = holder.get_node_or_null(NodePath(marker)) as Node3D
	if found == null:
		found = holder.get_child(0) as Node3D
	return found.global_transform


## Counts for budgets and reports: draw_nodes, instances, triangles, dust, haze_sheets.
func stats() -> Dictionary[StringName, int]:
	return _stats.duplicate()


func _mono_material() -> ShaderMaterial:
	var material: ShaderMaterial = ExteriorKit.mono_material()
	material.set_shader_parameter(&"use_sun_mask", false)
	material.set_shader_parameter(&"canyon_height", 0.0)
	material.set_shader_parameter(&"wetness", 0.15)
	material.set_shader_parameter(&"emission_energy", 2.6)
	_register_glow(material)
	return material


func _register_glow(material: ShaderMaterial) -> void:
	var past: Color = ShaftPlan.COLOUR_PAST.srgb_to_linear()
	var future: Color = ShaftPlan.COLOUR_FUTURE.srgb_to_linear()
	material.set_shader_parameter(&"glow_color_a", Vector3(past.r, past.g, past.b))
	material.set_shader_parameter(&"glow_color_b", Vector3(future.r, future.g, future.b))
	material.set_shader_parameter(&"light_fade", Vector2(-70.0, 100.0))
	_set_lamps(material)
	_glow_materials.append(material)


## The bridge lamps are arithmetic in the material, not lights (see exterior_lamps.gdshaderinc):
## five along the deck, 8 m apart, and one over each landing.
func _set_lamps(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"lamp_row", Vector4(-16.0, 8.0, 4.0, 1.3))
	material.set_shader_parameter(&"lamp_row_shape", Vector4(0.65, 3.1, 9.0, 1.4))
	material.set_shader_parameter(&"lamp_ends", Vector4(ShaftPlan.HALF_Z - 0.9, 2.6, 8.0, 1.6))


## The four walls: one quad each, from the basin floor to the roof.
func _walls() -> MeshInstance3D:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low: float = ShaftPlan.BASIN_FLOOR
	var high: float = ShaftPlan.TOP + 4.0
	for wall: Dictionary in ShaftLayout.WALLS:
		var origin: Vector3 = wall[&"at"]
		var yaw: float = wall[&"yaw"]
		var half: float = wall[&"half"]
		var turn: Basis = Basis(Vector3.UP, yaw)
		var side: Vector3 = turn.x * (half + 1.0)
		var corners: Array[Vector3] = [
			origin - side + Vector3(0.0, low, 0.0),
			origin + side + Vector3(0.0, low, 0.0),
			origin + side + Vector3(0.0, high, 0.0),
			origin - side + Vector3(0.0, high, 0.0),
		]
		ExteriorKit.add_quad(tool, corners, turn.z, Color.WHITE)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(WALL_SHADER) as Shader
	material.set_shader_parameter(&"detail_tex", load(ExteriorKit.DETAIL_TEXTURE))
	material.set_shader_parameter(&"detail_mean", ExteriorKit.DETAIL_MEAN)
	material.set_shader_parameter(&"top_height", ShaftPlan.TOP)
	material.set_shader_parameter(&"basin_height", ShaftPlan.BOTTOM)
	_register_glow(material)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Walls"
	node.mesh = tool.commit()
	node.material_override = material
	return node


## The bridge deck: an open grating you can look down through.
func _deck() -> MeshInstance3D:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(ShaftPlan.BRIDGE_WIDTH, ShaftPlan.BRIDGE_LENGTH)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(GRATING_SHADER) as Shader
	_set_lamps(material)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Deck"
	node.mesh = plane
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _build_lifts(world: Node3D, material: ShaderMaterial) -> void:
	for lift: int in _layout.lift_bases.size():
		var base: Transform3D = _layout.lift_bases[lift]
		for piece: StringName in [&"lift_car", &"lift_counterweight"]:
			var node: MeshInstance3D = MeshInstance3D.new()
			node.name = "%s_%d" % [piece, lift]
			node.mesh = _kit.mesh(piece)
			node.material_override = material
			node.transform = base
			world.add_child(node)
			if piece == &"lift_car":
				_lifts.append(node)
			else:
				_weights.append(node)
	for index: int in _lifts.size():
		_lifts[index].position.y = _lift_rest(index) + sin(index * 2.1) * LIFT_TRAVEL
		_weights[index].position.y = _lift_rest(index) - sin(index * 2.1) * LIFT_TRAVEL


func _lift_rest(index: int) -> float:
	return -20.0 + index * 46.0


func _build_reservoir() -> void:
	var noise: Texture2D = load(ExteriorKit.NOISE_TEXTURE)
	var past: Color = ShaftPlan.COLOUR_PAST.srgb_to_linear()
	var future: Color = ShaftPlan.COLOUR_FUTURE.srgb_to_linear()
	var size: Vector2 = Vector2(ShaftPlan.HALF_X * 2.0 + 2.0, ShaftPlan.HALF_Z * 2.0 + 2.0)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = size
	var surface: ShaderMaterial = ShaderMaterial.new()
	surface.shader = load(RESERVOIR_SHADER) as Shader
	_reservoir = MeshInstance3D.new()
	_reservoir.name = "Reservoir"
	_reservoir.mesh = plane
	_reservoir.material_override = surface
	add_child(_reservoir)
	# The haze: a stack of sheets in one mesh; vertex colour red is the place in the stack.
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sheet: int in HAZE_SHEETS:
		var place: float = (sheet + 0.5) / HAZE_SHEETS
		var height: float = 3.0 + HAZE_SPAN * place * place
		var half: Vector3 = Vector3(size.x * 0.5, 0.0, size.y * 0.5)
		var corners: Array[Vector3] = [
			Vector3(-half.x, height, half.z),
			Vector3(half.x, height, half.z),
			Vector3(half.x, height, -half.z),
			Vector3(-half.x, height, -half.z),
		]
		ExteriorKit.add_quad(tool, corners, Vector3.UP, Color(place, 0.0, 0.0))
	var sheets: ShaderMaterial = ShaderMaterial.new()
	sheets.shader = load(HAZE_SHADER) as Shader
	_haze = MeshInstance3D.new()
	_haze.name = "Haze"
	_haze.mesh = tool.commit()
	_haze.material_override = sheets
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_haze)
	for material: ShaderMaterial in [surface, sheets]:
		material.set_shader_parameter(&"noise_tex", noise)
		material.set_shader_parameter(&"color_past", Vector3(past.r, past.g, past.b))
		material.set_shader_parameter(&"color_future", Vector3(future.r, future.g, future.b))
		material.set_shader_parameter(&"speed", 0.012 if animated else 0.0)


## Dust motes and the shafts of light that fall from the glazed coffers of the roof.
func _build_air() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4409
	var lattice: Vector3 = Vector3(26.0, 18.0, 26.0)
	var quad: QuadMesh = QuadMesh.new()
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = DUST_COUNT
	for index: int in DUST_COUNT:
		var at: Vector3 = Vector3(rng.randf(), rng.randf(), rng.randf()) * lattice
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
		multimesh.set_instance_custom_data(index, Color(rng.randf(), rng.randf(), 0.0, 0.0))
	multimesh.custom_aabb = AABB(Vector3(-200.0, -400.0, -200.0), Vector3(400.0, 800.0, 400.0))
	var dust_material: ShaderMaterial = ShaderMaterial.new()
	dust_material.shader = load(DUST_SHADER) as Shader
	dust_material.set_shader_parameter(&"lattice", lattice)
	dust_material.set_shader_parameter(&"noise_tex", load(ExteriorKit.NOISE_TEXTURE))
	dust_material.set_shader_parameter(
		&"half_extent", Vector2(ShaftPlan.HALF_X - 1.0, ShaftPlan.HALF_Z - 1.0)
	)
	var dust: MultiMeshInstance3D = MultiMeshInstance3D.new()
	dust.name = "Dust"
	dust.multimesh = multimesh
	dust.material_override = dust_material
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
	# Light shafts: crossed cards hanging from some coffers, leaning the way the light falls.
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean: Vector3 = Vector3(0.1, -1.0, 0.05).normalized()
	for index: int in 5:
		var top: Vector3 = Vector3(
			rng.randf_range(-24.0, 24.0), ShaftPlan.TOP, rng.randf_range(-18.0, 18.0)
		)
		var length: float = rng.randf_range(110.0, 190.0)
		for turn: float in [0.0, PI * 0.5]:
			var side: Vector3 = (
				Vector3(cos(turn + index), 0.0, sin(turn + index)) * rng.randf_range(2.2, 4.2)
			)
			var bottom: Vector3 = top + lean * length
			var corners: Array[Vector3] = [top - side, top + side, bottom + side, bottom - side]
			var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			var normal: Vector3 = side.cross(lean).normalized()
			for corner: int in [0, 1, 2, 0, 2, 3]:
				tool.set_normal(normal)
				tool.set_uv(uvs[corner])
				tool.set_color(Color(rng.randf(), 0.0, 0.0))
				tool.add_vertex(corners[corner])
	var card: ShaderMaterial = ShaderMaterial.new()
	card.shader = load(CARD_SHADER) as Shader
	card.set_shader_parameter(&"streak_noise", load(ExteriorKit.NOISE_TEXTURE))
	card.set_shader_parameter(&"energy", 0.05)
	card.set_shader_parameter(&"streak_scale", 1.4)
	card.set_shader_parameter(&"length_fade_in", 0.02)
	card.set_shader_parameter(&"length_fade_out", 0.7)
	card.set_shader_parameter(&"near_fade", 8.0)
	card.set_shader_parameter(&"soft_depth", 5.0)
	card.set_shader_parameter(&"facing_power", 0.6)
	card.set_shader_parameter(&"drift", 0.004 if animated else 0.0)
	var shafts: MeshInstance3D = MeshInstance3D.new()
	shafts.name = "LightShafts"
	shafts.mesh = tool.commit()
	shafts.material_override = card
	shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shafts)


## Markers come with the scene file; a bare script instance gets the same defaults.
func _build_spawns() -> void:
	if has_node(^"Spawns"):
		return
	var holder: Node3D = Node3D.new()
	holder.name = "Spawns"
	add_child(holder)
	var edge: float = ShaftPlan.HALF_Z - 1.6
	var defaults: Dictionary[StringName, Transform3D] = {
		&"BridgeNorth": Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.05, -edge)),
		&"BridgeMiddle": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, 0.05, 0.0)),
		&"BridgeSouth": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, edge)),
	}
	for marker_name: StringName in defaults:
		var marker: Marker3D = Marker3D.new()
		marker.name = marker_name
		marker.transform = defaults[marker_name]
		holder.add_child(marker)


func _build_collision() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	var placements: Array[Array] = [
		[&"bridge_col", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)],
		[&"landing_col", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -ShaftPlan.HALF_Z))],
		[&"landing_col", Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, ShaftPlan.HALF_Z))],
	]
	for placement: Array in placements:
		var piece: StringName = placement[0]
		var found: Shape3D = _kit.shape(piece)
		if found == null:
			continue
		var node: CollisionShape3D = CollisionShape3D.new()
		node.shape = found
		node.transform = placement[1]
		body.add_child(node)
	# Guards nobody sees: the rails stop a walker, these stop a jump over them, and the walls
	# behind the landings close the ends.
	var half_z: float = ShaftPlan.HALF_Z
	var half_deck: float = ShaftPlan.BRIDGE_WIDTH * 0.5
	var half_landing: float = ShaftPlan.LANDING_WIDTH * 0.5
	var edge: float = half_z - ShaftPlan.LANDING_DEPTH
	var guards: Array[Array] = [
		[Vector3(-half_deck - 0.1, 2.0, 0.0), Vector3(0.2, 4.0, edge * 2.0)],
		[Vector3(half_deck + 0.1, 2.0, 0.0), Vector3(0.2, 4.0, edge * 2.0)],
	]
	for end: float in [-1.0, 1.0]:
		guards.append([Vector3(0.0, 2.0, end * (half_z + 0.25)), Vector3(12.0, 4.0, 0.5)])
		for side: float in [-1.0, 1.0]:
			var mid_x: float = side * (half_deck + half_landing) * 0.5
			guards.append(
				[Vector3(mid_x, 2.0, end * edge), Vector3(half_landing - half_deck, 4.0, 0.2)]
			)
			guards.append(
				[
					Vector3(
						side * half_landing, 2.0, end * (half_z - ShaftPlan.LANDING_DEPTH * 0.5)
					),
					Vector3(0.2, 4.0, ShaftPlan.LANDING_DEPTH)
				]
			)
	for guard: Array in guards:
		var box: BoxShape3D = BoxShape3D.new()
		box.size = guard[1]
		var node: CollisionShape3D = CollisionShape3D.new()
		node.shape = box
		node.position = guard[0]
		body.add_child(node)
	add_child(body)


## Darkness with a little grey light from the roof; the fog swallows the far levels.
func _build_environment() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.012, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.5)
	env.ambient_light_energy = 0.16
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.05, 0.05, 0.05)
	env.fog_density = 0.0045
	env.fog_sun_scatter = 0.0
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var holder: WorldEnvironment = WorldEnvironment.new()
	holder.name = "WorldEnvironment"
	holder.environment = env
	add_child(holder)
	var skylight: DirectionalLight3D = DirectionalLight3D.new()
	skylight.name = "Skylight"
	skylight.basis = Basis.looking_at(Vector3(-0.22, -1.0, -0.12).normalized(), Vector3.FORWARD)
	skylight.light_energy = 1.6
	skylight.shadow_enabled = false
	skylight.light_bake_mode = Light3D.BAKE_DISABLED
	add_child(skylight)
