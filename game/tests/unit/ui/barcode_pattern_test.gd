extends GdUnitTestSuite
## Unit tests for BarcodePattern: the bar layout behind the level strips of the HUD and the
## printed marks on forms (C21). Layouts must be stable between frames, stay inside their
## strip and fill from the left one bar at a time.

const LENGTH: float = 720.0


func test_same_length_and_seed_give_the_same_bars() -> void:
	var first: PackedFloat32Array = BarcodePattern.layout(LENGTH, 11)
	var second: PackedFloat32Array = BarcodePattern.layout(LENGTH, 11)
	assert_bool(first == second).is_true()
	assert_int(BarcodePattern.bar_count(first)).is_greater(40)


func test_seeds_give_different_bars() -> void:
	var past: PackedFloat32Array = BarcodePattern.layout(LENGTH, 11)
	var future: PackedFloat32Array = BarcodePattern.layout(LENGTH, 29)
	assert_bool(past == future).is_false()


func test_bars_stay_inside_the_strip_in_order_without_touching() -> void:
	for seed_value: int in [0, 5, 11, 29, 1848]:
		for length: float in [37.0, 400.0, LENGTH, 1443.5]:
			var bars: PackedFloat32Array = BarcodePattern.layout(length, seed_value)
			var previous_end: float = -1.0
			for index: int in range(0, bars.size(), 2):
				var x: float = bars[index]
				var width: float = bars[index + 1]
				assert_float(x).is_greater_equal(0.0)
				assert_float(x).is_greater(previous_end)
				assert_float(width).is_greater_equal(BarcodePattern.MODULE_PX * 0.5)
				assert_float(x + width).is_less_equal(length + 0.001)
				previous_end = x + width


func test_bar_widths_vary() -> void:
	var bars: PackedFloat32Array = BarcodePattern.layout(LENGTH, 11)
	var widths: Dictionary[float, bool] = {}
	for index: int in range(1, bars.size(), 2):
		widths[bars[index]] = true
	assert_int(widths.size()).is_greater_equal(3)


func test_strip_shorter_than_a_module_has_no_bars() -> void:
	assert_int(BarcodePattern.layout(1.0, 3).size()).is_equal(0)
	assert_int(BarcodePattern.layout(0.0, 3).size()).is_equal(0)
	assert_int(BarcodePattern.layout(100.0, 3, 0.0).size()).is_equal(0)


func test_module_width_scales_the_bars() -> void:
	var thin: PackedFloat32Array = BarcodePattern.layout(LENGTH, 7, 2.0)
	var thick: PackedFloat32Array = BarcodePattern.layout(LENGTH, 7, 4.0)
	assert_int(BarcodePattern.bar_count(thick)).is_less(BarcodePattern.bar_count(thin))
	assert_float(thick[1]).is_equal(thin[1] * 2.0)


func test_lit_count_fills_from_the_left_and_never_drops() -> void:
	var bars: PackedFloat32Array = BarcodePattern.layout(LENGTH, 29)
	var total: int = BarcodePattern.bar_count(bars)
	assert_int(BarcodePattern.lit_count(bars, 0.0)).is_equal(0)
	assert_int(BarcodePattern.lit_count(bars, LENGTH)).is_equal(total)
	var previous: int = 0
	var fill: float = 0.0
	while fill <= LENGTH:
		var lit: int = BarcodePattern.lit_count(bars, fill)
		assert_int(lit).is_greater_equal(previous)
		previous = lit
		fill += 9.0


func test_bar_lights_once_the_fill_reaches_its_middle() -> void:
	var bars: PackedFloat32Array = BarcodePattern.layout(LENGTH, 5)
	var middle: float = bars[0] + bars[1] * 0.5
	assert_int(BarcodePattern.lit_count(bars, middle - 0.01)).is_equal(0)
	assert_int(BarcodePattern.lit_count(bars, middle)).is_equal(1)


func test_lit_for_fraction_clamps() -> void:
	var bars: PackedFloat32Array = BarcodePattern.layout(LENGTH, 5)
	var total: int = BarcodePattern.bar_count(bars)
	assert_int(BarcodePattern.lit_for_fraction(bars, -0.5, LENGTH)).is_equal(0)
	assert_int(BarcodePattern.lit_for_fraction(bars, 2.0, LENGTH)).is_equal(total)
	var half: int = BarcodePattern.lit_for_fraction(bars, 0.5, LENGTH)
	assert_float(float(half) / float(total)).is_between(0.4, 0.6)
