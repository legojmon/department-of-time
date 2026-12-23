class_name App
extends Node
## Composition root and application state machine. Root script of the main scene.
##
## States: [code]BOOT -> TITLE -> LOADING -> PLAYING <-> PAUSED[/code], and back to TITLE.
## App owns the World node that stages are mounted under, the interface layer, the pause
## flag and [member Input.mouse_mode]: no other node sets the mouse mode. Each state lives
## in its own script under [code]res://app/states/[/code]; App validates transitions and
## ends the play session (stage and session view) when PLAYING or PAUSED is left for
## another state.
## [br][br]
## Command-line options are described in [LaunchOptions]. A capture run saves a screenshot
## a fixed number of frames after the first steady state (TITLE, PLAYING or PAUSED) and
## quits: exit code 0 when saved with no engine errors, 1 when engine errors were logged,
## 2 when the command line has problems, 3 when nothing could be rendered or written.

## Emitted after every state change.
signal state_changed(previous: State, current: State)

enum State { BOOT, TITLE, LOADING, PLAYING, PAUSED }

## Project setting that names the stage started from the title.
const START_STAGE_SETTING: String = "dot/start_stage"
const DEFAULT_START_STAGE: StringName = &"edu_01"
## Scene that 출근 opens while the game is a chain of play-test rooms. The one place to change
## it; [member start_scene] overrides it per instance.
const START_SCENE: String = "res://stages/playtest/playtest_room.tscn"

## Scene that [method start_game] opens when no stage id is given. It replaces the App (the last
## room of the chain opens the App again). Empty loads [method start_stage_id] inside the App.
@export_file("*.tscn") var start_scene: String = START_SCENE

## Command-line options. Assign before the node enters the tree to override them (tests do).
var options: LaunchOptions
## Stage that the LOADING state loads.
var pending_stage_id: StringName = &""
## Scene that the LOADING state opens instead of a stage; empty when a stage is loaded.
var pending_scene: String = ""

var _state: State = State.BOOT
var _states: Dictionary[State, AppState] = {}
var _session_view: Node
var _capture_started: bool = false

## Parent of the mounted stage. Paused with the game.
@onready var world: Node3D = $World
## Parent of views that last for a play session (HUD or the missing-stage notice).
@onready var session: Node = $Session
## Layer for menus and full-screen notices. Keeps running while the game is paused.
@onready var interface: CanvasLayer = $Interface


func _ready() -> void:
	if options == null:
		options = LaunchOptions.from_command_line()
	for problem: String in options.problems:
		Log.warn(&"boot", problem)
	if options.wants_capture() and not options.problems.is_empty():
		# An automated run with a bad command line must not turn into an interactive session.
		set_process_unhandled_input(false)
		get_tree().quit(2)
		return
	_states = {
		State.BOOT: BootState.new(self),
		State.TITLE: TitleState.new(self),
		State.LOADING: LoadingState.new(self),
		State.PLAYING: PlayingState.new(self),
		State.PAUSED: PausedState.new(self),
	}
	Stages.set_mount(world)
	state_changed.connect(_on_state_changed)
	_apply_mouse_mode()
	_states[_state].enter(State.BOOT)


func _exit_tree() -> void:
	Stages.set_mount(null)
	get_tree().paused = false
	if not options.wants_capture():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	_states[_state].handle_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _state == State.PLAYING:
		if not options.wants_capture():
			pause_game()


## Current state.
func state() -> State:
	return _state


## Switches to [param next] when the transition is allowed. Returns false otherwise.
func change_state(next: State) -> bool:
	var previous: State = _state
	if not can_transition(previous, next):
		push_error(
			"App: transition %s -> %s is not allowed" % [state_name(previous), state_name(next)]
		)
		return false
	_states[previous].exit(next)
	if is_session_state(previous) and not is_session_state(next):
		_end_session()
	_state = next
	_apply_mouse_mode()
	Log.info(&"app", "%s -> %s" % [state_name(previous), state_name(next)])
	_states[next].enter(previous)
	state_changed.emit(previous, next)
	return true


