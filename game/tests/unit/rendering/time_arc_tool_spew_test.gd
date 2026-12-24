extends GdUnitTestSuite
## Unit tests for ToolSpew: the sparks off the muzzles and the steam from the vents.

const NEAR: Vector3 = Vector3(1e-4, 1e-4, 1e-4)

var _spew: ToolSpew
var _muzzles: Array[Node3D] = []
var _vents: Array[Node3D] = []


func before_test() -> void:
	_muzzles = [_marker(Vector3(0.2, 1.3, -0.5)), _marker(Vector3(0.2, 1.35, -0.5))]
	_vents = [_marker(Vector3(0.3, 1.2, -0.2)), _marker(Vector3(0.25, 1.4, -0.1))]
	_spew = auto_free(ToolSpew.new())
	add_child(_spew)
	_spew.set_markers(_muzzles, _vents)


func _marker(at: Vector3) -> Node3D:
	var marker: Node3D = auto_free(Node3D.new())
	add_child(marker)
	marker.global_position = at
	return marker


func test_one_emitter_per_marker_within_the_budget() -> void:
	assert_int(_spew.muzzle_emitters().size()).is_equal(2)
	assert_int(_spew.vent_emitters().size()).is_equal(2)
	var budget: int = (
		2 * TimeArcAssets.MUZZLE_SPARK_AMOUNT * TimeArcAssets.MUZZLE_SPARK_SECTIONS
		+ 2 * TimeArcAssets.STEAM_AMOUNT
	)
	assert_int(_spew.particle_budget()).is_equal(budget)
	assert_int(_spew.particle_budget()).is_less_equal(120)
	assert_bool(_spew.is_processing()).is_false()
	for emitter: GPUParticles3D in _spew.muzzle_emitters() + _spew.vent_emitters():
		assert_bool(emitter.emitting).is_false()


func test_markers_past_the_limits_and_null_markers_are_dropped() -> void:
	var many: Array[Node3D] = []
	for index: int in 6:
		many.append(_marker(Vector3(float(index), 0.0, 0.0)))
	many.insert(1, null)
	_spew.set_markers(many, many)
	assert_int(_spew.muzzle_emitters().size()).is_equal(ToolSpew.MAX_MUZZLES)
	assert_int(_spew.vent_emitters().size()).is_equal(ToolSpew.MAX_VENTS)


func test_set_active_switches_the_muzzle_sparks() -> void:
	assert_bool(_spew.is_active()).is_false()
	_spew.set_active(true)
	assert_bool(_spew.is_active()).is_true()
	assert_bool(_spew.is_processing()).is_true()
	for emitter: GPUParticles3D in _spew.muzzle_emitters():
		assert_bool(emitter.emitting).is_true()
	for emitter: GPUParticles3D in _spew.vent_emitters():
		assert_bool(emitter.emitting).is_false()
	_spew.set_active(false)
	assert_bool(_spew.is_active()).is_false()
	for emitter: GPUParticles3D in _spew.muzzle_emitters():
		assert_bool(emitter.emitting).is_false()
	_spew.step(0.016)
	assert_bool(_spew.is_processing()).is_false()


func test_set_active_can_address_one_side() -> void:
	_spew.set_active(true, 1)
	assert_bool(_spew.muzzle_emitters()[0].emitting).is_false()
	assert_bool(_spew.muzzle_emitters()[1].emitting).is_true()
	assert_bool(_spew.is_active()).is_true()
	_spew.set_active(false, 0)
	assert_bool(_spew.is_active()).is_true()
	_spew.set_active(false, 1)
	assert_bool(_spew.is_active()).is_false()


func test_burst_puffs_steam_and_spits_sparks_for_a_moment() -> void:
	_spew.set_active(true)
	_spew.set_process(false)
	_spew.step(0.016)
	var idle_ratio: float = _spew.muzzle_emitters()[0].amount_ratio
	assert_float(idle_ratio).is_equal_approx(ToolSpew.IDLE_SPARK_RATIO, 1e-5)
	_spew.burst()
	_spew.set_process(false)
	assert_int(_spew.burst_count()).is_equal(1)
	assert_float(_spew.muzzle_emitters()[0].amount_ratio).is_equal(1.0)
	for steam: GPUParticles3D in _spew.vent_emitters():
		assert_bool(steam.one_shot).is_true()
		assert_float(steam.amount_ratio).is_equal(1.0)
	_spew.step(ToolSpew.SPIT_SECONDS + 0.01)
	assert_float(_spew.muzzle_emitters()[0].amount_ratio).is_equal_approx(idle_ratio, 1e-5)
	_spew.burst(0.5)
	assert_float(_spew.vent_emitters()[0].amount_ratio).is_equal(0.5)
	_spew.burst(0.0)
	assert_int(_spew.burst_count()).is_equal(2)


func test_emitters_follow_their_markers() -> void:
	_spew.set_active(true)
	_spew.set_process(false)
	_muzzles[0].global_position = Vector3(1.0, 2.0, 3.0)
	_vents[1].global_position = Vector3(-1.0, 0.5, 0.0)
	_spew.step(0.016)
	assert_vector(_spew.muzzle_emitters()[0].global_position).is_equal_approx(
		Vector3(1.0, 2.0, 3.0), NEAR
	)
	assert_vector(_spew.vent_emitters()[1].global_position).is_equal_approx(
		Vector3(-1.0, 0.5, 0.0), NEAR
	)


func test_sparks_are_neutral_and_resources_are_shared() -> void:
	# The T-01's own spew has no time of its own: it is achromatic (style bible, section 8).
	assert_float(_spew.spark_color.s).is_equal(0.0)
	var other: ToolSpew = auto_free(ToolSpew.new())
	add_child(other)
	other.set_markers(_muzzles, _vents)
	assert_object(other.muzzle_emitters()[0].process_material).is_same(
		_spew.muzzle_emitters()[0].process_material
	)
	assert_object(other.muzzle_emitters()[0].draw_pass_1).is_same(
		_spew.muzzle_emitters()[1].draw_pass_1
	)
	assert_object(other.vent_emitters()[0].process_material).is_same(
		_spew.vent_emitters()[1].process_material
	)
	assert_object(other.vent_emitters()[0].draw_pass_1).is_same(TimeArcAssets.steam_mesh())
