extends GdUnitTestSuite
## Unit tests for AgingPoseModifier: the stoop and tremble offsets per bone, and that the
## modifier bends a skeleton without leaving anything behind in its pose.


func test_no_stoop_and_no_tremble_is_no_offset() -> void:
	for bone: StringName in AgingPoseModifier.BONE_ORDER:
		assert_vector(AgingPoseModifier.bone_offset_degrees(bone, 0.0, 0.0, 1.234)).is_equal(
			Vector3.ZERO
		)


func test_stoop_scales_the_table_and_is_clamped() -> void:
	var full: Vector3 = AgingPoseModifier.STOOP_DEGREES[&"neck_01"]
	assert_vector(AgingPoseModifier.bone_offset_degrees(&"neck_01", 1.0, 0.0, 0.0)).is_equal(full)
	assert_vector(AgingPoseModifier.bone_offset_degrees(&"neck_01", 0.5, 0.0, 0.0)).is_equal_approx(
		full * 0.5, Vector3.ONE * 1e-6
	)
	assert_vector(AgingPoseModifier.bone_offset_degrees(&"neck_01", 7.0, 0.0, 0.0)).is_equal(full)
	assert_vector(AgingPoseModifier.bone_offset_degrees(&"neck_01", -1.0, 0.0, 0.0)).is_equal(
		Vector3.ZERO
	)


func test_the_head_tips_back_against_the_forward_lean() -> void:
	var lean: float = 0.0
	for bone: StringName in [&"spine_01", &"spine_02", &"spine_03", &"neck_01"]:
		var part: Vector3 = AgingPoseModifier.STOOP_DEGREES[bone]
		assert_bool(part.x > 0.0).is_true()
		lean += part.x
	var head: Vector3 = AgingPoseModifier.STOOP_DEGREES[&"head"]
	assert_bool(head.x < 0.0).is_true()
	# He still looks ahead, a little down: the head takes back most of the lean, not all.
	assert_bool(lean + head.x > 0.0 and lean + head.x < 10.0).is_true()


func test_tremble_stays_within_its_amplitude_and_moves() -> void:
	for bone: StringName in AgingPoseModifier.TREMBLE_DEGREES:
		var amplitude: Vector3 = AgingPoseModifier.TREMBLE_DEGREES[bone]
		var seen_low: Vector3 = Vector3.ZERO
		var seen_high: Vector3 = Vector3.ZERO
		for frame: int in 240:
			var offset: Vector3 = AgingPoseModifier.bone_offset_degrees(
				bone, 0.0, 1.0, frame / 60.0
			)
			assert_bool(absf(offset.x) <= amplitude.x + 1e-5).is_true()
			assert_bool(absf(offset.y) <= amplitude.y + 1e-5).is_true()
			assert_bool(absf(offset.z) <= amplitude.z + 1e-5).is_true()
			seen_low = seen_low.min(offset)
			seen_high = seen_high.max(offset)
		assert_bool(seen_high.x - seen_low.x > amplitude.x).is_true()


func test_tremble_is_the_same_for_the_same_time() -> void:
	var first: Vector3 = AgingPoseModifier.bone_offset_degrees(&"head", 0.3, 0.8, 0.75)
	var second: Vector3 = AgingPoseModifier.bone_offset_degrees(&"head", 0.3, 0.8, 0.75)
	assert_vector(first).is_equal(second)
	var hand_l: Vector3 = AgingPoseModifier.bone_offset_degrees(&"hand_l", 0.0, 1.0, 0.75)
	var hand_r: Vector3 = AgingPoseModifier.bone_offset_degrees(&"hand_r", 0.0, 1.0, 0.75)
	assert_vector(hand_l).is_not_equal(hand_r)


func test_bones_outside_the_tables_do_not_move() -> void:
	assert_vector(AgingPoseModifier.bone_offset_degrees(&"thigh_l", 1.0, 1.0, 0.5)).is_equal(
		Vector3.ZERO
	)


func test_every_table_bone_is_rotated_parents_first() -> void:
	var order: Array[StringName] = AgingPoseModifier.BONE_ORDER
	for bone: StringName in AgingPoseModifier.STOOP_DEGREES:
		assert_bool(order.has(bone)).is_true()
	for bone: StringName in AgingPoseModifier.TREMBLE_DEGREES:
		assert_bool(order.has(bone)).is_true()
	var chain: Array[StringName] = [&"spine_01", &"spine_02", &"spine_03", &"neck_01", &"head"]
	for index: int in range(1, chain.size()):
		assert_bool(order.find(chain[index - 1]) < order.find(chain[index])).is_true()
	assert_bool(order.find(&"spine_03") < order.find(&"clavicle_l")).is_true()
