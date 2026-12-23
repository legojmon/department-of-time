class_name FormRow
extends HBoxContainer
## One item of a paper form that can be chosen, like the lines of the title's duty approval
## form (doc 20 §4): a number, the item in official type with an optional small note under
## it, and a cell on the right where a seal is struck when the item is chosen.
## [br][br]
## The row takes focus. Enter, Space or a click chooses it; the mouse focuses it on hover.
## A disabled row is ruled through by hand and cannot be chosen.

## Emitted when the row is chosen, as the seal comes down.
signal chosen

## Width and height of the seal cell.
const CELL_SIZE: Vector2 = Vector2(92.0, 72.0)
## Diameter of the seal struck in the cell.
const SEAL_SIZE: float = 58.0

## Number printed at the start, for example "01".
@export var number: String = "":
	set(value):
		number = value
		_number.text = value
## Translation key of the item.
@export var text_key: String = "":
	set(value):
		text_key = value
		_item.text = value
## Small note under the item: a translation key or text that is already translated.
@export var note: String = "":
	set(value):
		note = value
		_note.text = value
		_note.visible = not value.is_empty()
## Translation key of the word in the seal.
@export var seal_key: String = "menu.title.approve":
	set(value):
		seal_key = value
		_seal.text = value
## Whether the row can be chosen.
@export var disabled: bool = false:
	set(value):
		disabled = value
		focus_mode = Control.FOCUS_NONE if value else Control.FOCUS_ALL
		_item.modulate.a = 0.38 if value else 1.0
		queue_redraw()

## 0..1 while the focus wash fades in or out.
var highlight: float = 0.0:
	set(value):
		highlight = value
		queue_redraw()

var _number: Label
var _item: Label
var _note: Label
var _cell: Control
var _seal: InkStamp
var _locked: bool = false
var _stamped: bool = false
var _fade: Tween


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_constant_override(&"separation", 18)
	custom_minimum_size = Vector2(0.0, CELL_SIZE.y)
	_number = UiBuild.value_label("", &"PrintGaugeSmallLabel")
	_number.custom_minimum_size = Vector2(40.0, 0.0)
	_number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_number.modulate.a = 0.7
	add_child(_number)
	var words: VBoxContainer = UiBuild.vbox(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(words)
	_item = UiBuild.label("", &"PrintHeadingLabel")
	words.add_child(_item)
	# A key is translated; text that is none stays as it is.
	_note = UiBuild.label("", &"PrintCaptionLabel")
	_note.add_theme_font_size_override(&"font_size", UiStyle.SIZE_SMALL)
	_note.visible = false
	words.add_child(_note)
	_cell = Control.new()
	_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell.custom_minimum_size = CELL_SIZE
	add_child(_cell)
	_seal = InkStamp.new()
	_seal.shape = InkStamp.Shape.DOUBLE_RING
	_seal.stamp_size = Vector2(SEAL_SIZE, SEAL_SIZE)
	_seal.font_size = UiStyle.SIZE_SMALL
	_seal.tilt_degrees = -11.0
	_seal.text = seal_key
	_seal.visible = false
	_seal.position = ((CELL_SIZE - _seal.stamp_size) * 0.5).round()
	_cell.add_child(_seal)
	focus_entered.connect(_fade_highlight.bind(1.0))
	focus_exited.connect(_fade_highlight.bind(0.0))
	mouse_entered.connect(_on_mouse_entered)
	# The ruling of a disabled row follows the laid-out item.
	sort_children.connect(queue_redraw)


func _ready() -> void:
	# The rules are drawn one screen pixel thick; redraw when the window's scale changes.
	get_viewport().size_changed.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	var pressed: bool = event.is_action_pressed(&"ui_accept", false, true)
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		pressed = button.pressed and button.button_index == MOUSE_BUTTON_LEFT
	if pressed:
		accept_event()
		grab_focus()
		choose()


func _draw() -> void:
	var cell_left: float = size.x - CELL_SIZE.x
	if highlight > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.PRINT, 0.06 * highlight))
		draw_rect(Rect2(-22.0, 8.0, 4.0, size.y - 16.0), Color(UiStyle.PRINT, highlight))
		if not _seal.visible:
			var center: Vector2 = Vector2(cell_left + CELL_SIZE.x * 0.5, size.y * 0.5)
			draw_arc(
				center,
				SEAL_SIZE * 0.5 - 2.0,
				0.0,
				TAU,
				48,
				Color(UiStyle.PRINT, 0.22 * highlight),
				1.0,
				true
			)
	var hair: float = UiBuild.hairline(self)
	draw_line(Vector2(0.0, size.y - 0.5), Vector2(size.x, size.y - 0.5), UiStyle.PRINT_RULE, hair)
	draw_line(Vector2(cell_left, 0.0), Vector2(cell_left, size.y), UiStyle.PRINT_RULE, hair)
	if disabled:
		_draw_ruled_out()


## Chooses the row: strikes the seal and emits [signal chosen]. Does nothing while the row
## is disabled or locked.
func choose() -> void:
	if disabled or _locked:
		return
	_stamped = true
	_seal.strike()
	queue_redraw()
	chosen.emit()


## Lifts the seal so the row can be chosen again.
func reset() -> void:
	_stamped = false
	_seal.lift()
	queue_redraw()


## While [param locked], the row ignores [method choose] (a menu locks its rows while a
## choice is carried out).
func set_locked(locked: bool) -> void:
	_locked = locked


## True from the moment the row is chosen until [method reset].
func is_stamped() -> bool:
	return _stamped


func _draw_ruled_out() -> void:
	# Two hand-drawn strokes through the item: the bureau has nothing to continue.
	var font: Font = _item.get_theme_font(&"font")
	var font_size: int = _item.get_theme_font_size(&"font_size")
	var width: float = (
		font.get_string_size(tr(text_key), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	)
	var words: Control = _item.get_parent_control()
	var left: float = words.position.x + _item.position.x
	var y: float = words.position.y + _item.position.y + _item.size.y * 0.55
	var ink: Color = Color(UiStyle.PRINT, 0.55)
	draw_line(Vector2(left - 4.0, y + 1.5), Vector2(left + width + 6.0, y - 2.0), ink, 1.5, true)
	draw_line(Vector2(left - 2.0, y + 5.5), Vector2(left + width + 4.0, y + 2.5), ink, 1.0, true)


func _fade_highlight(target: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, ^"highlight", target, UiStyle.MOTION_FAST)


func _on_mouse_entered() -> void:
	if not disabled and not has_focus():
		grab_focus()
