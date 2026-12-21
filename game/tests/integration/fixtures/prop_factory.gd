extends RefCounted
## Builds stage roots and props in code for the component and integration suites, laid out
## as docs/tech/CONTRACTS.md §5 describes a prop scene. Load with
## [code]const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")[/code].

## Physics layer 3, "interactable".
const INTERACTABLE_LAYER: int = 1 << 2


## A stage root for [param stage_id], not yet in the tree.
static func stage(stage_id: StringName = &"edu_01") -> StageRoot:
	var root: StageRoot = StageRoot.new()
	root.name = "Stage"
	root.stage_id = stage_id
	return root


## A prop root named [param prop_name]: a [TemporalProp] (or an instance of
## [param prop_script]) with a TimeVessel for [param archetype_id], a ChromaDriver, a Port
## marker, a mesh and a static body on the interactable layer.
static func prop(
	prop_name: String,
	archetype_id: StringName,
	initial_age: String = "",
	prop_script: GDScript = null
) -> TemporalProp:
	var root: TemporalProp = TemporalProp.new() if prop_script == null else prop_script.new()
	root.name = prop_name
	var vessel: TimeVessel = TimeVessel.new()
	vessel.name = "TimeVessel"
	vessel.archetype_id = archetype_id
	vessel.initial_age = initial_age
	vessel.port = ^"../Port"
	root.add_child(vessel)
	var chroma: ChromaDriver = ChromaDriver.new()
	chroma.name = "ChromaDriver"
	root.add_child(chroma)
	var port: Marker3D = Marker3D.new()
	port.name = "Port"
	port.position = Vector3(0.0, 1.0, 0.5)
	root.add_child(port)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = BoxMesh.new()
	root.add_child(mesh)
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = INTERACTABLE_LAYER
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	body.add_child(shape)
	root.add_child(body)
	return root


## The vessel of [param prop].
static func vessel_of(prop_root: Node) -> TimeVessel:
	return prop_root.get_node(^"TimeVessel") as TimeVessel


## The mesh of [param prop].
static func mesh_of(prop_root: Node) -> MeshInstance3D:
	return prop_root.get_node(^"Mesh") as MeshInstance3D


## The collider shape of [param prop].
static func collider_of(prop_root: Node) -> Node:
	return prop_root.get_node(^"Body/Shape")