## Leaves the title (or the current stage) and loads [param stage_id]. Without an id it opens
## [member start_scene], or the start stage when that is empty.
func start_game(stage_id: StringName = &"") -> void:
	pending_scene = start_scene if stage_id == &"" else ""
	pending_stage_id = stage_id if stage_id != &"" else start_stage_id()
	change_state(State.LOADING)


## Pauses a running game.
func pause_game() -> void:
	if _state == State.PLAYING:
		change_state(State.PAUSED)


## Resumes a paused game.
func resume_game() -> void:
	if _state == State.PAUSED:
		change_state(State.PLAYING)


## Ends the play session and shows the title.
func return_to_title() -> void:
	if _state != State.TITLE:
		change_state(State.TITLE)


## Quits the application.
func quit_game() -> void:
	get_tree().quit()


## Stage loaded by [method start_game] when no id is given: project setting
## [constant START_STAGE_SETTING], default [constant DEFAULT_START_STAGE].
func start_stage_id() -> StringName:
	var configured: Variant = ProjectSettings.get_setting(START_STAGE_SETTING, DEFAULT_START_STAGE)
	var id: StringName = StringName(str(configured))
	return id if id != &"" else DEFAULT_START_STAGE


## Gives the play session a view (HUD or notice) that lives until the session ends.
func set_session_view(view: Node) -> void:
	if _session_view != null:
		_session_view.queue_free()
	_session_view = view
	if view != null:
		session.add_child(view)


## View set with [method set_session_view], or null.
func session_view() -> Node:
	return _session_view


## Instances the scene at [param path] when it exists, else returns null.
static func instantiate_optional(path: String) -> Node:
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	var packed: PackedScene = load(path) as PackedScene
	return packed.instantiate() if packed != null else null


## Connects [param view]'s signal [param signal_name] to [param target] when the view has it.
static func connect_optional(view: Node, signal_name: StringName, target: Callable) -> void:
	if view.has_signal(signal_name):
		view.connect(signal_name, target)


## True for the transitions the state machine allows.
static func can_transition(from: State, to: State) -> bool:
	match from:
		State.BOOT:
			return to == State.TITLE or to == State.LOADING
		State.TITLE:
			return to == State.LOADING
		State.LOADING:
			return to == State.PLAYING or to == State.TITLE
		State.PLAYING:
			return to == State.PAUSED or to == State.TITLE or to == State.LOADING
		State.PAUSED:
			return to == State.PLAYING or to == State.TITLE or to == State.LOADING
	return false


## Mouse mode the app sets while in [param for_state].
static func mouse_mode_for(for_state: State) -> Input.MouseMode:
	return Input.MOUSE_MODE_CAPTURED if for_state == State.PLAYING else Input.MOUSE_MODE_VISIBLE


## True for the states that belong to a play session.
static func is_session_state(of_state: State) -> bool:
	return of_state == State.PLAYING or of_state == State.PAUSED


## Name of a state, for logs.
static func state_name(of_state: State) -> String:
	return State.find_key(of_state)


func _apply_mouse_mode() -> void:
	# Capture runs leave the pointer alone so an automated run does not grab the mouse.
	if not options.wants_capture():
		Input.mouse_mode = mouse_mode_for(_state)


func _end_session() -> void:
	set_session_view(null)
	Stages.unload()


func _on_state_changed(_previous: State, current: State) -> void:
	if _capture_started or not options.wants_capture():
		return
	if current == State.TITLE or current == State.PLAYING or current == State.PAUSED:
		_capture_started = true
		@warning_ignore("missing_await")  # Fire and forget: the coroutine ends the process.
		_capture_and_quit()


func _capture_and_quit() -> void:
	var result: FrameCapture.Result = await FrameCapture.capture(
		get_viewport(), options.capture_frame, options.capture_path
	)
	var engine_errors: int = Log.engine_error_count()
	var code: int = 0
	if result != FrameCapture.Result.SAVED:
		Log.error(
			&"capture",
			"%s failed: %s" % [options.capture_path, FrameCapture.Result.find_key(result)]
		)
		code = 3
	elif engine_errors > 0:
		code = 1
	Log.info(
		&"capture",
		(
			"state=%s path=%s engine_errors=%d exit=%d"
			% [state_name(_state), options.capture_path, engine_errors, code]
		)
	)
	get_tree().quit(code)
