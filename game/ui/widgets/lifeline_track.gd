class_name LifelineTrack
extends Control
## What a lifeline display shows, apart from how it is drawn: the lifeline, the age and the
## needle that follows it, the ghost and origin ages of a transfer, the struck-off state and
## the scale that turns an age into a place on the track. [LifelineBar] draws it.
##
## [method show_state] sets the lifeline and the age. The needle moves smoothly to a new age
## (about 200 ms) and follows a running transfer exactly ([method set_active]).
## [br][br]
## [method set_window] shows only a stretch of the line. Two tracks given windows of the same
## span share one scale, so their needles move at the same speed (the exchange meter).

## Height of one row of event labels.
const LABEL_ROW_HEIGHT: float = 18.0
## Height of the band that holds the line, ticks and needle.
const TRACK_HEIGHT: float = 28.0
## Height of the row under the line that holds the scale ends ("0", "40년").
const SCALE_HEIGHT: float = 16.0
## Horizontal room kept at both ends for the needle head and end stops.
const PAD_X: float = 10.0
## Height of the track band in barcode mode.
const BARCODE_TRACK_HEIGHT: float = 40.0
## Half the height of the barcode strip.
const BARCODE_HALF: float = 7.0
## Part of a line after which its needle counts as near the end ([member warn_near_end]): the
## last ten years of a person's ninety.
const NEAR_END_FRACTION: float = 8.0 / 9.0

## Whose side this line shows; sets the tint and the needle shape.
@export var role: UiStyle.Role = UiStyle.Role.NEUTRAL:
	set(value):
		role = value
		queue_redraw()
## Draw event labels above the line.
@export var show_event_labels: bool = true:
	set(value):
		show_event_labels = value
		_relayout()
## Draw the scale ends under the line.
@export var show_scale: bool = false:
	set(value):
		show_scale = value
		_relayout()
## Most rows of event labels; labels that do not fit are left out (their marks stay).
@export_range(1, 3, 1) var max_label_rows: int = 2
## Draw the line as a barcode level strip, like the T-01's own level strips (C21).
@export var barcode: bool = false:
	set(value):
		barcode = value
		update_minimum_size()
		queue_redraw()
## Picks the bar pattern of the barcode strip.
@export var barcode_seed: int = 0:
	set(value):
		barcode_seed = value
		_bars_length = -1.0
		queue_redraw()

## Age below which the line was never lived: the age a person was printed at (P33), or -1.
## The stretch before it is drawn hatched and without bars, with a mark where living began.
@export var floor_ms: int = -1:
	set(value):
		if value == floor_ms:
			return
		floor_ms = value
		queue_redraw()
## Turn the end stop red once the needle is near the end of the line (a person's line: the
## end is death by age, P37).
@export var warn_near_end: bool = false:
	set(value):
		warn_near_end = value
		queue_redraw()

## The lifeline shown; null draws an empty, muted line.
var lifeline: Lifeline
## Age the needle is moving to, in milliseconds.
var age_ms: int = 0

var _shown_age: float = 0.0
var _ghost_ms: int = -1
var _origin_ms: int = -1
var _active: bool = false
var _struck: bool = false
var _time: float = 0.0
var _label_rows_used: int = 0
var _label_font: Font
var _gauge_font: Font
var _bars: PackedFloat32Array = []
var _bars_length: float = -1.0
var _view_start_ms: float = 0.0
var _view_span_ms: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_label_font = UiStyle.font(UiStyle.Face.BODY_SEMIBOLD)
	_gauge_font = UiStyle.font(UiStyle.Face.GAUGE)
	_relayout()
	# Godot turns processing on for scripts with _process; run only while animating.
	set_process(_active or not is_equal_approx(_shown_age, float(age_ms)))


func _notification(what: int) -> void:
	# The labels are drawn, not Label nodes: a new locale needs a new drawing.
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _get_minimum_size() -> Vector2:
	var height: float = _track_height() + float(_label_rows_used) * LABEL_ROW_HEIGHT
	if show_scale:
		height += SCALE_HEIGHT
	return Vector2(160.0, height)


