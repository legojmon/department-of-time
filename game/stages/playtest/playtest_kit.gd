class_name PlaytestKit
extends RefCounted
## Small builders shared by the play-test room and its props: materials (concrete panels,
## registered-object colour, plain greys, light panels) and boxes, cylinders and meshes with
## optional colliders. Everything is built in code so the room is one readable script.

const PROP_SHADER: Shader = preload("res://stages/playtest/materials/prop_chroma.gdshader")
const PANEL_SHADER: Shader = preload("res://stages/playtest/materials/panel_concrete.gdshader")
## Physics layer bits (docs/tech/CONTRACTS.md section 2).
const LAYER_WORLD: int = 1
const LAYER_INTERACTABLE: int = 1 << 2
## No collider.
const NO_COLLISION: int = 0


## Cast-concrete panels with joints, [param panel] metres wide and high.
static func panel_material(
	base: Color, panel: Vector2 = Vector2(2.4, 1.2), roughness: float = 0.82
) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = PANEL_SHADER
	material.set_shader_parameter(&"base_color", base)
	material.set_shader_parameter(&"panel_size", panel)
	material.set_shader_parameter(&"roughness_value", roughness)
	return material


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
