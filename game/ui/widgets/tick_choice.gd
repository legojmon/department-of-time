class_name TickChoice
extends HBoxContainer
## One-of-several choice printed on a form: a tick box before each option, the chosen one
## ticked in red. It takes focus; left and right move the tick, a click ticks an option.

## Emitted when the user ticks the option at [param index].
signal selected(index: int)

## 0..1 while the focus colour fades in or out.
var highlight: float = 0.0:
	set(value):
		highlight = value
		_restyle()

var _boxes: Array[TickBox] = []
var _labels: Array[Label] = []
var _index: int = -1
var _fade: Tween


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_constant_override(&"separation", 26)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_entered.connect(_fade_highlight.bind(1.0))
	focus_exited.connect(_fade_highlight.bind(0.0))
	mouse_entered.connect(_on_mouse_entered)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_left", true):
		pick(maxi(_index - 1, 0))
		accept_event()
	elif event.is_action_pressed(&"ui_right", true):
		pick(mini(_index + 1, _boxes.size() - 1))
		accept_event()
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			var hit: int = _option_at(button.position)
			if hit >= 0:
				pick(hit)
			accept_event()


## Replaces the options with [param keys] (translation keys).
func set_options(keys: Array[String]) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_boxes.clear()
	_labels.clear()
	for key: String in keys:
		var option: HBoxContainer = UiBuild.hbox(8)
		option.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box: TickBox = TickBox.new()
		box.box_size = 18.0
		option.add_child(box)
		var label: Label = UiBuild.label(key, &"PrintLabel")
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		option.add_child(label)
		add_child(option)
		_boxes.append(box)
		_labels.append(label)
	_index = -1
	_restyle()


## Ticks the option at [param index] without emitting [signal selected].
func select(index: int) -> void:
	_index = clampi(index, -1, _boxes.size() - 1)
	for option: int in _boxes.size():
		_boxes[option].set_ticked_now(option == _index)
	_restyle()


## Index of the ticked option, -1 for none.
func selected_index() -> int:
	return _index


## Ticks the option at [param index] as the player does, emitting [signal selected] when
## the choice changes.
func pick(index: int) -> void:
	if index == _index or index < 0 or index >= _boxes.size():
		return
	_index = index
	for option: int in _boxes.size():
		_boxes[option].ticked = option == _index
	_restyle()
	selected.emit(index)


func _option_at(point: Vector2) -> int:
	for option: int in get_child_count():
		var child: Control = get_child(option) as Control
		if child != null and child.get_rect().grow(6.0).has_point(point):
			return option
	return -1


func _restyle() -> void:
	for option: int in _labels.size():
		var chosen: bool = option == _index
		var color: Color = UiStyle.PRINT if chosen else UiStyle.PRINT_SOFT
		if chosen:
			color = color.lerp(UiStyle.STAMP_RED, highlight)
		UiBuild.tint(_labels[option], color)
		_boxes[option].line_color = UiStyle.PRINT.lerp(UiStyle.STAMP_RED, highlight * 0.6)
		_boxes[option].queue_redraw()


func _fade_highlight(target: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, ^"highlight", target, UiStyle.MOTION_FAST)


func _on_mouse_entered() -> void:
	if not has_focus():
		grab_focus()
