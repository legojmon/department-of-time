class_name PlaytestHud
extends CanvasLayer
## What the play-test rooms show over the picture. The picture stays empty until there is
## something to say: an order in the corner, the sight in the middle ([Sight]), the status of
## whatever is aimed at or chosen beside the thing itself ([StatusWindows]), one lesson at a
## time ([FirstSteps]), spoken lines and notices, sheets held up to read, and the page of
## controls on F1 ([ManualPage]). Built in code; [method bind] connects it to the player.

const MARGIN: float = 44.0

## Shows "click to start" while the mouse is free (off for scripted runs).
var show_capture_hint: bool = true

var _player: PlayerController
var _root: Control
var _sight: Sight
var _windows: StatusWindows
var _order: OrderLine
var _lesson: FirstSteps
var _manual: ManualPage
var _spoken: _Spoken
var _sheet: _Sheet
var _start: _Start
var _readout: Label
var _extra: String = ""
var _covered: bool = false


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_order = OrderLine.new()
	_windows = StatusWindows.new()
	_sight = Sight.new()
	_lesson = FirstSteps.new()
	_spoken = _Spoken.new()
	_sheet = _Sheet.new()
	_manual = ManualPage.new()
	_start = _Start.new()
	for part: Control in [_order, _windows, _sight, _lesson, _spoken, _sheet, _manual, _start]:
		_root.add_child(part)
	_windows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_readout = Label.new()
	_readout.add_theme_font_override(&"font", ScreenInk.figures)
	_readout.add_theme_font_size_override(&"font_size", 18)
	_readout.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_readout.add_theme_constant_override(&"outline_size", 5)
	_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_readout)
	_root.resized.connect(_lay_out)
	_lay_out()
	Events.notice.connect(_on_notice)


## Connects the display to [param player] in [param stage].
func bind(player: PlayerController, stage: StageRoot) -> void:
	_player = player
	_windows.bind(player.t01(), player.camera())
	_sight.bind(player.t01())
	_order.bind(stage)
	_lesson.bind(player)
	_player.reset_hold_changed.connect(_on_reset_hold)


## Shows the page of controls, or puts it away.
func toggle_controls() -> void:
	_manual.visible = not _manual.visible
	_order.wake()


## Leaves out the newcomer's lessons (rooms after the first one).
func hide_basics() -> void:
	_lesson.skip()


## The lesson being taught (for checks).
func lesson() -> FirstSteps:
	return _lesson


## Test values shown beside the page of controls.
func set_extra_text(text: String) -> void:
	_extra = text


func _process(_delta: float) -> void:
	_readout.visible = _manual.visible
	if _readout.visible:
		_readout.text = "%d fps\n%s" % [Engine.get_frames_per_second(), _extra]
	_start.visible = show_capture_hint and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if _player == null:
		return
	_update_focus()
	_update_hand()


func _update_focus() -> void:
	var vessel: TimeVessel = _player.probe().focused_vessel
	if vessel != null and vessel.state == null:
		vessel = null
	var covered: bool = _covered or _sheet.visible or _manual.visible
	_sight.visible = not covered
	_sight.focus = vessel != null and not _player.t01().stowed
	_windows.visible = not covered
	_windows.look_at_vessel(vessel, _player.t01().stowed)


## What E or G would do now, under the dot.
func _update_hand() -> void:
	var probe: InteractionProbe = _player.probe()
	var collider: Node = probe.focused_collider()
	var item: Node3D = null
	if collider != null and probe.hit_distance() <= InteractionProbe.INTERACT_RANGE_M:
		item = ItemCarrier.carriable_root(collider)
	if item != null and item != _player.held_item():
		_sight.offer("E", tr("verb.take"))
	elif probe.focused_interactable != null:
		_sight.offer("E", tr(probe.focused_interactable.verb_key))
	elif _player.held_item() != null:
		_sight.offer("G", tr("verb.toss"))
	else:
		_sight.offer("", "")


## The prompt shown now, like "E 들기", or "" (for checks).
func hand_prompt() -> String:
	return ("%s %s" % [_sight.key, _sight.verb]).strip_edges()


