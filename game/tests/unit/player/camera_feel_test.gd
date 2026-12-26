extends GdUnitTestSuite
## Tests for CameraFeel: the landing dip is proportional to the fall speed and capped, the
## kick and the field-of-view punch stay small and return to rest, and the screen shake and
## view bob settings scale them down to nothing.

const FRAME: float = 1.0 / 120.0

var _feel: PlayerFeel
var _camera: CameraFeel


func before_test() -> void:
	_feel = PlayerFeel.new()
	_camera = CameraFeel.new(_feel)


func test_landing_dip_is_proportional_to_fall_speed() -> void:
	var slow: float = _deepest_dip(3.0)
	var fast: float = _deepest_dip(6.0)
	assert_float(slow).is_equal_approx(3.0 * _feel.landing_dip_per_speed, 0.0005)
	assert_float(fast).is_equal_approx(6.0 * _feel.landing_dip_per_speed, 0.0005)
	assert_float(fast / slow).is_equal_approx(2.0, 0.02)


func test_landing_dip_is_capped() -> void:
	assert_float(_deepest_dip(60.0)).is_equal_approx(_feel.landing_dip_max, 0.0005)


func test_small_drops_do_not_dip() -> void:
	assert_float(_deepest_dip(_feel.landing_min_fall_speed - 0.1)).is_equal(0.0)


func test_the_dip_goes_down_and_comes_back() -> void:
	_camera.land(7.0)
	var lowest: float = 0.0
	var highest: float = 0.0
	for _frame: int in 360:
		_camera.step(FRAME)
		lowest = minf(lowest, _camera.position_offset().y)
		highest = maxf(highest, _camera.position_offset().y)
	assert_float(lowest).is_less(-0.03)
	# Critically damped: it does not bounce above the rest height.
	assert_float(highest).is_less_equal(1e-5)
	assert_float(_camera.position_offset().y).is_equal_approx(0.0, 0.0005)


func test_fov_punch_never_exceeds_the_ceiling() -> void:
	# Even stacked punches (a latch right before a transfer start, twice) stay inside.
	var widest: float = 0.0
	for _burst: int in 4:
		_camera.latch(0)
		_camera.transfer_start()
		for _frame: int in 6:
			_camera.step(FRAME)
			widest = maxf(widest, absf(_camera.fov_offset()))
	assert_float(widest).is_greater(0.5)
	assert_float(widest).is_less_equal(PlayerFeel.MAX_FOV_PUNCH_DEGREES)


func test_a_single_transfer_punch_peaks_at_its_setting() -> void:
	_camera.transfer_start()
	var widest: float = 0.0
	# Fine steps: the peak comes 29 ms after the punch and is over in a few more.
	for _frame: int in 4000:
		_camera.step(0.0005)
		widest = maxf(widest, _camera.fov_offset())
	assert_float(widest).is_equal_approx(_feel.transfer_fov_punch_degrees, 0.01)
	assert_float(_camera.fov_offset()).is_equal_approx(0.0, 0.001)


func test_latch_kicks_up_and_away_from_the_emitter() -> void:
	_camera.latch(0)
	var past: Vector3 = _largest_rotation()
	assert_float(past.x).is_greater(0.0)
	# The past emitter is on the left: the view is pushed to the right (negative yaw).
	assert_float(past.y).is_less(0.0)
	_camera.reset()
	_camera.latch(1)
	var future: Vector3 = _largest_rotation()
	assert_float(future.x).is_greater(0.0)
	assert_float(future.y).is_greater(0.0)
	assert_float(rad_to_deg(past.x)).is_equal_approx(_feel.latch_kick_degrees, 0.01)
	assert_float(rad_to_deg(past.x)).is_less(1.0)


func test_strength_scales_the_latch() -> void:
	_camera.latch(0, 0.5)
	var half: Vector3 = _largest_rotation()
	assert_float(rad_to_deg(half.x)).is_equal_approx(_feel.latch_kick_degrees * 0.5, 0.01)