func _process(delta: float) -> void:
	_time += delta
	var target: float = float(age_ms)
	if _active:
		_shown_age = target
	else:
		_shown_age = UiMotion.approach(_shown_age, target, delta, 18.0)
		if absf(_shown_age - target) <= _ms_per_px() * 0.05:
			_shown_age = target
			set_process(false)
	queue_redraw()


## Shows [param line] with the needle at [param age]. A new lifeline places the needle at
## once; a new age on the same lifeline moves it smoothly.
func show_state(line: Lifeline, age: int) -> void:
	var is_new_line: bool = line != lifeline
	var life: int = line.life_ms if line != null else 0
	var clamped: int = clampi(age, 0, maxi(life, 0))
	if not is_new_line and clamped == age_ms:
		# Callers repeat the state every frame; nothing to animate or draw again.
		return
	lifeline = line
	age_ms = clamped
	if is_new_line:
		_shown_age = float(age_ms)
		_relayout()
	set_process(true)
	queue_redraw()


## Places the needle on the target age now, without animation.
func snap() -> void:
	_shown_age = float(age_ms)
	queue_redraw()


## Shows a ghost needle at [param preview_age]: where the object would stand after the
## preview transfer.
func set_ghost(preview_age: int) -> void:
	if preview_age == _ghost_ms:
		return
	_ghost_ms = preview_age
	queue_redraw()


## Removes the ghost needle.
func clear_ghost() -> void:
	set_ghost(-1)


## Marks [param start_age] as where the running transfer started; the line between it and
## the needle carries direction chevrons.
func set_origin(start_age: int) -> void:
	if start_age == _origin_ms:
		return
	_origin_ms = start_age
	queue_redraw()


## True while a transfer origin is set.
func has_origin() -> bool:
	return _origin_ms >= 0


## Removes the transfer origin.
func clear_origin() -> void:
	set_origin(-1)


## Switches the transfer look: the needle follows the age exactly, trembles, and the
## chevrons flow.
func set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	if active:
		set_process(true)
	queue_redraw()


## Shows the line as struck off the register: greyed, the needle hollow.
func set_struck(struck: bool) -> void:
	if struck == _struck:
		return
	_struck = struck
	queue_redraw()


## True while the struck-off look is on.
func is_struck() -> bool:
	return _struck


## Age the needle is drawn at right now (it lags [member age_ms] while animating).
func shown_age_ms() -> int:
	return roundi(_shown_age)


## Number of label rows the current layout uses.
func label_rows_used() -> int:
	return _label_rows_used


## True when [member warn_near_end] is on and the needle stands in the last stretch of the
## line ([constant NEAR_END_FRACTION]).
func is_near_end() -> bool:
	if not warn_near_end or lifeline == null or lifeline.life_ms <= 0:
		return false
	return _shown_age >= float(lifeline.life_ms) * NEAR_END_FRACTION


## Bars of the barcode strip at the current width (see [BarcodePattern.layout]).
func barcode_bars() -> PackedFloat32Array:
	var left: float = age_to_x(0.0)
	return _bar_layout(maxf(size.x - PAD_X, left + 1.0) - left)


## Number of barcode bars filled at the age the needle is drawn at: the bars between the
## start of the line (or of the window) and the needle.
func lit_bars() -> int:
	if lifeline == null or lifeline.life_ms <= 0:
		return 0
	var bars: PackedFloat32Array = barcode_bars()
	var first_x: float = _lived_start_x()
	var needle_x: float = age_to_x(_shown_age)
	var count: int = 0
	for index: int in range(0, bars.size(), 2):
		var mid: float = PAD_X + bars[index] + bars[index + 1] * 0.5
		if mid >= first_x and mid <= needle_x:
			count += 1
	return count


## Shows only the stretch of the line that starts at [param start_ms] and is
## [param span_ms] long. The stretch may reach before 0 or past the end of the line; nothing
## is drawn there. Bars with windows of the same span share one scale.
func set_window(start_ms: int, span_ms: int) -> void:
	var start: float = float(start_ms)
	var span: float = float(maxi(span_ms, 0))
	if start == _view_start_ms and span == _view_span_ms:
		return
	_view_start_ms = start
	_view_span_ms = span
	queue_redraw()