## Holds a written sheet up to the reader; "" puts it away.
func show_sheet(text: String) -> void:
	_sheet.visible = text != ""
	_sheet.text = text
	_sheet.queue_redraw()


## True while a sheet is held up.
func is_sheet_up() -> bool:
	return _sheet.visible


## Shows [param text] near the foot of the picture for [param seconds].
func show_notice(text: String, seconds: float) -> void:
	_spoken.say(text, seconds)


## Hides the sight, the order and the status windows while something else has the screen.
func set_covered(covered: bool) -> void:
	_covered = covered
	_order.visible = not covered


## Says which graphics preset F3 has just chosen.
func show_quality(quality: int) -> void:
	show_notice(tr("hud.quality").format({"name": tr("hud.quality.%d" % quality)}), 1.5)


func _on_notice(text_key: String, seconds: float) -> void:
	show_notice(tr(text_key), seconds)


func _on_reset_hold(progress: float) -> void:
	_sight.resetting = progress


func _lay_out() -> void:
	var middle: Vector2 = (_root.size * 0.5).round()
	_order.position = Vector2(MARGIN, MARGIN)
	_sight.position = middle
	_spoken.position = Vector2(middle.x, _root.size.y - 84.0)
	_lesson.position = Vector2(middle.x, _root.size.y - 160.0)
	_sheet.position = middle
	_manual.position = middle
	_readout.position = Vector2(MARGIN, 150.0)


## A spoken or official line at the foot of the picture.
class _Spoken:
	extends Control

	var _text: String = ""
	var _left: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func say(text: String, seconds: float) -> void:
		_text = text
		_left = seconds
		queue_redraw()

	func _process(delta: float) -> void:
		_left = maxf(_left - delta, 0.0)
		modulate.a = clampf(_left / 0.35, 0.0, 1.0)

	func _draw() -> void:
		var half: float = ScreenInk.width(ScreenInk.plain, _text, 27) * 0.5 + 22.0
		draw_rect(Rect2(-half, -33.0, half * 2.0, 50.0), ScreenInk.GROUND)
		ScreenInk.line(
			self,
			ScreenInk.plain,
			Vector2(0.0, 2.0),
			_text,
			27,
			ScreenInk.LIGHT,
			HORIZONTAL_ALIGNMENT_CENTER
		)


## A sheet with handwriting, held a little crooked.
class _Sheet:
	extends Control

	const EXTENT: Vector2 = Vector2(470.0, 600.0)
	const SIZE: int = 40
	const RULE: float = 52.0

	var font: Font = load("res://ui/fonts/hand.tres") as Font
	var text: String = ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, -0.026)
		var page: Rect2 = Rect2(-EXTENT * 0.5, EXTENT)
		SlipPrint.sheet(self, page)
		var left: float = page.position.x + 46.0
		var top: float = page.position.y + 104.0
		var width: float = EXTENT.x - 92.0
		var row: float = top
		while row < page.end.y - 36.0:
			draw_line(
				Vector2(left, row + 13.0), Vector2(left + width, row + 13.0), Color(0, 0, 0, 0.14)
			)
			row += RULE
		row = top
		for line: String in text.split("\n"):
			draw_multiline_string(
				font,
				Vector2(left, row),
				line,
				HORIZONTAL_ALIGNMENT_LEFT,
				width,
				SIZE,
				-1,
				SlipPrint.INK
			)
			var used: Vector2 = font.get_multiline_string_size(
				line, HORIZONTAL_ALIGNMENT_LEFT, width, SIZE
			)
			row += RULE * maxf(1.0, roundf(used.y / font.get_height(SIZE)))


## The picture held back until the first click.
class _Start:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.5))
		var middle: Vector2 = size * 0.5
		ScreenInk.over_picture(
			self,
			ScreenInk.bold,
			middle,
			tr("hud.start"),
			38,
			ScreenInk.LIGHT,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		ScreenInk.over_picture(
			self,
			ScreenInk.plain,
			middle + Vector2(0.0, 50.0),
			tr("hud.start.keys"),
			22,
			ScreenInk.DIM,
			HORIZONTAL_ALIGNMENT_CENTER
		)
