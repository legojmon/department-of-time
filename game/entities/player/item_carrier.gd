class_name ItemCarrier
extends Node
## The tool hook (docs/design/12 section 4): holds at most one carriable prop, which hangs at
## the hook anchor, low on the right next to the T-01, and stays where it is in the scene
## tree, so a registered prop keeps its ledger record and stays a valid T-01 target while
## carried (the [InteractionProbe] focuses it when the player looks down at it). Picking up
## another prop swaps the two: the held one takes the other's place.
##
## The held item follows the anchor every rendered frame, from the player's interpolated
## transform, with its own physics interpolation off, so it neither lags nor jitters.
##
## A prop is carriable when its root (or any node between the hit collider and the stage
## root) has a [code]carriable[/code] property or metadata set to true. While carried its
## colliders keep their layers (so the aim ray still finds it) but stop colliding with the
## player, and a [RigidBody3D] root is frozen. [method drop] sets it down on the floor in
## front of the player.

## The held item changed; null when the belt is empty.
signal held_item_changed(item: Node3D)

## Name of the property or metadata that marks a prop as carriable.
const CARRIABLE: StringName = &"carriable"
## How far in front of the feet a dropped item lands, in metres.
const DROP_DISTANCE: float = 0.65
## Physics layers 1 world and 3 interactable: what a dropped item can rest on.
const DROP_MASK: int = 1 | 1 << 2

## The [Marker3D] the held item hangs from.
@export var anchor_path: NodePath
## The body that must stop colliding with the held item (the player).
@export var body_path: NodePath = ^".."

var _held: Node3D
var _held_id: int = 0
var _held_interpolation: Node.PhysicsInterpolationMode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
var _anchor: Node3D
var _body: PhysicsBody3D
var _clock: float = 0.0


func _ready() -> void:
	_anchor = get_node_or_null(anchor_path) as Node3D
	_body = get_node_or_null(body_path) as PhysicsBody3D


func _process(delta: float) -> void:
	if _held_id == 0:
		return
	if not is_instance_id_valid(_held_id):
		_held = null
		_held_id = 0
		held_item_changed.emit(null)
		return
	_clock += delta
	_held.global_transform = hang_transform()


## The held item, or null.
func held_item() -> Node3D:
	return _held if _held_id != 0 and is_instance_id_valid(_held_id) else null


## Where the held item hangs now: the anchor as the player is drawn this frame, with a
## slight swing.
func hang_transform() -> Transform3D:
	if _anchor == null:
		return _held.global_transform if _held != null else Transform3D.IDENTITY
	var swing: Basis = Basis(Vector3.RIGHT, 0.035 * sin(_clock * 2.1)).rotated(
		Vector3.FORWARD, 0.025 * sin(_clock * 1.7)
	)
	var anchor: Transform3D = _anchor.global_transform
	if _body != null:
		var relative: Transform3D = _body.global_transform.affine_inverse() * anchor
		anchor = _body.get_global_transform_interpolated() * relative
	return Transform3D(anchor.basis * swing, anchor.origin)


## Picks up [param item] (a carriable prop root). Returns false when it is not carriable or
## already held. A held item is put down where [param item] was.
func carry(item: Node3D) -> bool:
	if item == null or item == held_item() or not is_carriable(item):
		return false
	var previous: Node3D = held_item()
	var spot: Transform3D = item.global_transform
	if previous != null:
		_release(previous, spot)
		previous.physics_interpolation_mode = _held_interpolation
		previous.reset_physics_interpolation()
	_held = item
	_held_id = item.get_instance_id()
	_held_interpolation = item.physics_interpolation_mode
	item.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_set_carried(item, true)
	item.global_transform = hang_transform()
	held_item_changed.emit(item)
	return true


## Puts the held item down on the floor in front of the player. Returns false when nothing
## is held.
func drop() -> bool:
	var item: Node3D = held_item()
	if item == null:
		return false
	_release(item, _drop_transform(item))
	item.physics_interpolation_mode = _held_interpolation
	item.reset_physics_interpolation()
	_held = null
	_held_id = 0
	held_item_changed.emit(null)
	return true


## True when [param node] is marked carriable by property or metadata.
static func is_carriable(node: Node) -> bool:
	if node == null:
		return false
	if CARRIABLE in node:
		var flag: Variant = node.get(CARRIABLE)
		if flag is bool and flag:
			return true
	var meta: Variant = node.get_meta(CARRIABLE, false)
	return meta is bool and meta


## The carriable prop root found walking up from [param from] (a hit collider), stopping
## at the stage root, or null.
static func carriable_root(from: Node) -> Node3D:
	var node: Node = from
	while node != null and node is not StageRoot:
		if node is Node3D and is_carriable(node):
			return node as Node3D
		node = node.get_parent()
	return null


func _release(item: Node3D, place: Transform3D) -> void:
	_set_carried(item, false)
	item.global_transform = place
	item.reset_physics_interpolation()


func _set_carried(item: Node3D, carried: bool) -> void:
	var bodies: Array[Node] = item.find_children("*", "PhysicsBody3D", true, false)
	if item is PhysicsBody3D:
		bodies.append(item)
	for found: Node in bodies:
		var physics_body: PhysicsBody3D = found as PhysicsBody3D
		if _body != null:
			if carried:
				_body.add_collision_exception_with(physics_body)
			else:
				_body.remove_collision_exception_with(physics_body)
		var rigid: RigidBody3D = physics_body as RigidBody3D
		if rigid != null:
			rigid.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			rigid.freeze = carried
			if not carried:
				rigid.linear_velocity = Vector3.ZERO
				rigid.angular_velocity = Vector3.ZERO


## On the floor [constant DROP_DISTANCE] in front of the player, facing the way the player
## faces; closer when a wall is in the way.
func _drop_transform(item: Node3D) -> Transform3D:
	var anchor: Node3D = _anchor if _anchor != null else item
	var facing: Vector3 = -anchor.global_basis.z
	facing.y = 0.0
	facing = facing.normalized() if not facing.is_zero_approx() else Vector3.FORWARD
	var origin: Vector3 = _body.global_position if _body != null else anchor.global_position
	var space: PhysicsDirectSpaceState3D = item.get_world_3d().direct_space_state
	var exclude: Array[RID] = _excluded_rids(item)
	var chest: Vector3 = origin + Vector3.UP * 1.0
	var reach: float = DROP_DISTANCE
	var ahead: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		chest, chest + facing * (DROP_DISTANCE + 0.25), DROP_MASK, exclude
	)
	var blocked: Dictionary = space.intersect_ray(ahead)
	if not blocked.is_empty():
		var wall: Vector3 = blocked["position"]
		reach = maxf(chest.distance_to(wall) - 0.25, 0.1)
	var above: Vector3 = chest + facing * reach
	var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		above, above + Vector3.DOWN * 3.0, DROP_MASK, exclude
	)
	var ground: Dictionary = space.intersect_ray(down)
	var spot: Vector3 = origin + facing * reach
	if not ground.is_empty():
		spot = ground["position"]
	return Transform3D(Basis.looking_at(facing), spot)


func _excluded_rids(item: Node3D) -> Array[RID]:
	var rids: Array[RID] = []
	for found: Node in item.find_children("*", "CollisionObject3D", true, false):
		rids.append((found as CollisionObject3D).get_rid())
	if item is CollisionObject3D:
		rids.append((item as CollisionObject3D).get_rid())
	if _body != null:
		rids.append(_body.get_rid())
	return rids
