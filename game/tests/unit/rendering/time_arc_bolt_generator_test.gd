extends GdUnitTestSuite
## Unit tests for TimeArcBoltGenerator, TimeArcBolt and TimeArcBoltStyle: the shape of a bolt.

const SEEDS: int = 48
const LENGTHS: Array[float] = [0.4, 3.0, 9.0]

var _generator: TimeArcBoltGenerator = TimeArcBoltGenerator.new()
var _style: TimeArcBoltStyle = TimeArcBoltStyle.new()


func _bolt(bolt_seed: int, length: float, charge: float) -> TimeArcBolt:
	var bolt: TimeArcBolt = TimeArcBolt.new()
	_generator.generate(bolt, _style, bolt_seed, length, charge)
	return bolt


func test_default_style_is_valid_and_fits_the_buffers() -> void:
	assert_array(_style.validate()).is_empty()
	assert_int(_style.worst_case_points()).is_less_equal(TimeArcBolt.MAX_POINTS)
	assert_int(_style.worst_case_strands()).is_less_equal(TimeArcBolt.MAX_STRANDS)


func test_validate_reports_a_bad_range() -> void:
	var broken: TimeArcBoltStyle = TimeArcBoltStyle.new()
	broken.held_branches = Vector2i(5, 2)
	broken.reference_metres = 0.0
	assert_int(broken.validate().size()).is_equal(2)


func test_main_strand_ends_exactly_on_the_muzzle_and_the_port() -> void:
	for bolt_seed: int in SEEDS:
		for charge: float in [0.0, 1.0]:
			var bolt: TimeArcBolt = _bolt(bolt_seed, 3.0, charge)
			var last: int = bolt.strand_size[0] - 1
			assert_int(bolt.strand_kind[0]).is_equal(TimeArcBolt.Kind.MAIN)
			assert_vector(bolt.strand_point(0, 0)).is_equal(Vector3.ZERO)
			assert_vector(bolt.strand_point(0, last)).is_equal(Vector3(1.0, 0.0, 0.0))


func test_endpoints_in_the_world_are_the_two_nodes() -> void:
	var from: Vector3 = Vector3(0.4, 1.2, -0.3)
	var to: Vector3 = Vector3(-2.5, 0.6, -4.0)
	var bolt: TimeArcBolt = _bolt(7, from.distance_to(to), 0.0)
	var last: int = bolt.strand_size[0] - 1
	assert_vector(TimeArcBolt.to_world(bolt.strand_point(0, 0), from, to)).is_equal_approx(
		from, Vector3.ONE * 1e-5
	)
	assert_vector(TimeArcBolt.to_world(bolt.strand_point(0, last), from, to)).is_equal_approx(
		to, Vector3.ONE * 1e-5
	)


func test_segment_and_point_counts_stay_in_bounds() -> void:
	var main_segments: int = 1 << _style.main_levels
	for bolt_seed: int in SEEDS:
		for length: float in LENGTHS:
			for charge: float in [0.0, 0.5, 1.0]:
				var bolt: TimeArcBolt = _bolt(bolt_seed, length, charge)
				assert_int(bolt.strand_size[0] - 1).is_equal(main_segments)
				assert_int(bolt.point_count).is_between(main_segments + 1, TimeArcBolt.MAX_POINTS)
				assert_int(bolt.point_count).is_less_equal(_style.worst_case_points())
				assert_int(bolt.strand_count).is_between(1, _style.worst_case_strands())
				var counted: int = 0
				for strand: int in bolt.strand_count:
					assert_int(bolt.strand_first[strand]).is_equal(counted)
					assert_int(bolt.strand_size[strand]).is_greater_equal(2)
					counted += bolt.strand_size[strand]
				assert_int(counted).is_equal(bolt.point_count)


