class_name StageRoot
extends Node3D
## Root script of every stage scene: owns the room's [TimeLedger], its baseline and its
## objectives.
##
## The ledger exists from construction, so the TimeVessels inside the scene register with it
## in their own [code]_ready()[/code], which runs before this node's. [method _ready] then
## takes the room's baseline: every vessel's age and floor, and the remitted time. A vessel
## that registers later (a prop carried in or spawned) joins the baseline with the age it
## arrives with, and [method reset_room] (R) returns every vessel in the room to its
## baseline. The baseline follows the vessel, not its ledger id, so a prop moved inside the
## room is still reset with the others.
## [br][br]
## Carrying a traded object out closes the books (docs/DECISIONS.md P28, ADR 0010): when a
## vessel that took part in a transfer since the baseline, or no longer matches it (it was
## remitted), leaves this node's subtree, the room takes a fresh baseline of every vessel
## still in it and announces [constant CARRY_OUT_NOTICE_KEY]. The leaving vessel is settled
## with the state it left in: R no longer touches it, and if it comes back it joins with the
## age it has then. Leaving is confirmed by a deferred call, which Godot runs at the end of
## the physics tick or frame the prop left in, so a prop that leaves and comes back before
## then (reparented inside the room) closes nothing. The new baseline is the room as it
## stands at the confirmation. Unloading the whole room closes nothing either: a room out of
## the tree confirms nothing, and when it is added again its own vessels register again
## first, so only the departures of vessels that did not come back with it are confirmed
## (a carry-out just before the unload still closes the books). So no R ever makes or
## destroys time: [method baseline_ms] always equals the ledger total.
## [br][br]
## The rate, title and objectives come from the [StageDef] with [member stage_id]; a stage
## without a definition (a test fixture) still has a working ledger but a rate of 0, so
## nothing can transfer. State changes are announced on [code]Events[/code]. A stage script
## that overrides [method _ready] must call the base method.

## Group every stage root is in.
const GROUP: StringName = &"stage_root"
## Translation key (game/loc/rules.csv) of the notice shown when carrying a traded object
## out closed the room's books (docs/DECISIONS.md P28): "반출 결재."
const CARRY_OUT_NOTICE_KEY: String = "notice.carried_out"
## Seconds the carry-out notice stays on screen.
const NOTICE_SECONDS: float = 2.5

## Id of the [StageDef] of this stage.
@export var stage_id: StringName = &""

## The room's book of time. Written only through its own methods.
var ledger: TimeLedger = TimeLedger.new()

## Remitted time at the baseline.
var _baseline_remitted_ms: int = 0
## Age and floor of each vessel at the room's baseline, keyed by its ledger record.
var _baseline: Dictionary[VesselState, PackedInt64Array] = {}
## Vessels that took part in a transfer since the baseline.
var _traded: Dictionary[VesselState, bool] = {}
## Vessels that left the ledger and are not confirmed yet, each with whether its leaving
## closes the books. Confirmed by a deferred call unless the vessel registers here again
## first.
var _departures: Dictionary[VesselState, bool] = {}
var _confirm_queued: bool = false
var _objectives: Dictionary[StringName, bool] = {}
## Objectives kept in step with a lifeline state, by objective id.
var _tracked: Dictionary[StringName, _Tracked] = {}


## One objective tracked by [method track_objective].
class _Tracked:
	extends RefCounted

	var vessel: VesselState
	var event_id: StringName
	var done_when_reached: bool
	var callback: Callable

	func is_done() -> bool:
		return vessel.has_reached(event_id) == done_when_reached


func _init() -> void:
	add_to_group(GROUP)
	ledger.registered.connect(_on_vessel_registered)
	ledger.unregistered.connect(_on_vessel_unregistered)
	ledger.transferred.connect(_on_transferred)


func _ready() -> void:
	_take_baseline()
	var stage_def: StageDef = definition()
	if stage_def == null:
		Log.warn(&"stage", "%s: no stage definition '%s', transfers are off" % [name, stage_id])
		return
	for objective: ObjectiveDef in stage_def.objectives:
		_objectives[objective.id] = false
	Log.info(
		&"stage",
		"%s ready: %d vessels, total %s" % [stage_id, ledger.states().size(), _total_text()]
	)


