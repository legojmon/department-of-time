class_name TimeArcBoltGenerator
extends RefCounted
## Builds the shape of a [TimeArcBolt] by midpoint displacement: a jagged main strand from the
## muzzle to the port, branches that fork off it and die out in the air, twigs off the
## branches, and short grips splaying around the port and the muzzle.
##
## The same seed, style, length and charge always give the same bolt, on every machine
## ([RandomNumberGenerator] is PCG32), so tests can check geometry and a capture can be
## reproduced. Nothing is allocated: the points go straight into the bolt's buffers.

## Brightness of the second main strand.
const SECOND_MAIN_INTENSITY: float = 0.7
## Share of the main strand, from each end, that no branch forks from.
const BRANCH_FREE_ENDS: float = 0.1
## Width of a strand's tip as a share of the width at its root.
const TIP_WIDTH: float = 0.3
## Width of a twig as a share of the width of its branch.
const TWIG_WIDTH: float = 0.6
## Width of a grip as a share of the main strand.
const GRIP_WIDTH: float = 0.45

const _AXIS_A: Vector3 = Vector3(0.0, 1.0, 0.0)
const _AXIS_B: Vector3 = Vector3(0.0, 0.0, 1.0)

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## The two axes [method _displace] pushes points along.
var _side_u: Vector3 = _AXIS_A
var _side_v: Vector3 = _AXIS_B


## Replaces the contents of [param bolt] with a new bolt for an arc [param length_m] metres
## long. [param charge] is 0 while the arc is only held and 1 at full transfer: it adds the
## second main strand, branches, twigs and grips as [param style] says.
func generate(
	bolt: TimeArcBolt, style: TimeArcBoltStyle, bolt_seed: int, length_m: float, charge: float
) -> void:
	bolt.clear()
	_rng.seed = bolt_seed
	var length: float = maxf(length_m, 0.05)
	var k: float = clampf(charge, 0.0, 1.0)
	var levels: int = style.main_levels_for(length)
	var amplitude: float = minf(style.displacement, style.max_displacement_metres / length)
	_add_main(bolt, levels, Vector2(amplitude, style.roughness), Vector2(1.0, 1.0))
	if k >= style.second_main_charge:
		_add_main(
			bolt,
			levels,
			Vector2(amplitude * 0.8, style.roughness),
			Vector2(style.second_main_width, SECOND_MAIN_INTENSITY)
		)
	_add_branches(bolt, style, length, k)
	_add_grips(bolt, style, length, k)


## Adds a strand from (0, 0, 0) to (1, 0, 0) with 2^[param levels] segments. [param rough] is
## (first offset, roughness); [param look] is (width, intensity).
func _add_main(bolt: TimeArcBolt, levels: int, rough: Vector2, look: Vector2) -> void:
	var segments: int = 1 << levels
	var first: int = bolt.begin_strand(TimeArcBolt.Kind.MAIN, look.y, _rng.randf(), segments + 1)
	if first < 0:
		return
	var points: PackedVector3Array = bolt.points
	points[first] = Vector3.ZERO
	points[first + segments] = Vector3(1.0, 0.0, 0.0)
	_side_u = _AXIS_A
	_side_v = _AXIS_B
	_displace(points, first, segments, rough)
	bolt.taper(bolt.strand_count - 1, look.x, look.x)


func _add_branches(bolt: TimeArcBolt, style: TimeArcBoltStyle, length: float, k: float) -> void:
	var count_range: Vector2i = style.branches_for(k)
	var twig_range: Vector2i = style.twigs_for(k)
	var count: int = _rng.randi_range(count_range.x, count_range.y)
	var main_first: int = bolt.strand_first[0]
	var main_segments: int = bolt.strand_size[0] - 1
	var margin: int = maxi(int(float(main_segments) * BRANCH_FREE_ENDS), 1)
	var max_share: float = style.max_branch_metres / length
	var points: PackedVector3Array = bolt.points
	for _branch: int in count:
		var root_index: int = main_first + _rng.randi_range(margin, main_segments - margin)
		var tangent: Vector3 = (points[root_index + 1] - points[root_index - 1]).normalized()
		if _rng.randf() < style.backward_branches:
			tangent = -tangent
		var angle: float = deg_to_rad(_rng.randf_range(style.branch_angle.x, style.branch_angle.y))
		var share: float = minf(
			_rng.randf_range(style.branch_length.x, style.branch_length.y), max_share
		)
		var reach: Vector3 = _cone(tangent, angle) * share
		var intensity: float = _rng.randf_range(0.55, 0.9)
		var branch: int = _add_fork(
			bolt,
			TimeArcBolt.Kind.BRANCH,
			points[root_index],
			reach,
			style.branch_levels,
			Vector3(style.branch_width, intensity, style.branch_displacement)
		)
		if branch < 0:
			return
		var twigs: int = _rng.randi_range(twig_range.x, twig_range.y)
		for _twig: int in twigs:
			_add_twig(bolt, style, branch, reach)


