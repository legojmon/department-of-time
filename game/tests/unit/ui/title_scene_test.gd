extends GdUnitTestSuite
## Unit tests for the picture behind the title: nothing moves until time runs, the rain falls
## for exactly as long as asked, the camera stays within the reach of the plates, and 출근
## waits for the rain before the game is asked for.

const SCENE: String = "res://ui/title_scene/title_scene.tscn"
const MENU: String = "res://ui/menus/title.tscn"


func test_the_rain_hangs_until_time_runs() -> void:
	var scene: TitleScene = _scene()
	await await_millis(200)
	assert_float(scene.fallen()).is_equal(0.0)
	assert_bool(scene.is_time_running()).is_false()


func test_time_runs_for_as_long_as_asked_and_stops() -> void:
	var scene: TitleScene = _scene()
	var ended: Array[bool] = [false]
	scene.time_ran.connect(func() -> void: ended[0] = true)
	scene.run_time(0.3)
	assert_bool(scene.is_time_running()).is_true()
	await await_millis(700)
	assert_bool(ended[0]).is_true()
	assert_bool(scene.is_time_running()).is_false()
	# Reaching its speed costs a little of the distance.
	var fallen: float = scene.fallen()
	var most: float = TitleWeather.FALL_SPEED * 0.3 + 0.001
	assert_float(fallen).is_between(TitleWeather.FALL_SPEED * 0.2, most)
	await await_millis(150)
	assert_float(scene.fallen()).is_equal(fallen)


func test_the_camera_stays_within_a_few_centimetres() -> void:
	for step: int in 2000:
		var at: Vector3 = TitleScene.drift_at(step * 0.37)
		assert_bool(absf(at.x) <= TitleScene.DRIFT.x).is_true()
		assert_bool(absf(at.y) <= TitleScene.DRIFT.y).is_true()
		assert_bool(absf(at.z) <= TitleScene.DRIFT.z).is_true()


func test_wide_views_crop_and_narrow_views_keep_the_height() -> void:
	var full: float = TitleScene.frame_height(16.0 / 9.0)
	assert_float(TitleScene.frame_height(4.0 / 3.0)).is_equal_approx(full, 0.0001)
	assert_float(TitleScene.frame_height(21.0 / 9.0)).is_less(full)


func test_every_quality_tier_can_be_applied() -> void:
	var scene: TitleScene = _scene()
	for tier: TitleScene.Tier in [
		TitleScene.Tier.HIGH, TitleScene.Tier.LOW, TitleScene.Tier.BALANCED
	]:
		scene.apply_tier(tier)
		var rain: MultiMeshInstance3D = scene.get_node(^"Weather/Rain") as MultiMeshInstance3D
		assert_int(rain.multimesh.visible_instance_count).is_equal(TitleWeather.RAIN_COUNT[tier])


func test_clock_in_lets_time_run_before_the_game_is_asked_for() -> void:
	var menu: TitleMenu = (load(MENU) as PackedScene).instantiate() as TitleMenu
	add_child(menu)
	auto_free(menu)
	var scene: TitleScene = menu.background_viewport().get_child(0) as TitleScene
	assert_object(scene).is_not_null()
	var fallen_at_start: Array[float] = [-1.0]
	menu.start_requested.connect(func() -> void: fallen_at_start[0] = scene.fallen())
	menu.choose(TitleMenu.Item.START)
	await await_millis(300)
	assert_float(fallen_at_start[0]).is_equal(-1.0)
	assert_bool(scene.is_time_running()).is_true()
	await await_millis(900)
	assert_float(fallen_at_start[0]).is_greater(1.0)


func test_a_pushed_sign_swings_and_stops_dead() -> void:
	var parts: TitleParts = _scene().parts()
	assert_bool(parts.is_still()).is_true()
	parts.push_sign(1.0)
	var widest: float = 0.0
	for step: int in 900:
		parts._process(0.0166)
		widest = maxf(widest, absf(parts.swing()))
	assert_float(rad_to_deg(widest)).is_between(3.0, 12.0)
	assert_float(parts.swing()).is_equal(0.0)
	assert_bool(parts.is_still()).is_true()


func test_reduced_motion_makes_the_sign_swing_less() -> void:
	var parts: TitleParts = _scene().parts()
	parts.calm = true
	parts.push_sign(1.0)
	var widest: float = 0.0
	for step: int in 300:
		parts._process(0.0166)
		widest = maxf(widest, absf(parts.swing()))
	assert_float(rad_to_deg(widest)).is_between(0.2, 3.0)


func test_the_clock_strains_but_never_reaches_the_next_minute() -> void:
	var parts: TitleParts = _scene().parts()
	parts.strain_clock()
	var furthest: float = 0.0
	for step: int in 120:
		parts._process(0.0166)
		furthest = maxf(furthest, parts.strained())
	assert_float(furthest).is_between(0.5, 0.95)
	assert_float(parts.strained()).is_equal_approx(0.0, 0.001)


func test_the_lamp_burns_while_held_and_stays_when_switched() -> void:
	var parts: TitleParts = _scene().parts()
	parts.hold_lamp(true)
	_run(parts, 2.0)
	assert_float(parts.lamp_level()).is_equal(1.0)
	parts.hold_lamp(false)
	_run(parts, 1.0)
	assert_float(parts.lamp_level()).is_equal(0.0)
	parts.toggle_lamp()
	_run(parts, 2.0)
	assert_float(parts.lamp_level()).is_equal(1.0)
	parts.toggle_lamp()
	_run(parts, 1.0)
	assert_float(parts.lamp_level()).is_equal(0.0)