func test_branch_twig_and_grip_counts_stay_in_bounds() -> void:
	for bolt_seed: int in SEEDS:
		for length: float in LENGTHS:
			var held: TimeArcBolt = _bolt(bolt_seed, length, 0.0)
			var held_branches: int = held.count_kind(TimeArcBolt.Kind.BRANCH)
			assert_int(held_branches).is_between(_style.held_branches.x, _style.held_branches.y)
			# The brief: two to four tendrils while held.
			assert_int(held_branches).is_between(2, 4)
			assert_int(held.count_kind(TimeArcBolt.Kind.MAIN)).is_equal(1)
			assert_int(held.count_kind(TimeArcBolt.Kind.TWIG)).is_between(
				0, held_branches * _style.held_twigs.y
			)
			assert_int(held.count_kind(TimeArcBolt.Kind.GRIP)).is_between(
				_style.held_grips.x + _style.muzzle_grips.x,
				_style.held_grips.y + _style.muzzle_grips.y
			)
			var transfer: TimeArcBolt = _bolt(bolt_seed, length, 1.0)
			var transfer_branches: int = transfer.count_kind(TimeArcBolt.Kind.BRANCH)
			assert_int(transfer_branches).is_between(
				_style.transfer_branches.x, _style.transfer_branches.y
			)
			assert_int(transfer_branches).is_greater(held_branches)
			assert_int(transfer.count_kind(TimeArcBolt.Kind.MAIN)).is_equal(2)
			assert_int(transfer.count_kind(TimeArcBolt.Kind.TWIG)).is_between(
				transfer_branches * _style.transfer_twigs.x,
				transfer_branches * _style.transfer_twigs.y
			)


func test_same_seed_gives_the_same_bolt() -> void:
	var other: TimeArcBoltGenerator = TimeArcBoltGenerator.new()
	for bolt_seed: int in [0, 1, 99, 0x7A3C1005]:
		var first: TimeArcBolt = _bolt(bolt_seed, 3.0, 1.0)
		# A different bolt in between must leave no trace in the generator.
		_bolt(bolt_seed + 1, 5.0, 0.0)
		var again: TimeArcBolt = TimeArcBolt.new()
		other.generate(again, _style, bolt_seed, 3.0, 1.0)
		assert_int(again.point_count).is_equal(first.point_count)
		assert_int(again.strand_count).is_equal(first.strand_count)
		assert_bool(again.points == first.points).is_true()
		assert_bool(again.widths == first.widths).is_true()
		assert_bool(again.strand_kind == first.strand_kind).is_true()
		assert_bool(again.strand_intensity == first.strand_intensity).is_true()


func test_different_seeds_give_different_bolts() -> void:
	var first: TimeArcBolt = _bolt(1, 3.0, 0.0)
	var second: TimeArcBolt = _bolt(2, 3.0, 0.0)
	@warning_ignore("integer_division")
	var middle: int = first.strand_size[0] / 2
	assert_vector(first.strand_point(0, middle)).is_not_equal(second.strand_point(0, middle))


func test_bolt_is_jagged_but_stays_near_the_axis() -> void:
	for bolt_seed: int in SEEDS:
		var bolt: TimeArcBolt = _bolt(bolt_seed, 3.0, 0.0)
		var off_axis: float = 0.0
		for index: int in bolt.strand_size[0]:
			var point: Vector3 = bolt.strand_point(0, index)
			off_axis = maxf(off_axis, Vector2(point.y, point.z).length())
			assert_float(point.x).is_between(0.0, 1.0)
		# Never a flat line, never a tangle.
		assert_float(off_axis).is_between(0.01, 0.35)
		assert_float(bolt.lateral_extent()).is_less(0.6)


func test_main_strand_kinks_at_every_point_along_its_whole_length() -> void:
	# The finest level moves every other point off the line between its neighbours by at
	# least MIN_KINK of that level's offset, so no stretch of the strand runs straight; the
	# offsets only fade inside the short tapers at the muzzle and the port.
	var segments: int = 1 << _style.main_levels
	var finest: float = _style.displacement * pow(_style.roughness, float(_style.main_levels - 1))
	for bolt_seed: int in SEEDS:
		var bolt: TimeArcBolt = _bolt(bolt_seed, 3.0, 0.0)
		for index: int in range(1, segments, 2):
			var along: float = float(index) / float(segments)
			if along < _style.muzzle_taper or along > 1.0 - _style.port_taper:
				continue
			var chord: Vector3 = (
				(bolt.strand_point(0, index - 1) + bolt.strand_point(0, index + 1)) * 0.5
			)
			var kink: float = bolt.strand_point(0, index).distance_to(chord)
			assert_float(kink).is_greater_equal(finest * TimeArcBoltGenerator.MIN_KINK * 0.999)
			assert_float(kink).is_less_equal(finest * 1.001)
	assert_float(_style.muzzle_taper).is_less_equal(0.15)
	assert_float(_style.port_taper).is_less_equal(0.15)


