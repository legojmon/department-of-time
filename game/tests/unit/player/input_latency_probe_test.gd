extends GdUnitTestSuite
## Tests for InputLatencyProbe with scripted clocks: frames, ticks and microseconds from a
## press to its first visible answer, per channel, and the statistics it reports.

var _probe: InputLatencyProbe
var _frame: int = 100
var _tick: int = 500
var _usec: int = 1_000_000


func before_test() -> void:
	_frame = 100
	_tick = 500
	_usec = 1_000_000
	_probe = InputLatencyProbe.new()
	_probe.set_clocks(
		func() -> int: return _frame, func() -> int: return _tick, func() -> int: return _usec
	)


func test_an_answer_in_the_same_frame_is_zero_frames() -> void:
	_probe.press(InputLatencyProbe.Channel.SELECT)
	_usec += 40
	_probe.respond(InputLatencyProbe.Channel.SELECT)
	assert_int(_probe.count(InputLatencyProbe.Channel.SELECT)).is_equal(1)
	assert_int(_probe.last_frames(InputLatencyProbe.Channel.SELECT)).is_equal(0)
	assert_int(_probe.worst_ticks(InputLatencyProbe.Channel.SELECT)).is_equal(0)
	assert_float(_probe.mean_usec(InputLatencyProbe.Channel.SELECT)).is_equal(40.0)


func test_frames_and_ticks_are_counted_until_the_answer() -> void:
	_probe.press(InputLatencyProbe.Channel.JUMP)
	_frame += 2
	_tick += 1
	_usec += 9000
	_probe.respond(InputLatencyProbe.Channel.JUMP)
	assert_int(_probe.last_frames(InputLatencyProbe.Channel.JUMP)).is_equal(2)
	assert_int(_probe.worst_ticks(InputLatencyProbe.Channel.JUMP)).is_equal(1)
	assert_bool(_probe.is_pending(InputLatencyProbe.Channel.JUMP)).is_false()


func test_a_second_press_keeps_the_first_time() -> void:
	_probe.press(InputLatencyProbe.Channel.TRANSFER)
	_frame += 1
	_probe.press(InputLatencyProbe.Channel.TRANSFER)
	_frame += 1
	_probe.respond(InputLatencyProbe.Channel.TRANSFER)
	assert_int(_probe.last_frames(InputLatencyProbe.Channel.TRANSFER)).is_equal(2)


func test_an_answer_without_a_press_is_ignored() -> void:
	_probe.respond(InputLatencyProbe.Channel.LOOK)
	assert_int(_probe.count(InputLatencyProbe.Channel.LOOK)).is_equal(0)
	assert_int(_probe.last_frames(InputLatencyProbe.Channel.LOOK)).is_equal(-1)
	assert_float(_probe.mean_frames(InputLatencyProbe.Channel.LOOK)).is_equal(-1.0)


func test_cancel_drops_the_waiting_press() -> void:
	_probe.press(InputLatencyProbe.Channel.SELECT)
	_probe.cancel(InputLatencyProbe.Channel.SELECT)
	_frame += 5
	_probe.respond(InputLatencyProbe.Channel.SELECT)
	assert_int(_probe.count(InputLatencyProbe.Channel.SELECT)).is_equal(0)


func test_channels_are_independent() -> void:
	_probe.press(InputLatencyProbe.Channel.SELECT)
	_probe.press(InputLatencyProbe.Channel.JUMP)
	_frame += 1
	_probe.respond(InputLatencyProbe.Channel.SELECT)
	_frame += 2
	_probe.respond(InputLatencyProbe.Channel.JUMP)
	assert_int(_probe.last_frames(InputLatencyProbe.Channel.SELECT)).is_equal(1)
	assert_int(_probe.last_frames(InputLatencyProbe.Channel.JUMP)).is_equal(3)


func test_statistics_cover_every_answer() -> void:
	for frames: int in [0, 0, 1, 3]:
		_probe.press(InputLatencyProbe.Channel.JUMP)
		_frame += frames
		_probe.respond(InputLatencyProbe.Channel.JUMP)
	assert_int(_probe.count(InputLatencyProbe.Channel.JUMP)).is_equal(4)
	assert_float(_probe.mean_frames(InputLatencyProbe.Channel.JUMP)).is_equal(1.0)
	assert_int(_probe.worst_frames(InputLatencyProbe.Channel.JUMP)).is_equal(3)
	assert_int(_probe.last_frames(InputLatencyProbe.Channel.JUMP)).is_equal(3)


func test_history_is_bounded() -> void:
	for _sample: int in InputLatencyProbe.HISTORY + 50:
		_probe.press(InputLatencyProbe.Channel.LOOK)
		_probe.respond(InputLatencyProbe.Channel.LOOK)
	assert_int(_probe.count(InputLatencyProbe.Channel.LOOK)).is_equal(InputLatencyProbe.HISTORY)


func test_disabled_probe_records_nothing() -> void:
	_probe.enabled = false
	_probe.press(InputLatencyProbe.Channel.SELECT)
	_probe.respond(InputLatencyProbe.Channel.SELECT)
	assert_int(_probe.count(InputLatencyProbe.Channel.SELECT)).is_equal(0)


func test_report_has_a_line_per_channel() -> void:
	_probe.press(InputLatencyProbe.Channel.SELECT)
	_probe.respond(InputLatencyProbe.Channel.SELECT)
	var lines: PackedStringArray = _probe.report().split("\n")
	assert_int(lines.size()).is_equal(InputLatencyProbe.Channel.size())
	assert_str(lines[InputLatencyProbe.Channel.SELECT]).contains("n=1")
	assert_str(lines[InputLatencyProbe.Channel.JUMP]).contains("jump")


func test_clear_forgets_everything() -> void:
	_probe.press(InputLatencyProbe.Channel.SELECT)
	_probe.respond(InputLatencyProbe.Channel.SELECT)
	_probe.press(InputLatencyProbe.Channel.JUMP)
	_probe.clear()
	assert_int(_probe.count(InputLatencyProbe.Channel.SELECT)).is_equal(0)
	assert_bool(_probe.is_pending(InputLatencyProbe.Channel.JUMP)).is_false()
