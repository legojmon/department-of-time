class_name KeyHintLedger
extends RefCounted
## Counts how often each key hint has been shown, across sessions, so a hint appears only
## the first [constant MAX_SHOWS] times (doc 20 §3: "키 안내는 처음 세 번만 뜬다"). After
## that the hints are on the hint key only.
##
## Counts are kept in a small ConfigFile owned by the interface ([member file_path]).

## Times a hint is shown before it retires.
const MAX_SHOWS: int = 3
const DEFAULT_FILE_PATH: String = "user://ui_hints.cfg"
const _SECTION: String = "shown"

## File the counts are read from and written to. Tests point it at a scratch file.
var file_path: String = DEFAULT_FILE_PATH

var _counts: Dictionary[StringName, int] = {}


func _init(path: String = DEFAULT_FILE_PATH) -> void:
	file_path = path
	load_counts()


## True while [param hint_id] has been shown fewer than [constant MAX_SHOWS] times.
func should_show(hint_id: StringName) -> bool:
	return times_shown(hint_id) < MAX_SHOWS


## Times [param hint_id] has been shown.
func times_shown(hint_id: StringName) -> int:
	return _counts.get(hint_id, 0)


## Counts one showing of [param hint_id] and writes the file.
func record_shown(hint_id: StringName) -> void:
	_counts[hint_id] = times_shown(hint_id) + 1
	save_counts()


## Forgets every count (and writes the empty file).
func reset() -> void:
	_counts.clear()
	save_counts()


## Reads the counts from [member file_path]; a missing or unreadable file means none.
func load_counts() -> void:
	_counts.clear()
	var file: ConfigFile = ConfigFile.new()
	if file.load(file_path) != OK or not file.has_section(_SECTION):
		return
	for key: String in file.get_section_keys(_SECTION):
		var value: Variant = file.get_value(_SECTION, key, 0)
		if value is int:
			var count: int = value
			_counts[StringName(key)] = clampi(count, 0, MAX_SHOWS)


## Writes the counts to [member file_path].
func save_counts() -> Error:
	var file: ConfigFile = ConfigFile.new()
	for hint_id: StringName in _counts:
		file.set_value(_SECTION, String(hint_id), _counts[hint_id])
	return file.save(file_path)
