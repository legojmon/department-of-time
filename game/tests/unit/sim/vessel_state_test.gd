extends GdUnitTestSuite
## Unit tests for VesselState: construction rules (clamping, safety lock, irreversible
## floor) and the derived quantities.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const DAY: int = TimeUnits.MS_PER_DAY


func test_constructor_sets_fields() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY)
	var state: VesselState = VesselState.new(&"cake", ObjectClass.Kind.CONSUMABLE, line, 2 * DAY)
	assert_str(state.id).is_equal("cake")
	assert_int(state.kind).is_equal(ObjectClass.Kind.CONSUMABLE)
	assert_object(state.lifeline).is_same(line)
	assert_int(state.age_ms).is_equal(2 * DAY)
	assert_bool(state.registered).is_true()
	assert_bool(state.locked).is_false()
	assert_bool(state.exempt_from_remit).is_false()
	assert_int(state.rewind_floor_ms).is_equal(0)


func test_initial_age_is_clamped_onto_the_lifeline() -> void:
	assert_int(Fixtures.vessel(&"a", DAY, 5 * DAY).age_ms).is_equal(DAY)
	assert_int(Fixtures.vessel(&"a", DAY, -5).age_ms).is_equal(0)


func test_missing_lifeline_gives_an_empty_vessel() -> void:
	var state: VesselState = VesselState.new(&"x", ObjectClass.Kind.STORAGE, null, 500)
	assert_object(state.lifeline).is_not_null()
	assert_int(state.age_ms).is_equal(0)
	assert_int(state.rewindable_ms()).is_equal(0)
	assert_int(state.headroom_ms()).is_equal(0)


func test_negative_life_is_treated_as_empty() -> void:
	var state: VesselState = Fixtures.vessel(&"x", -10, 5)
	assert_int(state.age_ms).is_equal(0)


func test_people_start_locked() -> void:
	(
		assert_bool(
			Fixtures.vessel(&"p", 90 * TimeUnits.MS_PER_YEAR, DAY, ObjectClass.Kind.PERSON).locked
		)
		. is_true()
	)
	for kind: ObjectClass.Kind in [
		ObjectClass.Kind.BREAKABLE,
		ObjectClass.Kind.CONSUMABLE,
		ObjectClass.Kind.GROWING,
		ObjectClass.Kind.DEVICE,
		ObjectClass.Kind.STORAGE,
		ObjectClass.Kind.IRREVERSIBLE
	]:
		assert_bool(Fixtures.vessel(&"o", DAY, 0, kind).locked).is_false()


func test_irreversible_kind_starts_with_its_floor_at_its_age() -> void:
	var state: VesselState = Fixtures.vessel(
		&"paper", 10 * DAY, 3 * DAY, ObjectClass.Kind.IRREVERSIBLE
	)
	assert_bool(state.is_irreversible()).is_true()
	assert_int(state.rewind_floor_ms).is_equal(3 * DAY)
	assert_int(state.rewindable_ms()).is_equal(0)


func test_irreversible_lifeline_starts_with_its_floor_at_its_age() -> void:
	var candle: VesselState = Fixtures.vessel(
		&"candle", 4 * DAY, DAY, ObjectClass.Kind.CONSUMABLE, true
	)
	assert_bool(candle.is_irreversible()).is_true()
	assert_int(candle.rewind_floor_ms).is_equal(DAY)


func test_reversible_vessels_start_with_floor_zero() -> void:
	var cake: VesselState = Fixtures.vessel(&"cake", 12 * DAY, 2 * DAY, ObjectClass.Kind.CONSUMABLE)
	assert_bool(cake.is_irreversible()).is_false()
	assert_int(cake.rewind_floor_ms).is_equal(0)
	assert_int(cake.rewindable_ms()).is_equal(2 * DAY)


func test_rewindable_and_headroom() -> void:
	var state: VesselState = Fixtures.vessel(&"a", 10 * DAY, 4 * DAY)
	assert_int(state.rewindable_ms()).is_equal(4 * DAY)
	assert_int(state.headroom_ms()).is_equal(6 * DAY)
	state.rewind_floor_ms = DAY
	assert_int(state.rewindable_ms()).is_equal(3 * DAY)


func test_level_chroma_and_phase_follow_the_lifeline() -> void:
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 2 * DAY])
	var state: VesselState = VesselState.new(&"cake", ObjectClass.Kind.CONSUMABLE, line, 3 * DAY)
	assert_float(state.level()).is_equal(line.level(3 * DAY))
	assert_float(state.chroma()).is_equal(line.chroma(3 * DAY))
	assert_str(state.phase()).is_equal("e1")
