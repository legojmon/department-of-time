extends GdUnitTestSuite
## Unit tests for the HUD scene and its widgets: subtitles stay readable (at least 22 px on
## a band at least 75 % opaque), the struck-off readout, colour-blind glyphs for the two
## sides, and the HUD answering Events (subtitle, coupling, objective).

const Fixtures := preload("res://tests/unit/sim/sim_fixtures.gd")
const HUD_SCENE: String = "res://ui/hud/hud.tscn"
const HINT_FILE: String = "user://test_ui_hud_hints.cfg"
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY


func after_test() -> void:
	if FileAccess.file_exists(HINT_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HINT_FILE))


func test_subtitles_stay_readable() -> void:
	var band: SubtitleBand = auto_free(SubtitleBand.new())
	add_child(band)
	band.set_text_scale(1.0)
	assert_int(band.text_size()).is_greater_equal(22)
	band.set_text_scale(1.5)
	assert_int(band.text_size()).is_equal(33)
	band.set_text_scale(0.5)
	assert_int(band.text_size()).is_greater_equal(22)
	assert_float(UiStyle.SUBTITLE_BAND_ALPHA).is_greater_equal(0.75)


func test_sides_carry_glyphs_as_well_as_colour() -> void:
	assert_str(UiStyle.role_glyph(UiStyle.Role.PAST)).is_equal("◀")
	assert_str(UiStyle.role_glyph(UiStyle.Role.FUTURE)).is_equal("▶")
	assert_str(UiStyle.role_glyph(UiStyle.Role.NEUTRAL)).is_empty()


func test_readout_struck_off() -> void:
	var readout: TargetReadout = auto_free(TargetReadout.new())
	add_child(readout)
	var state: VesselState = Fixtures.vessel(&"clock", 18 * HOUR, 6 * HOUR)
	readout.show_vessel(VesselReading.from_state(state, "clock"))
	assert_bool(readout.is_struck_off()).is_false()
	readout.set_struck_off(true)
	assert_bool(readout.is_struck_off()).is_true()
	assert_bool(readout.bar().is_struck()).is_true()
	readout.set_struck_off(false)
	assert_bool(readout.bar().is_struck()).is_false()


func test_motion_stays_within_the_style_bounds() -> void:
	for duration: float in [UiStyle.MOTION_FAST, UiStyle.MOTION_BASE, UiStyle.MOTION_SLOW]:
		assert_float(duration).is_between(0.15, 0.25)


func test_hud_answers_events() -> void:
	var hud: Hud = (load(HUD_SCENE) as PackedScene).instantiate() as Hud
	hud.hint_ledger_path = HINT_FILE
	add_child(hud)
	auto_free(hud)
	Events.subtitle.emit("hud.clock.label", "hud.badge.done", 3.0)
	assert_bool(hud.subtitles().is_showing()).is_true()
	Events.coupling_changed.emit(null, null)
	await await_idle_frame()
	assert_bool(hud.meter().is_shown()).is_false()
	Events.stage_loaded.emit(&"edu_01")
	var stage_id: StringName = hud.papers.order()["stage_id"]
	assert_str(String(stage_id)).is_equal("edu_01")


func test_meter_strips_are_barcodes_on_one_shared_scale() -> void:
	var meter: ExchangeMeter = auto_free(ExchangeMeter.new())
	add_child(meter)
	var year: int = TimeUnits.MS_PER_YEAR
	var cabinet: VesselState = Fixtures.vessel(&"cabinet", 40 * year, 22 * year)
	var cake: VesselState = Fixtures.vessel(
		&"cake", 12 * DAY, 2 * HOUR, ObjectClass.Kind.CONSUMABLE
	)
	meter.set_coupling(
		VesselReading.from_state(cabinet, "cabinet"), VesselReading.from_state(cake, "cake")
	)
	var past: LifelineBar = meter.side_bar(UiStyle.Role.PAST)
	var future: LifelineBar = meter.side_bar(UiStyle.Role.FUTURE)
	assert_bool(past.barcode and future.barcode).is_true()
	assert_bool(past.barcode_bars() == future.barcode_bars()).is_false()
	assert_bool(past.has_window() and future.has_window()).is_true()
	assert_int(past.major_tick_ms()).is_equal(future.major_tick_ms())
	# The same two days are the same distance on both strips, forty years or twelve days.
	var past_step: float = (
		past.age_to_x(float(cabinet.age_ms)) - past.age_to_x(float(cabinet.age_ms - 2 * DAY))
	)
	var future_step: float = (
		future.age_to_x(float(cake.age_ms + 2 * DAY)) - future.age_to_x(float(cake.age_ms))
	)
	assert_float(past_step).is_greater(4.0)
	assert_float(past_step).is_equal_approx(future_step, 0.01)
	# The levels the T-01's own strips can mirror: one falls as the other rises.
	var past_level: float = meter.level(UiStyle.Role.PAST)
	var future_level: float = meter.level(UiStyle.Role.FUTURE)
	meter.begin_transfer()
	cabinet.age_ms -= 2 * DAY
	cake.age_ms += 2 * DAY
	meter.progress(2 * DAY)
	assert_float(meter.level(UiStyle.Role.PAST)).is_less(past_level)
	assert_float(meter.level(UiStyle.Role.FUTURE)).is_greater(future_level)
	assert_float(past_level - meter.level(UiStyle.Role.PAST)).is_equal_approx(
		meter.level(UiStyle.Role.FUTURE) - future_level, 0.000001
	)