## Adds a twig that forks off the middle of strand [param branch], whose root-to-tip vector
## is [param branch_reach].
func _add_twig(
	bolt: TimeArcBolt, style: TimeArcBoltStyle, branch: int, branch_reach: Vector3
) -> void:
	var points: PackedVector3Array = bolt.points
	var segments: int = bolt.strand_size[branch] - 1
	var index: int = bolt.strand_first[branch] + _rng.randi_range(1, maxi(segments - 1, 1))
	var angle: float = deg_to_rad(_rng.randf_range(25.0, 60.0))
	var share: float = branch_reach.length() * _rng.randf_range(0.3, 0.55)
	var reach: Vector3 = _cone(branch_reach.normalized(), angle) * share
	var look: Vector3 = Vector3(
		style.branch_width * TWIG_WIDTH, _rng.randf_range(0.4, 0.75), style.branch_displacement
	)
	_add_fork(bolt, TimeArcBolt.Kind.TWIG, points[index], reach, style.twig_levels(), look)


func _add_grips(bolt: TimeArcBolt, style: TimeArcBoltStyle, length: float, k: float) -> void:
	var port_range: Vector2i = style.grips_for(k)
	var levels: int = style.twig_levels()
	var port: Vector3 = Vector3(1.0, 0.0, 0.0)
	for _grip: int in _rng.randi_range(port_range.x, port_range.y):
		# Mostly sideways and a little back along the arc: the tendril crawls over the surface
		# around the port instead of diving into it.
		var dir: Vector3 = _around_axis(_rng.randf_range(-0.45, 0.1))
		var metres: float = _rng.randf_range(style.grip_metres.x, style.grip_metres.y)
		var look: Vector3 = Vector3(GRIP_WIDTH, _rng.randf_range(0.6, 0.95), 0.3)
		if _add_fork(bolt, TimeArcBolt.Kind.GRIP, port, dir * (metres / length), levels, look) < 0:
			return
	for _grip: int in _rng.randi_range(style.muzzle_grips.x, style.muzzle_grips.y):
		var dir: Vector3 = _around_axis(_rng.randf_range(0.15, 0.7))
		var metres: float = _rng.randf_range(style.muzzle_grip_metres.x, style.muzzle_grip_metres.y)
		var look: Vector3 = Vector3(GRIP_WIDTH, _rng.randf_range(0.6, 0.95), 0.3)
		var reach: Vector3 = dir * (metres / length)
		if _add_fork(bolt, TimeArcBolt.Kind.GRIP, Vector3.ZERO, reach, 1, look) < 0:
			return


## Adds a strand from [param root] to [param root] + [param reach] with 2^[param levels]
## segments. [param look] is (root width, intensity, first offset as a share of the strand's
## length). Returns the strand's number, or -1 when the bolt is full.
func _add_fork(
	bolt: TimeArcBolt,
	kind: TimeArcBolt.Kind,
	root: Vector3,
	reach: Vector3,
	levels: int,
	look: Vector3
) -> int:
	var segments: int = 1 << levels
	var first: int = bolt.begin_strand(kind, look.y, _rng.randf(), segments + 1)
	if first < 0:
		return -1
	var points: PackedVector3Array = bolt.points
	points[first] = root
	points[first + segments] = root + reach
	var span: float = reach.length()
	if span > TimeArcBolt.MIN_LENGTH:
		_side_u = _perpendicular(reach / span)
		_side_v = (reach / span).cross(_side_u)
	_displace(points, first, segments, Vector2(look.z * span, 0.55))
	var strand: int = bolt.strand_count - 1
	bolt.taper(strand, look.x, look.x * TIP_WIDTH)
	return strand


## Midpoint displacement of the [param segments] + 1 points from [param first] on: the end
## points stay, every midpoint moves sideways by up to the current offset, and the offset
## shrinks each level. [param rough] is (first offset, factor per level).
func _displace(points: PackedVector3Array, first: int, segments: int, rough: Vector2) -> void:
	var rng: RandomNumberGenerator = _rng
	var side_u: Vector3 = _side_u
	var side_v: Vector3 = _side_v
	var offset: float = rough.x
	var last: int = first + segments
	var step: int = segments
	while step > 1:
		var half: int = step >> 1
		var i: int = first + half
		while i < last:
			points[i] = (
				(points[i - half] + points[i + half]) * 0.5
				+ side_u * rng.randf_range(-offset, offset)
				+ side_v * rng.randf_range(-offset, offset)
			)
			i += step
		offset *= rough.y
		step = half


## A random unit vector [param angle] radians away from the unit vector [param axis].
func _cone(axis: Vector3, angle: float) -> Vector3:
	var side_u: Vector3 = _perpendicular(axis)
	var side_v: Vector3 = axis.cross(side_u)
	var turn: float = _rng.randf() * TAU
	return axis * cos(angle) + (side_u * cos(turn) + side_v * sin(turn)) * sin(angle)


## A random unit vector whose component along the arc is [param along] (-1..1).
func _around_axis(along: float) -> Vector3:
	var turn: float = _rng.randf() * TAU
	var radius: float = sqrt(maxf(1.0 - along * along, 0.0))
	return Vector3(along, cos(turn) * radius, sin(turn) * radius)


static func _perpendicular(axis: Vector3) -> Vector3:
	var up_hint: Vector3 = Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP
	return axis.cross(up_hint).normalized()
