class_name TimeLedger
extends RefCounted
## The book of one room's time, and the only writer of vessel ages.
##
## Time is never made or destroyed here (law 3): a transfer rewinds one vessel by exactly the
## amount it advances another, and a remittance moves age into [member remitted_ms]. So
## [method total_ms] stays constant from the moment every vessel is registered until the room
## is left. Every amount is an exact [int] of milliseconds, and no age ever leaves
## [code][rewind_floor_ms, life_ms][/code].
## [br][br]
## The ledger belongs to the stage scene (a [code]StageRoot[/code]), never to an autoload, so
## two rooms cannot share state and a test can build one from scratch.

## A transfer moved [param moved_ms] (> 0) from [param past_id] to [param future_id].
signal transferred(past_id: StringName, future_id: StringName, moved_ms: int)
## A remittance moved [param amount_ms] (>= 0) out of the room's vessels.
signal remitted(amount_ms: int)
## [param state] joined the book through [method register].
signal registered(state: VesselState)
## [param state] left the book through [method unregister], with its age.
signal unregistered(state: VesselState)

## Keys of the plain-data form written by [method snapshot].
const SNAPSHOT_REMITTED: String = "remitted_ms"
const SNAPSHOT_VESSELS: String = "vessels"
const SNAPSHOT_AGE: String = "age_ms"
const SNAPSHOT_FLOOR: String = "rewind_floor_ms"

## Floats at or beyond this magnitude do not convert to [int] safely.
const _FLOAT_INT_LIMIT: float = 9.0e18

## Time remitted out of this room so far. Part of [method total_ms].
var remitted_ms: int = 0

var _states: Dictionary[StringName, VesselState] = {}


## Adds [param state] to the book and emits [signal registered]. Its id must be non-empty
## and not registered yet, and its age must keep [method total_ms] at or below
## [constant TimeUnits.MAX_VESSEL_MS] (about 292 million years); a rejected state is
## reported with an engine error and left out.
func register(state: VesselState) -> void:
	if state == null:
		push_error("TimeLedger: cannot register a null vessel")
		return
	if state.id == &"":
		push_error("TimeLedger: cannot register a vessel without an id")
		return
	if _states.has(state.id):
		push_error("TimeLedger: vessel '%s' is already registered" % state.id)
		return
	if state.age_ms > TimeUnits.MAX_VESSEL_MS - total_ms():
		push_error(
			"TimeLedger: vessel '%s' would take the room total past the int range" % state.id
		)
		return
	_states[state.id] = state
	registered.emit(state)


## Removes the vessel [param id] from the book, with its age, and emits
## [signal unregistered]. Unknown ids are ignored.
func unregister(id: StringName) -> void:
	var state: VesselState = get_state(id)
	if state == null:
		return
	_states.erase(id)
	unregistered.emit(state)


## True when a vessel with [param id] is registered.
func has_state(id: StringName) -> bool:
	return _states.has(id)


## The vessel registered as [param id], or null.
func get_state(id: StringName) -> VesselState:
	return _states.get(id, null)


## Every registered vessel, in registration order.
func states() -> Array[VesselState]:
	var result: Array[VesselState] = []
	result.assign(_states.values())
	return result


## Rewinds [param past_id] and advances [param future_id] by the same amount: the smaller of
## [param request_ms] and [method ExchangeCheck.max_transfer_ms]. Returns the milliseconds
## actually moved, 0 when the pair is not valid or the request is not positive. Time an
## irreversible vessel receives raises its floor by the same amount. A transfer never
## carries the future vessel past its destruction: it stops there, and the vessel's
## [signal VesselState.struck_off_changed] follows its [signal VesselState.age_changed].
func transfer(past_id: StringName, future_id: StringName, request_ms: int) -> int:
	if request_ms <= 0:
		return 0
	var past: VesselState = get_state(past_id)
	var future: VesselState = get_state(future_id)
	var moved: int = mini(request_ms, ExchangeCheck.max_transfer_ms(past, future))
	if moved <= 0:
		return 0
	var past_old: int = past.age_ms
	var future_old: int = future.age_ms
	past.age_ms = past_old - moved
	future.age_ms = future_old + moved
	if future.is_irreversible():
		future.rewind_floor_ms += moved
	past.age_changed.emit(past_old, past.age_ms)
	future.age_changed.emit(future_old, future.age_ms)
	_emit_struck_off_change(future, future_old)
	transferred.emit(past_id, future_id, moved)
	return moved


