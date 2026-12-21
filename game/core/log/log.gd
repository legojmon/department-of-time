class_name LogService
extends Node
## Autoload [code]Log[/code]: leveled, channel-tagged logging plus an engine-error counter.
##
## Messages go through [method @GlobalScope.print] and [method @GlobalScope.printerr], so they
## reach stdout, the editor Output panel and the engine's rotating log file without extra code.
## A [Logger] sink counts engine errors and warnings ([method @GlobalScope.push_error],
## [code]SCRIPT ERROR[/code], failed engine checks) so tools and tests can turn them into exit
## codes. [method error] itself is a message: it does not raise the engine error count.
## [br][br]
## Channels are short [StringName] tags such as [code]&"boot"[/code], [code]&"stage"[/code],
## [code]&"exchange"[/code], [code]&"save"[/code], [code]&"input"[/code], [code]&"ui"[/code].

enum Level { DEBUG, INFO, WARN, ERROR }

const _LEVEL_TAGS: PackedStringArray = ["DEBUG", "INFO", "WARN", "ERROR"]

## Messages below this level are dropped.
var min_level: Level = Level.DEBUG

var _sink: _ErrorCounter = _ErrorCounter.new()


## Engine-side sink. Called from any thread; it must never print or push errors itself.
class _ErrorCounter:
	extends Logger

	var _mutex: Mutex = Mutex.new()
	var _error_count: int = 0
	var _warning_count: int = 0

	# The engine fixes this override's parameter list.
	# gdlint:ignore=function-arguments-number
	func _log_error(
		_function: String,
		_file: String,
		_line: int,
		_code: String,
		_rationale: String,
		_editor_notify: bool,
		error_type: int,
		_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		_mutex.lock()
		if error_type == Logger.ERROR_TYPE_WARNING:
			_warning_count += 1
		else:
			_error_count += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	## Returns (errors, warnings) counted so far.
	func counts() -> Vector2i:
		_mutex.lock()
		var result: Vector2i = Vector2i(_error_count, _warning_count)
		_mutex.unlock()
		return result


func _init() -> void:
	OS.add_logger(_sink)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		OS.remove_logger(_sink)


## Logs a diagnostic message that is only useful while developing.
func debug(channel: StringName, message: String) -> void:
	_write(Level.DEBUG, channel, message)


## Logs a normal event.
func info(channel: StringName, message: String) -> void:
	_write(Level.INFO, channel, message)


## Logs something unexpected that the game recovered from. Goes to stderr.
func warn(channel: StringName, message: String) -> void:
	_write(Level.WARN, channel, message)


## Logs a failure. Goes to stderr; does not change [method engine_error_count].
func error(channel: StringName, message: String) -> void:
	_write(Level.ERROR, channel, message)


## Number of engine and script errors seen since this node was created.
func engine_error_count() -> int:
	return _sink.counts().x


## Number of engine and script warnings seen since this node was created.
func engine_warning_count() -> int:
	return _sink.counts().y


## Formats one log line: seconds since start, level tag, channel and message.
static func format_line(
	level: Level, channel: StringName, message: String, seconds: float
) -> String:
	return "%8.3f %-5s [%s] %s" % [seconds, _LEVEL_TAGS[level], channel, message]


func _write(level: Level, channel: StringName, message: String) -> void:
	if level < min_level:
		return
	var line: String = format_line(level, channel, message, Time.get_ticks_msec() / 1000.0)
	if level >= Level.WARN:
		printerr(line)
	else:
		print(line)
