extends GdUnitTestSuite
## Unit tests for the menus: the title's list (focus, choosing, signals and the
## 1,848th first shift), the pause list, and the settings, whose lines write to the
## Settings autoload (quality through Events.quality_changed) and which saves on close.
## Settings are pointed at a scratch file and restored after each test.

const TITLE_SCENE: String = "res://ui/menus/title.tscn"
const PAUSE_SCENE: String = "res://ui/menus/pause.tscn"
const SCRATCH_FILE: String = "user://test_ui_settings.cfg"

var _saved_path: String = ""
var _saved_values: Dictionary[String, Variant] = {}
var _locale: String = ""


func before_test() -> void:
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("ko")
	_saved_path = Settings.file_path
	_saved_values.clear()
	for section: StringName in Settings.DEFAULTS:
		var keys: Dictionary = Settings.DEFAULTS[section]
		for key: StringName in keys:
			_saved_values["%s/%s" % [section, key]] = Settings.get_value(section, key)
	Settings.file_path = SCRATCH_FILE


func after_test() -> void:
	for path: String in _saved_values:
		var parts: PackedStringArray = path.split("/")
		Settings.set_value(StringName(parts[0]), StringName(parts[1]), _saved_values[path])
	Settings.file_path = _saved_path
	if FileAccess.file_exists(SCRATCH_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH_FILE))
	TranslationServer.set_locale(_locale)


func test_title_focuses_clock_in() -> void:
	var title: TitleMenu = _title()
	assert_bool(title.row(TitleMenu.Item.START).has_focus()).is_true()


func test_title_states_the_first_shift_count() -> void:
	var title: TitleMenu = _title()
	assert_str(title.count_line()).contains("1,848")


func test_title_clock_in_blinks_then_asks_to_start() -> void:
	var title: TitleMenu = _title()
	var monitor: GdUnitSignalAssert = assert_signal(monitor_signals(title, false))
	title.choose(TitleMenu.Item.START)
	assert_bool(title.row(TitleMenu.Item.START).is_chosen()).is_true()
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await monitor.wait_until(2000).is_emitted("start_requested")


func test_title_continue_falls_back_to_start_when_nothing_listens() -> void:
	var title: TitleMenu = _title()
	title.row(TitleMenu.Item.CONTINUE).disabled = false
	var started: Array[bool] = [false]
	title.start_requested.connect(func() -> void: started[0] = true)
	title.choose(TitleMenu.Item.CONTINUE)
	await await_millis(600)
	assert_bool(started[0]).is_true()


func test_title_disabled_line_cannot_be_chosen() -> void:
	var title: TitleMenu = _title()
	var line: MenuLine = title.row(TitleMenu.Item.CONTINUE)
	line.disabled = true
	line.choose()
	assert_bool(line.is_chosen()).is_false()
	assert_int(line.focus_mode).is_equal(Control.FOCUS_NONE)


func test_title_settings_line_opens_the_form_and_returns() -> void:
	var title: TitleMenu = _title()
	title.choose(TitleMenu.Item.SETTINGS)
	await await_millis(450)
	assert_bool(title.settings_menu().is_open()).is_true()
	title.settings_menu().close()
	await await_millis(450)
	assert_bool(title.settings_menu().is_open()).is_false()
	assert_bool(title.row(TitleMenu.Item.SETTINGS).has_focus()).is_true()


func test_pause_resume_and_leave() -> void:
	var pause: PauseMenu = _pause()
	assert_bool(pause.row(PauseMenu.Item.RESUME).has_focus()).is_true()
	var monitor: GdUnitSignalAssert = assert_signal(monitor_signals(pause, false))
	pause.choose(PauseMenu.Item.QUIT)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await monitor.wait_until(2000).is_emitted("quit_to_title_requested")


func test_pause_offers_the_four_lines_in_order() -> void:
	var pause: PauseMenu = _pause()
	var keys: Array[String] = []
	for item: PauseMenu.Item in PauseMenu.Item.values():
		keys.append(pause.row(item).text_key)
	assert_array(keys).is_equal(
		["menu.pause.resume", "menu.pause.restart", "menu.pause.settings", "menu.pause.quit"]
	)
	for key: String in keys:
		assert_str(tr(key)).is_not_equal(key)


func test_pause_restart_is_ruled_out_until_something_listens() -> void:
	var unheard: PauseMenu = _pause()
	assert_bool(unheard.row(PauseMenu.Item.RESTART).disabled).is_true()
	var pause: PauseMenu = (load(PAUSE_SCENE) as PackedScene).instantiate() as PauseMenu
	var heard: Array[int] = [0]
	pause.restart_stage_requested.connect(func() -> void: heard[0] += 1)
	add_child(pause)
	auto_free(pause)
	assert_bool(pause.row(PauseMenu.Item.RESTART).disabled).is_false()
	pause.choose(PauseMenu.Item.RESTART)
	assert_bool(pause.row(PauseMenu.Item.RESTART).is_chosen()).is_true()
	await await_millis(roundi(PauseMenu.CHOICE_DELAY_S * 1000.0) + 200)
	assert_int(heard[0]).is_equal(1)


