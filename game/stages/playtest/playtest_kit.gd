class_name PlaytestKit
extends RefCounted
## Small builders shared by the play-test room and its props: materials (concrete panels,
## registered-object colour, plain greys, light panels) and boxes, cylinders and meshes with
## optional colliders. Everything is built in code so the room is one readable script.

const PROP_SHADER: Shader = preload("res://stages/playtest/materials/prop_chroma.gdshader")
const PANEL_SHADER: Shader = preload("res://stages/playtest/materials/panel_concrete.gdshader")
const LATTICE: Texture2D = preload("res://assets/materials/lattice/lattice.png")
## Physics layer bits (docs/tech/CONTRACTS.md section 2).
const LAYER_WORLD: int = 1
const LAYER_INTERACTABLE: int = 1 << 2
## The scanned surfaces under [method panel_material]: folder in assets/materials, tile size in
## metres, the scan's average linear brightness, how much of it shows, and metalness.
const SCANS: Dictionary[StringName, Dictionary] = {
	&"concrete":
	{"id": "concrete_cast", "size": 2.4, "mean": 0.235, "amount": 0.8, "metallic": 0.0},
	&"terrazzo":
	{"id": "terrazzo_floor", "size": 3.0, "mean": 0.17, "amount": 0.42, "metallic": 0.0},
	&"steel": {"id": "steel_brushed", "size": 1.2, "mean": 0.29, "amount": 0.7, "metallic": 0.55},
	&"plaster":
	{"id": "plaster_painted", "size": 2.0, "mean": 0.37, "amount": 0.7, "metallic": 0.0},
}
## No collider.
const NO_COLLISION: int = 0


## Panels with joints, [param panel] metres wide and high, over the scanned [param surface]
## (a key of [constant SCANS]).
static func panel_material(
	base: Color,
	panel: Vector2 = Vector2(2.4, 1.2),
	roughness: float = 0.82,
	surface: StringName = &"concrete"
) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = PANEL_SHADER
	material.set_shader_parameter(&"lattice", LATTICE)
	material.set_shader_parameter(&"base_color", base)
	material.set_shader_parameter(&"panel_size", panel)
	material.set_shader_parameter(&"roughness_value", roughness)
	var scan: Dictionary = SCANS[surface]
	var path: String = "res://assets/materials/%s/%s_" % [scan["id"], scan["id"]]
	material.set_shader_parameter(&"detail_albedo", load(path + "albedo.jpg"))
	material.set_shader_parameter(&"detail_normal", load(path + "normal.jpg"))
	material.set_shader_parameter(&"detail_orm", load(path + "orm.jpg"))
	material.set_shader_parameter(&"detail_size", scan["size"])
	material.set_shader_parameter(&"detail_mean", scan["mean"])
	material.set_shader_parameter(&"detail_amount", scan["amount"])
	material.set_shader_parameter(&"metallic_value", scan["metallic"])
	if surface != &"concrete":
		material.set_shader_parameter(&"tie_holes", 0.0)
	if surface == &"terrazzo":
		# Brass-thin divider strips, not the open joints of cast panels.
		material.set_shader_parameter(&"joint_width", 0.008)
		material.set_shader_parameter(&"panel_variation", 0.03)
		material.set_shader_parameter(&"wax", 1.0)
	return material


## The hall wall: stained concrete with the bureau's enamel band up to waist height above
## [param floor_height].
static func wall_material(base: Color, floor_height: float = 0.0) -> ShaderMaterial:
	var material: ShaderMaterial = panel_material(base)
	material.set_shader_parameter(&"band_bottom", floor_height)
	material.set_shader_parameter(&"band_top", floor_height + PlaytestTone.BAND_HEIGHT)
	material.set_shader_parameter(&"band_value", PlaytestTone.BAND_VALUE)
	material.set_shader_parameter(&"stains", 0.8)
	return material


## Waxed terrazzo: the lamps lie in it as long soft reflections.
static func floor_material(base: Color = PlaytestTone.FLOOR) -> ShaderMaterial:
	return panel_material(base, Vector2(2.4, 2.4), 0.3, &"terrazzo")


