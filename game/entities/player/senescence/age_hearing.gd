class_name AgeHearing
extends RefCounted
## Old ears on one audio bus: a low-pass filter that takes the high notes first, and a
## small loss of level.
##
## The integrator points it at the bus the world plays on (not the voice of the broadcast
## if that must stay intelligible, and never the UI bus). At the print age both effects are
## switched off on the bus, so young ears cost nothing. The ringing in the ears is a number
## only ([member tinnitus]); there is no sound for it yet.

## [member Resource.resource_name] of the filter this helper adds to the bus.
const FILTER_NAME: String = "AgeHearingLowPass"
## [member Resource.resource_name] of the level effect this helper adds to the bus.
const LEVEL_NAME: String = "AgeHearingLevel"
## A cut-off at or above this is the same as no filter.
const NEUTRAL_CUTOFF_HZ: float = 19000.0

## Bus the effects sit on; empty when not attached.
var bus_name: StringName = &""
## Cut-off of the filter now, in hertz.
var cutoff_hz: float = 20000.0
## Level change now, in decibels.
var level_db: float = 0.0
## Level of the ringing in the ears now, 0 to 1.
var tinnitus: float = 0.0

var _filter: AudioEffectLowPassFilter
var _level: AudioEffectAmplify


## Adds the two effects to [param bus] (reusing ones added earlier). Returns false when
## there is no such bus.
func attach(bus: StringName) -> bool:
	detach()
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		return false
	bus_name = bus
	_filter = _find(index, FILTER_NAME) as AudioEffectLowPassFilter
	if _filter == null:
		_filter = AudioEffectLowPassFilter.new()
		_filter.resource_name = FILTER_NAME
		_filter.resonance = 0.5
		AudioServer.add_bus_effect(index, _filter)
	_level = _find(index, LEVEL_NAME) as AudioEffectAmplify
	if _level == null:
		_level = AudioEffectAmplify.new()
		_level.resource_name = LEVEL_NAME
		AudioServer.add_bus_effect(index, _level)
	_push()
	return true


## Removes the effects from the bus again.
func detach() -> void:
	var index: int = AudioServer.get_bus_index(bus_name) if bus_name != &"" else -1
	if index >= 0:
		for effect_index: int in range(AudioServer.get_bus_effect_count(index) - 1, -1, -1):
			var effect: AudioEffect = AudioServer.get_bus_effect(index, effect_index)
			if effect == _filter or effect == _level:
				AudioServer.remove_bus_effect(index, effect_index)
	bus_name = &""
	_filter = null
	_level = null


## True while the effects sit on a bus.
func is_attached() -> bool:
	return bus_name != &"" and _filter != null


## Sets the ears of [param age_years] from [param profile].
func apply_age(profile: AgeProfile, age_years: float) -> void:
	var age: float = AgeProfile.clamp_age(age_years)
	cutoff_hz = profile.hearing_cutoff_hz.sample(age)
	level_db = profile.hearing_level_db.sample(age)
	tinnitus = profile.tinnitus.sample(age)
	_push()


## True when the ears change nothing.
func is_neutral() -> bool:
	return cutoff_hz >= NEUTRAL_CUTOFF_HZ and absf(level_db) < 0.05


func _push() -> void:
	if not is_attached():
		return
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	_filter.cutoff_hz = clampf(cutoff_hz, 200.0, 20500.0)
	_level.volume_db = level_db
	for effect_index: int in AudioServer.get_bus_effect_count(index):
		var effect: AudioEffect = AudioServer.get_bus_effect(index, effect_index)
		if effect == _filter:
			AudioServer.set_bus_effect_enabled(index, effect_index, cutoff_hz < NEUTRAL_CUTOFF_HZ)
		elif effect == _level:
			AudioServer.set_bus_effect_enabled(index, effect_index, absf(level_db) >= 0.05)


static func _find(bus_index: int, effect_name: String) -> AudioEffect:
	for effect_index: int in AudioServer.get_bus_effect_count(bus_index):
		var effect: AudioEffect = AudioServer.get_bus_effect(bus_index, effect_index)
		if effect != null and effect.resource_name == effect_name:
			return effect
	return null
