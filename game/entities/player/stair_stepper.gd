class_name StairStepper
## Lets a [CharacterBody3D] walk up and down steps and kerbs no taller than a limit, which
## [method CharacterBody3D.move_and_slide] does not do by itself.
##
## Before the body moves, [method step_up] tests the tick's horizontal motion. When a steep
## surface blocks it, it tests the same motion from higher up, then down again: if that lands
## on walkable ground at most the limit above the feet, the body is raised onto it and the
## slide carries it forward. Ramps (walkable blockers) and tall walls are left alone. The
## caller smooths the camera over the sudden rise.
##
## The landing is probed at least [constant PROBE_M] ahead. A body pressed against a riser
## moves only millimetres a tick, and the rounded rim of its collider would land on the
## step's edge, which reads as a wall; probing further puts the rim's flat bottom on the
## tread. The body is then moved forward by the difference, so it ends the tick where the
## probe landed.
##
## Going down, the floor snap usually keeps the body on each lower tread. It fails when the
## body leaves an upper tread over a rounded edge (box colliders have rounded edges), which
## reads as a wall: [method step_down] then probes the same distance ahead and lowers the
## body onto the tread below instead of letting it fall past it.

## Climbs less than this are ignored, in metres.
const MIN_CLIMB: float = 0.004
## Shortest distance ahead at which the landing is probed, in metres.
const PROBE_M: float = 0.06

## Query objects, made once: the stepper runs on every physics tick the player walks.
static var _parameters: PhysicsTestMotionParameters3D
static var _result: PhysicsTestMotionResult3D


## Raises [param body] onto the step in the way of [param motion] (the horizontal distance it
## is about to travel this tick) when that step is at most [param max_height] high. Returns
## the height climbed, 0 when it did not step.
static func step_up(body: CharacterBody3D, motion: Vector3, max_height: float) -> float:
	var flat: Vector3 = Vector3(motion.x, 0.0, motion.z)
	if flat.length() < 0.0005 or max_height <= 0.0 or not _blocked_by_steep(body, flat):
		return 0.0
	var probe: Vector3 = flat.normalized() * maxf(flat.length(), PROBE_M)
	var climb: float = _landing_height(body, probe, max_height)
	if climb < MIN_CLIMB or climb > max_height + 0.001:
		return 0.0
	# The slide that follows covers [param motion]; the rest of the probe is covered here.
	body.global_position += Vector3.UP * climb + probe - flat
	return climb


## Lowers [param body], which just left the floor while walking by [param motion], onto
## walkable ground at most [param max_height] below a little ahead. Returns the height
## dropped, 0 when there is no such ground (a real ledge: the body falls).
static func step_down(body: CharacterBody3D, motion: Vector3, max_height: float) -> float:
	var flat: Vector3 = Vector3(motion.x, 0.0, motion.z)
	if flat.length() < 0.0005 or max_height <= 0.0:
		return 0.0
	var result: PhysicsTestMotionResult3D = _shared_result()
	var ahead: Transform3D = body.global_transform
	var probe: Vector3 = flat.normalized() * PROBE_M
	if _test(body, ahead, probe, result):
		return 0.0
	ahead.origin += probe
	var walkable: bool = (
		_test(body, ahead, Vector3.DOWN * (max_height + 0.02), result)
		and result.get_collision_normal().angle_to(Vector3.UP) <= body.floor_max_angle
	)
	var drop: float = -result.get_travel().y if walkable else 0.0
	if drop < MIN_CLIMB or drop > max_height + 0.02:
		return 0.0
	body.global_position = ahead.origin + result.get_travel()
	body.apply_floor_snap()
	return drop


## True when moving [param body] by [param flat] hits a surface too steep to walk.
static func _blocked_by_steep(body: CharacterBody3D, flat: Vector3) -> bool:
	var result: PhysicsTestMotionResult3D = _shared_result()
	if not _test(body, body.global_transform, flat, result):
		return false
	return result.get_collision_normal().angle_to(Vector3.UP) > body.floor_max_angle


## Height above the feet of walkable ground reached by rising up to [param max_height],
## moving [param flat] and coming down again; -1 when there is none.
static func _landing_height(body: CharacterBody3D, flat: Vector3, max_height: float) -> float:
	var start: Transform3D = body.global_transform
	var result: PhysicsTestMotionResult3D = _shared_result()
	var raised: Transform3D = start
	raised.origin += Vector3.UP * max_height
	if _test(body, start, Vector3.UP * max_height, result):
		raised.origin = start.origin + result.get_travel()
	var ahead: Transform3D = raised
	ahead.origin += flat
	if _test(body, raised, flat, result):
		if result.get_travel().length() < flat.length() * 0.25:
			return -1.0
		ahead.origin = raised.origin + result.get_travel()
	var walkable: bool = (
		_test(body, ahead, Vector3.DOWN * (max_height + 0.02), result)
		and result.get_collision_normal().angle_to(Vector3.UP) <= body.floor_max_angle
	)
	if not walkable:
		return -1.0
	return ahead.origin.y + result.get_travel().y - start.origin.y


static func _shared_result() -> PhysicsTestMotionResult3D:
	if _result == null:
		_result = PhysicsTestMotionResult3D.new()
	return _result


static func _test(
	body: CharacterBody3D, from: Transform3D, motion: Vector3, result: PhysicsTestMotionResult3D
) -> bool:
	if _parameters == null:
		_parameters = PhysicsTestMotionParameters3D.new()
	var parameters: PhysicsTestMotionParameters3D = _parameters
	parameters.from = from
	parameters.motion = motion
	parameters.margin = body.safe_margin
	parameters.recovery_as_collision = false
	return PhysicsServer3D.body_test_motion(body.get_rid(), parameters, result)