## The material of a registered object: [param color] shown by the object's time level.
static func prop_material(
	color: Color, roughness: float = 0.6, metallic: float = 0.0, value_scale: float = 1.0
) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = PROP_SHADER
	material.set_shader_parameter(&"albedo_color", color)
	material.set_shader_parameter(&"roughness_value", roughness)
	material.set_shader_parameter(&"metallic_value", metallic)
	material.set_shader_parameter(&"value_scale", value_scale)
	return material


## A plain grey (or any) surface.
static func plain_material(
	color: Color, roughness: float = 0.7, metallic: float = 0.0
) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


## An unshaded glowing surface (light panels, signs).
static func emissive_material(color: Color, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color * energy
	return material


## A box centred at [param centre] with [param size], under [param parent]; with a collider
## on [param layer] unless it is [constant NO_COLLISION].
static func box(
	parent: Node3D,
	box_name: String,
	centre: Vector3,
	size: Vector3,
	material: Material,
	layer: int = LAYER_WORLD
) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var instance: MeshInstance3D = mesh_instance(parent, box_name, mesh, material)
	instance.position = centre
	if layer != NO_COLLISION:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		add_collider(instance, shape, layer)
	return instance


## A vertical cylinder centred at [param centre].
# gdlint:ignore=function-arguments-number
static func cylinder(
	parent: Node3D,
	cylinder_name: String,
	centre: Vector3,
	radius: float,
	height: float,
	material: Material,
	layer: int = NO_COLLISION,
	sides: int = 32
) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	var instance: MeshInstance3D = mesh_instance(parent, cylinder_name, mesh, material)
	instance.position = centre
	if layer != NO_COLLISION:
		var shape: CylinderShape3D = CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		add_collider(instance, shape, layer)
	return instance


## A louvred opening in a wall, [param size] wide and high, with the dark behind it.
static func grille(parent: Node3D, at: Vector3, yaw: float, size: Vector2) -> void:
	var tool: SurfaceTool = SurfaceTool.new()
	var bar: BoxMesh = BoxMesh.new()
	for side: float in [-0.5, 0.5]:
		bar.size = Vector3(0.04, size.y + 0.04, 0.03)
		tool.append_from(bar, 0, Transform3D(Basis.IDENTITY, Vector3(side * size.x, 0.0, 0.015)))
		bar.size = Vector3(size.x + 0.04, 0.04, 0.03)
		tool.append_from(bar, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, side * size.y, 0.015)))
	var count: int = floori(size.y / 0.055)
	bar.size = Vector3(size.x, 0.006, 0.045)
	for index: int in count:
		var height: float = ((index + 0.5) / count - 0.5) * size.y
		var tilt: Basis = Basis(Vector3.RIGHT, 0.7)
		tool.append_from(bar, 0, Transform3D(tilt, Vector3(0.0, height, 0.016)))
	var tin: StandardMaterial3D = plain_material(Color(0.36, 0.36, 0.36), 0.5, 0.4)
	var frame: MeshInstance3D = mesh_instance(parent, "Grille", tool.commit(), tin)
	frame.position = at
	frame.rotation.y = deg_to_rad(yaw)
	var dark: StandardMaterial3D = plain_material(Color(0.012, 0.012, 0.012), 0.9)
	box(frame, "Behind", Vector3(0.0, 0.0, 0.002), Vector3(size.x, size.y, 0.004), dark, 0)


## A [MeshInstance3D] of [param mesh] with [param material] under [param parent].
static func mesh_instance(
	parent: Node3D, instance_name: String, mesh: Mesh, material: Material
) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = instance_name
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
	return instance


## Adds a static collider of [param shape] to [param owner_node] on [param layer].
static func add_collider(owner_node: Node3D, shape: Shape3D, layer: int) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collider"
	body.collision_layer = layer
	body.collision_mask = 0
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	owner_node.add_child(body)
	return body