## Shows the whole line again.
func clear_window() -> void:
	set_window(0, 0)


## True while [method set_window] limits what is shown.
func has_window() -> bool:
	return _view_span_ms > 0.0


## Milliseconds between two major ticks at the current width, or 0 when none fit.
func major_tick_ms() -> int:
	if lifeline == null or lifeline.life_ms <= 0:
		return 0
	return UiFormat.tick_steps(roundi(_span_ms()), _track_px())[1]


## Horizontal position of [param age] on the line, in local pixels, kept inside the track.
func age_to_x(age: float) -> float:
	var left: float = PAD_X
	return clampf(_raw_x(age), left, maxf(size.x - PAD_X, left + 1.0))


## Grows or shrinks the label band to [param rows] rows (at least one while labels show).
func _fit_label_rows(rows: int) -> void:
	var wanted: int = clampi(rows, 1, max_label_rows)
	if wanted != _label_rows_used:
		_label_rows_used = wanted
		update_minimum_size.call_deferred()
		queue_redraw.call_deferred()


## Events on the shown stretch of the line, in the order of their marks.
func _sorted_events() -> Array[LifelineEvent]:
	var marks: Array[LifelineEvent] = []
	var left: float = PAD_X - 0.5
	var right: float = maxf(size.x - PAD_X, PAD_X + 1.0) + 0.5
	for event: LifelineEvent in lifeline.events:
		if event == null or event.at_ms < 0 or event.at_ms > lifeline.life_ms:
			continue
		var x: float = _raw_x(float(event.at_ms))
		if x >= left and x <= right:
			marks.append(event)
	marks.sort_custom(func(a: LifelineEvent, b: LifelineEvent) -> bool: return a.at_ms < b.at_ms)
	return marks


func _track_height() -> float:
	return BARCODE_TRACK_HEIGHT if barcode else TRACK_HEIGHT


## Half the height of what the needle crosses: the strip in barcode mode, nothing otherwise.
func _half() -> float:
	return BARCODE_HALF if barcode else 0.0


func _bar_layout(length: float) -> PackedFloat32Array:
	if not is_equal_approx(length, _bars_length):
		_bars_length = length
		_bars = BarcodePattern.layout(length, barcode_seed)
	return _bars


func _ms_per_px() -> float:
	if lifeline == null or lifeline.life_ms <= 0:
		return 1.0
	return _span_ms() / _track_px()


## Length of the track in pixels.
func _track_px() -> float:
	return maxf(size.x - PAD_X * 2.0, 1.0)


## Milliseconds the track shows: the window's span, or the whole life.
func _span_ms() -> float:
	if _view_span_ms > 0.0:
		return _view_span_ms
	return float(lifeline.life_ms) if lifeline != null else 0.0


## Position of [param age] on the track without keeping it inside the track.
func _raw_x(age: float) -> float:
	if lifeline == null or lifeline.life_ms <= 0:
		return PAD_X
	var start: float = _view_start_ms if has_window() else 0.0
	return PAD_X + (age - start) / _span_ms() * _track_px()


## Where the drawn line starts: age 0, or the left edge when a window cuts the line.
func _line_start_x() -> float:
	return age_to_x(0.0)


## Where the lived part of the line starts: [member floor_ms] when set, else the line's start.
func _lived_start_x() -> float:
	if floor_ms > 0:
		return maxf(age_to_x(float(floor_ms)), _line_start_x())
	return _line_start_x()


## Where the drawn line ends: the end of life, or the right edge when a window cuts the line.
func _line_end_x() -> float:
	return age_to_x(float(lifeline.life_ms)) if lifeline != null else PAD_X


func _is_cut_at_start() -> bool:
	return has_window() and _raw_x(0.0) < PAD_X - 0.5


func _is_cut_at_end() -> bool:
	return (
		has_window() and lifeline != null and _raw_x(float(lifeline.life_ms)) > size.x - PAD_X + 0.5
	)


func _relayout() -> void:
	var rows: int = 0
	if show_event_labels and lifeline != null and not lifeline.events.is_empty():
		rows = 1
	if rows != _label_rows_used:
		_label_rows_used = rows
		update_minimum_size()
	queue_redraw()
