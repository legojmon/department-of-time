class_name ExteriorRecords
extends RefCounted
## Small typed records the exterior layouts pass around.


## One kit piece at one place.
class Placement:
	extends RefCounted
	var piece: StringName
	var xform: Transform3D
	## Shown from this distance (0 = from the camera).
	var near: float = 0.0
	## Shown up to this distance (0 = no limit).
	var far: float = 0.0
	## Wants a twin under the mirror node (a reflection in the wet road).
	var mirrored: bool = true
	var casts_shadow: bool = true

	func _init(piece_name: StringName, where: Transform3D) -> void:
		piece = piece_name
		xform = where


## A roof that keeps rain off: a box (half size, yaw) or a disc (radius above zero).
class Roof:
	extends RefCounted
	var centre: Vector2
	var half: Vector2
	var yaw: float = 0.0
	var radius: float = 0.0
	var height: float = 0.0

	static func box(at: Vector2, half_size: Vector2, turn: float, top: float) -> Roof:
		var roof: Roof = Roof.new()
		roof.centre = at
		roof.half = half_size
		roof.yaw = turn
		roof.height = top
		return roof

	static func disc(at: Vector2, reach: float, top: float) -> Roof:
		var roof: Roof = Roof.new()
		roof.centre = at
		roof.radius = reach
		roof.height = top
		return roof


## A collision solid: a box (size, yaw) or an upright cylinder (radius above zero).
class Solid:
	extends RefCounted
	var centre: Vector3
	var size: Vector3
	var yaw: float = 0.0
	var radius: float = 0.0

	static func box(at: Vector3, extent: Vector3, turn: float = 0.0) -> Solid:
		var solid: Solid = Solid.new()
		solid.centre = at
		solid.size = extent
		solid.yaw = turn
		return solid

	static func post(at: Vector3, reach: float, tall: float) -> Solid:
		var solid: Solid = Solid.new()
		solid.centre = at
		solid.radius = reach
		solid.size = Vector3(reach * 2.0, tall, reach * 2.0)
		return solid
