class_name SenescenceSettings
extends Resource
## The player's choices about how ageing is shown: accessibility options, ready to be
## stored by the [code]Settings[/code] autoload.
##
## The options change how ageing looks and feels, never what it costs: with everything
## turned down the body still walks slower and jumps lower at 90.
## [br][br]
## To store them, the integrator adds [constant DEFAULTS] and [constant RANGES] to
## [code]SettingsService.DEFAULTS[/code] and [code]RANGES[/code] (section
## [constant SECTION]) and calls [method read_from] at start-up and whenever
## [code]Settings.changed[/code] fires for that section.

## Emitted after an option changed.
signal options_changed

## Settings section the options are stored under.
const SECTION: StringName = &"accessibility"
## Key of [member vision_strength], stored as a whole percentage 0 to 100.
const KEY_VISION_STRENGTH: StringName = &"age_vision_strength"
## Key of [member reduce_blur].
const KEY_REDUCE_BLUR: StringName = &"age_reduce_blur"
## Key of [member fixed_camera_height].
const KEY_FIXED_CAMERA_HEIGHT: StringName = &"age_fixed_camera_height"

## Default of every option, in the shape of [code]SettingsService.DEFAULTS[SECTION][/code].
const DEFAULTS: Dictionary[StringName, Variant] = {
	KEY_VISION_STRENGTH: 100,
	KEY_REDUCE_BLUR: false,
	KEY_FIXED_CAMERA_HEIGHT: false,
}
## Limits of the numeric options, in the shape of [code]SettingsService.RANGES[/code].
const RANGES: Dictionary[StringName, Vector2] = {
	&"accessibility/age_vision_strength": Vector2(0.0, 100.0),
}

## Largest near blur (0 to 1 of the blur stack) with [member reduce_blur] on. At this
## level 14 px text is still readable at 720p.
const REDUCED_NEAR_BLUR: float = 0.3
## Largest full-frame blur with [member reduce_blur] on.
const REDUCED_FAR_BLUR: float = 0.06

## Strength of the age vision, 0 to 1 (shown to the player as 0 to 100 percent). Scales
## every part of the effect; at 0 the post-process is switched off.
@export_range(0.0, 1.0, 0.01) var vision_strength: float = 1.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if not is_equal_approx(clamped, vision_strength):
			vision_strength = clamped
			options_changed.emit()
## Caps the blur so that text in the world stays readable, and drops the focus hunting
## during rapid ageing. Haze, tint and glare are kept.
@export var reduce_blur: bool = false:
	set(value):
		if value != reduce_blur:
			reduce_blur = value
			options_changed.emit()
## Keeps the camera at the height of the 31-year-old and level: no sinking, no stoop.
@export var fixed_camera_height: bool = false:
	set(value):
		if value != fixed_camera_height:
			fixed_camera_height = value
			options_changed.emit()


## Sets one option from its stored form. Returns false for an unknown key or a value of
## the wrong type, and changes nothing then.
func apply_setting(key: StringName, value: Variant) -> bool:
	match key:
		KEY_VISION_STRENGTH:
			if value is int or value is float:
				var percent: float = value
				vision_strength = percent / 100.0
				return true
		KEY_REDUCE_BLUR:
			if value is bool:
				reduce_blur = value
				return true
		KEY_FIXED_CAMERA_HEIGHT:
			if value is bool:
				fixed_camera_height = value
				return true
	return false


## The options in their stored form, keyed like [constant DEFAULTS].
func to_settings() -> Dictionary[StringName, Variant]:
	return {
		KEY_VISION_STRENGTH: roundi(vision_strength * 100.0),
		KEY_REDUCE_BLUR: reduce_blur,
		KEY_FIXED_CAMERA_HEIGHT: fixed_camera_height,
	}


## Reads the options from the [code]Settings[/code] autoload (or anything with the same
## [code]has_setting[/code] and [code]get_value[/code] methods). Options the service does
## not know yet keep their value, so this is safe before the keys are registered.
func read_from(service: Object) -> void:
	if service == null or not service.has_method(&"has_setting"):
		return
	for key: StringName in DEFAULTS:
		if service.call(&"has_setting", SECTION, key):
			apply_setting(key, service.call(&"get_value", SECTION, key))


## Scales a full-strength blur amount (0 to 1) by [member vision_strength] and applies the
## [member reduce_blur] cap [param reduced_limit].
func scaled_blur(amount: float, reduced_limit: float) -> float:
	var scaled: float = amount * vision_strength
	if reduce_blur:
		scaled = minf(scaled, reduced_limit)
	return scaled
