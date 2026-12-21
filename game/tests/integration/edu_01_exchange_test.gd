extends GdUnitTestSuite
## Integration test of the first room's one lesson (docs/design/30-stage-edu-01.md §3-4):
## rewinding the fallen cabinet by two days makes the birthday cake live two days, and the
## room's total time never changes. Runs a scene with a StageRoot and the two edu_01 props,
## driven at 60 physics ticks per second through TransferDriver. The door is clear once the
## cabinet is younger than its "fallen" event (docs/DECISIONS.md P32: an event applies from
## its own age on), so the player lets go on the first tick past exactly two days.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const ROOM: String = "res://tests/integration/fixtures/edu_01_exchange_room.tscn"
const FRAME: float = 1.0 / 60.0
const MAX_FRAMES: int = 1200
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _room: StageRoot
var _cabinet: TimeVessel
var _cake: TimeVessel
var _events: Array = []
var _total_mismatches: PackedStringArray = []


func before_test() -> void:
	_events.clear()
	_total_mismatches.clear()
	var scene: PackedScene = load(ROOM)
	_room = auto_free(scene.instantiate() as StageRoot)
	_cabinet = _room.get_node(^"FallenCabinet/TimeVessel") as TimeVessel
	_cake = _room.get_node(^"BirthdayCake/TimeVessel") as TimeVessel
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(_on_progress)
	Events.transfer_stopped.connect(_on_stopped)
	Events.stage_reset.connect(_on_stage_reset)
	Events.objective_changed.connect(_on_objective_changed)


func after_test() -> void:
	Events.transfer_started.disconnect(_on_started)
	Events.transfer_progress.disconnect(_on_progress)
	Events.transfer_stopped.disconnect(_on_stopped)
	Events.stage_reset.disconnect(_on_stage_reset)
	Events.objective_changed.disconnect(_on_objective_changed)


func test_room_enters_with_the_designed_ages() -> void:
	add_child(_room)
	assert_int(_room.ledger.states().size()).is_equal(2)
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	assert_str(_cabinet.state.phase()).is_equal("fallen")
	assert_int(_room.rate_ms_per_s()).is_equal(12 * HOUR)


func test_rewinding_the_cabinet_two_days_ages_the_cake_two_days() -> void:
	add_child(_room)
	var total: int = _room.ledger.total_ms()
	var cabinet_start: int = _cabinet.state.age_ms
	var cake_start: int = _cake.state.age_ms
	var cabinet_chroma: float = _chroma(_cabinet)
	var cake_chroma: float = _chroma(_cake)

	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	var frames: int = _hold(driver, func() -> bool: return _door_is_clear())
	driver.release()

	# 2 days at 12 hours per second take 4 s at full rate plus half the 0.4 s ramp: 252
	# ticks. At exactly two days the cabinet is at the moment it fell, so it still lies
	# there; the next tick stands it up.
	assert_int(frames).is_equal(253)
	var moved: int = driver.session.moved_ms
	assert_int(moved - 2 * DAY).is_between(1, _one_tick_ms())
	assert_int(cabinet_start - _cabinet.state.age_ms).is_equal(moved)
	assert_int(_cake.state.age_ms - cake_start).is_equal(moved)
	assert_int(_room.ledger.total_ms()).is_equal(total)
	assert_array(Array(_total_mismatches)).is_empty()

	# Just before the moment it fell: standing, and the fall is still ahead.
	var fallen: LifelineEvent = _cabinet.state.lifeline.find_event(&"fallen")
	assert_int(_cabinet.state.age_ms).is_less(fallen.at_ms)
	assert_str(_cabinet.state.phase()).is_empty()
	assert_str(_cabinet.state.lifeline.phase_at(fallen.at_ms)).is_equal("fallen")
	assert_str(_cake.state.phase()).is_equal("cracked")
	assert_float(_chroma(_cabinet)).is_less(cabinet_chroma)
	assert_float(_chroma(_cake)).is_greater(cake_chroma)
	assert_float(_chroma(_cake)).is_equal_approx(_cake.state.chroma(), 1e-6)

	assert_int(_count("started")).is_equal(1)
	assert_object(_events[0][1]).is_same(_cabinet)
	assert_object(_events[0][2]).is_same(_cake)
	assert_int(_count("progress")).is_equal(frames)
	assert_array(_last("progress")).is_equal(["progress", moved])
	assert_int(_count("stopped")).is_equal(1)
	assert_array(_last("stopped")).is_equal(["stopped", moved, TransferSession.Stop.RELEASED])


func test_clearing_the_door_completes_the_first_objective() -> void:
	add_child(_room)
	_room.track_objective(&"clear_door", _cabinet.state, &"fallen")
	assert_bool(_room.is_objective_done(&"clear_door")).is_false()
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	_hold(driver, func() -> bool: return _room.is_objective_done(&"clear_door"))
	driver.release()
	assert_bool(_door_is_clear()).is_true()
	assert_int(_count("objective")).is_equal(1)
	assert_array(_last("objective")).is_equal(["objective", &"edu_01", &"clear_door", true])


func test_letting_go_halfway_leaves_both_halfway() -> void:
	add_child(_room)
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	for _frame: int in 132:
		driver.step(FRAME)
	driver.release()
	assert_int(22 * YEAR - _cabinet.state.age_ms).is_equal(DAY)
	assert_int(_cake.state.age_ms).is_equal(DAY + 2 * HOUR)
	assert_bool(_door_is_clear()).is_false()


