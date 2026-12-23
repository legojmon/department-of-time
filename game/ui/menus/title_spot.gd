class_name TitleSpot
extends Control
## A thing in the street behind the title that can be touched. It lies invisibly over the
## picture where the thing is seen. The pointer passing over it and the keyboard focus do the
## same; Enter or a click does a little more.
## [br][br]
## With the keyboard it shows where it is by four short corner marks, like the crop marks of
## a photograph.

## The pointer or the focus came to the thing, or left it.
signal attended(here: bool)
## Enter, Space or a click.
signal used

## Length of the corner marks and their distance from the thing, in interface pixels.
const MARK: float = 14.0
const MARK_GAP: float = 6.0

var _hovered: bool = false
var _here: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_entered.connect(_attend)
	focus_exited.connect(_attend)
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = event.is_action_pressed(&"ui_accept", false, true)
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		pressed = button.pressed and button.button_index == MOUSE_BUTTON_LEFT
	if pressed:
		accept_event()
		used.emit()


func _draw() -> void:
	if not has_focus():
		return
	var area: Rect2 = Rect2(Vector2.ZERO, size).grow(MARK_GAP)
	var width: float = maxf(UiBuild.hairline(self) * 2.0, 2.0)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at: Vector2 = area.position + area.size * corner
		var inward: Vector2 = Vector2.ONE - corner * 2.0
		for reach: Vector2 in [Vector2(MARK * inward.x, 0.0), Vector2(0.0, MARK * inward.y)]:
			# A dark line under the light one keeps it readable on the lit dial.
			draw_line(at, at + reach, Color(0.0, 0.0, 0.0, 0.7), width + 2.0)
			draw_line(at, at + reach, UiStyle.PAPER, width)


## Lets the thing be touched, or not (while another form is open or a choice carried out).
func set_active(active: bool) -> void:
	focus_mode = Control.FOCUS_ALL if active else Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	if not active:
		_on_hover(false)


func _on_hover(over: bool) -> void:
	_hovered = over
	_attend()


func _attend() -> void:
	queue_redraw()
	var now: bool = _hovered or has_focus()
	if now != _here:
		_here = now
		attended.emit(now)
