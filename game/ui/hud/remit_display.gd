class_name RemitDisplay
extends Control
## The two moments the whole screen answers (doc 20 §6): a remittance, where a dark band
## crosses the screen, the amount rises in mint and is stamped "납부 완료"; and a cleared
## zone, where a large "CLEAR" stamp is struck on the same band. A clear that arrives while
## a remittance shows waits for it and then takes its place. Both leave on their own.

## Seconds the remitted amount takes to count up.
const COUNT_S: float = 1.2
## Seconds a result stays after it settles.
const HOLD_S: float = 1.6
## Height of the band.
const BAND_HEIGHT: float = 210.0

var _target_ms: int = 0
var _count_t: float = -1.0
var _clear_waiting: bool = false
var _band_alpha: float = 0.0
var _remit_row: HBoxContainer
var _caption: Label
var _amount: Label
var _remit_stamp: InkStamp
var _clear_stamp: InkStamp
var _fade: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_process(false)
	_remit_row = UiBuild.hbox(36)
	_remit_row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_remit_row)
	var column: VBoxContainer = UiBuild.vbox(0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_remit_row.add_child(column)
	_caption = UiBuild.label("hud.remit.label", &"TrackedLabel")
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiBuild.tint(_caption, UiStyle.MINT)
	column.add_child(_caption)
	_amount = UiBuild.value_label("", &"NumeralDisplayLabel")
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_amount.custom_minimum_size = Vector2(260.0, 0.0)
	UiBuild.tint(_amount, UiStyle.MINT)
	column.add_child(_amount)
	_remit_stamp = _make_stamp("hud.remit.done", "", UiStyle.MINT, Vector2(150.0, 64.0))
	_remit_stamp.shape = InkStamp.Shape.DOUBLE_BOX
	_remit_stamp.font_size = UiStyle.SIZE_LEAD
	_remit_stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_remit_row.add_child(_remit_stamp)
	_remit_row.visible = false
	_clear_stamp = _make_stamp(
		"hud.clear.stamp", "hud.clear.sub", UiStyle.WARNING, Vector2(300.0, 150.0)
	)
	_clear_stamp.face = UiStyle.Face.DISPLAY
	_clear_stamp.font_size = UiStyle.SIZE_DISPLAY
	_clear_stamp.shape = InkStamp.Shape.DOUBLE_BOX
	add_child(_clear_stamp)


func _process(delta: float) -> void:
	_count_t += delta
	var t: float = clampf(_count_t / COUNT_S, 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - t, 3.0)
	_amount.text = UiFormat.amount(roundi(float(_target_ms) * eased))
	if t >= 1.0:
		set_process(false)
		_remit_stamp.strike()
		if _clear_waiting:
			get_tree().create_timer(HOLD_S, false).timeout.connect(_swap_to_clear)
		else:
			_leave_after(HOLD_S * 1.5)


func _draw() -> void:
	if _band_alpha <= 0.0:
		return
	var width: float = get_viewport_rect().size.x
	var top: float = -BAND_HEIGHT * 0.5
	var edge: float = 46.0
	var ink: Color = Color(UiStyle.INK, 0.72 * _band_alpha)
	var clear: Color = Color(UiStyle.INK, 0.0)
	var left: float = -position.x
	draw_rect(Rect2(left, top + edge, width, BAND_HEIGHT - edge * 2.0), ink)
	for side: int in 2:
		var y0: float = top if side == 0 else top + BAND_HEIGHT - edge
		var colors: PackedColorArray = (
			[clear, clear, ink, ink] if side == 0 else [ink, ink, clear, clear]
		)
		draw_polygon(
			PackedVector2Array(
				[
					Vector2(left, y0),
					Vector2(left + width, y0),
					Vector2(left + width, y0 + edge),
					Vector2(left, y0 + edge)
				]
			),
			colors
		)
	var rule: Color = Color(UiStyle.MINT if _remit_row.visible else UiStyle.WARNING, 0.35)
	rule.a *= _band_alpha
	var hair: float = UiBuild.hairline(self)
	draw_line(Vector2(left, top + edge), Vector2(left + width, top + edge), rule, hair)
	draw_line(
		Vector2(left, top + BAND_HEIGHT - edge),
		Vector2(left + width, top + BAND_HEIGHT - edge),
		rule,
		hair
	)


## Shows "납부 중" while the remitter runs.
func begin_remit() -> void:
	_show_band()
	_caption.text = "hud.remit.started"
	_amount.text = UiFormat.amount(0)
	_remit_stamp.visible = false


## Counts the remitted [param amount_ms] up and stamps it.
func show_remit(amount_ms: int) -> void:
	_show_band()
	_caption.text = "hud.remit.label"
	_remit_stamp.visible = false
	_target_ms = maxi(amount_ms, 0)
	_count_t = 0.0
	set_process(true)


## Strikes the zone-cleared stamp, after the remittance on screen if one is counting.
func show_clear() -> void:
	if is_counting():
		_clear_waiting = true
		return
	if _remit_row.visible and modulate.a > 0.0:
		_swap_to_clear()
		return
	_strike_clear()


## The amount text on screen.
func amount_text() -> String:
	return _amount.text


## True while a remitted amount is still counting up.
func is_counting() -> bool:
	return is_processing()


func _swap_to_clear() -> void:
	_clear_waiting = false
	_cancel_fade()
	var tween: Tween = UiMotion.fade(_remit_row, 0.0, UiStyle.MOTION_BASE)
	tween.tween_callback(_strike_clear)


func _strike_clear() -> void:
	_remit_row.visible = false
	_remit_row.modulate.a = 1.0
	_cancel_fade()
	modulate.a = 1.0
	_set_band_alpha(1.0)
	_clear_stamp.position = -_clear_stamp.stamp_size * 0.5
	_clear_stamp.strike()
	_leave_after(HOLD_S * 1.6)


func _show_band() -> void:
	_cancel_fade()
	modulate.a = 1.0
	_set_band_alpha(1.0)
	_clear_stamp.visible = false
	_remit_row.visible = true
	_remit_row.reset_size()
	var row_size: Vector2 = _remit_row.get_combined_minimum_size()
	_remit_row.position = (-row_size * 0.5).round()


func _set_band_alpha(alpha: float) -> void:
	_band_alpha = alpha
	queue_redraw()


func _leave_after(seconds: float) -> void:
	_cancel_fade()
	_fade = create_tween()
	_fade.tween_interval(seconds)
	_fade.tween_property(self, ^"modulate:a", 0.0, UiStyle.MOTION_SLOW * 2.0)
	_fade.tween_callback(_reset)


func _reset() -> void:
	_remit_row.visible = false
	_remit_stamp.visible = false
	_clear_stamp.visible = false
	_set_band_alpha(0.0)
	modulate.a = 1.0


func _cancel_fade() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()


func _make_stamp(text_key: String, sub_key: String, ink: Color, stamp_size: Vector2) -> InkStamp:
	var stamp: InkStamp = InkStamp.new()
	stamp.text = text_key
	stamp.sub_text = sub_key
	stamp.ink_color = ink
	stamp.stamp_size = stamp_size
	stamp.tilt_degrees = -7.0
	stamp.visible = false
	return stamp
