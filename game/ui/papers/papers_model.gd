class_name PapersModel
extends RefCounted
## What the papers clipboard (Tab) and the badge show: today's work order, collected
## documents, recovered memories and the remittance record (doc 20 §5).
##
## Read-only for views: every getter returns a copy, and [signal changed] says which tab's
## data moved. It is filled from [code]Events[/code] ([method bind_events]): a loaded stage
## fills the work order from its [StageDef], objective changes tick its lines and
## remittances add to the record. Documents and memories have no events yet; gameplay adds
## them with [method add_document] and [method add_memory].

## Data behind one tab changed.
signal changed(tab: Tab)

enum Tab { ORDERS, DOCUMENTS, MEMORIES, RECORD }

## Memory slots on the memories page; empty ones show the return time.
const MEMORY_SLOTS: int = 6
## Default return time (반납 시각) shown on the badge and in empty memory slots: 17:52.
const DEFAULT_RETURN_MS_OF_DAY: int = 17 * 3_600_000 + 52 * 60_000

var _stage_id: StringName = &""
var _title_key: String = ""
var _department_key: String = ""
var _floor_label: String = ""
var _objectives: Array[Dictionary] = []
var _documents: Array[Dictionary] = []
var _memories: Array[Dictionary] = []
var _return_ms_of_day: int = DEFAULT_RETURN_MS_OF_DAY
var _remits: Array[Dictionary] = []
var _remitted_total_ms: int = 0
var _bus: EventBus


## Fills the model from [param bus] (the [code]Events[/code] autoload) from now on.
func bind_events(bus: EventBus) -> void:
	unbind_events()
	_bus = bus
	bus.stage_loaded.connect(_on_stage_loaded)
	bus.objective_changed.connect(set_objective)
	bus.remitted.connect(record_remit)


## Stops listening to the bus given to [method bind_events].
func unbind_events() -> void:
	if _bus == null or not is_instance_valid(_bus):
		_bus = null
		return
	if _bus.stage_loaded.is_connected(_on_stage_loaded):
		_bus.stage_loaded.disconnect(_on_stage_loaded)
	if _bus.objective_changed.is_connected(set_objective):
		_bus.objective_changed.disconnect(set_objective)
	if _bus.remitted.is_connected(record_remit):
		_bus.remitted.disconnect(record_remit)
	_bus = null


## Starts a new work order from [param stage]: its title, department, floor and objectives,
## none of them done.
func load_stage(stage: StageDef) -> void:
	_stage_id = stage.id
	_title_key = stage.title_key
	_department_key = stage.department_key
	_floor_label = stage.floor_label
	_objectives.clear()
	for objective: ObjectiveDef in stage.objectives:
		if objective != null:
			_objectives.append({"id": objective.id, "text_key": objective.text_key, "done": false})
	changed.emit(Tab.ORDERS)


## Marks objective [param objective_id] of [param stage_id] done or not. Other stages'
## objectives are ignored.
func set_objective(stage_id: StringName, objective_id: StringName, done: bool) -> void:
	if stage_id != _stage_id:
		return
	for objective: Dictionary in _objectives:
		if objective["id"] == objective_id and objective["done"] != done:
			objective["done"] = done
			changed.emit(Tab.ORDERS)
			return


## Adds a remittance of [param amount_ms] by [param stage_id] to the record, with the
## stage's title key when the stage is known.
func record_remit(stage_id: StringName, amount_ms: int) -> void:
	var title_key: String = _title_key if stage_id == _stage_id else ""
	if title_key.is_empty():
		var stage: StageDef = Database.stage(stage_id)
		title_key = stage.title_key if stage != null else String(stage_id)
	_remits.append({"stage_id": stage_id, "title_key": title_key, "amount_ms": amount_ms})
	_remitted_total_ms += amount_ms
	changed.emit(Tab.RECORD)


## Files a document. Returns false when one with [param id] is already filed.
func add_document(
	id: StringName, title_key: String, body_key: String, handwritten: bool = false
) -> bool:
	for document: Dictionary in _documents:
		if document["id"] == id:
			return false
	_documents.append(
		{"id": id, "title_key": title_key, "body_key": body_key, "handwritten": handwritten}
	)
	changed.emit(Tab.DOCUMENTS)
	return true


## Adds a recovered memory. Returns false when it is already there or every slot is full.
func add_memory(id: StringName, title_key: String) -> bool:
	if _memories.size() >= MEMORY_SLOTS:
		return false
	for memory: Dictionary in _memories:
		if memory["id"] == id:
			return false
	_memories.append({"id": id, "title_key": title_key})
	changed.emit(Tab.MEMORIES)
	return true


## Sets the return time shown on the badge and the memories page.
func set_return_time(ms_of_day: int) -> void:
	_return_ms_of_day = posmod(ms_of_day, TimeUnits.MS_PER_DAY)
	changed.emit(Tab.MEMORIES)


## Work order header: stage_id, title_key, department_key, floor_label.
func order() -> Dictionary:
	return {
		"stage_id": _stage_id,
		"title_key": _title_key,
		"department_key": _department_key,
		"floor_label": _floor_label,
	}


## Objectives in order: id, text_key, done.
func objectives() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for objective: Dictionary in _objectives:
		copy.append(objective.duplicate())
	return copy


## The first objective not done, or an empty Dictionary when all are done (or none exist).
func current_objective() -> Dictionary:
	for objective: Dictionary in _objectives:
		if not objective["done"]:
			return objective.duplicate()
	return {}


## True when the order has objectives and all are done.
func all_done() -> bool:
	return not _objectives.is_empty() and current_objective().is_empty()


## Filed documents in the order they were filed: id, title_key, body_key, handwritten.
func documents() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for document: Dictionary in _documents:
		copy.append(document.duplicate())
	return copy


## Recovered memories, oldest first: id, title_key.
func memories() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for memory: Dictionary in _memories:
		copy.append(memory.duplicate())
	return copy


## Return time of day in milliseconds.
func return_ms_of_day() -> int:
	return _return_ms_of_day


## Remittances in order: stage_id, title_key, amount_ms.
func remits() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for remit: Dictionary in _remits:
		copy.append(remit.duplicate())
	return copy


## Total remitted today.
func remitted_total_ms() -> int:
	return _remitted_total_ms


func _on_stage_loaded(stage_id: StringName) -> void:
	var stage: StageDef = Database.stage(stage_id)
	if stage != null:
		load_stage(stage)
		return
	_stage_id = stage_id
	_title_key = ""
	_department_key = ""
	_floor_label = ""
	_objectives.clear()
	changed.emit(Tab.ORDERS)
