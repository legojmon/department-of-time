class_name SettingsService
extends Node
## Autoload [code]Settings[/code]: player settings stored in [code]user://settings.cfg[/code].
##
## Every setting has a default in [constant DEFAULTS]. A value read from disk or passed to
## [method set_value] is accepted only when its type matches the default (an [int] is
## accepted for a [float] setting), and numbers are clamped to [constant RANGES], so a
## hand-edited file cannot inject other types or extreme values.
## [br][br]
## On start-up only settings that differ from their default are applied, so command-line
## switches such as [code]--fullscreen[/code] or [code]--disable-vsync[/code] keep working
## until the player changes the setting. Later changes are applied immediately.
## Input settings are not applied here; their users read them.

## Emitted after a setting changed and was applied.
signal changed(section: StringName, key: StringName)

## Default value of every known setting, by section and key.
const DEFAULTS: Dictionary[StringName, Dictionary] = {
	&"video":
	{
		&"fullscreen": false,
		&"vsync": true,
		&"max_fps": 0,
		&"quality_tier": 1,
	},
	&"audio":
	{
		&"master_volume": 1.0,
		&"music_volume": 1.0,
		&"ambience_volume": 1.0,
		&"sfx_volume": 1.0,
		&"voice_volume": 1.0,
		&"ui_volume": 1.0,
	},
	&"interface":
	{
		&"locale": "",
		&"ui_scale": 1.0,
		&"subtitle_scale": 1.0,
		&"reduced_motion": false,
	},
	&"input":
	{
		&"mouse_sensitivity": 0.12,
		&"invert_y": false,
	},
}

## Inclusive (min, max) for numeric settings, keyed "section/key".
const RANGES: Dictionary[StringName, Vector2] = {
	&"video/max_fps": Vector2(0.0, 1000.0),
	&"video/quality_tier": Vector2(0.0, 2.0),
	&"audio/master_volume": Vector2(0.0, 1.0),
	&"audio/music_volume": Vector2(0.0, 1.0),
	&"audio/ambience_volume": Vector2(0.0, 1.0),
	&"audio/sfx_volume": Vector2(0.0, 1.0),
	&"audio/voice_volume": Vector2(0.0, 1.0),
	&"audio/ui_volume": Vector2(0.0, 1.0),
	&"interface/ui_scale": Vector2(0.75, 1.5),
	&"interface/subtitle_scale": Vector2(1.0, 1.5),
	&"input/mouse_sensitivity": Vector2(0.01, 1.0),
}

## Audio bus driven by each volume setting. Buses are defined in default_bus_layout.tres.
const VOLUME_BUSES: Dictionary[StringName, StringName] = {
	&"master_volume": &"Master",
	&"music_volume": &"Music",
	&"ambience_volume": &"Ambience",
	&"sfx_volume": &"SFX",
	&"voice_volume": &"Voice",
	&"ui_volume": &"UI",
}

const DEFAULT_FILE_PATH: String = "user://settings.cfg"

## File the settings are read from and written to.
var file_path: String = DEFAULT_FILE_PATH

var _values: Dictionary[StringName, Dictionary] = {}
var _started: bool = false


func _init() -> void:
	_values = _defaults_copy()


func _ready() -> void:
	load_from_disk()
	apply_non_defaults()
	_started = true


## Returns the current value, or [code]null[/code] for an unknown setting.
func get_value(section: StringName, key: StringName) -> Variant:
	if not has_setting(section, key):
		push_error("Settings: unknown setting %s/%s" % [section, key])
		return null
	var values: Dictionary = _values[section]
	return values[key]


## Returns a boolean setting.
func get_bool(section: StringName, key: StringName) -> bool:
	var value: bool = get_value(section, key)
	return value


## Returns an integer setting.
func get_int(section: StringName, key: StringName) -> int:
	var value: int = get_value(section, key)
	return value


## Returns a float setting.
func get_float(section: StringName, key: StringName) -> float:
	var value: float = get_value(section, key)
	return value


## Returns a string setting.
func get_string(section: StringName, key: StringName) -> String:
	var value: String = get_value(section, key)
	return value


## True when [param section]/[param key] is a known setting.
func has_setting(section: StringName, key: StringName) -> bool:
	if not DEFAULTS.has(section):
		return false
	var defaults: Dictionary = DEFAULTS[section]
	return defaults.has(key)


## Sets, clamps and applies a value. Returns false (and changes nothing) for an unknown
## setting or a value of the wrong type. Does not write the file; call [method save_to_disk].
func set_value(section: StringName, key: StringName, value: Variant) -> bool:
	if not has_setting(section, key):
		push_error("Settings: unknown setting %s/%s" % [section, key])
		return false
	var accepted: Variant = _sanitize(section, key, value)
	if accepted == null:
		push_error("Settings: %s/%s rejects %s" % [section, key, type_string(typeof(value))])
		return false
	var values: Dictionary = _values[section]
	if values[key] == accepted:
		return true
	values[key] = accepted
	_apply(section, key)
	changed.emit(section, key)
	return true


