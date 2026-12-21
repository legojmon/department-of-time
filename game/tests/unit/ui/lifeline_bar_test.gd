extends GdUnitTestSuite
## Unit tests for LifelineBar: label placement (rows, leaders that never cross a label,
## spans kept inside the bar) and the needle state.

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY


func test_label_span_starts_just_left_of_its_mark() -> void:
	var span: Vector2 = LifelineBar.label_span(100.0, 80.0, 0.0, 400.0)
	assert_float(span.x).is_equal(100.0 - LifelineBar.LABEL_LEAD)
	assert_float(span.y - span.x).is_equal(80.0)


func test_label_span_stays_inside_the_bar() -> void:
	var right: Vector2 = LifelineBar.label_span(390.0, 80.0, 0.0, 400.0)
	assert_float(right.y).is_less_equal(400.0)
	var left: Vector2 = LifelineBar.label_span(1.0, 80.0, 0.0, 400.0)
	assert_float(left.x).is_greater_equal(0.0)
	var wide: Vector2 = LifelineBar.label_span(10.0, 500.0, 0.0, 400.0)
	assert_float(wide.x).is_equal(0.0)


func test_apart_labels_share_the_first_row() -> void:
	var spans: Array[Vector2] = [Vector2(0.0, 80.0), Vector2(120.0, 200.0)]
	var anchors: PackedFloat32Array = [3.0, 123.0]
	var rows: PackedInt32Array = LifelineBar.assign_label_rows(spans, anchors, 2)
	assert_array(Array(rows)).is_equal([0, 0])
	assert_int(LifelineBar.rows_needed(rows)).is_equal(1)


func test_crowded_label_moves_up_when_its_leader_stays_clear() -> void:
	# The second mark lies past the first label, so its leader can run down beside it.
	var spans: Array[Vector2] = [Vector2(0.0, 80.0), Vector2(70.0, 150.0)]
	var anchors: PackedFloat32Array = [3.0, 90.0]
	var rows: PackedInt32Array = LifelineBar.assign_label_rows(spans, anchors, 2)
	assert_array(Array(rows)).is_equal([0, 1])
	assert_int(LifelineBar.rows_needed(rows)).is_equal(2)


func test_label_whose_leader_would_cross_a_lower_label_is_dropped() -> void:
	# The second mark sits under the first label: a leader from row 1 would cut through it.
	var spans: Array[Vector2] = [Vector2(0.0, 120.0), Vector2(40.0, 140.0)]
	var anchors: PackedFloat32Array = [3.0, 43.0]
	var rows: PackedInt32Array = LifelineBar.assign_label_rows(spans, anchors, 2)
	assert_array(Array(rows)).is_equal([0, -1])
	assert_int(LifelineBar.rows_needed(rows)).is_equal(1)


func test_rows_needed_of_none() -> void:
	assert_int(LifelineBar.rows_needed(PackedInt32Array())).is_equal(0)
	assert_int(LifelineBar.rows_needed(PackedInt32Array([-1, -1]))).is_equal(0)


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
