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
