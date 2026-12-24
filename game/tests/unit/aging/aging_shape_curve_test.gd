extends GdUnitTestSuite
## Unit tests for AgingShapeCurve: the mapping from an age in years to the weights of the stored
## age shapes, and the skin, hair, posture and rapid age-up curves that follow from it.

const AGES: PackedFloat32Array = AgingShapeCurve.STORED_AGES
const SWEEP_STEP: float = 0.25


func test_stored_ages_match_the_morph_names() -> void:
	assert_int(AGES.size()).is_equal(AgingShapeCurve.MORPH_NAMES.size() + 1)
	assert_float(AGES[0]).is_equal(AgingShapeCurve.PRINT_AGE)
	assert_float(AGES[AGES.size() - 1]).is_equal(AgingShapeCurve.OLDEST_AGE)
	for index: int in AgingShapeCurve.MORPH_NAMES.size():
		assert_str(String(AgingShapeCurve.MORPH_NAMES[index])).is_equal(
			"age_%d" % roundi(AGES[index + 1])
		)
		assert_bool(AGES[index + 1] > AGES[index]).is_true()


func test_a_stored_age_shows_its_own_shape_alone() -> void:
	for stored: int in AGES.size():
		var weights: PackedFloat32Array = AgingShapeCurve.stored_weights(AGES[stored])
		assert_int(weights.size()).is_equal(AGES.size())
		for index: int in weights.size():
			assert_float(weights[index]).is_equal_approx(1.0 if index == stored else 0.0, 1e-6)


func test_the_print_age_leaves_every_blend_shape_at_rest() -> void:
	var weights: PackedFloat32Array = AgingShapeCurve.morph_weights(AgingShapeCurve.PRINT_AGE)
	assert_int(weights.size()).is_equal(AgingShapeCurve.MORPH_NAMES.size())
	for weight: float in weights:
		assert_float(weight).is_equal_approx(0.0, 1e-6)


func test_morph_weights_are_the_stored_weights_without_the_base() -> void:
	var stored: PackedFloat32Array = AgingShapeCurve.stored_weights(63.5)
	var morphs: PackedFloat32Array = AgingShapeCurve.morph_weights(63.5)
	for index: int in morphs.size():
		assert_float(morphs[index]).is_equal_approx(stored[index + 1], 1e-6)


func test_weights_always_sum_to_one_and_stay_bounded() -> void:
	var years: float = AgingShapeCurve.PRINT_AGE
	while years <= AgingShapeCurve.OLDEST_AGE:
		var total: float = 0.0
		for weight: float in AgingShapeCurve.stored_weights(years):
			total += weight
			assert_bool(weight >= -0.1 and weight <= 1.05).is_true()
		assert_float(total).is_equal_approx(1.0, 1e-5)
		years += SWEEP_STEP


func test_weights_reproduce_a_straight_line_exactly() -> void:
	# A shape that changes linearly with age must be shown at exactly the asked age: the
	# weighted mean of the stored ages is the age itself, also on the uneven first segment.
	var years: float = AgingShapeCurve.PRINT_AGE
	while years <= AgingShapeCurve.OLDEST_AGE:
		var weights: PackedFloat32Array = AgingShapeCurve.stored_weights(years)
		var shown: float = 0.0
		for index: int in weights.size():
			shown += weights[index] * AGES[index]
		assert_float(shown).is_equal_approx(years, 1e-3)
		years += SWEEP_STEP


func test_halfway_between_even_neighbours_is_the_catmull_rom_midpoint() -> void:
	var weights: PackedFloat32Array = AgingShapeCurve.stored_weights(65.0)
	var expected: PackedFloat32Array = [0.0, 0.0, -0.0625, 0.5625, 0.5625, -0.0625, 0.0]
	for index: int in weights.size():
		assert_float(weights[index]).is_equal_approx(expected[index], 1e-5)


func test_weights_have_no_step_and_no_kink_at_a_stored_age() -> void:
	var step: float = 0.01
	for stored: int in range(1, AGES.size() - 1):
		var below: PackedFloat32Array = AgingShapeCurve.stored_weights(AGES[stored] - step)
		var at: PackedFloat32Array = AgingShapeCurve.stored_weights(AGES[stored])
		var above: PackedFloat32Array = AgingShapeCurve.stored_weights(AGES[stored] + step)
		for index: int in at.size():
			assert_float(above[index] - at[index]).is_equal_approx(0.0, 0.01)
			var slope_in: float = (at[index] - below[index]) / step
			var slope_out: float = (above[index] - at[index]) / step
			assert_float(slope_out).is_equal_approx(slope_in, 0.002)