func test_branches_spread_along_the_strand_and_one_forks_near_the_muzzle() -> void:
	for charge: float in [0.0, 1.0]:
		for bolt_seed: int in SEEDS:
			var bolt: TimeArcBolt = _bolt(bolt_seed, 3.0, charge)
			var nearest: float = INF
			var furthest: float = 0.0
			for strand: int in bolt.strand_count:
				if bolt.strand_kind[strand] != TimeArcBolt.Kind.BRANCH:
					continue
				var root: float = bolt.strand_point(strand, 0).x
				nearest = minf(nearest, root)
				furthest = maxf(furthest, root)
			assert_float(nearest).is_between(
				TimeArcBoltGenerator.BRANCH_FREE_START - 0.04,
				TimeArcBoltGenerator.FIRST_BRANCH_WITHIN + 1e-4
			)
			assert_float(furthest).is_greater(0.5)
			assert_float(furthest).is_less_equal(1.0 - TimeArcBoltGenerator.BRANCH_FREE_END + 0.04)


func test_sideways_wander_is_capped_in_metres_on_long_arcs() -> void:
	for bolt_seed: int in 16:
		var bolt: TimeArcBolt = _bolt(bolt_seed, 12.0, 0.0)
		for index: int in bolt.strand_size[0]:
			var point: Vector3 = bolt.strand_point(0, index)
			# Each axis moves by less than the sum of every level's offset.
			var metres: float = Vector2(point.y, point.z).length() * 12.0
			var sum_of_levels: float = _style.max_displacement_metres / (1.0 - _style.roughness)
			assert_float(metres).is_less(sum_of_levels * sqrt(2.0))


func test_widths_close_every_strand_and_stay_in_range() -> void:
	for bolt_seed: int in 16:
		var bolt: TimeArcBolt = _bolt(bolt_seed, 3.0, 1.0)
		for strand: int in bolt.strand_count:
			var first: int = bolt.strand_first[strand]
			var last: int = first + bolt.strand_size[strand] - 1
			assert_float(bolt.widths[first]).is_equal(0.0)
			assert_float(bolt.widths[last]).is_equal(0.0)
			for index: int in range(first + 1, last):
				assert_float(bolt.widths[index]).is_between(0.01, 1.0)
			assert_float(bolt.strand_intensity[strand]).is_between(0.05, 1.0)


func test_side_strands_start_on_another_strand() -> void:
	for bolt_seed: int in 16:
		var bolt: TimeArcBolt = _bolt(bolt_seed, 3.0, 1.0)
		for strand: int in range(1, bolt.strand_count):
			if bolt.strand_kind[strand] == TimeArcBolt.Kind.MAIN:
				continue
			var root: Vector3 = bolt.strand_point(strand, 0)
			var nearest: float = INF
			for index: int in bolt.strand_first[strand]:
				nearest = minf(nearest, bolt.points[index].distance_to(root))
			assert_float(nearest).is_less(1e-5)


func test_begin_strand_refuses_what_does_not_fit() -> void:
	var bolt: TimeArcBolt = TimeArcBolt.new()
	var whole: int = bolt.begin_strand(TimeArcBolt.Kind.MAIN, 1.0, 0.0, TimeArcBolt.MAX_POINTS)
	assert_int(whole).is_equal(0)
	assert_int(bolt.begin_strand(TimeArcBolt.Kind.BRANCH, 1.0, 0.0, 2)).is_equal(-1)
	assert_int(bolt.point_count).is_equal(TimeArcBolt.MAX_POINTS)
	assert_int(bolt.strand_count).is_equal(1)
	bolt.clear()
	assert_int(bolt.point_count).is_equal(0)
	assert_int(bolt.strand_count).is_equal(0)


func test_frame_basis_is_orthonormal_for_any_direction() -> void:
	var directions: Array[Vector3] = [
		Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3(1.0, 2.0, -3.0)
	]
	for direction: Vector3 in directions:
		var frame: Basis = TimeArcBolt.frame_basis(Vector3.ZERO, direction)
		assert_vector(frame.x).is_equal_approx(direction.normalized(), Vector3.ONE * 1e-5)
		assert_float(frame.x.dot(frame.y)).is_equal_approx(0.0, 1e-5)
		assert_float(frame.x.dot(frame.z)).is_equal_approx(0.0, 1e-5)
		assert_float(frame.y.dot(frame.z)).is_equal_approx(0.0, 1e-5)
		assert_float(frame.y.length()).is_equal_approx(1.0, 1e-5)
		assert_float(frame.z.length()).is_equal_approx(1.0, 1e-5)
	# The same point twice still gives a usable frame.
	assert_bool(TimeArcBolt.frame_transform(Vector3.ONE, Vector3.ONE).is_finite()).is_true()
