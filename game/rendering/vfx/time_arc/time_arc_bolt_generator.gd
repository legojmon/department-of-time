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
## Share of the main strand next to the muzzle that no branch forks from, so the bolt leaves
## the crystal tip as one line. Short: branches leave the bolt everywhere, the stretch next
## to the muzzle included (the ribbon shader lays a bolt out evenly on the screen, so a fork
## near a first-person camera is no larger than one at the port).
const BRANCH_FREE_START: float = 0.07
## The first branch always forks within this share of the main strand from the muzzle.
const FIRST_BRANCH_WITHIN: float = 0.33
## Every midpoint moves by at least this share of its level's offset, so a strand never has
## a straight stretch where a kink was due.
const MIN_KINK: float = 0.5
## Share of the main strand next to the port that no branch forks from.
const BRANCH_FREE_END: float = 0.06
## No branch reaches further along the arc than this, or further back than 1 minus this.
const BRANCH_LIMIT: float = 0.97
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
	var amplitude: float = style.displacement * style.lateral_fit(length)
	var ends: Vector2 = Vector2(style.muzzle_taper, style.port_taper)
	var segments: int = 1 << style.main_levels
	var first: int = bolt.begin_strand(TimeArcBolt.Kind.MAIN, 1.0, _rng.randf(), segments + 1)
	var points: PackedVector3Array = bolt.points
	points[first] = Vector3.ZERO
	points[first + segments] = Vector3(1.0, 0.0, 0.0)
	_side_u = _AXIS_A
	_side_v = _AXIS_B
	_displace(points, first, segments, Vector2(amplitude, style.roughness), ends)
	bolt.taper(0, 1.0, 1.0)
	if k >= style.second_main_charge:
		_add_second_main(bolt, style, amplitude * style.second_main_stray, ends)
	_add_branches(bolt, style, length, k)
	_add_grips(bolt, style, length, k)


## Adds a thinner main strand that braids along the first: the first strand's points plus a
## wander of its own of at most [param stray] at the first level.
func _add_second_main(
	bolt: TimeArcBolt, style: TimeArcBoltStyle, stray: float, ends: Vector2
) -> void:
	var segments: int = bolt.strand_size[0] - 1
	var first: int = bolt.begin_strand(
		TimeArcBolt.Kind.MAIN, SECOND_MAIN_INTENSITY, _rng.randf(), segments + 1
	)
	if first < 0:
		return
	var points: PackedVector3Array = bolt.points
	points[first] = Vector3.ZERO
	points[first + segments] = Vector3.ZERO
	_side_u = _AXIS_A
	_side_v = _AXIS_B
	_displace(points, first, segments, Vector2(stray, 0.62), ends)
	var main_first: int = bolt.strand_first[0]
	for i: int in segments + 1:
		points[first + i] += points[main_first + i]
	bolt.taper(bolt.strand_count - 1, style.second_main_width, style.second_main_width)


func _add_branches(bolt: TimeArcBolt, style: TimeArcBoltStyle, length: float, k: float) -> void:
	var count_range: Vector2i = style.branches_for(k)
	var twig_range: Vector2i = style.twigs_for(k)
	var count: int = _rng.randi_range(count_range.x, count_range.y)
	var main_first: int = bolt.strand_first[0]
	var main_segments: int = bolt.strand_size[0] - 1
	var first_root: int = maxi(int(float(main_segments) * BRANCH_FREE_START), 1)
	var last_root: int = main_segments - maxi(int(float(main_segments) * BRANCH_FREE_END), 1)
	var max_share: float = style.max_branch_metres / length
	var points: PackedVector3Array = bolt.points
	var first_within: int = maxi(int(float(main_segments) * FIRST_BRANCH_WITHIN), first_root)
	for branch_number: int in count:
		# One branch per stretch of the strand, so they spread along its whole length; the
		# first stretch ends within FIRST_BRANCH_WITHIN of the muzzle.
		var from_root: int = first_root
		var to_root: int = first_within
		if branch_number > 0:
			var rest: float = float(last_root - first_within) / float(count - 1)
			from_root = first_within + 1 + int(rest * float(branch_number - 1))
			to_root = maxi(first_within + int(rest * float(branch_number)), from_root)
		var root_index: int = main_first + _rng.randi_range(from_root, mini(to_root, last_root))
		var tangent: Vector3 = (points[root_index + 1] - points[root_index - 1]).normalized()
		if _rng.randf() < style.backward_branches:
			tangent = -tangent
		var angle: float = deg_to_rad(_rng.randf_range(style.branch_angle.x, style.branch_angle.y))
		var share: float = minf(
			_rng.randf_range(style.branch_length.x, style.branch_length.y), max_share
		)
		var reach: Vector3 = _cone(tangent, angle) * share
		var tip_along: float = points[root_index].x + reach.x
		if tip_along > BRANCH_LIMIT or tip_along < 1.0 - BRANCH_LIMIT:
			# It would run on past the port and into the target, or back past the muzzle and
			# into the tool: fork the other way instead.
			reach.x = -reach.x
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
		var look: Vector3 = Vector3(GRIP_WIDTH, _rng.randf_range(0.6, 0.95), 0.16)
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
	_displace(points, first, segments, Vector2(look.z * span, 0.55), Vector2.ZERO)
	var strand: int = bolt.strand_count - 1
	bolt.taper(strand, look.x, look.x * TIP_WIDTH)
	return strand


## Midpoint displacement of the [param segments] + 1 points from [param first] on: the end
## points stay, every midpoint moves sideways by [constant MIN_KINK] to 1 times the current
## offset, and the offset shrinks each level. [param rough] is (first offset, factor per
## level). [param ends] is the share of the strand, from its start (x) and before its end
## (y), over which the offsets fade in and out; 0 means no fade.
func _displace(
	points: PackedVector3Array, first: int, segments: int, rough: Vector2, ends: Vector2
) -> void:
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
			var along: float = float(i - first) / float(segments)
			var reach: float = offset
			if ends.x > 0.0:
				reach *= smoothstep(0.0, ends.x, along)
			if ends.y > 0.0:
				reach *= smoothstep(0.0, ends.y, 1.0 - along)
			# A direction and a size, not two independent offsets: those are near zero too
			# often, and a midpoint that does not move leaves a straight stretch.
			var turn: float = rng.randf() * TAU
			var size: float = reach * rng.randf_range(MIN_KINK, 1.0)
			points[i] = (
				(points[i - half] + points[i + half]) * 0.5
				+ side_u * (cos(turn) * size)
				+ side_v * (sin(turn) * size)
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
