extends GdUnitTestSuite
## Randomized property test of the time-exchange rules (docs/tech/CONTRACTS.md §3
## invariants): thousands of seeded random transfers and held sessions over vessels of
## every kind, with locks toggled, remittances and snapshot round trips mixed in.
##
## After every mutation it checks: the ledger total never changes; every age stays within
## [rewind_floor_ms, life_ms]; floors are never negative; an irreversible vessel's floor
## never falls and it never gives time back; a struck-off vessel's age only changes through
## a restore; each transfer moves exactly what it reports, never more than requested; and
## restore(snapshot()) is the identity. Remittance takes exactly the remittable vessels
## (not people, exempt, unregistered or struck-off ones; docs/DECISIONS.md P29, P30).
## Violations are collected and asserted once at the end so the run stays fast.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const SECOND: int = TimeUnits.MS_PER_SECOND
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const INT_MAX: int = 9_223_372_036_854_775_807
const SEED: int = 0x1848
const ITERATIONS: int = 7000
const GHOST: StringName = &"ghost"

var _random: RandomNumberGenerator
var _ledger: TimeLedger
var _ids: Array[StringName] = []
var _expected_total: int = 0
var _floors: Dictionary[StringName, int] = {}
## The book as it was set up, for the occasional return to the start.
var _entry: Dictionary = {}
## Age of every vessel that was struck off after the last check.
var _ash: Dictionary[StringName, int] = {}
var _violations: PackedStringArray = []
var _operations: Dictionary[String, int] = {}


func before_test() -> void:
	_random = RandomNumberGenerator.new()
	_random.seed = SEED
	_ledger = TimeLedger.new()
	_ids.clear()
	_violations.clear()
	_operations.clear()
	_add(&"cabinet", ObjectClass.Kind.BREAKABLE, Fixtures.lifeline(40 * YEAR), 22 * YEAR)
	_add(&"cake", ObjectClass.Kind.CONSUMABLE, Fixtures.lifeline(12 * DAY, [DAY, 4 * DAY]), 0)
	_add(&"candle", ObjectClass.Kind.CONSUMABLE, Fixtures.lifeline(4 * HOUR, [], true), HOUR)
	_add(&"plant", ObjectClass.Kind.GROWING, Fixtures.lifeline(90 * DAY), 30 * DAY)
	_add(&"door", ObjectClass.Kind.DEVICE, Fixtures.lifeline(3 * SECOND), 0)
	_add(&"clock", ObjectClass.Kind.STORAGE, Fixtures.lifeline(18 * HOUR), 6 * HOUR)
	_add(&"paper", ObjectClass.Kind.IRREVERSIBLE, Fixtures.lifeline(5 * YEAR), YEAR)
	_add(&"clerk", ObjectClass.Kind.PERSON, Fixtures.lifeline(90 * YEAR), 31 * YEAR)
	_add(&"oak", ObjectClass.Kind.BREAKABLE, Fixtures.lifeline(300 * YEAR), 300 * YEAR)
	_add(&"beam", ObjectClass.Kind.BREAKABLE, Fixtures.lifeline(300 * YEAR), 0)
	_add(&"tag", ObjectClass.Kind.BREAKABLE, Fixtures.lifeline(DAY), 12 * HOUR)
	_add(&"watch", ObjectClass.Kind.STORAGE, Fixtures.lifeline(9 * HOUR), 3 * HOUR)
	var bread: Lifeline = Fixtures.lifeline(10 * DAY, [DAY, 6 * DAY, 8 * DAY], false, [1])
	_add(&"bread", ObjectClass.Kind.CONSUMABLE, bread, 2 * DAY)
	var paper_ash: Lifeline = Fixtures.lifeline(2 * YEAR, [YEAR], true, [0])
	_add(&"letter", ObjectClass.Kind.IRREVERSIBLE, paper_ash, 0)
	_ledger.get_state(&"tag").registered = false
	_ledger.get_state(&"watch").exempt_from_remit = true
	_expected_total = _ledger.total_ms()
	_entry = _ledger.snapshot()
	_remember_floors()
	_remember_ash()


