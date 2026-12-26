extends GdUnitTestSuite
## Tests for Quality: tier values, the 3D scale per output height and what apply() writes to
## a viewport and an environment.

var _viewport: SubViewport
var _env: Environment


func before_test() -> void:
	_viewport = auto_free(SubViewport.new())
	_viewport.size = Vector2i(1920, 1080)
	add_child(_viewport)
	_env = Environment.new()
	_env.ssao_enabled = true
	_env.ssil_enabled = true
	_env.ssr_enabled = true
	_env.glow_enabled = true
	_env.volumetric_fog_enabled = true
	_env.fog_enabled = false
	_env.set_meta(Quality.META_FALLBACK_FOG_DENSITY, 0.02)


func after_test() -> void:
	Quality.current_tier = Quality.Tier.DEFAULT


func test_every_tier_defines_the_same_keys() -> void:
	var keys: Array = Quality.settings(Quality.Tier.DEFAULT).keys()
	for tier: Quality.Tier in [Quality.Tier.LOW, Quality.Tier.HIGH]:
		assert_array(Quality.settings(tier).keys()).contains_exactly_in_any_order(keys)


func test_tier_values_follow_the_measured_presets() -> void:
	var low: Dictionary = Quality.settings(Quality.Tier.LOW)
	var mid: Dictionary = Quality.settings(Quality.Tier.DEFAULT)
	var high: Dictionary = Quality.settings(Quality.Tier.HIGH)
	assert_int(low[&"scaling_mode"]).is_equal(Viewport.SCALING_3D_MODE_FSR)
	assert_int(low[&"shadow_atlas"]).is_equal(2048)
	assert_int(low[&"mirror_max_height"]).is_equal(360)
	assert_bool(low[&"volumetric_fog"]).is_false()
	assert_bool(low[&"lightmap_bicubic"]).is_false()
	assert_int(mid[&"screen_space_aa"]).is_equal(Viewport.SCREEN_SPACE_AA_FXAA)
	assert_int(mid[&"msaa_3d"]).is_equal(Viewport.MSAA_DISABLED)
	assert_int(mid[&"soft_shadows"]).is_equal(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	assert_int(mid[&"mirror_max_height"]).is_equal(540)
	assert_bool(mid[&"ssr"]).is_false()
	assert_int(mid[&"volumetric_size"]).is_equal(32)
	assert_bool(mid[&"lightmap_bicubic"]).is_false()
	assert_bool(high[&"lightmap_bicubic"]).is_true()
	assert_int(high[&"msaa_3d"]).is_equal(Viewport.MSAA_4X)
	assert_int(high[&"screen_space_aa"]).is_equal(Viewport.SCREEN_SPACE_AA_SMAA)
	assert_bool(high[&"ssr"]).is_true()
	assert_bool(high[&"ssil"]).is_true()
	assert_int(high[&"volumetric_size"]).is_equal(64)
	assert_int(high[&"max_active_mirrors"]).is_equal(2)
	assert_float(high[&"key_light_size"]).is_greater(0.0)


func test_scale_for_caps_the_3d_buffer_per_tier() -> void:
	assert_float(Quality.scale_for(Quality.Tier.DEFAULT, 720)).is_equal_approx(1.0, 1e-6)
	assert_float(Quality.scale_for(Quality.Tier.DEFAULT, 1080)).is_equal_approx(
		720.0 / 1080.0, 1e-6
	)
	assert_float(Quality.scale_for(Quality.Tier.DEFAULT, 1440)).is_equal_approx(0.5, 1e-6)
	assert_float(Quality.scale_for(Quality.Tier.LOW, 720)).is_equal_approx(0.67, 1e-6)
	assert_float(Quality.scale_for(Quality.Tier.LOW, 1080)).is_equal_approx(0.5, 1e-6)
	assert_float(Quality.scale_for(Quality.Tier.LOW, 900)).is_between(0.5, 0.67)
	assert_float(Quality.scale_for(Quality.Tier.HIGH, 1080)).is_equal_approx(1.0, 1e-6)
	assert_float(Quality.scale_for(Quality.Tier.HIGH, 2160)).is_equal_approx(0.77, 1e-6)


func test_apply_writes_the_viewport_settings() -> void:
	Quality.apply(Quality.Tier.DEFAULT, _viewport, null)
	assert_int(_viewport.scaling_3d_mode).is_equal(Viewport.SCALING_3D_MODE_BILINEAR)
	assert_float(_viewport.scaling_3d_scale).is_equal_approx(720.0 / 1080.0, 1e-6)
	assert_int(_viewport.screen_space_aa).is_equal(Viewport.SCREEN_SPACE_AA_FXAA)
	assert_bool(_viewport.use_debanding).is_true()
	assert_int(_viewport.positional_shadow_atlas_size).is_equal(4096)
	assert_int(Quality.current_tier).is_equal(Quality.Tier.DEFAULT)
	Quality.apply(Quality.Tier.HIGH, _viewport, null)
	assert_int(_viewport.msaa_3d).is_equal(Viewport.MSAA_4X)
	assert_int(_viewport.anisotropic_filtering_level).is_equal(Viewport.ANISOTROPY_16X)
	assert_float(_viewport.scaling_3d_scale).is_equal_approx(1.0, 1e-6)
	Quality.apply(Quality.Tier.LOW, _viewport, null)
	assert_int(_viewport.scaling_3d_mode).is_equal(Viewport.SCALING_3D_MODE_FSR)
	assert_float(_viewport.scaling_3d_scale).is_equal_approx(0.5, 1e-6)
	assert_int(_viewport.positional_shadow_atlas_size).is_equal(2048)


func test_apply_switches_effects_off_and_back_on_from_the_authored_state() -> void:
	Quality.apply(Quality.Tier.LOW, _viewport, _env)
	assert_bool(_env.ssr_enabled).is_false()
	assert_bool(_env.ssil_enabled).is_false()
	assert_bool(_env.volumetric_fog_enabled).is_false()
	assert_bool(_env.fog_enabled).is_true()
	assert_float(_env.fog_density).is_equal_approx(0.02, 1e-6)
	Quality.apply(Quality.Tier.HIGH, _viewport, _env)
	assert_bool(_env.ssr_enabled).is_true()
	assert_bool(_env.ssil_enabled).is_true()
	assert_bool(_env.volumetric_fog_enabled).is_true()
	assert_bool(_env.fog_enabled).is_false()
	Quality.apply(Quality.Tier.DEFAULT, _viewport, _env)
	assert_bool(_env.ssao_enabled).is_true()
	assert_bool(_env.ssr_enabled).is_false()
	assert_bool(_env.volumetric_fog_enabled).is_true()


func test_a_tier_never_switches_on_what_the_room_did_not_author() -> void:
	var plain: Environment = Environment.new()
	plain.ssr_enabled = false
	plain.volumetric_fog_enabled = false
	Quality.apply(Quality.Tier.HIGH, null, plain)
	assert_bool(plain.ssr_enabled).is_false()
	assert_bool(plain.volumetric_fog_enabled).is_false()
	assert_bool(plain.fog_enabled).is_false()


func test_key_lights_get_the_tier_light_size() -> void:
	var light: SpotLight3D = auto_free(SpotLight3D.new())
	light.add_to_group(Quality.KEY_LIGHT_GROUP)
	add_child(light)
	Quality.apply_key_lights(Quality.Tier.HIGH, get_tree())
	assert_float(light.light_size).is_equal_approx(0.12, 1e-6)
	Quality.apply_key_lights(Quality.Tier.DEFAULT, get_tree())
	assert_float(light.light_size).is_equal(0.0)


func test_applier_maps_settings_integers_to_tiers() -> void:
	assert_int(QualityApplier.to_tier(0)).is_equal(Quality.Tier.LOW)
	assert_int(QualityApplier.to_tier(1)).is_equal(Quality.Tier.DEFAULT)
	assert_int(QualityApplier.to_tier(2)).is_equal(Quality.Tier.HIGH)
	assert_int(QualityApplier.to_tier(7)).is_equal(Quality.Tier.DEFAULT)
