extends GdUnitTestSuite
## Tests for TransferDriver: the session on the stage ledger at the stage rate, the
## Events.transfer_* signals and the colour flow on both props.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const YEAR: int = TimeUnits.MS_PER_YEAR
## Moved in the first second at 12 h/s: 0.8 s worth after the 0.4 s ramp.
const FIRST_SECOND_MS: int = 34_560_000

var _stage: StageRoot
var _cabinet: TimeVessel
var _cake: TimeVessel
var _clock: TimeVessel
var _events: Array = []


func before_test() -> void:
	_events.clear()
	_stage = auto_free(PropFactory.stage())
	_cabinet = _add_prop("Cabinet", &"fallen_cabinet")
	_cake = _add_prop("Cake", &"birthday_cake")
	_clock = _add_prop("Clock", &"wall_clock")
	add_child(_stage)
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(_on_progress)
	Events.transfer_stopped.connect(_on_stopped)


func after_test() -> void:
	Events.transfer_started.disconnect(_on_started)
	Events.transfer_progress.disconnect(_on_progress)
	Events.transfer_stopped.disconnect(_on_stopped)


func test_start_announces_the_pair_and_begins_the_flow() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	assert_bool(driver.is_running()).is_true()
	assert_object(driver.past).is_same(_cabinet)
	assert_object(driver.future).is_same(_cake)
	assert_array(_events).has_size(1)
	assert_str(_events[0][0]).is_equal("started")
	assert_object(_events[0][1]).is_same(_cabinet)
	assert_object(_events[0][2]).is_same(_cake)
	for vessel: TimeVessel in [_cabinet, _cake]:
		var mesh: MeshInstance3D = PropFactory.mesh_of(vessel.get_parent())
		assert_that(mesh.get_instance_shader_parameter(&"flow_color")).is_equal(
			_cabinet.dominant_color()
		)
		assert_float(mesh.get_instance_shader_parameter(&"flow_amount")).is_equal(0.0)


func test_session_runs_at_the_stage_rate() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	assert_int(driver.step(1.0)).is_equal(FIRST_SECOND_MS)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR - FIRST_SECOND_MS)


func test_progress_reports_the_running_total() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	driver.step(0.1)
	driver.step(0.1)
	driver.step(0.0)
	assert_array(_events.slice(1)).is_equal([["progress", 540_000], ["progress", 2_160_000]])
	assert_int(driver.session.moved_ms).is_equal(2_160_000)


func test_flow_amount_follows_the_ramp() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	driver.step(0.2)
	var mesh: MeshInstance3D = PropFactory.mesh_of(_cake.get_parent())
	assert_float(mesh.get_instance_shader_parameter(&"flow_amount")).is_equal_approx(0.5, 1e-6)
	driver.step(0.5)
	assert_float(mesh.get_instance_shader_parameter(&"flow_amount")).is_equal(1.0)


func test_release_stops_once_and_ends_the_flow() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	driver.step(0.5)
	var moved: int = driver.session.moved_ms
	driver.release()
	driver.release()
	assert_int(driver.step(1.0)).is_equal(0)
	assert_bool(driver.is_running()).is_false()
	assert_array(_events.back()).is_equal(["stopped", moved, TransferSession.Stop.RELEASED])
	assert_int(_count("stopped")).is_equal(1)
	var mesh: MeshInstance3D = PropFactory.mesh_of(_cabinet.get_parent())
	assert_float(mesh.get_instance_shader_parameter(&"flow_amount")).is_equal(0.0)
	assert_that(mesh.get_instance_shader_parameter(&"flow_plane")).is_equal(
		ChromaDriver.IDLE_FLOW_PLANE
	)


func test_full_vessel_stops_the_transfer_with_its_reason() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _clock)
	for _frame: int in 120:
		driver.step(1.0 / 60.0)
	assert_bool(driver.is_running()).is_false()
	assert_array(_events.back()).is_equal(["stopped", 12 * HOUR, TransferSession.Stop.FUTURE_FULL])
	assert_int(_count("stopped")).is_equal(1)
	assert_int(_clock.state.age_ms).is_equal(18 * HOUR)


func test_invalid_pairs_never_start_and_stay_silent() -> void:
	var outsider: TemporalProp = auto_free(PropFactory.prop("Outsider", &"birthday_cake"))
	var other: StageRoot = auto_free(PropFactory.stage())
	other.add_child(outsider)
	add_child(other)
	var cases: Array = [
		[_cake, _cake],
		[_cabinet, PropFactory.vessel_of(outsider)],
		[null, _cake],
		[_cabinet, null],
	]
	for pair: Array in cases:
		var past: TimeVessel = pair[0]
		var future: TimeVessel = pair[1]
		var driver: TransferDriver = TransferDriver.new(past, future)
		assert_bool(driver.is_running()).is_false()
		assert_int(driver.step(1.0)).is_equal(0)
		driver.release()
	assert_array(_events).is_empty()


func test_locked_pair_does_not_start() -> void:
	_cake.state.locked = true
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	assert_int(driver.session.stop).is_equal(TransferSession.Stop.INVALID)
	assert_array(_events).is_empty()


func test_freed_vessel_ends_the_transfer() -> void:
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	driver.step(0.5)
	var cake_prop: Node = _cake.get_parent()
	_stage.remove_child(cake_prop)
	cake_prop.free()
	assert_int(driver.step(0.5)).is_equal(0)
	assert_bool(driver.is_running()).is_false()
	assert_array(_events.back()).is_equal(
		["stopped", driver.session.moved_ms, TransferSession.Stop.INVALID]
	)
	driver.release()
	assert_int(_count("stopped")).is_equal(1)


func _add_prop(prop_name: String, archetype_id: StringName) -> TimeVessel:
	var prop: TemporalProp = PropFactory.prop(prop_name, archetype_id)
	_stage.add_child(prop)
	return PropFactory.vessel_of(prop)


func _count(kind: String) -> int:
	var count: int = 0
	for event: Array in _events:
		if event[0] == kind:
			count += 1
	return count


func _on_started(past: Node, future: Node) -> void:
	_events.append(["started", past, future])


func _on_progress(moved_ms: int) -> void:
	_events.append(["progress", moved_ms])


func _on_stopped(moved_ms: int, reason: int) -> void:
	_events.append(["stopped", moved_ms, reason])
