class_name LaunchOptions
extends RefCounted
## Command-line options of the game, read from the user arguments after [code]--[/code].
##
## [codeblock]
## --start=<stage_id>     skip the title and load this stage
## --capture=<png path>   save a screenshot and quit (visual regression)
## --capture-frame=<n>    frames to wait after the first steady state (default 30)
## [/codeblock]
## Example: [code]godot --path game -- --start=edu_01 --capture=C:/tmp/edu_01.png[/code].

const DEFAULT_CAPTURE_FRAME: int = 30

## Stage to load instead of showing the title, or [code]&""[/code].
var start_stage: StringName = &""
## Where to save the screenshot, or [code]""[/code] for a normal run.
var capture_path: String = ""
## Frames to wait, after the app first reaches a steady state, before the screenshot.
var capture_frame: int = DEFAULT_CAPTURE_FRAME
## Problems found while parsing, one line each. Unknown arguments are reported here.
var problems: PackedStringArray = []


## Parses [param arguments] (the user arguments, without the leading [code]--[/code]).
static func parse(arguments: PackedStringArray) -> LaunchOptions:
	var options: LaunchOptions = LaunchOptions.new()
	for argument: String in arguments:
		if argument.begins_with("--start="):
			options.start_stage = StringName(argument.trim_prefix("--start="))
		elif argument.begins_with("--capture="):
			options.capture_path = argument.trim_prefix("--capture=")
			if not FrameCapture.is_valid_output_path(options.capture_path):
				options.problems.append(
					"--capture needs an absolute or user:// .png path: %s" % options.capture_path
				)
		elif argument.begins_with("--capture-frame="):
			var text: String = argument.trim_prefix("--capture-frame=")
			if text.is_valid_int() and text.to_int() >= 0:
				options.capture_frame = text.to_int()
			else:
				options.problems.append("--capture-frame needs a whole number >= 0: %s" % text)
		else:
			options.problems.append("unknown argument: %s" % argument)
	if options.start_stage == &"" and arguments.has("--start="):
		options.problems.append("--start needs a stage id")
	return options


## Parses the arguments this process was started with.
static func from_command_line() -> LaunchOptions:
	return parse(OS.get_cmdline_user_args())


## True when the run should save a screenshot and quit.
func wants_capture() -> bool:
	return not capture_path.is_empty()
