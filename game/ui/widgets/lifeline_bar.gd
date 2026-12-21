class_name LifelineBar
extends Control
## An object's line of life drawn as an instrument scale: end stops, a tick scale, the
## lived part of the line, event marks with their labels, the current age as a needle and,
## optionally, a ghost needle at a preview age (docs/design/10-time-exchange.md §5).
##
## [method show_state] sets the lifeline and the age. The needle moves smoothly to a new age
## (about 200 ms) and follows a running transfer exactly, trembling slightly like a meter
## needle under load ([method set_active]). In a transfer the part of the line the needle has
## crossed carries arrow chevrons that point the way it moves, so the direction reads without
## colour: inward ([constant UiStyle.PAST_GLYPH]) for the past side, outward
## ([constant UiStyle.FUTURE_GLYPH]) for the future side.

## Height of one row of event labels.
const LABEL_ROW_HEIGHT: float = 18.0
## Height of the band that holds the line, ticks and needle.
const TRACK_HEIGHT: float = 28.0
## Height of the row under the line that holds the scale ends ("0", "40년").
const SCALE_HEIGHT: float = 16.0
## Horizontal room kept at both ends for the needle head and end stops.
const PAD_X: float = 10.0
## Smallest gap between two event labels on the same row.
const LABEL_GAP: float = 10.0
## How far a label starts left of its mark.
const LABEL_LEAD: float = 3.0
## Spacing of the chevrons on the moved part of the line.
const CHEVRON_SPACING: float = 9.0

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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_label_font = UiStyle.font(UiStyle.Face.BODY_SEMIBOLD)
	_gauge_font = UiStyle.font(UiStyle.Face.GAUGE)
	_relayout()
	# Godot turns processing on for scripts with _process; run only while animating.
	set_process(_active or not is_equal_approx(_shown_age, float(age_ms)))


func _get_minimum_size() -> Vector2:
	var height: float = TRACK_HEIGHT + float(_label_rows_used) * LABEL_ROW_HEIGHT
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
	lifeline = line
	var life: int = line.life_ms if line != null else 0
	age_ms = clampi(age, 0, maxi(life, 0))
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
	_ghost_ms = preview_age
	queue_redraw()


## Removes the ghost needle.
func clear_ghost() -> void:
	_ghost_ms = -1
	queue_redraw()


## Marks [param start_age] as where the running transfer started; the line between it and
## the needle carries direction chevrons.
func set_origin(start_age: int) -> void:
	_origin_ms = start_age
	queue_redraw()


## True while a transfer origin is set.
func has_origin() -> bool:
	return _origin_ms >= 0


## Removes the transfer origin.
func clear_origin() -> void:
	_origin_ms = -1
	queue_redraw()


## Switches the transfer look: the needle follows the age exactly, trembles, and the
## chevrons flow.
func set_active(active: bool) -> void:
	_active = active
	if active:
		set_process(true)
	queue_redraw()


## Shows the line as struck off the register: greyed, the needle hollow.
func set_struck(struck: bool) -> void:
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


## Horizontal position of [param age] on the line, in local pixels.
func age_to_x(age: float) -> float:
	var left: float = PAD_X
	var right: float = maxf(size.x - PAD_X, left + 1.0)
	if lifeline == null or lifeline.life_ms <= 0:
		return left
	return lerpf(left, right, clampf(age / float(lifeline.life_ms), 0.0, 1.0))


## The span of a label [param width] wide that starts just left of its mark at
## [param anchor], moved left when it would run past [param right] but never past
## [param left].
static func label_span(anchor: float, width: float, left: float, right: float) -> Vector2:
	var start: float = clampf(anchor - LABEL_LEAD, left, maxf(right - width, left))
	return Vector2(start, start + width)


## Rows for labels spanning [param spans] (x = left, y = right) whose marks are at
## [param anchors], in the order of their marks. Each label takes the lowest of
## [param max_rows] rows where it keeps [param gap] from every label already on that row,
## where no label on a lower row covers its mark (its leader runs down through those rows)
## and where it covers no mark of a label on a higher row. -1 when no row has room.
static func assign_label_rows(
	spans: Array[Vector2], anchors: PackedFloat32Array, max_rows: int, gap: float = LABEL_GAP
) -> PackedInt32Array:
	var rows: PackedInt32Array = []
	for index: int in spans.size():
		var chosen: int = -1
		for row: int in max_rows:
			if _row_has_room(spans, anchors, rows, index, row, gap):
				chosen = row
				break
		rows.append(chosen)
	return rows


