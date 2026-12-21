class_name StageRoot
extends Node3D
## Root script of every stage scene: owns the room's [TimeLedger] and its objectives.
##
## The ledger exists from construction, so the TimeVessels inside the scene register with it
## in their own [code]_ready()[/code], which runs before this node's. [method _ready] then
## records every vessel's entry age and floor, and a vessel that registers later (a prop
## carried in or spawned) is recorded when it arrives; [method reset_room] returns every
## vessel in the room to its record. Records follow the vessel, not its ledger id, so a prop
## moved inside the room is still reset with the others and the total stays the same. The
## rate, title and
## objectives come from the [StageDef] with [member stage_id]; a stage without a definition
## (a test fixture) still has a working ledger but a rate of 0, so nothing can transfer.
## State changes are announced on [code]Events[/code].

## Group every stage root is in.
const GROUP: StringName = &"stage_root"

## Id of the [StageDef] of this stage.
@export var stage_id: StringName = &""

## The room's book of time. Written only through its own methods.
var ledger: TimeLedger = TimeLedger.new()

var _entry_remitted_ms: int = 0
## Age and floor of each vessel when it entered the room, keyed by its ledger record.
var _entry_records: Dictionary[VesselState, PackedInt64Array] = {}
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


func _ready() -> void:
	_entry_remitted_ms = ledger.remitted_ms
	for state: VesselState in ledger.states():
		_record_entry(state)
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


## The [StageDef] of this stage, or null when [member stage_id] has none.
func definition() -> StageDef:
	return Database.stage(stage_id)


## Transfer rate of the room in milliseconds per real second: the definition's
## [member StageDef.rate_override], or its scale's default. 0 without a definition.
func rate_ms_per_s() -> int:
	var stage_def: StageDef = definition()
	return stage_def.rate_ms_per_s() if stage_def != null else 0


## Returns every vessel in the room to the age and floor it had on entry (the R key), and
## the remitted time to its entry value, then emits [signal EventBus.stage_reset].
func reset_room() -> void:
	ledger.restore(_entry_book())
	Log.info(&"stage", "%s reset to entry, total %s" % [stage_id, _total_text()])
	Events.stage_reset.emit(stage_id)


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


func _record_entry(state: VesselState) -> void:
	_entry_records[state] = PackedInt64Array([state.age_ms, state.rewind_floor_ms])


func _on_vessel_registered(state: VesselState) -> void:
	if is_node_ready() and not _entry_records.has(state):
		_record_entry(state)


## The entry records of the vessels in the ledger now, as a [method TimeLedger.snapshot].
func _entry_book() -> Dictionary:
	var vessels: Dictionary = {}
	for state: VesselState in ledger.states():
		var current: PackedInt64Array = [state.age_ms, state.rewind_floor_ms]
		var entry: PackedInt64Array = _entry_records.get(state, current)
		vessels[String(state.id)] = {
			TimeLedger.SNAPSHOT_AGE: entry[0],
			TimeLedger.SNAPSHOT_FLOOR: entry[1],
		}
	return {
		TimeLedger.SNAPSHOT_REMITTED: _entry_remitted_ms,
		TimeLedger.SNAPSHOT_VESSELS: vessels,
	}


func _total_text() -> String:
	return TimeUnits.format_ledger(ledger.total_ms())
