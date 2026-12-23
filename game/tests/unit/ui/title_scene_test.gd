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
	assert_float(fallen).is_between(TitleScene.FALL_SPEED * 0.2, TitleScene.FALL_SPEED * 0.3)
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
		var rain: MultiMeshInstance3D = scene.get_node(^"Rain") as MultiMeshInstance3D
		assert_int(rain.multimesh.visible_instance_count).is_equal(TitleScene.RAIN_COUNT[tier])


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


func _scene() -> TitleScene:
	var scene: TitleScene = (load(SCENE) as PackedScene).instantiate() as TitleScene
	add_child(scene)
	auto_free(scene)
	return scene
