extends GdUnitTestSuite
## Unit tests for what remittance takes (docs/DECISIONS.md P29, P30): every registered
## vessel down to its floor, except people (they keep their age, locked or not), the exempt
## pocket watch, unregistered objects and struck-off objects (their time stays as ash).

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _cabinet: VesselState
var _clerk: VesselState
var _watch: VesselState
var _tag: VesselState
var _ash: VesselState
var _ledger: TimeLedger


func before_test() -> void:
	_cabinet = Fixtures.vessel(&"cabinet", 40 * YEAR, 22 * YEAR)
	_clerk = Fixtures.vessel(&"clerk", 90 * YEAR, 31 * YEAR, ObjectClass.Kind.PERSON)
	_watch = Fixtures.vessel(&"watch", 9 * HOUR, 3 * HOUR, ObjectClass.Kind.STORAGE)
	_watch.exempt_from_remit = true
	_tag = Fixtures.vessel(&"tag", DAY, 12 * HOUR)
	_tag.registered = false
	var burnt: Lifeline = Fixtures.lifeline(YEAR, [DAY], false, [0])
	_ash = VesselState.new(&"ash", ObjectClass.Kind.BREAKABLE, burnt, 2 * DAY)
	_ledger = Fixtures.ledger([_cabinet, _clerk, _watch, _tag, _ash])


func test_what_is_remittable() -> void:
	assert_bool(_cabinet.is_remittable()).is_true()
	assert_bool(_clerk.is_remittable()).is_false()
	assert_bool(_watch.is_remittable()).is_false()
	assert_bool(_tag.is_remittable()).is_false()
	assert_bool(_ash.is_remittable()).is_false()


func test_remit_never_takes_a_locked_person() -> void:
	var total: int = _ledger.total_ms()
	assert_bool(_clerk.locked).is_true()
	assert_int(_ledger.remit()).is_equal(22 * YEAR)
	assert_int(_clerk.age_ms).is_equal(31 * YEAR)
	assert_int(_ledger.total_ms()).is_equal(total)


func test_remit_never_takes_an_unlocked_person() -> void:
	_clerk.locked = false
	assert_int(_ledger.transfer(&"cabinet", &"clerk", DAY)).is_equal(DAY)
	assert_int(_ledger.remit()).is_equal(22 * YEAR - DAY)
	assert_int(_clerk.age_ms).is_equal(31 * YEAR + DAY)
	assert_bool(_clerk.is_remittable()).is_false()


func test_remit_keeps_every_exception_whole() -> void:
	var recorders: Array[Array] = []
	for state: VesselState in [_clerk, _watch, _tag, _ash]:
		recorders.append(Fixtures.record_ages(state))
	_ledger.remit()
	for changes: Array in recorders:
		assert_array(changes).is_empty()
	assert_int(_watch.age_ms).is_equal(3 * HOUR)
	assert_int(_tag.age_ms).is_equal(12 * HOUR)
	assert_int(_ash.age_ms).is_equal(2 * DAY)
	assert_int(_ledger.remitted_ms).is_equal(22 * YEAR)


func test_a_person_is_still_a_vessel_of_the_room() -> void:
	assert_int(_ledger.total_ms()).is_equal(22 * YEAR + 31 * YEAR + 3 * HOUR + 12 * HOUR + 2 * DAY)