func test_reversing_the_beam_undoes_the_transfer() -> void:
	add_child(_room)
	var forward: TransferDriver = TransferDriver.new(_cabinet, _cake)
	_hold(forward, func() -> bool: return _door_is_clear())
	forward.release()
	var back: TransferDriver = TransferDriver.new(_cake, _cabinet)
	_hold(back, func() -> bool: return _cabinet.state.age_ms >= 22 * YEAR)
	back.release()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	assert_str(_cabinet.state.phase()).is_equal("fallen")


func test_reset_room_restores_the_entry_distribution() -> void:
	add_child(_room)
	var driver: TransferDriver = TransferDriver.new(_cabinet, _cake)
	_hold(driver, func() -> bool: return _door_is_clear())
	driver.release()
	_room.reset_room()
	assert_int(_cabinet.state.age_ms).is_equal(22 * YEAR)
	assert_int(_cake.state.age_ms).is_equal(2 * HOUR)
	assert_float(_chroma(_cake)).is_equal_approx(_cake.state.chroma(), 1e-6)
	assert_array(_last("reset")).is_equal(["reset", &"edu_01"])


func test_the_wall_clock_alone_stops_at_a_quarter() -> void:
	var clock: TimeVessel = _add_clock()
	add_child(_room)
	var driver: TransferDriver = TransferDriver.new(_cabinet, clock)
	var frames: int = _hold(driver, func() -> bool: return false)
	assert_int(frames).is_less(MAX_FRAMES)
	assert_int(driver.session.stop).is_equal(TransferSession.Stop.FUTURE_FULL)
	assert_int(driver.session.moved_ms * 4).is_equal(2 * DAY)
	assert_bool(_door_is_clear()).is_false()
	assert_array(_last("stopped")).is_equal(
		["stopped", 12 * HOUR, TransferSession.Stop.FUTURE_FULL]
	)


func test_twelve_hours_in_the_clock_and_thirty_six_in_the_cake_also_clear_the_door() -> void:
	var clock: TimeVessel = _add_clock()
	add_child(_room)
	var total: int = _room.ledger.total_ms()
	var to_clock: TransferDriver = TransferDriver.new(_cabinet, clock)
	_hold(to_clock, func() -> bool: return false)
	var to_cake: TransferDriver = TransferDriver.new(_cabinet, _cake)
	_hold(to_cake, func() -> bool: return _door_is_clear())
	to_cake.release()
	assert_int(_cake.state.age_ms - 2 * HOUR - 36 * HOUR).is_between(1, _one_tick_ms())
	assert_int(clock.state.headroom_ms()).is_equal(0)
	assert_bool(clock.state.is_struck_off()).is_false()
	assert_bool(_door_is_clear()).is_true()
	assert_int(_room.ledger.total_ms()).is_equal(total)
	assert_array(Array(_total_mismatches)).is_empty()


## The clear_door condition of docs/design/30-stage-edu-01.md §4, read from the cabinet's
## lifeline state: it has not reached its "fallen" event.
func _door_is_clear() -> bool:
	return not _cabinet.state.has_reached(&"fallen")


## Most one tick at full rate can move, with the rounding of elapsed time to microseconds.
func _one_tick_ms() -> int:
	@warning_ignore("integer_division")
	return _room.rate_ms_per_s() / 60 + 100


## Steps [param driver] at 60 Hz until it stops, [param done] returns true or
## [constant MAX_FRAMES] ran, checking the ledger total on every tick. Returns the frames run.
func _hold(driver: TransferDriver, done: Callable) -> int:
	var total: int = _room.ledger.total_ms()
	var frames: int = 0
	while driver.is_running() and not done.call() and frames < MAX_FRAMES:
		driver.step(FRAME)
		frames += 1
		if _room.ledger.total_ms() != total:
			_total_mismatches.append(
				"frame %d: %d != %d" % [frames, _room.ledger.total_ms(), total]
			)
	return frames


func _add_clock() -> TimeVessel:
	var clock: TemporalProp = PropFactory.prop("WallClock", &"wall_clock")
	clock.position = Vector3(4.0, 1.8, 0.0)
	_room.add_child(clock)
	return PropFactory.vessel_of(clock)


func _chroma(vessel: TimeVessel) -> float:
	var mesh: MeshInstance3D = vessel.get_parent().get_node(^"Mesh") as MeshInstance3D
	return mesh.get_instance_shader_parameter(&"chroma")


func _count(kind: String) -> int:
	var count: int = 0
	for event: Array in _events:
		if event[0] == kind:
			count += 1
	return count


func _last(kind: String) -> Array:
	for index: int in range(_events.size() - 1, -1, -1):
		var event: Array = _events[index]
		if event[0] == kind:
			return event
	return []


func _on_started(past: Node, future: Node) -> void:
	_events.append(["started", past, future])


func _on_progress(moved_ms: int) -> void:
	_events.append(["progress", moved_ms])


func _on_stopped(moved_ms: int, reason: int) -> void:
	_events.append(["stopped", moved_ms, reason])


func _on_stage_reset(stage_id: StringName) -> void:
	_events.append(["reset", stage_id])


func _on_objective_changed(stage_id: StringName, objective_id: StringName, done: bool) -> void:
	_events.append(["objective", stage_id, objective_id, done])