func test_random_exchanges_keep_every_invariant() -> void:
	for iteration: int in ITERATIONS:
		var roll: int = _random.randi_range(0, 99)
		if roll < 55:
			_random_transfer(iteration)
		elif roll < 85:
			_random_session(iteration)
		elif roll < 92:
			_toggle_lock(iteration)
		elif roll < 98:
			_snapshot_round_trip(iteration)
		elif roll < 99:
			_remit_and_refill(iteration)
		else:
			_return_to_entry(iteration)
	var exchanges: int = _operations.get("transfer", 0) + _operations.get("session", 0)
	assert_int(exchanges).is_greater_equal(5000)
	assert_int(_operations.get("moved", 0)).is_greater(1000)
	assert_int(_operations.get("session_steps", 0)).is_greater(10_000)
	assert_int(_operations.get("remit", 0)).is_greater(10)
	assert_int(_operations.get("struck_off", 0)).is_greater(10)
	assert_int(_ids.size()).is_greater_equal(8)
	(
		assert_array(_violations.slice(0, 20))
		. override_failure_message(
			(
				"%d violations, first ones:\n%s"
				% [_violations.size(), "\n".join(_violations.slice(0, 20))]
			)
		)
		. is_empty()
	)


func test_the_same_seed_gives_the_same_book() -> void:
	for iteration: int in 300:
		_random_transfer(iteration)
	var first: Dictionary = _ledger.snapshot()
	before_test()
	for iteration: int in 300:
		_random_transfer(iteration)
	assert_dict(_ledger.snapshot()).is_equal(first)


func _add(id: StringName, kind: ObjectClass.Kind, line: Lifeline, age_ms: int) -> void:
	_ledger.register(VesselState.new(id, kind, line, age_ms))
	_ids.append(id)


func _random_id() -> StringName:
	if _random.randi_range(0, 40) == 0:
		return GHOST
	return _ids[_random.randi_range(0, _ids.size() - 1)]


## A request of a random size class: zero, negative, the int limit, milliseconds, days,
## hours or years.
func _random_request() -> int:
	var request: int = 0
	match _random.randi_range(0, 9):
		1:
			request = -_random.randi_range(1, 1000)
		2:
			request = INT_MAX
		3:
			request = _random.randi_range(1, 1000)
		4, 5:
			request = _random.randi_range(1, 2 * DAY)
		6, 7:
			request = _random.randi_range(1, 30) * HOUR
		8, 9:
			request = _random.randi_range(1, 100) * YEAR
	return request


func _random_transfer(iteration: int) -> void:
	_count("transfer")
	var past_id: StringName = _random_id()
	var future_id: StringName = _random_id()
	var request: int = _random_request()
	var past_before: int = _age(past_id)
	var future_before: int = _age(future_id)
	var limit: int = ExchangeCheck.max_transfer_ms(
		_ledger.get_state(past_id), _ledger.get_state(future_id)
	)
	var moved: int = _ledger.transfer(past_id, future_id, request)
	if moved > 0:
		_count("moved")
	var label: String = "#%d transfer %s->%s %d" % [iteration, past_id, future_id, request]
	if moved < 0 or moved > maxi(request, 0) or moved != mini(maxi(request, 0), limit):
		_violations.append("%s: moved %d, limit %d" % [label, moved, limit])
	if past_id != future_id and moved > 0:
		if past_before - _age(past_id) != moved or _age(future_id) - future_before != moved:
			_violations.append("%s: ages did not move by %d" % [label, moved])
	_check_invariants(label)


func _random_session(iteration: int) -> void:
	_count("session")
	var past_id: StringName = _random_id()
	var future_id: StringName = _random_id()
	var rate: int = ScaleClass.rate_ms_per_s(_random.randi_range(0, 4) as ScaleClass.Scale)
	if _random.randi_range(0, 9) == 0:
		rate = _random.randi_range(-10, 10)
	var session: TransferSession = TransferSession.new(_ledger, past_id, future_id, rate)
	var steps: int = _random.randi_range(1, 40)
	var release_at: int = _random.randi_range(0, steps * 2)
	var label: String = "#%d session %s->%s @%d" % [iteration, past_id, future_id, rate]
	for index: int in steps:
		if index == release_at:
			session.release()
		var past_before: int = _age(past_id)
		var moved: int = session.step(_random.randf_range(0.0, 0.1))
		_count("session_steps")
		if moved > 0:
			_count("moved")
			if past_before - _age(past_id) != moved:
				_violations.append("%s step %d: moved %d unevenly" % [label, index, moved])
		if index >= release_at and moved != 0:
			_violations.append("%s step %d: moved after release" % [label, index])
		_check_invariants("%s step %d" % [label, index])
	var past: VesselState = _ledger.get_state(past_id)
	var future: VesselState = _ledger.get_state(future_id)
	var stop_reason: TransferSession.Stop = session.stop
	if stop_reason == TransferSession.Stop.PAST_EMPTY and past.rewindable_ms() != 0:
		_violations.append("%s: PAST_EMPTY with %d left" % [label, past.rewindable_ms()])
	if stop_reason == TransferSession.Stop.FUTURE_FULL and future.headroom_ms() != 0:
		_violations.append("%s: FUTURE_FULL with %d room" % [label, future.headroom_ms()])
	if stop_reason == TransferSession.Stop.STRUCK_OFF:
		if not (past.is_struck_off() or future.is_struck_off()):
			_violations.append("%s: STRUCK_OFF with neither side struck off" % label)
		elif future.is_struck_off() and future.age_ms != future.lifeline.destruction_ms():
			if session.moved_ms > 0:
				_violations.append("%s: future passed its destruction" % label)