func _notification(what: int) -> void:
	if what == NOTIFICATION_POST_ENTER_TREE and is_node_ready():
		# Added again after an unload: the vessels that left with the room have registered
		# again by now (their departures are gone), so what is left was really carried out.
		_confirm_departures()


## The [StageDef] of this stage, or null when [member stage_id] has none.
func definition() -> StageDef:
	return Database.stage(stage_id)


## Transfer rate of the room in milliseconds per real second: the definition's
## [member StageDef.rate_override], or its scale's default. 0 without a definition.
func rate_ms_per_s() -> int:
	var stage_def: StageDef = definition()
	return stage_def.rate_ms_per_s() if stage_def != null else 0


## Returns every vessel in the room to its age and floor at the newest baseline (the R key),
## and the remitted time to its baseline value, then emits [signal EventBus.stage_reset].
## Objects carried out and not confirmed yet are settled first, as the deferred
## confirmation would.
func reset_room() -> void:
	_confirm_departures()
	ledger.restore(_baseline_book())
	_traded.clear()
	Log.info(&"stage", "%s reset to its baseline, total %s" % [stage_id, _total_text()])
	Events.stage_reset.emit(stage_id)


## The room total that [method reset_room] returns to: the baseline age of every vessel in
## the room plus the baseline remitted time. Always equal to [method TimeLedger.total_ms],
## because no reset makes or destroys time.
func baseline_ms() -> int:
	var total: int = _baseline_remitted_ms
	for state: VesselState in ledger.states():
		var record: PackedInt64Array = _baseline_of(state)
		total += record[0]
	return total


## Marks objective [param id] done or not done and emits
## [signal EventBus.objective_changed] when its state changed. Ids that the stage
## definition does not list are logged and ignored.
func set_objective(id: StringName, done: bool) -> void:
	if not _objectives.has(id):
		Log.warn(&"stage", "%s has no objective '%s'" % [stage_id, id])
		return
	if _objectives[id] == done:
		return
	_objectives[id] = done
	Events.objective_changed.emit(stage_id, id, done)


## Keeps objective [param objective_id] in step with the lifeline state of [param vessel]
## (docs/DECISIONS.md P32): done while the vessel has not reached event [param event_id],
## or, with [param done_when_reached], once it has. Evaluated now and after every age
## change of the vessel, so the objective reads the same state the prop shows (an event
## applies from its own age on). Tracking an objective again replaces the earlier tracking.
## Call it once the stage is ready; unknown objectives and events are logged and ignored.
func track_objective(
	objective_id: StringName,
	vessel: VesselState,
	event_id: StringName,
	done_when_reached: bool = false
) -> void:
	if not _objectives.has(objective_id):
		Log.warn(&"stage", "%s has no objective '%s' to track" % [stage_id, objective_id])
		return
	if vessel == null or vessel.lifeline.find_event(event_id) == null:
		Log.warn(
			&"stage",
			"%s: objective '%s' cannot track event '%s'" % [stage_id, objective_id, event_id]
		)
		return
	_untrack(objective_id)
	var tracked: _Tracked = _Tracked.new()
	tracked.vessel = vessel
	tracked.event_id = event_id
	tracked.done_when_reached = done_when_reached
	tracked.callback = _on_tracked_age_changed.bind(objective_id)
	vessel.age_changed.connect(tracked.callback)
	_tracked[objective_id] = tracked
	set_objective(objective_id, tracked.is_done())


## True when objective [param id] is marked done.
func is_objective_done(id: StringName) -> bool:
	return _objectives.get(id, false)


## True when the stage has objectives and every one is done.
func objectives_done() -> bool:
	return not _objectives.is_empty() and not _objectives.values().has(false)


## Remits the room's time to the bureau: emits [signal EventBus.remit_started], runs
## [method TimeLedger.remit], then emits [signal EventBus.remitted] and
## [signal EventBus.stage_completed]. Returns the amount remitted.
func remit() -> int:
	Events.remit_started.emit(stage_id)
	var amount: int = ledger.remit()
	Log.info(&"stage", "%s remitted %s" % [stage_id, TimeUnits.format_ledger(amount)])
	Events.remitted.emit(stage_id, amount)
	Events.stage_completed.emit(stage_id)
	return amount


