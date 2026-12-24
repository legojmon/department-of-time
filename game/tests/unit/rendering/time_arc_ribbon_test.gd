extends GdUnitTestSuite
## Unit tests for TimeArcRibbon and TimeArcBoltPool: the bolt as vertex data.

var _generator: TimeArcBoltGenerator = TimeArcBoltGenerator.new()
var _style: TimeArcBoltStyle = TimeArcBoltStyle.new()


func _encoded(bolt: TimeArcBolt) -> Array[PackedByteArray]:
	var positions: PackedByteArray = PackedByteArray()
	positions.resize(TimeArcRibbon.VERTEX_BUFFER_BYTES)
	var attributes: PackedByteArray = PackedByteArray()
	attributes.resize(TimeArcRibbon.ATTRIBUTE_BUFFER_BYTES)
	TimeArcRibbon.encode(bolt, positions, attributes)
	return [positions, attributes]


func test_mesh_is_one_surface_with_the_layout_the_encoder_writes() -> void:
	var ribbon: TimeArcRibbon = TimeArcRibbon.new()
	assert_int(ribbon.mesh.get_surface_count()).is_equal(1)
	assert_int(ribbon.mesh.surface_get_array_len(0)).is_equal(TimeArcRibbon.VERTICES)
	assert_int(ribbon.mesh.surface_get_array_index_len(0)).is_equal(TimeArcRibbon.INDICES)
	assert_bool(ribbon.layout_matches_mesh()).is_true()
	assert_object(ribbon.mesh.surface_get_material(0)).is_null()
	assert_bool(ribbon.mesh.custom_aabb.has_volume()).is_true()


func test_each_point_becomes_two_vertices_at_the_point() -> void:
	var bolt: TimeArcBolt = TimeArcBolt.new()
	_generator.generate(bolt, _style, 21, 3.0, 1.0)
	var buffers: Array[PackedByteArray] = _encoded(bolt)
	for point: int in bolt.point_count:
		for twin: int in 2:
			var vertex: int = point * 2 + twin
			assert_vector(TimeArcRibbon.decode_position(buffers[0], vertex)).is_equal_approx(
				bolt.points[point], Vector3.ONE * 1e-6
			)
			var custom: Vector4 = TimeArcRibbon.decode_custom(buffers[1], vertex)
			assert_float(custom.w).is_equal_approx(bolt.widths[point], 1e-6)
			assert_float(Vector3(custom.x, custom.y, custom.z).length()).is_equal_approx(1.0, 1e-4)


func test_strand_values_are_packed_per_vertex() -> void:
	var bolt: TimeArcBolt = TimeArcBolt.new()
	_generator.generate(bolt, _style, 22, 3.0, 1.0)
	var buffers: Array[PackedByteArray] = _encoded(bolt)
	for strand: int in bolt.strand_count:
		var packed: int = TimeArcRibbon.decode_strand(buffers[1], bolt.strand_first[strand] * 2)
		assert_int((packed >> 16) & 0xFF).is_equal(bolt.strand_kind[strand] * 85)
		assert_int(packed & 0xFF).is_equal(roundi(bolt.strand_intensity[strand] * 255.0))
	assert_int(TimeArcRibbon.pack_strand(1.0, 0.0, TimeArcBolt.Kind.GRIP)).is_equal(0xFFFF00FF)
	assert_int(TimeArcRibbon.pack_strand(2.0, -1.0, TimeArcBolt.Kind.MAIN)).is_equal(0xFF0000FF)


func test_vertices_past_the_bolt_have_no_width() -> void:
	var big: TimeArcBolt = TimeArcBolt.new()
	_generator.generate(big, _style, 23, 3.0, 1.0)
	var small: TimeArcBolt = TimeArcBolt.new()
	_generator.generate(small, _style, 24, 3.0, 0.0)
	assert_int(small.point_count).is_less(big.point_count)
	var positions: PackedByteArray = PackedByteArray()
	positions.resize(TimeArcRibbon.VERTEX_BUFFER_BYTES)
	var attributes: PackedByteArray = PackedByteArray()
	attributes.resize(TimeArcRibbon.ATTRIBUTE_BUFFER_BYTES)
	# The small bolt overwrites the big one in the same buffers: nothing of the big one may
	# stay visible.
	TimeArcRibbon.encode(big, positions, attributes)
	TimeArcRibbon.encode(small, positions, attributes)
	for vertex: int in range(small.point_count * 2, TimeArcRibbon.VERTICES):
		assert_float(TimeArcRibbon.decode_custom(attributes, vertex).w).is_equal(0.0)


