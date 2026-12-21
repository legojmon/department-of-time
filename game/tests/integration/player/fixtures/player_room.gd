extends RefCounted
## Builds small rooms in code for the player suites: a stage root with a floor, static
## boxes for walls, steps and ledges, registered props, and a player from player.tscn.
## Load with [code]const PlayerRoom := preload(...)[/code].

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const PLAYER_SCENE: PackedScene = preload("res://entities/player/player.tscn")
## Physics layer 1, "world".
const WORLD_LAYER: int = 1


## A stage root for edu_01 (its rate and archetypes) with a 40 m floor whose top is y = 0.
## Not yet in the tree.
static func stage() -> StageRoot:
	var root: StageRoot = PropFactory.stage(&"edu_01")
	add_box(root, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0))
	return root


## Adds a static world box of [param size] centred on [param centre] under [param parent].
static func add_box(parent: Node, box_name: String, centre: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = box_name
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.position = centre
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "Shape"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


## Adds a registered prop (a 1 m box, see PropFactory) of [param archetype] centred on
## [param centre] and returns its vessel.
static func add_prop(
	parent: Node, prop_name: String, archetype: StringName, centre: Vector3
) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype)
	prop.position = centre
	parent.add_child(prop)
	return PropFactory.vessel_of(prop)


## Instances the player under [param parent] (in the tree) standing at [param feet] and
## facing [param yaw_degrees] (0 looks along -Z).
static func spawn_player(
	parent: Node, feet: Vector3, yaw_degrees: float = 0.0
) -> PlayerController:
	var spawned: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	parent.add_child(spawned)
	spawned.teleport(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_degrees)), feet))
	return spawned


## Points the player's view at [param point].
static func aim_at(player: PlayerController, point: Vector3) -> void:
	var eye: Vector3 = player.camera().global_position
	var to_point: Vector3 = point - eye
	var flat: float = Vector2(to_point.x, to_point.z).length()
	player.set_look(
		rad_to_deg(atan2(-to_point.x, -to_point.z)), rad_to_deg(atan2(to_point.y, flat))
	)