func _toggle_lock(iteration: int) -> void:
	_count("lock")
	var id: StringName = _ids[_random.randi_range(0, _ids.size() - 1)]
	var state: VesselState = _ledger.get_state(id)
	if state.kind != ObjectClass.Kind.PERSON:
		state.locked = not state.locked
	_check_invariants("#%d lock %s" % [iteration, id])


func _snapshot_round_trip(iteration: int) -> void:
	_count("snapshot")
	var saved: Dictionary = _ledger.snapshot()
	_ledger.restore(saved)
	var label: String = "#%d snapshot" % iteration
	if _ledger.snapshot() != saved:
		_violations.append("%s: restore(snapshot()) changed the book" % label)
	_remember_ash()
	for _index: int in _random.randi_range(1, 5):
		_ledger.transfer(_random_id(), _random_id(), _random_request())
	var from_json: Dictionary = JSON.parse_string(JSON.stringify(saved))
	_ledger.restore(from_json)
	if _ledger.snapshot() != saved:
		_violations.append("%s: restore of the JSON form differs" % label)
	_remember_floors()
	_remember_ash()
	_check_invariants(label)


func _remit_and_refill(iteration: int) -> void:
	_count("remit")
	var saved: Dictionary = _ledger.snapshot()
	var remittable_before: Dictionary[VesselState, int] = {}
	for state: VesselState in _ledger.states():
		if state.is_remittable():
			remittable_before[state] = state.rewindable_ms()
	var amount: int = _ledger.remit()
	var label: String = "#%d remit %d" % [iteration, amount]
	if amount < 0:
		_violations.append("%s: negative amount" % label)
	var expected: int = 0
	for state: VesselState in _ledger.states():
		if state.is_remittable() and state.rewindable_ms() != 0:
			_violations.append("%s: %s kept %d" % [label, state.id, state.rewindable_ms()])
	for state: VesselState in remittable_before.keys():
		expected += remittable_before[state]
	if amount != expected:
		_violations.append("%s: expected %d" % [label, expected])
	_check_invariants(label)
	_ledger.restore(saved)
	_remember_floors()
	_remember_ash()
	_check_invariants("%s refill" % label)


## Restores the book of the start: struck-off vessels are whole again and can be struck off
## once more.
func _return_to_entry(iteration: int) -> void:
	_count("entry")
	_ledger.restore(_entry)
	_remember_floors()
	_remember_ash()
	_check_invariants("#%d entry" % iteration)


func _check_invariants(label: String) -> void:
	if _ledger.total_ms() != _expected_total:
		_violations.append("%s: total %d != %d" % [label, _ledger.total_ms(), _expected_total])
	for state: VesselState in _ledger.states():
		if state.rewind_floor_ms < 0 or state.age_ms < state.rewind_floor_ms:
			_violations.append(
				(
					"%s: %s age %d below floor %d"
					% [label, state.id, state.age_ms, state.rewind_floor_ms]
				)
			)
		if state.age_ms > state.lifeline.life_ms:
			_violations.append("%s: %s age %d beyond life" % [label, state.id, state.age_ms])
		if state.is_irreversible():
			if state.rewind_floor_ms < _floors[state.id]:
				_violations.append("%s: %s floor fell" % [label, state.id])
			if state.rewindable_ms() != 0:
				_violations.append("%s: %s can give time back" % [label, state.id])
		if _ash.has(state.id) and state.age_ms != _ash[state.id]:
			_violations.append("%s: struck-off %s changed age" % [label, state.id])
		if state.is_struck_off() and state.age_ms > state.lifeline.destruction_ms():
			if not _ash.has(state.id):
				_violations.append("%s: %s went past its destruction" % [label, state.id])
	_remember_floors()
	_remember_ash()


func _remember_floors() -> void:
	for state: VesselState in _ledger.states():
		_floors[state.id] = state.rewind_floor_ms


func _remember_ash() -> void:
	for state: VesselState in _ledger.states():
		if state.is_struck_off():
			if not _ash.has(state.id):
				_count("struck_off")
			_ash[state.id] = state.age_ms
		else:
			_ash.erase(state.id)


func _age(id: StringName) -> int:
	var state: VesselState = _ledger.get_state(id)
	return state.age_ms if state != null else 0


func _count(operation: String) -> void:
	_operations[operation] = _operations.get(operation, 0) + 1