## Number of rows [param rows] (from [method assign_label_rows]) occupy.
static func rows_needed(rows: PackedInt32Array) -> int:
	var highest: int = -1
	for row: int in rows:
		highest = maxi(highest, row)
	return highest + 1


static func _row_has_room(
	spans: Array[Vector2],
	anchors: PackedFloat32Array,
	rows: PackedInt32Array,
	index: int,
	row: int,
	gap: float
) -> bool:
	var span: Vector2 = spans[index]
	for other: int in rows.size():
		var other_row: int = rows[other]
		if other_row < 0:
			continue
		var other_span: Vector2 = spans[other]
		if other_row == row and span.x < other_span.y + gap and other_span.x < span.y + gap:
			return false
		if other_row < row and _covers(other_span, anchors[index]):
			return false
		if other_row > row and _covers(span, anchors[other]):
			return false
	return true


static func _covers(span: Vector2, x: float) -> bool:
	return x >= span.x - 3.0 and x <= span.y + 3.0


func _draw() -> void:
	var track_y: float = float(_label_rows_used) * LABEL_ROW_HEIGHT + TRACK_HEIGHT * 0.5
	var left: float = age_to_x(0.0)
	var right: float = maxf(size.x - PAD_X, left + 1.0)
	var tint: Color = _tint()
	if lifeline == null or lifeline.life_ms <= 0:
		draw_line(Vector2(left, track_y), Vector2(right, track_y), UiStyle.MUTED, 1.0, true)
		return
	var needle_x: float = age_to_x(_shown_age)
	if _active and not _struck:
		needle_x += UiMotion.jitter(_time)
	_draw_ticks(left, right, track_y)
	draw_line(Vector2(needle_x, track_y), Vector2(right, track_y), _remaining_color(), 1.0, true)
	draw_line(Vector2(left, track_y), Vector2(needle_x, track_y), tint, 2.0, true)
	_draw_end_stops(left, right, track_y)
	_draw_events(track_y)
	_draw_moved(needle_x, track_y, tint)
	_draw_ghost(needle_x, track_y, tint)
	_draw_needle(needle_x, track_y, tint)
	if show_scale:
		_draw_scale(left, right, track_y)


func _draw_ticks(left: float, right: float, track_y: float) -> void:
	var steps: PackedInt64Array = UiFormat.tick_steps(lifeline.life_ms, right - left)
	var minor: int = steps[0]
	var major: int = steps[1]
	if minor <= 0:
		return
	var color_minor: Color = Color(UiStyle.ASH, 0.32 if not _struck else 0.18)
	var color_major: Color = Color(UiStyle.ASH, 0.62 if not _struck else 0.3)
	var at: int = minor
	while at < lifeline.life_ms:
		var x: float = age_to_x(float(at))
		var is_major: bool = major > 0 and at % major == 0
		var length: float = 6.0 if is_major else 3.5
		draw_line(
			Vector2(x, track_y + 3.0),
			Vector2(x, track_y + 3.0 + length),
			color_major if is_major else color_minor,
			1.0
		)
		at += minor


func _draw_end_stops(left: float, right: float, track_y: float) -> void:
	var color: Color = Color(UiStyle.PAPER, 0.78) if not _struck else UiStyle.MUTED
	for x: float in [left, right]:
		draw_line(Vector2(x, track_y - 6.0), Vector2(x, track_y + 7.0), color, 1.5, true)