func test_screen_shake_off_removes_kick_and_punch_but_keeps_the_dip() -> void:
	_camera.shake_scale = 0.0
	_camera.latch(0)
	_camera.transfer_start()
	_camera.land(6.0)
	var turned: float = 0.0
	var widened: float = 0.0
	var dipped: float = 0.0
	for _frame: int in 120:
		_camera.step(FRAME)
		turned = maxf(turned, _camera.rotation_offset().length())
		widened = maxf(widened, absf(_camera.fov_offset()))
		dipped = minf(dipped, _camera.position_offset().y)
	assert_float(turned).is_equal(0.0)
	assert_float(widened).is_equal(0.0)
	assert_float(dipped).is_less(-0.03)


func test_screen_shake_scales_the_punch() -> void:
	_camera.shake_scale = 0.5
	_camera.transfer_start()
	var widest: float = 0.0
	for _frame: int in 4000:
		_camera.step(0.0005)
		widest = maxf(widest, _camera.fov_offset())
	assert_float(widest).is_equal_approx(_feel.transfer_fov_punch_degrees * 0.5, 0.01)


func test_view_bob_off_removes_the_dip() -> void:
	_camera.bob_scale = 0.0
	assert_float(_deepest_dip(7.0)).is_equal(0.0)


func test_reset_stops_everything() -> void:
	_camera.latch(1)
	_camera.transfer_start()
	_camera.land(7.0)
	_camera.step(0.03)
	_camera.reset()
	assert_vector(_camera.rotation_offset()).is_equal(Vector3.ZERO)
	assert_vector(_camera.position_offset()).is_equal(Vector3.ZERO)
	assert_float(_camera.fov_offset()).is_equal(0.0)


## Deepest dip, in metres (positive), after landing at [param fall_speed] m/s.
func _deepest_dip(fall_speed: float) -> float:
	_camera.reset()
	_camera.land(fall_speed)
	var lowest: float = 0.0
	for _frame: int in 480:
		_camera.step(FRAME * 0.25)
		lowest = minf(lowest, _camera.position_offset().y)
	return -lowest


## The rotation offset at its largest, by pitch.
func _largest_rotation() -> Vector3:
	var largest: Vector3 = Vector3.ZERO
	for _frame: int in 480:
		_camera.step(FRAME * 0.25)
		if absf(_camera.rotation_offset().x) > absf(largest.x):
			largest = _camera.rotation_offset()
	return largest


func test_a_setting_value_becomes_a_strength() -> void:
	assert_float(CameraFeel.scale_of(true)).is_equal(1.0)
	assert_float(CameraFeel.scale_of(false)).is_equal(0.0)
	assert_float(CameraFeel.scale_of(0.4)).is_equal_approx(0.4, 1e-6)
	assert_float(CameraFeel.scale_of(1)).is_equal(1.0)
	assert_float(CameraFeel.scale_of(0)).is_equal(0.0)
	# Out of range is clamped; no value, or a wrong one, leaves the reaction on.
	assert_float(CameraFeel.scale_of(3.0)).is_equal(1.0)
	assert_float(CameraFeel.scale_of(-1.0)).is_equal(0.0)
	assert_float(CameraFeel.scale_of(null)).is_equal(1.0)
	assert_float(CameraFeel.scale_of("off")).is_equal(1.0)


func test_the_optional_settings_are_followed_where_they_exist() -> void:
	var section: StringName = CameraFeel.SETTING_SECTION
	var camera: CameraFeel = CameraFeel.new()
	camera.shake_scale = 0.25
	camera.bob_scale = 0.25
	camera.read_settings()
	var expected_shake: float = 1.0
	var expected_bob: float = 1.0
	if Settings.has_setting(section, CameraFeel.SETTING_SCREEN_SHAKE):
		expected_shake = CameraFeel.scale_of(
			Settings.get_value(section, CameraFeel.SETTING_SCREEN_SHAKE)
		)
	if Settings.has_setting(section, CameraFeel.SETTING_VIEW_BOB):
		expected_bob = CameraFeel.scale_of(Settings.get_value(section, CameraFeel.SETTING_VIEW_BOB))
	assert_float(camera.shake_scale).is_equal_approx(expected_shake, 1e-6)
	assert_float(camera.bob_scale).is_equal_approx(expected_bob, 1e-6)
	assert_str(String(section)).is_equal("accessibility")
