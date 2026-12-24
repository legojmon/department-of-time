class_name SfxUi
extends Node
## The three sounds of the forms and menus: a stamp for a decision, a breath of paper when a
## row takes the focus, sheets put down when the game pauses. They play on the UI bus, dry and
## without a place in the room, also while the tree is paused.
##
## A menu adds one of these and calls [method bind_menu] once with its root control.

const VOICES: int = 3
## Two focus sounds closer than this, in seconds, are one: a held arrow key does not rattle.
const FOCUS_GAP_S: float = 0.045

var _bank: SfxBank
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _last_focus_ms: int = -1000


func _init(bank: SfxBank = null) -> void:
	_bank = bank if bank != null else SfxBank.new()
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	for index: int in VOICES:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "Voice%d" % index
		player.bus = &"UI"
		add_child(player)
		_players.append(player)


## Gives everything under [param root] that can be focused its sounds: buttons are pressed
## lightly, and a line of a form (a signal [code]chosen[/code]) is stamped. Call it after the rows
## are built and before one grabs the focus, or that first focus is heard.
func bind_menu(root: Node) -> void:
	var field: Control = root as Control
	if field != null and field.focus_mode == Control.FOCUS_ALL:
		if not field.focus_entered.is_connected(focus):
			field.focus_entered.connect(focus)
			if field is BaseButton:
				(field as BaseButton).pressed.connect(choose)
			elif field.has_signal(&"chosen"):
				field.connect(&"chosen", approve)
	for child: Node in root.get_children():
		bind_menu(child)


## A row took the focus.
func focus() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_focus_ms < roundi(FOCUS_GAP_S * 1000.0):
		return
	_last_focus_ms = now
	play(&"ui_row_focus")


## A row was chosen.
func choose() -> void:
	play(&"ui_stamp_light")


## The pause form was put on the desk.
func pause_slap() -> void:
	play(&"ui_pause_slap")


## An objective was met.
func approve() -> void:
	play(&"ui_stamp_heavy")


## Plays any sound of the UI folder; returns the player used, or null.
func play(id: StringName) -> AudioStreamPlayer:
	var stream: AudioStream = _bank.take(id)
	if stream == null or _players.is_empty():
		return null
	var player: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.volume_db = _bank.level_db(id)
	player.pitch_scale = _bank.pitch()
	player.play()
	return player
