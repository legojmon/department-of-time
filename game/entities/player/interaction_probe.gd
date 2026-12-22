class_name InteractionProbe
extends RayCast3D
## The aim ray from the eye (docs/design/12 section 3): finds the registered object the T-01
## can couple (up to 12 m, line of sight) and the usable thing within arm's reach (2 m).
##
## The ray hits the world and the interactable layer, so walls block it. It is refreshed on
## every physics tick; when the focus changes it emits [signal focus_changed] and
## [signal EventBus.focus_changed] once. A vessel that has no ledger record (its archetype is
## unknown) is not focused. The player's own collider is on the player layer, which the ray
## does not see.
##
## The item on the tool hook never reaches the middle of the view, so it is focused instead
## when the aim comes within [constant HELD_ITEM_CONE_DEGREES] of it (looking down at it)
## and nothing nearer is in the way.

## The focused vessel or interactable changed; either may be null.
signal focus_changed(vessel: TimeVessel, interactable: Interactable)

## Reach of the T-01, in metres.
const RANGE_M: float = 12.0
## Reach of the hands, in metres.
const INTERACT_RANGE_M: float = 2.0
## Physics layers 1 world and 3 interactable.
const MASK: int = 1 | 1 << 2
## How close to the held item the aim must come to focus it, in degrees.
const HELD_ITEM_CONE_DEGREES: float = 16.0

## The registered object under the aim, or null.
var focused_vessel: TimeVessel
## The usable thing under the aim within [constant INTERACT_RANGE_M], or null.
var focused_interactable: Interactable
## The item on the tool hook (set by the player), or null.
var held_item: Node3D

var _collider: Node
var _hit_position: Vector3 = Vector3.ZERO
var _hit_distance: float = INF


func _init() -> void:
	target_position = Vector3(0.0, 0.0, -RANGE_M)
	collision_mask = MASK
	collide_with_areas = false
	collide_with_bodies = true
	hit_from_inside = false


func _physics_process(_delta: float) -> void:
	refresh()


## Casts the ray now and updates the focus.
func refresh() -> void:
	if not is_inside_tree():
		return
	force_raycast_update()
	_collider = get_collider() as Node if is_colliding() else null
	if _collider != null:
		_hit_position = get_collision_point()
		_hit_distance = global_position.distance_to(_hit_position)
	else:
		_hit_position = to_global(target_position)
		_hit_distance = INF
	_aim_at_held_item()
	var vessel: TimeVessel = _vessel_for(_collider)
	var interactable: Interactable = null
	if _collider != null and _hit_distance <= INTERACT_RANGE_M:
		interactable = Interactable.find_for(_collider)
		if interactable != null and not interactable.enabled:
			interactable = null
	set_focus(vessel, interactable)


## Focuses the held item when the aim is close enough to it and nothing nearer is hit.
func _aim_at_held_item() -> void:
	if not is_instance_valid(held_item) or not held_item.is_inside_tree():
		return
	var centre: Vector3 = _item_centre(held_item)
	var to_item: Vector3 = centre - global_position
	var forward: Vector3 = (global_basis * target_position).normalized()
	if to_item.is_zero_approx() or forward.angle_to(to_item) > deg_to_rad(HELD_ITEM_CONE_DEGREES):
		return
	if _collider != null and _hit_distance < to_item.length() - 0.05:
		return
	_collider = held_item
	_hit_position = centre
	_hit_distance = to_item.length()


## Sets the focus directly (the ray normally does this) and announces a change.
func set_focus(vessel: TimeVessel, interactable: Interactable) -> void:
	var vessel_same: bool = _same(vessel, focused_vessel)
	var interactable_same: bool = _same(interactable, focused_interactable)
	focused_vessel = vessel
	focused_interactable = interactable
	if vessel_same and interactable_same:
		return
	focus_changed.emit(vessel, interactable)
	Events.focus_changed.emit(vessel, interactable)


## Where the ray hit, or its far end when it hit nothing.
func hit_position() -> Vector3:
	return _hit_position


## Distance from the eye to the hit, INF when nothing was hit.
func hit_distance() -> float:
	return _hit_distance


## The node the ray hit (a collider), or null.
func focused_collider() -> Node:
	return _collider if is_instance_valid(_collider) else null


## Middle of [param item]'s visible bounds, or its origin when it shows nothing.
static func _item_centre(item: Node3D) -> Vector3:
	var bounds: AABB = AABB()
	var found: bool = false
	for child: Node in item.find_children("*", "GeometryInstance3D", true, false):
		var visual: GeometryInstance3D = child as GeometryInstance3D
		var box: AABB = visual.global_transform * visual.get_aabb()
		bounds = box if not found else bounds.merge(box)
		found = true
	return bounds.get_center() if found else item.global_position


static func _vessel_for(collider: Node) -> TimeVessel:
	if collider == null:
		return null
	var vessel: TimeVessel = TimeVessel.find_for(collider)
	if vessel == null or vessel.state == null:
		return null
	return vessel


## True when [param a] and [param b] are the same live object, or both null.
static func _same(a: Object, b: Object) -> bool:
	return a == b and (a == null or is_instance_valid(a))