## Sum of every registered age plus [member remitted_ms]. Transfers, remittances and
## restores of a snapshot taken with the same vessels never change it.
func total_ms() -> int:
	var total: int = remitted_ms
	for state: VesselState in _states.values():
		total += state.age_ms
	return total


## Rewinds every remittable vessel ([method VesselState.is_remittable]) to its floor and
## adds what came out to [member remitted_ms]. People, the exempt pocket watch and
## unregistered objects keep their age (docs/DECISIONS.md P29); a struck-off object keeps
## its whole age as ash, so the room total stays the same but the bureau gets none of it
## (P30); irreversible ones have nothing to give. Returns the amount remitted and emits
## [signal remitted] with it.
func remit() -> int:
	var changed: Array[VesselState] = []
	var old_ages: PackedInt64Array = []
	var amount: int = 0
	for state: VesselState in _states.values():
		if not state.is_remittable() or state.rewindable_ms() <= 0:
			continue
		changed.append(state)
		old_ages.append(state.age_ms)
		amount += state.rewindable_ms()
		state.age_ms = state.rewind_floor_ms
	remitted_ms += amount
	_emit_age_changes(changed, old_ages)
	remitted.emit(amount)
	return amount


## The book as plain data (JSON-safe): [member remitted_ms] and, per vessel id, its age and
## floor. [method restore] reads it back.
func snapshot() -> Dictionary:
	var vessels: Dictionary = {}
	for state: VesselState in _states.values():
		vessels[String(state.id)] = {
			SNAPSHOT_AGE: state.age_ms,
			SNAPSHOT_FLOOR: state.rewind_floor_ms,
		}
	return {SNAPSHOT_REMITTED: remitted_ms, SNAPSHOT_VESSELS: vessels}


## Sets [member remitted_ms] and the age and floor of every registered vessel that appears
## in [param saved], a [method snapshot] result. Numbers may be floats (as JSON gives them
## back); values are clamped onto each lifeline. Vessels the snapshot does not list keep
## their state, and listed ids that are not registered are ignored. Emits
## [signal VesselState.age_changed] for every vessel whose age changed, after all are set,
## each followed by [signal VesselState.struck_off_changed] when the change crossed its
## destruction age: restoring an earlier age un-strikes a vessel.
func restore(saved: Dictionary) -> void:
	remitted_ms = _to_int(saved.get(SNAPSHOT_REMITTED), remitted_ms)
	var raw_vessels: Variant = saved.get(SNAPSHOT_VESSELS)
	var vessels: Dictionary = {}
	if raw_vessels is Dictionary:
		vessels = raw_vessels
	var changed: Array[VesselState] = []
	var old_ages: PackedInt64Array = []
	for state: VesselState in _states.values():
		var raw_entry: Variant = vessels.get(String(state.id))
		if raw_entry is not Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var life: int = maxi(state.lifeline.life_ms, 0)
		var age: int = clampi(_to_int(entry.get(SNAPSHOT_AGE), state.age_ms), 0, life)
		var floor_ms: int = _to_int(entry.get(SNAPSHOT_FLOOR), state.rewind_floor_ms)
		state.rewind_floor_ms = clampi(floor_ms, 0, age)
		if age != state.age_ms:
			changed.append(state)
			old_ages.append(state.age_ms)
			state.age_ms = age
	_emit_age_changes(changed, old_ages)


static func _emit_age_changes(changed: Array[VesselState], old_ages: PackedInt64Array) -> void:
	for index: int in changed.size():
		changed[index].age_changed.emit(old_ages[index], changed[index].age_ms)
		_emit_struck_off_change(changed[index], old_ages[index])


## Emits [signal VesselState.struck_off_changed] when [param state] was struck off at
## [param old_ms] and is not now, or the other way round.
static func _emit_struck_off_change(state: VesselState, old_ms: int) -> void:
	var struck: bool = state.is_struck_off()
	if struck != state.lifeline.is_struck_off_at(old_ms):
		state.struck_off_changed.emit(struck)


## [param value] as an [int] when it is an int or a whole float within the [int] range,
## otherwise [param fallback].
static func _to_int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float:
		var number: float = value
		if absf(number) < _FLOAT_INT_LIMIT and number == floorf(number):
			return int(number)
	return fallback