## Restores every default, applies the ones that changed and emits [signal changed] for them.
func reset_to_defaults() -> void:
	for section: StringName in DEFAULTS:
		var defaults: Dictionary = DEFAULTS[section]
		for key: StringName in defaults:
			set_value(section, key, defaults[key])


## Reads [member file_path]. Unknown keys and values of the wrong type are ignored.
func load_from_disk() -> void:
	_values = _defaults_copy()
	if not FileAccess.file_exists(file_path):
		return
	var file: ConfigFile = ConfigFile.new()
	var err: Error = file.load(file_path)
	if err != OK:
		Log.warn(&"settings", "cannot read %s: %s" % [file_path, error_string(err)])
		return
	for section: StringName in DEFAULTS:
		var defaults: Dictionary = DEFAULTS[section]
		for key: StringName in defaults:
			if not file.has_section_key(section, key):
				continue
			var accepted: Variant = _sanitize(section, key, file.get_value(section, key))
			if accepted == null:
				Log.warn(&"settings", "ignored %s/%s: wrong type in %s" % [section, key, file_path])
				continue
			var values: Dictionary = _values[section]
			values[key] = accepted


## Writes every setting to [member file_path].
func save_to_disk() -> Error:
	var file: ConfigFile = ConfigFile.new()
	for section: StringName in _values:
		var values: Dictionary = _values[section]
		for key: StringName in values:
			file.set_value(section, key, values[key])
	var err: Error = file.save(file_path)
	if err != OK:
		Log.error(&"settings", "cannot write %s: %s" % [file_path, error_string(err)])
	return err


## Applies every setting whose value differs from its default.
func apply_non_defaults() -> void:
	for section: StringName in _values:
		var values: Dictionary = _values[section]
		var defaults: Dictionary = DEFAULTS[section]
		for key: StringName in values:
			if values[key] != defaults[key]:
				_apply(section, key)


func _defaults_copy() -> Dictionary[StringName, Dictionary]:
	var copy: Dictionary[StringName, Dictionary] = {}
	for section: StringName in DEFAULTS:
		var defaults: Dictionary = DEFAULTS[section]
		copy[section] = defaults.duplicate()
	return copy


## Returns the value converted and clamped for the setting, or null when the type is wrong.
func _sanitize(section: StringName, key: StringName, value: Variant) -> Variant:
	var defaults: Dictionary = DEFAULTS[section]
	var expected: int = typeof(defaults[key])
	var range_key: StringName = StringName("%s/%s" % [section, key])
	if expected == TYPE_FLOAT and (value is float or value is int):
		var number: float = value
		return _clamp_float(range_key, number)
	if expected == TYPE_INT and value is int:
		var whole: int = value
		return _clamp_int(range_key, whole)
	if (expected == TYPE_BOOL or expected == TYPE_STRING) and typeof(value) == expected:
		return value
	return null


func _clamp_float(range_key: StringName, number: float) -> float:
	if not RANGES.has(range_key):
		return number
	return clampf(number, RANGES[range_key].x, RANGES[range_key].y)


func _clamp_int(range_key: StringName, whole: int) -> int:
	if not RANGES.has(range_key):
		return whole
	return clampi(whole, roundi(RANGES[range_key].x), roundi(RANGES[range_key].y))


func _apply(section: StringName, key: StringName) -> void:
	match section:
		&"video":
			_apply_video(key)
		&"audio":
			_apply_audio(key)
		&"interface":
			_apply_interface(key)


func _apply_video(key: StringName) -> void:
	var headless: bool = DisplayServer.get_name() == "headless"
	match key:
		&"fullscreen":
			if not headless:
				DisplayServer.window_set_mode(
					(
						DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
						if get_bool(&"video", key)
						else DisplayServer.WINDOW_MODE_WINDOWED
					)
				)
		&"vsync":
			if not headless:
				DisplayServer.window_set_vsync_mode(
					(
						DisplayServer.VSYNC_ENABLED
						if get_bool(&"video", key)
						else DisplayServer.VSYNC_DISABLED
					)
				)
		&"max_fps":
			Engine.max_fps = get_int(&"video", key)
		&"quality_tier":
			# The rendering module reads the tier at start-up and listens for later changes.
			if _started:
				Events.quality_changed.emit(get_int(&"video", key))


func _apply_audio(key: StringName) -> void:
	var bus_index: int = AudioServer.get_bus_index(VOLUME_BUSES[key])
	if bus_index >= 0:
		AudioServer.set_bus_volume_linear(bus_index, get_float(&"audio", key))


func _apply_interface(key: StringName) -> void:
	match key:
		&"locale":
			var locale: String = get_string(&"interface", key)
			TranslationServer.set_locale(locale if not locale.is_empty() else OS.get_locale())
		&"ui_scale":
			if is_inside_tree():
				get_tree().root.content_scale_factor = get_float(&"interface", key)
