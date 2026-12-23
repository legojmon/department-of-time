class_name SfxCatalog
extends RefCounted
## Every sound effect of the game: folder, number of variants, trim and bus.
##
## Written by tools/sfx/generate.py from tools/sfx/dotsfx/catalog.py: do not edit by hand.
## docs/design/47-sound-effects.md says what each one is and when it plays.

const ROOT: String = "res://audio/sfx"
## Sounds that run until stopped.
const LOOPS: Array[StringName] = [
	&"arc_held",
	&"transfer_body",
	&"transfer_tension",
	&"tape_wind",
	&"tape_reel",
	&"bed_room",
	&"bed_shaft",
	&"bed_street",
]
## Number of takes, by id. Every sound is a key here.
const VARIANTS: Dictionary[StringName, int] = {
	&"foot_concrete_walk_l": 5,
	&"foot_concrete_walk_r": 5,
	&"foot_concrete_run_l": 5,
	&"foot_concrete_run_r": 5,
	&"foot_steel_walk_l": 5,
	&"foot_steel_walk_r": 5,
	&"foot_steel_run_l": 5,
	&"foot_steel_run_r": 5,
	&"foot_ice_walk_l": 5,
	&"foot_ice_walk_r": 5,
	&"foot_water_walk_l": 5,
	&"foot_water_walk_r": 5,
	&"jump_takeoff": 5,
	&"land_soft": 5,
	&"land_hard": 5,
	&"t01_select_past": 6,
	&"t01_select_future": 6,
	&"t01_deselect": 5,
	&"t01_refused": 5,
	&"arc_attach": 6,
	&"arc_release": 4,
	&"arc_held": 2,
	&"transfer_body": 1,
	&"transfer_tension": 1,
	&"transfer_start": 4,
	&"transfer_stop": 4,
	&"transfer_end": 4,
	&"cabinet_right": 4,
	&"cabinet_fall": 4,
	&"door_open": 4,
	&"door_close": 4,
	&"shutter_up": 4,
	&"shutter_down": 4,
	&"shutter_unjam": 4,
	&"locker_lean": 4,
	&"locker_fall": 4,
	&"locker_right": 4,
	&"clock_tick": 6,
	&"ice_crack": 5,
	&"ice_break": 4,
	&"ice_melt": 4,
	&"ice_freeze": 4,
	&"tape_wind": 1,
	&"tape_reel": 1,
	&"cake_decay": 4,
	&"ui_stamp_heavy": 6,
	&"ui_stamp_light": 6,
	&"ui_row_focus": 6,
	&"ui_pause_slap": 5,
	&"bed_room": 1,
	&"bed_shaft": 1,
	&"bed_street": 1,
}
## Trim in the mix, in dB.
const MIX_DB: Dictionary[StringName, float] = {
	&"foot_concrete_walk_l": -8.0,
	&"foot_concrete_walk_r": -8.0,
	&"foot_concrete_run_l": -6.5,
	&"foot_concrete_run_r": -6.5,
	&"foot_steel_walk_l": -8.0,
	&"foot_steel_walk_r": -8.0,
	&"foot_steel_run_l": -6.5,
	&"foot_steel_run_r": -6.5,
	&"foot_ice_walk_l": -7.0,
	&"foot_ice_walk_r": -7.0,
	&"foot_water_walk_l": -7.0,
	&"foot_water_walk_r": -7.0,
	&"jump_takeoff": -5.0,
	&"land_soft": -5.0,
	&"land_hard": -3.0,
	&"t01_select_past": -4.0,
	&"t01_select_future": -4.0,
	&"t01_deselect": -5.0,
	&"t01_refused": -5.0,
	&"arc_attach": -4.0,
	&"arc_release": -6.0,
	&"arc_held": -8.0,
	&"transfer_body": -9.0,
	&"transfer_tension": -9.0,
	&"transfer_start": -4.0,
	&"transfer_stop": -4.0,
	&"transfer_end": -3.0,
	&"cabinet_right": -2.0,
	&"cabinet_fall": 0.0,
	&"door_open": -3.0,
	&"door_close": -2.0,
	&"shutter_up": -2.0,
	&"shutter_down": -2.0,
	&"shutter_unjam": -1.5,
	&"locker_lean": -6.0,
	&"locker_fall": 0.0,
	&"locker_right": -2.0,
	&"clock_tick": -4.0,
	&"ice_crack": -3.0,
	&"ice_break": -1.0,
	&"ice_melt": -2.0,
	&"ice_freeze": -2.0,
	&"tape_wind": -7.0,
	&"tape_reel": -8.0,
	&"cake_decay": -6.0,
	&"ui_stamp_heavy": -5.0,
	&"ui_stamp_light": -6.0,
	&"ui_row_focus": -11.0,
	&"ui_pause_slap": -8.0,
	&"bed_room": -16.0,
	&"bed_shaft": -12.0,
	&"bed_street": -24.0,
}
## Folder under [constant ROOT].
const FOLDERS: Dictionary[StringName, StringName] = {
	&"foot_concrete_walk_l": &"feet",
	&"foot_concrete_walk_r": &"feet",
	&"foot_concrete_run_l": &"feet",
	&"foot_concrete_run_r": &"feet",
	&"foot_steel_walk_l": &"feet",
	&"foot_steel_walk_r": &"feet",
	&"foot_steel_run_l": &"feet",
	&"foot_steel_run_r": &"feet",
	&"foot_ice_walk_l": &"feet",
	&"foot_ice_walk_r": &"feet",
	&"foot_water_walk_l": &"feet",
	&"foot_water_walk_r": &"feet",
	&"jump_takeoff": &"feet",
	&"land_soft": &"feet",
	&"land_hard": &"feet",
	&"t01_select_past": &"tool",
	&"t01_select_future": &"tool",
	&"t01_deselect": &"tool",
	&"t01_refused": &"tool",
	&"arc_attach": &"tool",
	&"arc_release": &"tool",
	&"arc_held": &"tool",
	&"transfer_body": &"tool",
	&"transfer_tension": &"tool",
	&"transfer_start": &"tool",
	&"transfer_stop": &"tool",
	&"transfer_end": &"tool",
	&"cabinet_right": &"props",
	&"cabinet_fall": &"props",
	&"door_open": &"props",
	&"door_close": &"props",
	&"shutter_up": &"props",
	&"shutter_down": &"props",
	&"shutter_unjam": &"props",
	&"locker_lean": &"props",
	&"locker_fall": &"props",
	&"locker_right": &"props",
	&"clock_tick": &"props",
	&"ice_crack": &"props",
	&"ice_break": &"props",
	&"ice_melt": &"props",
	&"ice_freeze": &"props",
	&"tape_wind": &"props",
	&"tape_reel": &"props",
	&"cake_decay": &"props",
	&"ui_stamp_heavy": &"ui",
	&"ui_stamp_light": &"ui",
	&"ui_row_focus": &"ui",
	&"ui_pause_slap": &"ui",
	&"bed_room": &"beds",
	&"bed_shaft": &"beds",
	&"bed_street": &"beds",
}
## Bus of each folder.
const BUSES: Dictionary[StringName, StringName] = {
	&"feet": &"SFX",
	&"tool": &"SFX",
	&"props": &"SFX",
	&"ui": &"UI",
	&"beds": &"Ambience",
}


static func has(id: StringName) -> bool:
	return VARIANTS.has(id)


static func folder(id: StringName) -> StringName:
	return FOLDERS.get(id, &"")


static func variants(id: StringName) -> int:
	return VARIANTS.get(id, 0)


static func mix_db(id: StringName) -> float:
	return MIX_DB.get(id, 0.0)


static func bus(id: StringName) -> StringName:
	return BUSES.get(folder(id), &"SFX")


static func is_loop(id: StringName) -> bool:
	return LOOPS.has(id)


## Resource path of [param variant] (from 0) of [param id].
static func path(id: StringName, variant: int) -> String:
	return "%s/%s/%s_%02d.wav" % [ROOT, folder(id), id, variant + 1]