func test_the_form_and_the_person_go_back_to_rest() -> void:
	var parts: TitleParts = _scene().parts()
	parts.hold_sheet(true)
	parts.look_round(true)
	_run(parts, 3.0)
	assert_float(parts.lifted()).is_equal(1.0)
	assert_float(parts.turned()).is_equal(1.0)
	parts.hold_sheet(false)
	parts.let_go_of_person()
	_run(parts, 6.0)
	assert_float(parts.lifted()).is_equal(0.0)
	assert_float(parts.turned()).is_equal(0.0)


func test_the_person_looks_round_after_a_long_idle_only() -> void:
	var scene: TitleScene = _scene()
	scene.set_process(false)
	scene._process(TitleScene.IDLE_LOOK_S - 1.0)
	_run(scene.parts(), 0.3)
	assert_float(scene.parts().turned()).is_equal(0.0)
	scene._process(2.0)
	_run(scene.parts(), 0.3)
	assert_float(scene.parts().turned()).is_greater(0.1)


func test_looking_at_clock_in_lets_the_rain_slip_and_catch_itself() -> void:
	var scene: TitleScene = _scene()
	scene.set_process(false)
	scene.slip()
	for step: int in 30:
		scene._process(0.0166)
	assert_float(scene.fallen()).is_equal_approx(TitleWeather.SLIP_M, 0.0005)
	assert_bool(scene.is_still()).is_true()


func test_touched_drops_give_way_and_stop() -> void:
	var scene: TitleScene = _scene()
	var rain: TitleNearRain = scene.weather().near_rain
	var eye: Camera3D = scene.get_node(^"Camera") as Camera3D
	var drop: int = rain.largest(eye, 0.0)
	assert_int(drop).is_greater_equal(0)
	var hung: Vector3 = rain.place(drop, 0.0)
	var at: Vector2 = eye.unproject_position(hung)
	assert_int(rain.touch(eye, at + Vector2(1.0, 0.0), Vector2(1.5, 0.0), 0.0)).is_greater(0)
	for step: int in 400:
		rain._process(0.0166)
	assert_bool(rain.is_moving()).is_false()
	assert_float(rain.place(drop, 0.0).x).is_greater(hung.x)


func test_everything_that_can_be_touched_is_in_view() -> void:
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i(1920, 1080)
	view.own_world_3d = true
	add_child(view)
	auto_free(view)
	var scene: TitleScene = (load(SCENE) as PackedScene).instantiate() as TitleScene
	view.add_child(scene)
	await await_idle_frame()
	for thing: int in TitleScene.Spot.size():
		var area: Rect2 = scene.spot_rect(thing as TitleScene.Spot)
		var seen: bool = area.has_area() and Rect2(0.0, 0.0, 1.0, 1.0).encloses(area)
		var spot_name: String = TitleScene.Spot.keys()[thing]
		assert_bool(seen).override_failure_message("%s at %s" % [spot_name, area]).is_true()


func test_the_street_can_be_reached_with_the_keyboard() -> void:
	var menu: TitleMenu = (load(MENU) as PackedScene).instantiate() as TitleMenu
	add_child(menu)
	auto_free(menu)
	await await_idle_frame()
	var control: Control = menu.row(TitleMenu.Item.START)
	for thing: int in TitleScene.Spot.size():
		control = control.find_valid_focus_neighbor(SIDE_RIGHT)
		assert_object(control).is_same(menu.spot(thing as TitleScene.Spot))
	assert_object(control.find_valid_focus_neighbor(SIDE_RIGHT)).is_same(
		menu.row(TitleMenu.Item.START)
	)
	var scene: TitleScene = menu.background_viewport().get_child(0) as TitleScene
	menu.spot(TitleScene.Spot.LAMP).grab_focus()
	assert_bool(scene.parts().is_lamp_wanted()).is_true()
	menu.row(TitleMenu.Item.QUIT).grab_focus()
	assert_bool(scene.parts().is_lamp_wanted()).is_false()
	assert_bool(scene.is_still()).is_false()


func test_the_street_answers_to_the_mouse() -> void:
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i(1920, 1080)
	view.handle_input_locally = true
	add_child(view)
	auto_free(view)
	var menu: TitleMenu = (load(MENU) as PackedScene).instantiate() as TitleMenu
	view.add_child(menu)
	await await_millis(200)
	var scene: TitleScene = menu.background_viewport().get_child(0) as TitleScene
	var lamp: TitleSpot = menu.spot(TitleScene.Spot.LAMP)
	_point(view, lamp.get_rect().end - Vector2(12.0, 12.0))
	assert_bool(scene.parts().is_lamp_wanted()).is_true()
	# Away from everything: the lamp goes out, and a click on the wet road leaves a ring.
	var road: Vector2 = Vector2(1720.0, 1020.0)
	_point(view, road)
	assert_bool(scene.parts().is_lamp_wanted()).is_false()
	var rings: int = scene.weather().next_ring()
	_click(view, road)
	assert_int(scene.weather().next_ring()).is_equal(rings + 1)
	# Lines of the form take the mouse as well.
	var quit: MenuLine = menu.row(TitleMenu.Item.QUIT)
	_point(view, quit.get_global_rect().get_center())
	assert_bool(quit.has_focus()).is_true()


func _point(view: Viewport, at: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	view.push_input(motion, true)


func _click(view: Viewport, at: Vector2) -> void:
	for down: bool in [true, false]:
		var button: InputEventMouseButton = InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		button.position = at
		button.global_position = at
		view.push_input(button, true)


func _run(parts: TitleParts, seconds: float) -> void:
	for step: int in ceili(seconds / 0.0166):
		parts._process(0.0166)


func _scene() -> TitleScene:
	var scene: TitleScene = (load(SCENE) as PackedScene).instantiate() as TitleScene
	add_child(scene)
	auto_free(scene)
	return scene