func test_strands_are_not_joined_by_visible_triangles() -> void:
	var bolt: TimeArcBolt = TimeArcBolt.new()
	_generator.generate(bolt, _style, 25, 3.0, 1.0)
	var buffers: Array[PackedByteArray] = _encoded(bolt)
	# The index buffer joins every point to the next; where one strand ends and the next
	# starts both ends have width 0, so that quad is never drawn.
	for strand: int in bolt.strand_count - 1:
		var last: int = bolt.strand_first[strand] + bolt.strand_size[strand] - 1
		assert_float(TimeArcRibbon.decode_custom(buffers[1], last * 2).w).is_equal(0.0)
		assert_float(TimeArcRibbon.decode_custom(buffers[1], (last + 1) * 2).w).is_equal(0.0)


func test_write_and_show_encoded_upload_without_errors() -> void:
	var ribbon: TimeArcRibbon = TimeArcRibbon.new()
	var bolt: TimeArcBolt = TimeArcBolt.new()
	_generator.generate(bolt, _style, 26, 3.0, 0.0)
	var errors: int = Log.engine_error_count()
	ribbon.write(bolt)
	var pool: TimeArcBoltPool = TimeArcBoltPool.for_style(null)
	ribbon.show_encoded(pool.positions_of(true, 3), pool.attributes_of(true, 3))
	assert_int(Log.engine_error_count()).is_equal(errors)
	assert_int(ribbon.vertex_bytes.size()).is_equal(TimeArcRibbon.VERTEX_BUFFER_BYTES)


func test_pool_is_shared_per_style() -> void:
	var pool: TimeArcBoltPool = TimeArcBoltPool.for_style(null)
	assert_object(TimeArcBoltPool.for_style(null)).is_same(pool)
	assert_object(TimeArcBoltPool.for_style(TimeArcBoltPool.default_style())).is_same(pool)
	assert_object(pool.style).is_same(TimeArcBoltPool.default_style())
	var own_style: TimeArcBoltStyle = TimeArcBoltStyle.new()
	var own_pool: TimeArcBoltPool = TimeArcBoltPool.for_style(own_style)
	assert_object(own_pool).is_not_same(pool)
	assert_object(TimeArcBoltPool.for_style(own_style)).is_same(own_pool)


func test_pool_holds_distinct_bolts_within_the_style_bounds() -> void:
	var pool: TimeArcBoltPool = TimeArcBoltPool.for_style(null)
	var style: TimeArcBoltStyle = pool.style
	assert_int(pool.max_points).is_less_equal(TimeArcBolt.MAX_POINTS)
	for variant: int in TimeArcBoltPool.VARIANTS:
		var held: PackedByteArray = pool.positions_of(false, variant)
		assert_int(held.size()).is_equal(TimeArcRibbon.VERTEX_BUFFER_BYTES)
		assert_int(pool.attributes_of(true, variant).size()).is_equal(
			TimeArcRibbon.ATTRIBUTE_BUFFER_BYTES
		)
		assert_int(pool.branch_count(false, variant)).is_between(
			style.held_branches.x, style.held_branches.y
		)
		assert_int(pool.branch_count(true, variant)).is_between(
			style.transfer_branches.x, style.transfer_branches.y
		)
		assert_int(pool.point_count(true, variant)).is_greater(pool.point_count(false, variant))
		if variant > 0:
			assert_bool(held == pool.positions_of(false, variant - 1)).is_false()
	# Any integer picks a bolt.
	assert_bool(pool.positions_of(false, -1) == pool.positions_of(false, 15)).is_true()
	assert_bool(pool.positions_of(true, 16) == pool.positions_of(true, 0)).is_true()


func test_pool_is_deterministic() -> void:
	var first: TimeArcBoltPool = TimeArcBoltPool.new(TimeArcBoltStyle.new())
	var second: TimeArcBoltPool = TimeArcBoltPool.new(TimeArcBoltStyle.new())
	for variant: int in TimeArcBoltPool.VARIANTS:
		var held: PackedByteArray = first.positions_of(false, variant)
		assert_bool(held == second.positions_of(false, variant)).is_true()
		var transfer: PackedByteArray = first.attributes_of(true, variant)
		assert_bool(transfer == second.attributes_of(true, variant)).is_true()
	assert_int(TimeArcBoltPool.seed_of(false, 3)).is_not_equal(TimeArcBoltPool.seed_of(true, 3))