func test_title_counts_first_days() -> void:
	var title: TitleMenu = _title()
	assert_int(title.shift_count()).is_equal(TitleMenu.FIRST_SHIFT_COUNT)
	# Death by age assigns a new employee (P37).
	title.set_shift_count(1849)
	assert_str(title.count_line()).contains("1,849")
	title.set_shift_count(0)
	assert_int(title.shift_count()).is_equal(1)


func test_settings_quality_goes_through_settings_and_events() -> void:
	var settings: SettingsMenu = _settings()
	Settings.set_value(&"video", &"quality_tier", 1)
	var events: GdUnitSignalAssert = assert_signal(monitor_signals(Events, false))
	settings.quality_choice().pick(2)
	assert_int(Settings.get_int(&"video", &"quality_tier")).is_equal(2)
	@warning_ignore("redundant_await")  # gdUnit asserts are coroutines at run time.
	await events.wait_until(500).is_emitted("quality_changed", [2])


func test_settings_sliders_write_settings() -> void:
	var settings: SettingsMenu = _settings()
	var master: GaugeSlider = settings.slider(&"audio/master_volume")
	master.value = 0.4
	assert_float(Settings.get_float(&"audio", &"master_volume")).is_equal_approx(0.4, 0.001)
	assert_str(master.reading()).is_equal("40%")
	var sensitivity: GaugeSlider = settings.slider(&"input/mouse_sensitivity")
	sensitivity.value = 0.25
	assert_float(Settings.get_float(&"input", &"mouse_sensitivity")).is_equal_approx(0.25, 0.001)
	assert_str(sensitivity.reading()).is_equal("0.25")
	settings.slider(&"interface/subtitle_scale").value = 1.3
	assert_float(Settings.get_float(&"interface", &"subtitle_scale")).is_equal_approx(1.3, 0.001)


func test_settings_reduced_motion_is_a_switch() -> void:
	var settings: SettingsMenu = _settings()
	assert_bool(Settings.get_bool(&"interface", &"reduced_motion")).is_false()
	settings.switch(&"interface/reduced_motion").pick(1)
	assert_bool(Settings.get_bool(&"interface", &"reduced_motion")).is_true()
	settings.switch(&"interface/reduced_motion").pick(0)


func test_settings_language_switches_the_locale() -> void:
	var settings: SettingsMenu = _settings()
	settings.language_choice().pick(1)
	assert_str(Settings.get_string(&"interface", &"locale")).is_equal("en")
	assert_str(TranslationServer.get_locale()).starts_with("en")
	settings.language_choice().pick(0)
	assert_str(TranslationServer.get_locale()).starts_with("ko")


func test_settings_close_saves_and_follows_outside_changes() -> void:
	var settings: SettingsMenu = _settings()
	settings.open()
	Settings.set_value(&"audio", &"sfx_volume", 0.35)
	assert_float(settings.slider(&"audio/sfx_volume").value).is_equal_approx(0.35, 0.001)
	settings.close()
	assert_bool(FileAccess.file_exists(SCRATCH_FILE)).is_true()
	var file: ConfigFile = ConfigFile.new()
	assert_int(file.load(SCRATCH_FILE)).is_equal(OK)
	var saved: float = file.get_value("audio", "sfx_volume", 0.0)
	assert_float(saved).is_equal_approx(0.35, 0.001)


func test_settings_fields_chain_focus_in_order() -> void:
	var settings: SettingsMenu = _settings()
	var fields: Array[Control] = settings.fields()
	assert_int(fields.size()).is_greater(8)
	for index: int in fields.size():
		var next: Control = fields[(index + 1) % fields.size()]
		assert_object(fields[index].get_node(fields[index].focus_neighbor_bottom)).is_same(next)


func _title() -> TitleMenu:
	var title: TitleMenu = (load(TITLE_SCENE) as PackedScene).instantiate() as TitleMenu
	add_child(title)
	auto_free(title)
	return title


func _pause() -> PauseMenu:
	var pause: PauseMenu = (load(PAUSE_SCENE) as PackedScene).instantiate() as PauseMenu
	add_child(pause)
	auto_free(pause)
	return pause


func _settings() -> SettingsMenu:
	var settings: SettingsMenu = SettingsMenu.new()
	add_child(settings)
	auto_free(settings)
	return settings