func test_ages_outside_the_stored_range_are_clamped() -> void:
	assert_float(AgingShapeCurve.clamp_years(12.0)).is_equal(AgingShapeCurve.PRINT_AGE)
	assert_float(AgingShapeCurve.clamp_years(140.0)).is_equal(AgingShapeCurve.OLDEST_AGE)
	assert_array(AgingShapeCurve.stored_weights(-5.0)).is_equal(
		AgingShapeCurve.stored_weights(31.0)
	)
	assert_array(AgingShapeCurve.stored_weights(500.0)).is_equal(
		AgingShapeCurve.stored_weights(90.0)
	)
	assert_float(AgingShapeCurve.age_fraction(31.0)).is_equal_approx(0.0, 1e-6)
	assert_float(AgingShapeCurve.age_fraction(60.5)).is_equal_approx(0.5, 1e-6)
	assert_float(AgingShapeCurve.age_fraction(95.0)).is_equal_approx(1.0, 1e-6)


func test_segment_index_names_the_stored_age_below() -> void:
	assert_int(AgingShapeCurve.segment_index(31.0)).is_equal(0)
	assert_int(AgingShapeCurve.segment_index(39.99)).is_equal(0)
	assert_int(AgingShapeCurve.segment_index(40.0)).is_equal(1)
	assert_int(AgingShapeCurve.segment_index(89.0)).is_equal(5)
	assert_int(AgingShapeCurve.segment_index(90.0)).is_equal(5)
	assert_int(AgingShapeCurve.segment_index(1000.0)).is_equal(5)


func test_skin_photographs_cross_fade_young_to_middle_to_old() -> void:
	_assert_skin(31.0, Vector3(1.0, 0.0, 0.0))
	_assert_skin(43.0, Vector3(0.5, 0.5, 0.0))
	_assert_skin(55.0, Vector3(0.0, 1.0, 0.0))
	_assert_skin(70.0, Vector3(0.0, 0.5, 0.5))
	_assert_skin(85.0, Vector3(0.0, 0.0, 1.0))
	_assert_skin(90.0, Vector3(0.0, 0.0, 1.0))


func test_hair_posture_and_density_only_ever_get_older() -> void:
	var previous: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, -1.0, -1.0]
	var years: float = AgingShapeCurve.PRINT_AGE
	while years <= AgingShapeCurve.OLDEST_AGE:
		var now: Array[float] = [
			AgingShapeCurve.hair_grey(years),
			AgingShapeCurve.hair_thin(years),
			AgingShapeCurve.hair_recede(years),
			AgingShapeCurve.brow_grey(years),
			AgingShapeCurve.stoop(years),
			-AgingShapeCurve.brow_density(years),
			-AgingShapeCurve.lash_density(years),
		]
		for index: int in now.size():
			assert_bool(now[index] >= previous[index] - 1e-6).is_true()
		previous = now
		years += SWEEP_STEP
	assert_float(AgingShapeCurve.hair_grey(31.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.hair_grey(90.0)).is_equal(1.0)
	assert_float(AgingShapeCurve.hair_thin(31.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.hair_thin(90.0)).is_equal(1.0)
	assert_float(AgingShapeCurve.hair_recede(31.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.hair_recede(90.0)).is_equal_approx(
		AgingShapeCurve.MAX_HAIR_RECESSION, 1e-6
	)
	assert_float(AgingShapeCurve.stoop(40.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.stoop(90.0)).is_equal(1.0)
	assert_float(AgingShapeCurve.brow_density(31.0)).is_equal(1.0)
	assert_bool(AgingShapeCurve.lash_density(90.0) >= 0.45 - 1e-6).is_true()


func test_rapid_progress_runs_from_start_to_end_without_going_back() -> void:
	assert_float(AgingShapeCurve.rapid_progress(0.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.rapid_progress(1.0)).is_equal(1.0)
	assert_float(AgingShapeCurve.rapid_progress(0.5)).is_equal_approx(0.5, 1e-6)
	assert_float(AgingShapeCurve.rapid_progress(-1.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.rapid_progress(2.0)).is_equal(1.0)
	var previous: float = 0.0
	for step: int in range(1, 101):
		var now: float = AgingShapeCurve.rapid_progress(step / 100.0)
		assert_bool(now > previous).is_true()
		previous = now


func test_tremble_is_gone_at_both_ends_and_full_in_the_middle() -> void:
	assert_float(AgingShapeCurve.tremble_envelope(0.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.tremble_envelope(1.0)).is_equal(0.0)
	assert_float(AgingShapeCurve.tremble_envelope(0.4)).is_equal_approx(1.0, 1e-6)
	for step: int in 101:
		var strength: float = AgingShapeCurve.tremble_envelope(step / 100.0)
		assert_bool(strength >= 0.0 and strength <= 1.0).is_true()


func _assert_skin(years: float, expected: Vector3) -> void:
	assert_vector(AgingShapeCurve.skin_weights(years)).is_equal_approx(expected, Vector3.ONE * 1e-6)