## [param from] itself when it is a stage root, otherwise its nearest ancestor that is one,
## or null outside any stage.
static func find(from: Node) -> StageRoot:
	var node: Node = from
	while node != null:
		if node is StageRoot:
			return node as StageRoot
		node = node.get_parent()
	return null


## Makes the current state of every vessel in the room, and the remitted time, the
## baseline that [method reset_room] returns to.
func _take_baseline() -> void:
	_baseline.clear()
	for state: VesselState in ledger.states():
		_baseline[state] = _record_of(state)
	_baseline_remitted_ms = ledger.remitted_ms
	_traded.clear()


## Settles the vessels that left the room since the last confirmation and, when one of them
## traded, closes the books with a fresh baseline and the carry-out notice. Waits while the
## room is out of the tree.
func _confirm_departures() -> void:
	_confirm_queued = false
	if _departures.is_empty() or not is_inside_tree():
		# Out of the tree, the room's own vessels left with it: wait until it is back.
		return
	var settled: PackedStringArray = []
	for state: VesselState in _departures:
		_baseline.erase(state)
		_traded.erase(state)
		if _departures[state]:
			settled.append("'%s' at %s" % [state.id, TimeUnits.format_ledger(state.age_ms)])
	_departures.clear()
	if settled.is_empty():
		return
	_take_baseline()
	Log.info(
		&"stage",
		(
			"%s: carried out %s; books closed, new baseline %s"
			% [stage_id, ", ".join(settled), _total_text()]
		)
	)
	Events.notice.emit(CARRY_OUT_NOTICE_KEY, NOTICE_SECONDS)


func _on_vessel_registered(state: VesselState) -> void:
	if not is_node_ready():
		return
	if _departures.has(state):
		# Back before its departure was confirmed: moved inside the room.
		_departures.erase(state)
	elif not _baseline.has(state):
		# Carried in, spawned or come back: it joins with the age it has now.
		_baseline[state] = _record_of(state)


func _on_vessel_unregistered(state: VesselState) -> void:
	if not is_node_ready() or not is_inside_tree():
		return
	var record: PackedInt64Array = _baseline_of(state)
	_departures[state] = _traded.has(state) or record != _record_of(state)
	if not _confirm_queued:
		_confirm_queued = true
		_confirm_departures.call_deferred()


# Runs on every physics tick of a held transfer, so it allocates nothing.
func _on_transferred(past_id: StringName, future_id: StringName, _moved_ms: int) -> void:
	_mark_traded(past_id)
	_mark_traded(future_id)


func _mark_traded(id: StringName) -> void:
	var state: VesselState = ledger.get_state(id)
	if state != null:
		_traded[state] = true


func _untrack(objective_id: StringName) -> void:
	var tracked: _Tracked = _tracked.get(objective_id)
	if tracked == null:
		return
	if tracked.vessel.age_changed.is_connected(tracked.callback):
		tracked.vessel.age_changed.disconnect(tracked.callback)
	_tracked.erase(objective_id)


func _on_tracked_age_changed(_old_ms: int, _new_ms: int, objective_id: StringName) -> void:
	var tracked: _Tracked = _tracked.get(objective_id)
	if tracked != null:
		set_objective(objective_id, tracked.is_done())


## The baseline of the vessels in the ledger now, as a [method TimeLedger.snapshot].
func _baseline_book() -> Dictionary:
	var vessels: Dictionary = {}
	for state: VesselState in ledger.states():
		var record: PackedInt64Array = _baseline_of(state)
		vessels[String(state.id)] = {
			TimeLedger.SNAPSHOT_AGE: record[0],
			TimeLedger.SNAPSHOT_FLOOR: record[1],
		}
	return {
		TimeLedger.SNAPSHOT_REMITTED: _baseline_remitted_ms,
		TimeLedger.SNAPSHOT_VESSELS: vessels,
	}


func _total_text() -> String:
	return TimeUnits.format_ledger(ledger.total_ms())


## Age and floor of [param state] at the baseline, or now when it has no baseline record.
func _baseline_of(state: VesselState) -> PackedInt64Array:
	if _baseline.has(state):
		return _baseline[state]
	return _record_of(state)


## Age and floor of [param state] now.
static func _record_of(state: VesselState) -> PackedInt64Array:
	return PackedInt64Array([state.age_ms, state.rewind_floor_ms])
