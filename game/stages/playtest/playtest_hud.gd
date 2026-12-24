class_name PlaytestHud
extends CanvasLayer
## What the play-test rooms print over the picture. The picture stays empty until there is
## something to say: an order in the corner, a dot in the middle, the property label of what
## is aimed at ([AssetTag]), the form of a transfer ([TransferSlip]), one lesson at a time
## ([FirstSteps]), spoken lines and notices, sheets held up to read, and the page of controls
## on F1 ([ManualPage]). Built in code; [method bind] connects it to the player.

const MARGIN: float = 44.0
## The label stands above and to the right of the dot, over the T-01's shoulder.
const TAG_AT: Vector2 = Vector2(96.0, -262.0)

## Shows "click to start" while the mouse is free (off for scripted runs).
var show_capture_hint: bool = true

var _player: PlayerController
var _root: Control
var _sight: _Sight
var _tag: AssetTag
var _slip: TransferSlip
var _order: OrderLine
var _lesson: FirstSteps
var _manual: ManualPage
var _spoken: _Spoken
var _sheet: _Sheet
var _start: _Start
var _readout: Label
var _extra: String = ""


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_order = OrderLine.new()
	_tag = AssetTag.new()
	_slip = TransferSlip.new()
	_sight = _Sight.new()
	_lesson = FirstSteps.new()
	_spoken = _Spoken.new()
	_sheet = _Sheet.new()
	_manual = ManualPage.new()
	_start = _Start.new()
	for part: Control in [_order, _tag, _slip, _sight, _lesson, _spoken, _sheet, _manual, _start]:
		_root.add_child(part)
	_start.set_anchors_preset(Control.PRESET_FULL_RECT)
	_readout = Label.new()
	_readout.add_theme_font_override(&"font", SlipPrint.gauge)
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
	_slip.bind(player.t01())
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
	_spoken.position = Vector2(_foot_x(), _root.size.y - 70.0 - _slip.risen())
	_lesson.position = Vector2(_foot_x(), _root.size.y - 118.0 - _slip.risen())
	if _player == null:
		return
	_update_focus()
	_update_hand()


func _update_focus() -> void:
	var tool: T01Tool = _player.t01()
	var vessel: TimeVessel = _player.probe().focused_vessel
	if vessel != null and vessel.state == null:
		vessel = null
	_sight.focus = 0.0 if vessel == null else 1.0
	_sight.chosen_out = vessel != null and vessel == tool.past_target
	_sight.chosen_in = vessel != null and vessel == tool.future_target
	if vessel == null or _sheet.visible or _manual.visible:
		_tag.tie(null, Vector2.ZERO, false, false)
		return
	var port: Vector3 = vessel.port_global_position()
	var view: Camera3D = _player.camera()
	var knot: Vector2 = _root.size * 0.5
	if not view.is_position_behind(port):
		knot = view.unproject_position(port)
	var free: bool = not tool.is_transferring()
	_tag.tie(
		vessel, knot, free and vessel != tool.past_target, free and vessel != tool.future_target
	)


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


## Says which graphics preset F3 has just chosen.
func show_quality(quality: int) -> void:
	show_notice(tr("hud.quality").format({"name": tr("hud.quality.%d" % quality)}), 1.5)


func _on_notice(text_key: String, seconds: float) -> void:
	show_notice(tr(text_key), seconds)


func _on_reset_hold(progress: float) -> void:
	_sight.resetting = progress


## Middle of everything printed at the foot of the picture: left of the T-01 and the hand.
func _foot_x() -> float:
	return MARGIN + TransferSlip.EXTENT.x * 0.5


func _lay_out() -> void:
	var middle: Vector2 = (_root.size * 0.5).round()
	_order.position = Vector2(MARGIN, MARGIN)
	_sight.position = middle
	_tag.position = middle + TAG_AT
	_slip.position = Vector2(MARGIN, _root.size.y - TransferSlip.EXTENT.y - 34.0)
	_sheet.position = middle
	_manual.position = middle
	_readout.position = Vector2(MARGIN, 150.0)


## The dot in the middle, the word under it, and the ring that closes while R is held.
class _Sight:
	extends Control

	var focus: float = 0.0:
		set(value):
			if focus != value:
				focus = value
				queue_redraw()
	var chosen_out: bool = false:
		set(value):
			if chosen_out != value:
				chosen_out = value
				queue_redraw()
	var chosen_in: bool = false:
		set(value):
			if chosen_in != value:
				chosen_in = value
				queue_redraw()
	var resetting: float = 0.0:
		set(value):
			if resetting != value:
				resetting = value
				queue_redraw()
	var key: String = ""
	var verb: String = ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func offer(new_key: String, new_verb: String) -> void:
		if new_key != key or new_verb != verb:
			key = new_key
			verb = new_verb
			queue_redraw()

	func _draw() -> void:
		draw_circle(Vector2.ZERO, 4.0, Color(0.0, 0.0, 0.0, 0.45))
		draw_circle(Vector2.ZERO, 2.4, SlipPrint.LIGHT)
		if focus > 0.0:
			for out: bool in [true, false]:
				var middle: float = PI if out else 0.0
				var chosen: bool = chosen_out if out else chosen_in
				var ink: Color = SlipPrint.LIGHT
				if chosen:
					ink = UiStyle.PAST if out else UiStyle.FUTURE
				draw_arc(
					Vector2.ZERO, 15.0, middle - 0.75, middle + 0.75, 16, Color(0, 0, 0, 0.4), 5.0
				)
				draw_arc(
					Vector2.ZERO,
					15.0,
					middle - 0.7,
					middle + 0.7,
					16,
					ink,
					3.4 if chosen else 1.8,
					true
				)
		if resetting > 0.0:
			var end: float = -PI * 0.5 + TAU * resetting
			draw_arc(Vector2.ZERO, 30.0, -PI * 0.5, end, 48, SlipPrint.LIGHT, 4.0, true)
			SlipPrint.over_picture(
				self,
				SlipPrint.body,
				Vector2(0.0, 72.0),
				tr("hud.resetting"),
				22,
				HORIZONTAL_ALIGNMENT_CENTER
			)
		elif key != "":
			var width: float = SlipPrint.key(self, Vector2(-15.0, 48.0), key, SlipPrint.LIGHT)
			SlipPrint.over_picture(self, SlipPrint.body, Vector2(width - 5.0, 55.5), verb, 22)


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
		var width: float = (
			SlipPrint.body.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		)
		draw_rect(Rect2(-width * 0.5 - 20.0, -31.0, width + 40.0, 46.0), Color(0, 0, 0, 0.72))
		SlipPrint.line(
			self,
			SlipPrint.body,
			Vector2(0.0, 1.0),
			_text,
			26,
			SlipPrint.LIGHT,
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
		SlipPrint.over_picture(
			self, SlipPrint.title, middle, tr("hud.start"), 36, HORIZONTAL_ALIGNMENT_CENTER
		)
		SlipPrint.over_picture(
			self,
			SlipPrint.body,
			middle + Vector2(0.0, 48.0),
			tr("hud.start.keys"),
			20,
			HORIZONTAL_ALIGNMENT_CENTER,
			Color(SlipPrint.LIGHT, 0.8)
		)
