extends RefCounted
## Builders for the sim test suites. Load with
## [code]const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")[/code].

const SECOND: int = TimeUnits.MS_PER_SECOND
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR
const INT_MAX: int = 9_223_372_036_854_775_807


## A lifeline of [param life_ms] with events at the given ages, named e0, e1, ... The events
## whose indexes are in [param destroying] destroy the object.
static func lifeline(
	life_ms: int,
	event_ages: Array[int] = [],
	irreversible: bool = false,
	destroying: Array[int] = []
) -> Lifeline:
	var events: Array[LifelineEvent] = []
	for index: int in event_ages.size():
		events.append(
			LifelineEvent.new(
				event_ages[index], StringName("e%d" % index), "key", destroying.has(index)
			)
		)
	return Lifeline.new(life_ms, events, irreversible)


## A vessel record with a plain lifeline.
static func vessel(
	id: StringName,
	life_ms: int,
	age_ms: int,
	kind: ObjectClass.Kind = ObjectClass.Kind.BREAKABLE,
	irreversible: bool = false
) -> VesselState:
	return VesselState.new(id, kind, lifeline(life_ms, [], irreversible), age_ms)


## A ledger holding [param states], registered in order.
static func ledger(states: Array[VesselState]) -> TimeLedger:
	var book: TimeLedger = TimeLedger.new()
	for state: VesselState in states:
		book.register(state)
	return book


## Records every [signal VesselState.age_changed] of [param state] as [old, new] pairs.
static func record_ages(state: VesselState) -> Array[PackedInt64Array]:
	var changes: Array[PackedInt64Array] = []
	state.age_changed.connect(
		func(old_ms: int, new_ms: int) -> void: changes.append(PackedInt64Array([old_ms, new_ms]))
	)
	return changes