func test_readout_strip_is_a_barcode_over_the_whole_line() -> void:
	var readout: TargetReadout = auto_free(TargetReadout.new())
	add_child(readout)
	var state: VesselState = Fixtures.vessel(&"clock", 18 * HOUR, 6 * HOUR)
	readout.show_vessel(VesselReading.from_state(state, "clock"))
	assert_bool(readout.bar().barcode).is_true()
	assert_bool(readout.bar().has_window()).is_false()


func test_hair_rule_is_never_thinner_than_a_screen_pixel() -> void:
	var rule: HairRule = auto_free(UiBuild.rule(UiStyle.PRINT_RULE))
	add_child(rule)
	assert_float(rule.custom_minimum_size.y).is_equal(1.0)
	assert_float(UiBuild.hairline(rule)).is_greater_equal(1.0)
	assert_float(UiBuild.hairline(rule, 2.0)).is_greater_equal(2.0)
	var loose: HairRule = auto_free(HairRule.new())
	assert_float(UiBuild.hairline(loose, 1.5)).is_equal(1.5)


func test_struck_off_flags_outlive_a_freed_vessel() -> void:
	var hud: Hud = (load(HUD_SCENE) as PackedScene).instantiate() as Hud
	hud.hint_ledger_path = HINT_FILE
	add_child(hud)
	auto_free(hud)
	# Destruction strikes an object off and may free its node in the same breath (P30).
	var destroyed: Node = Node.new()
	hud.set_vessel_struck_off(true, destroyed)
	destroyed.free()
	var other: Node = auto_free(Node.new())
	hud.set_vessel_struck_off(true, other)
	hud.set_vessel_struck_off(false, other)
	hud.set_vessel_struck_off(true, null)
	Events.focus_changed.emit(null, null)
	assert_bool(hud.readout().is_struck_off()).is_false()


func test_meter_rests_inside_the_screen_margin() -> void:
	var hud: Hud = (load(HUD_SCENE) as PackedScene).instantiate() as Hud
	hud.hint_ledger_path = HINT_FILE
	add_child(hud)
	auto_free(hud)
	var cabinet: VesselState = Fixtures.vessel(&"cabinet", 40 * TimeUnits.MS_PER_YEAR, 22 * DAY)
	hud.meter().set_coupling(VesselReading.from_state(cabinet, "cabinet"), null)
	await await_millis(400)
	var meter: ExchangeMeter = hud.meter()
	var frame: Control = meter.get_parent() as Control
	var bottom: float = meter.position.y + meter.get_combined_minimum_size().y
	# Measured with the bureau theme, whatever the project's default theme is: the meter's
	# lower edge keeps the margin and its text is the theme's, not the engine's.
	assert_float(bottom).is_equal_approx(frame.size.y - UiStyle.SCREEN_MARGIN, 1.0)
	assert_object(frame.theme).is_same(UiStyle.theme())
	assert_float(meter.get_combined_minimum_size().y).is_greater(230.0)


func test_idle_lifeline_neither_processes_nor_redraws() -> void:
	var bar: LifelineBar = auto_free(LifelineBar.new())
	add_child(bar)
	var line: Lifeline = Fixtures.lifeline(18 * HOUR)
	bar.show_state(line, 6 * HOUR)
	bar.snap()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(bar.is_processing()).is_false()
	var draws: Array[int] = [0]
	bar.draw.connect(func() -> void: draws[0] += 1)
	# The meter repeats the same state every frame; that must cost nothing.
	for frame: int in 3:
		bar.show_state(line, 6 * HOUR)
		bar.set_window(0, 0)
		bar.clear_ghost()
		bar.clear_origin()
		bar.set_active(false)
		await await_idle_frame()
	assert_bool(bar.is_processing()).is_false()
	assert_int(draws[0]).is_equal(0)
	bar.show_state(line, 7 * HOUR)
	assert_bool(bar.is_processing()).is_true()
	await await_idle_frame()
	assert_int(draws[0]).is_greater(0)


func test_tint_is_set_once_per_colour() -> void:
	var label: Label = auto_free(Label.new())
	add_child(label)
	var changes: Array[int] = [0]
	label.theme_changed.connect(func() -> void: changes[0] += 1)
	UiBuild.tint(label, UiStyle.BRASS)
	UiBuild.tint(label, UiStyle.BRASS)
	UiBuild.tint(label, UiStyle.BRASS)
	assert_int(changes[0]).is_equal(1)
	UiBuild.tint(label, UiStyle.ASH)
	assert_int(changes[0]).is_equal(2)
	assert_bool(label.get_theme_color(&"font_color").is_equal_approx(UiStyle.ASH)).is_true()
