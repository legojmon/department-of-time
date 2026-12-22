class_name KeyHints
extends Control
## Key hints under the reticle: small keycaps with what they do ("◀ 좌클릭 과거 지정").
## Each hint shows only its first [constant KeyHintLedger.MAX_SHOWS] times (doc 20 §3);
## after that the hints appear only while the hint key (H) asks for them
## ([method reveal_all]).
##
## A hint is a Dictionary: [code]id[/code] (StringName), [code]device[/code]
## ([enum KeyCap.Device]), [code]key[/code] (keycap label), [code]text_key[/code] and
## optionally [code]hold[/code] and [code]role[/code] ([enum UiStyle.Role], tints the text).

## Seconds [method reveal_all] keeps every hint up.
const REVEAL_S: float = 4.0

var _ledger: KeyHintLedger
var _context: Array[Dictionary] = []
var _shown_ids: Array[StringName] = []
var _reveal_left: float = 0.0
var _row: HBoxContainer
var _fade: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_process(_reveal_left > 0.0)
	_row = UiBuild.hbox(22)
	add_child(_row)
	modulate.a = 0.0
	if _ledger == null:
		_ledger = KeyHintLedger.new()


func _process(delta: float) -> void:
	_reveal_left -= delta
	if _reveal_left <= 0.0:
		set_process(false)
		_rebuild()


## Uses [param ledger] to count showings (tests and demos pass a scratch file).
func set_ledger(counts: KeyHintLedger) -> void:
	_ledger = counts


## The ledger that counts showings.
func hint_ledger() -> KeyHintLedger:
	return _ledger


## Sets the hints that apply now. Each one still under its show limit appears; a hint that
## newly appears counts one showing.
func set_context(hints: Array[Dictionary]) -> void:
	_context = hints.duplicate()
	_rebuild()


## Shows every hint of the current context for [constant REVEAL_S] seconds, whatever the
## counts.
func reveal_all() -> void:
	_reveal_left = REVEAL_S
	set_process(true)
	_rebuild()


## Ids of the hints on screen.
func shown_ids() -> Array[StringName]:
	return _shown_ids.duplicate()


func _rebuild() -> void:
	var revealing: bool = _reveal_left > 0.0
	var visible_hints: Array[Dictionary] = []
	for hint: Dictionary in _context:
		var id: StringName = hint["id"]
		if revealing or _shown_ids.has(id) or _ledger.should_show(id):
			visible_hints.append(hint)
	var ids: Array[StringName] = []
	for hint: Dictionary in visible_hints:
		var id: StringName = hint["id"]
		ids.append(id)
		if not _shown_ids.has(id) and not revealing:
			_ledger.record_shown(id)
	if ids == _shown_ids:
		return
	_shown_ids = ids
	for child: Node in _row.get_children():
		child.queue_free()
	for hint: Dictionary in visible_hints:
		_row.add_child(_make_chip(hint))
	_row.reset_size()
	_row.position = Vector2(-_row.get_combined_minimum_size().x * 0.5, 0.0)
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = UiMotion.fade(self, 1.0 if not ids.is_empty() else 0.0, UiStyle.MOTION_BASE)


func _make_chip(hint: Dictionary) -> Control:
	var chip: HBoxContainer = UiBuild.hbox(7)
	var cap: KeyCap = KeyCap.new()
	var device: int = hint.get("device", KeyCap.Device.KEY)
	cap.device = device as KeyCap.Device
	cap.label = hint.get("key", "")
	cap.hold = hint.get("hold", false)
	chip.add_child(cap)
	var role_value: int = hint.get("role", UiStyle.Role.NEUTRAL)
	var role: UiStyle.Role = role_value as UiStyle.Role
	var text_key: String = hint.get("text_key", "")
	var words: String = tr(text_key)
	if role != UiStyle.Role.NEUTRAL:
		words = "%s %s" % [UiStyle.role_glyph(role), words]
	var text: Label = UiBuild.value_label(words, &"SmallLabel")
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if role != UiStyle.Role.NEUTRAL:
		UiBuild.tint(text, UiStyle.role_color(role))
	chip.add_child(text)
	return chip
