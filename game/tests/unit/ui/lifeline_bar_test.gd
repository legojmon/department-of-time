extends GdUnitTestSuite
## Unit tests for LifelineBar: label placement (rows, leaders that never cross a label,
## spans kept inside the bar) and the needle state.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY


func test_label_span_starts_just_left_of_its_mark() -> void:
	var span: Vector2 = LifelineLabels.place(100.0, 80.0, 0.0, 400.0)
	assert_float(span.x).is_equal(100.0 - LifelineLabels.LEAD)
	assert_float(span.y - span.x).is_equal(80.0)


func test_label_span_stays_inside_the_bar() -> void:
	var right: Vector2 = LifelineLabels.place(390.0, 80.0, 0.0, 400.0)
	assert_float(right.y).is_less_equal(400.0)
	var left: Vector2 = LifelineLabels.place(1.0, 80.0, 0.0, 400.0)
	assert_float(left.x).is_greater_equal(0.0)
	var wide: Vector2 = LifelineLabels.place(10.0, 500.0, 0.0, 400.0)
	assert_float(wide.x).is_equal(0.0)


func test_apart_labels_share_the_first_row() -> void:
	var spans: Array[Vector2] = [Vector2(0.0, 80.0), Vector2(120.0, 200.0)]
	var anchors: PackedFloat32Array = [3.0, 123.0]
	var rows: PackedInt32Array = LifelineLabels.assign_rows(spans, anchors, 2)
	assert_array(Array(rows)).is_equal([0, 0])
	assert_int(LifelineLabels.rows_needed(rows)).is_equal(1)


func test_crowded_label_moves_up_when_its_leader_stays_clear() -> void:
	# The second mark lies past the first label, so its leader can run down beside it.
	var spans: Array[Vector2] = [Vector2(0.0, 80.0), Vector2(70.0, 150.0)]
	var anchors: PackedFloat32Array = [3.0, 90.0]
	var rows: PackedInt32Array = LifelineLabels.assign_rows(spans, anchors, 2)
	assert_array(Array(rows)).is_equal([0, 1])
	assert_int(LifelineLabels.rows_needed(rows)).is_equal(2)


func test_label_whose_leader_would_cross_a_lower_label_is_dropped() -> void:
	# The second mark sits under the first label: a leader from row 1 would cut through it.
	var spans: Array[Vector2] = [Vector2(0.0, 120.0), Vector2(40.0, 140.0)]
	var anchors: PackedFloat32Array = [3.0, 43.0]
	var rows: PackedInt32Array = LifelineLabels.assign_rows(spans, anchors, 2)
	assert_array(Array(rows)).is_equal([0, -1])
	assert_int(LifelineLabels.rows_needed(rows)).is_equal(1)


func test_rows_needed_of_none() -> void:
	assert_int(LifelineLabels.rows_needed(PackedInt32Array())).is_equal(0)
	assert_int(LifelineLabels.rows_needed(PackedInt32Array([-1, -1]))).is_equal(0)


func test_show_state_snaps_for_a_new_line_and_marks_struck() -> void:
	var bar: LifelineBar = auto_free(LifelineBar.new())
	bar.size = Vector2(400.0, 60.0)
	add_child(bar)
	var line: Lifeline = Fixtures.lifeline(12 * DAY, [DAY, 5 * DAY])
	bar.show_state(line, 2 * HOUR)
	assert_int(bar.shown_age_ms()).is_equal(2 * HOUR)
	assert_bool(bar.is_struck()).is_false()
	bar.set_struck(true)
	assert_bool(bar.is_struck()).is_true()
	assert_float(bar.age_to_x(0.0)).is_less(bar.age_to_x(float(12 * DAY)))


func test_barcode_strip_fills_bar_by_bar_with_age() -> void:
	var bar: LifelineBar = _bar(true)
	var line: Lifeline = Fixtures.lifeline(12 * DAY)
	bar.show_state(line, 0)
	bar.snap()
	var total: int = BarcodePattern.bar_count(bar.barcode_bars())
	assert_int(total).is_greater(20)
	assert_int(bar.lit_bars()).is_equal(0)
	var previous: int = 0
	for day: int in range(1, 13):
		bar.show_state(line, day * DAY)
		bar.snap()
		assert_int(bar.lit_bars()).is_greater_equal(previous)
		previous = bar.lit_bars()
	assert_int(previous).is_equal(total)