func _draw_events(track_y: float) -> void:
	if lifeline.events.is_empty():
		return
	var marks: Array[LifelineEvent] = _sorted_events()
	var mark_color: Color = Color(UiStyle.BRASS, 0.95) if not _struck else UiStyle.MUTED
	for event: LifelineEvent in marks:
		var x: float = age_to_x(float(event.at_ms))
		draw_line(Vector2(x, track_y - 5.0), Vector2(x, track_y + 5.0), mark_color, 1.5, true)
		draw_colored_polygon(
			PackedVector2Array(
				[
					Vector2(x, track_y - 9.0),
					Vector2(x + 3.0, track_y - 6.0),
					Vector2(x, track_y - 3.0),
					Vector2(x - 3.0, track_y - 6.0)
				]
			),
			mark_color
		)
	if show_event_labels:
		_draw_event_labels(marks, track_y)


func _draw_event_labels(marks: Array[LifelineEvent], track_y: float) -> void:
	var size_px: int = UiStyle.SIZE_CAPTION
	var spans: Array[Vector2] = []
	var anchors: PackedFloat32Array = []
	var names: PackedStringArray = []
	var amounts: PackedStringArray = []
	for event: LifelineEvent in marks:
		var label: String = tr(event.label_key) + " — "
		var relative: String = UiFormat.relative(event.at_ms, roundi(_shown_age))
		names.append(label)
		amounts.append(relative)
		var width: float = (
			_label_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
			+ _gauge_font.get_string_size(relative, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		)
		var anchor: float = age_to_x(float(event.at_ms))
		anchors.append(anchor)
		spans.append(label_span(anchor, width, 0.0, size.x))
	var rows: PackedInt32Array = assign_label_rows(spans, anchors, max_label_rows)
	_fit_label_rows(rows_needed(rows))
	for index: int in marks.size():
		var row: int = rows[index]
		if row < 0 or row >= _label_rows_used:
			continue
		var event: LifelineEvent = marks[index]
		var passed: bool = event.at_ms <= roundi(_shown_age)
		var name_color: Color = Color(UiStyle.PAPER, 0.92 if passed else 0.62)
		var amount_color: Color = Color(UiStyle.ASH, 0.95 if passed else 0.7)
		if _struck:
			name_color = UiStyle.MUTED
			amount_color = UiStyle.MUTED
		var baseline: float = track_y - TRACK_HEIGHT * 0.5 - float(row) * LABEL_ROW_HEIGHT - 4.0
		var x: float = spans[index].x
		draw_string(
			_label_font,
			Vector2(x, baseline),
			names[index],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			size_px,
			name_color
		)
		var name_width: float = (
			_label_font.get_string_size(names[index], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		)
		draw_string(
			_gauge_font,
			Vector2(x + name_width, baseline),
			amounts[index],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			size_px,
			amount_color
		)
		draw_line(
			Vector2(anchors[index], baseline + 3.0),
			Vector2(anchors[index], track_y - 10.0),
			Color(UiStyle.BRASS, 0.4 if not _struck else 0.15),
			1.0
		)


## Grows or shrinks the label band to [param rows] rows (at least one while labels show).
func _fit_label_rows(rows: int) -> void:
	var wanted: int = clampi(rows, 1, max_label_rows)
	if wanted != _label_rows_used:
		_label_rows_used = wanted
		update_minimum_size.call_deferred()
		queue_redraw.call_deferred()


func _draw_moved(needle_x: float, track_y: float, tint: Color) -> void:
	if _origin_ms < 0 or _struck:
		return
	var origin_x: float = age_to_x(float(_origin_ms))
	var span: float = needle_x - origin_x
	if absf(span) < 2.0:
		return
	var direction: float = signf(span)
	var flow: float = fmod(_time * 26.0, CHEVRON_SPACING) if _active else 0.0
	var start: float = minf(origin_x, needle_x)
	var stop: float = maxf(origin_x, needle_x)
	var x: float = start + 4.0 + (flow if direction > 0.0 else CHEVRON_SPACING - flow)
	var color: Color = Color(tint, 0.9)
	while x < stop - 3.0:
		var tip: Vector2 = Vector2(x + direction * 2.5, track_y)
		draw_polyline(
			PackedVector2Array(
				[
					Vector2(x - direction * 2.0, track_y - 3.5),
					tip,
					Vector2(x - direction * 2.0, track_y + 3.5)
				]
			),
			color,
			1.5,
			true
		)
		x += CHEVRON_SPACING


func _draw_ghost(needle_x: float, track_y: float, tint: Color) -> void:
	if _ghost_ms < 0 or _struck:
		return
	var ghost_x: float = age_to_x(float(_ghost_ms))
	if absf(ghost_x - needle_x) < 1.0:
		return
	var band: Rect2 = Rect2(
		Vector2(minf(needle_x, ghost_x), track_y - 3.0), Vector2(absf(ghost_x - needle_x), 6.0)
	)
	draw_rect(band, Color(tint, 0.2))
	var head: PackedVector2Array = _head_shape(ghost_x, track_y)
	head.append(head[0])
	draw_polyline(head, Color(tint, 0.85), 1.25, true)


func _draw_needle(needle_x: float, track_y: float, tint: Color) -> void:
	var color: Color = tint if not _struck else UiStyle.MUTED
	draw_line(Vector2(needle_x, track_y - 10.0), Vector2(needle_x, track_y + 10.0), color, 2.0)
	var head: PackedVector2Array = _head_shape(needle_x, track_y)
	var outline: PackedVector2Array = head.duplicate()
	outline.append(head[0])
	if _struck:
		draw_polyline(outline, color, 1.5, true)
		return
	draw_colored_polygon(head, color)
	draw_polyline(outline, Color(UiStyle.INK, 0.85), 1.25, true)


## Needle head: a disc for a neutral line, a left-pointing triangle for the past side and
## a right-pointing one for the future side.
func _head_shape(x: float, y: float) -> PackedVector2Array:
	match role:
		UiStyle.Role.PAST:
			return PackedVector2Array(
				[Vector2(x - 6.0, y), Vector2(x + 4.0, y - 5.5), Vector2(x + 4.0, y + 5.5)]
			)
		UiStyle.Role.FUTURE:
			return PackedVector2Array(
				[Vector2(x + 6.0, y), Vector2(x - 4.0, y + 5.5), Vector2(x - 4.0, y - 5.5)]
			)
	var disc: PackedVector2Array = []
	for index: int in 16:
		var angle: float = TAU * float(index) / 16.0
		disc.append(Vector2(x + cos(angle) * 4.5, y + sin(angle) * 4.5))
	return disc


func _draw_scale(left: float, right: float, track_y: float) -> void:
	var baseline: float = track_y + TRACK_HEIGHT * 0.5 + SCALE_HEIGHT - 3.0
	var color: Color = Color(UiStyle.ASH, 0.8) if not _struck else UiStyle.MUTED
	var size_px: int = UiStyle.SIZE_CAPTION
	draw_string(
		_gauge_font,
		Vector2(left - 3.0, baseline),
		"0",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		size_px,
		color
	)
	var end_text: String = UiFormat.amount(lifeline.life_ms)
	var width: float = (
		_gauge_font.get_string_size(end_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	)
	draw_string(
		_gauge_font,
		Vector2(right - width + 3.0, baseline),
		end_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		size_px,
		color
	)


func _tint() -> Color:
	if _struck:
		return UiStyle.MUTED
	return UiStyle.role_color(role, Color(UiStyle.PAPER, 0.95))


func _remaining_color() -> Color:
	return Color(UiStyle.ASH, 0.5 if not _struck else 0.22)


func _sorted_events() -> Array[LifelineEvent]:
	var marks: Array[LifelineEvent] = []
	for event: LifelineEvent in lifeline.events:
		if event != null and event.at_ms >= 0 and event.at_ms <= lifeline.life_ms:
			marks.append(event)
	marks.sort_custom(func(a: LifelineEvent, b: LifelineEvent) -> bool: return a.at_ms < b.at_ms)
	return marks


func _ms_per_px() -> float:
	if lifeline == null or lifeline.life_ms <= 0:
		return 1.0
	return float(lifeline.life_ms) / maxf(size.x - PAD_X * 2.0, 1.0)


func _relayout() -> void:
	var rows: int = 0
	if show_event_labels and lifeline != null and not lifeline.events.is_empty():
		rows = 1
	if rows != _label_rows_used:
		_label_rows_used = rows
		update_minimum_size()
	queue_redraw()
