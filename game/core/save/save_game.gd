class_name SaveGameService
extends Node
## Autoload [code]SaveGame[/code]: versioned JSON save slots under [code]user://saves[/code].
##
## A save is plain data: [code]{"format": FORMAT_VERSION, "state": {...}}[/code]. It is never
## read with [method @GDScript.load] or [ResourceLoader], because a .tres/.res file can embed
## a script that runs on load. Writes go to a temporary file that is then renamed, so a crash
## mid-write cannot corrupt the previous save. JSON numbers come back as [float]; callers
## round fields that must be integers. This service does not know what the fields mean.

const FORMAT_VERSION: int = 1
const DEFAULT_SAVE_DIR: String = "user://saves"

## Folder that holds the slot files. Tests point it at a scratch folder.
var save_dir: String = DEFAULT_SAVE_DIR


## Writes [param state] to [param slot], replacing the previous contents atomically.
func write_slot(slot: int, state: Dictionary) -> Error:
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(save_dir)
	if dir_err != OK:
		return dir_err
	var payload: Dictionary = {"format": FORMAT_VERSION, "state": state}
	var final_path: String = slot_path(slot)
	var tmp_path: String = final_path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	# rename_absolute replaces an existing file (ReplaceFileW on Windows, rename(2) elsewhere).
	return DirAccess.rename_absolute(tmp_path, final_path)


## Returns the saved state, or an empty Dictionary when the slot is missing or invalid.
func read_slot(slot: int) -> Dictionary:
	var path: String = slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is not Dictionary:
		Log.warn(&"save", "slot %d: root is not an object" % slot)
		return {}
	var root: Dictionary = parsed
	var format: Variant = root.get("format")
	var state: Variant = root.get("state")
	if format is not float or state is not Dictionary:
		Log.warn(&"save", "slot %d: malformed header" % slot)
		return {}
	var format_number: float = format
	if roundi(format_number) != FORMAT_VERSION:
		Log.warn(&"save", "slot %d: unsupported format %d" % [slot, roundi(format_number)])
		return {}
	return state


## True when a file exists for [param slot]. It may still be invalid.
func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))


## Deletes the file of [param slot]. Deleting a missing slot is not an error.
func delete_slot(slot: int) -> Error:
	var path: String = slot_path(slot)
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(path)


## Path of the file that holds [param slot].
func slot_path(slot: int) -> String:
	return "%s/slot_%02d.json" % [save_dir, slot]