func test_barcode_strip_is_taller_than_the_plain_line() -> void:
	var plain: LifelineBar = _bar(false)
	var strip: LifelineBar = _bar(true)
	assert_float(strip.get_combined_minimum_size().y).is_greater(
		plain.get_combined_minimum_size().y
	)


func test_barcode_seed_changes_the_pattern_not_the_scale() -> void:
	var first: LifelineBar = _bar(true)
	var second: LifelineBar = _bar(true)
	first.barcode_seed = 11
	second.barcode_seed = 29
	assert_bool(first.barcode_bars() == second.barcode_bars()).is_false()
	var line: Lifeline = Fixtures.lifeline(12 * DAY)
	first.show_state(line, 3 * DAY)
	second.show_state(line, 3 * DAY)
	assert_float(first.age_to_x(float(3 * DAY))).is_equal(second.age_to_x(float(3 * DAY)))


func test_windows_of_one_span_share_one_scale() -> void:
	# A cabinet of forty years and a cake of twelve days: the same two days move both
	# needles the same distance once both bars show a window of the same span.
	var year: int = TimeUnits.MS_PER_YEAR
	var past: LifelineBar = _bar(true)
	var future: LifelineBar = _bar(true)
	past.show_state(Fixtures.lifeline(40 * year), 22 * year)
	future.show_state(Fixtures.lifeline(12 * DAY), 2 * HOUR)
	var span: int = 15 * DAY
	past.set_window(22 * year - 13 * DAY, span)
	future.set_window(-DAY, span)
	assert_bool(past.has_window()).is_true()
	var past_step: float = (
		past.age_to_x(float(22 * year)) - past.age_to_x(float(22 * year - 2 * DAY))
	)
	var future_step: float = (
		future.age_to_x(float(2 * HOUR + 2 * DAY)) - future.age_to_x(float(2 * HOUR))
	)
	assert_float(past_step).is_greater(10.0)
	assert_float(past_step).is_equal_approx(future_step, 0.01)
	assert_int(past.major_tick_ms()).is_equal(future.major_tick_ms())


func test_window_keeps_positions_on_the_track() -> void:
	var bar: LifelineBar = _bar(true)
	var year: int = TimeUnits.MS_PER_YEAR
	bar.show_state(Fixtures.lifeline(40 * year), 22 * year)
	bar.set_window(22 * year - 10 * DAY, 20 * DAY)
	var left: float = LifelineBar.PAD_X
	var right: float = bar.size.x - LifelineBar.PAD_X
	assert_float(bar.age_to_x(0.0)).is_equal(left)
	assert_float(bar.age_to_x(float(40 * year))).is_equal(right)
	assert_float(bar.age_to_x(float(22 * year))).is_equal_approx((left + right) * 0.5, 0.01)
	bar.clear_window()
	assert_bool(bar.has_window()).is_false()
	assert_float(bar.age_to_x(float(20 * year))).is_equal_approx((left + right) * 0.5, 0.01)


func test_window_reaching_past_the_ends_leaves_the_line_short() -> void:
	# The window starts a day before the cake existed and ends two days after its end.
	var bar: LifelineBar = _bar(true)
	bar.show_state(Fixtures.lifeline(12 * DAY), 0)
	bar.snap()
	bar.set_window(-DAY, 15 * DAY)
	assert_float(bar.age_to_x(0.0)).is_greater(LifelineBar.PAD_X + 10.0)
	assert_float(bar.age_to_x(float(12 * DAY))).is_less(bar.size.x - LifelineBar.PAD_X - 10.0)
	assert_int(bar.lit_bars()).is_equal(0)
	bar.show_state(bar.lifeline, 12 * DAY)
	bar.snap()
	assert_int(bar.lit_bars()).is_greater(20)
	assert_int(bar.lit_bars()).is_less(BarcodePattern.bar_count(bar.barcode_bars()))


func test_major_tick_is_zero_without_a_line() -> void:
	var bar: LifelineBar = _bar(true)
	assert_int(bar.major_tick_ms()).is_equal(0)
	assert_int(bar.lit_bars()).is_equal(0)


func _bar(as_barcode: bool) -> LifelineBar:
	var bar: LifelineBar = auto_free(LifelineBar.new())
	bar.barcode = as_barcode
	bar.size = Vector2(740.0, 80.0)
	add_child(bar)
	return bar
