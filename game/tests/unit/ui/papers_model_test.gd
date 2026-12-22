extends GdUnitTestSuite
## Unit tests for PapersModel: the work order, objectives, filed documents, memories and
## the day's remittances shown on the papers screen (docs/design/20-ui-typography.md §5).

const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _model: PapersModel
var _bus: EventBus
var _changes: Array[PapersModel.Tab] = []


func before_test() -> void:
	_model = PapersModel.new()
	_bus = auto_free(EventBus.new())
	_changes.clear()
	_model.changed.connect(func(tab: PapersModel.Tab) -> void: _changes.append(tab))


func after_test() -> void:
	_model.unbind_events()


func test_loading_a_stage_starts_its_order() -> void:
	_model.load_stage(_stage())
	var order: Dictionary = _model.order()
	var stage_id: StringName = order["stage_id"]
	assert_str(String(stage_id)).is_equal("test_room")
	assert_str(order["title_key"]).is_equal("stage.test.title")
	assert_int(_model.objectives().size()).is_equal(2)
	var current: StringName = _model.current_objective()["id"]
	assert_str(String(current)).is_equal("first")
	assert_bool(_model.all_done()).is_false()
	assert_array(_changes).contains([PapersModel.Tab.ORDERS])


func test_objectives_tick_in_order() -> void:
	_model.load_stage(_stage())
	_model.set_objective(&"test_room", &"first", true)
	var current: StringName = _model.current_objective()["id"]
	assert_str(String(current)).is_equal("second")
	_model.set_objective(&"other_room", &"second", true)
	assert_bool(_model.all_done()).is_false()
	_model.set_objective(&"test_room", &"second", true)
	assert_bool(_model.all_done()).is_true()
	assert_bool(_model.current_objective().is_empty()).is_true()


func test_getters_return_copies() -> void:
	_model.load_stage(_stage())
	var objectives: Array[Dictionary] = _model.objectives()
	objectives[0]["done"] = true
	assert_bool(_model.objectives()[0]["done"]).is_false()


func test_documents_and_memories_are_filed_once() -> void:
	assert_bool(_model.add_document(&"memo", "doc.memo.title", "doc.memo.body", true)).is_true()
	assert_bool(_model.add_document(&"memo", "doc.memo.title", "doc.memo.body")).is_false()
	assert_int(_model.documents().size()).is_equal(1)
	assert_bool(_model.documents()[0]["handwritten"]).is_true()
	for index: int in PapersModel.MEMORY_SLOTS:
		assert_bool(_model.add_memory(StringName("m%d" % index), "memory.key")).is_true()
	assert_bool(_model.add_memory(&"one_more", "memory.key")).is_false()
	assert_bool(_model.add_memory(&"m0", "memory.key")).is_false()


func test_remittances_add_up() -> void:
	_model.load_stage(_stage())
	_model.record_remit(&"test_room", 22 * YEAR)
	_model.record_remit(&"test_room", 3 * DAY)
	assert_int(_model.remits().size()).is_equal(2)
	assert_int(_model.remitted_total_ms()).is_equal(22 * YEAR + 3 * DAY)
	assert_str(_model.remits()[0]["title_key"]).is_equal("stage.test.title")
	assert_array(_changes).contains([PapersModel.Tab.RECORD])


func test_return_time_wraps_the_day() -> void:
	assert_int(_model.return_ms_of_day()).is_equal(PapersModel.DEFAULT_RETURN_MS_OF_DAY)
	_model.set_return_time(DAY + 60_000)
	assert_int(_model.return_ms_of_day()).is_equal(60_000)


func test_events_fill_the_model() -> void:
	_model.bind_events(_bus)
	_bus.stage_loaded.emit(&"edu_01")
	var stage_id: StringName = _model.order()["stage_id"]
	assert_str(String(stage_id)).is_equal("edu_01")
	assert_bool(_model.objectives().is_empty()).is_false()
	var first: StringName = _model.current_objective()["id"]
	_bus.objective_changed.emit(&"edu_01", first, true)
	assert_bool(_model.objectives()[0]["done"]).is_true()
	_bus.remitted.emit(&"edu_01", YEAR)
	assert_int(_model.remitted_total_ms()).is_equal(YEAR)
	_model.unbind_events()
	_bus.remitted.emit(&"edu_01", YEAR)
	assert_int(_model.remitted_total_ms()).is_equal(YEAR)


func _stage() -> StageDef:
	var stage: StageDef = StageDef.new()
	stage.id = &"test_room"
	stage.title_key = "stage.test.title"
	stage.department_key = "department.test"
	stage.floor_label = "B1"
	var objectives: Array[ObjectiveDef] = []
	for id: StringName in [&"first", &"second"]:
		var objective: ObjectiveDef = ObjectiveDef.new()
		objective.id = id
		objective.text_key = "objective.%s" % id
		objectives.append(objective)
	stage.objectives = objectives
	return stage
