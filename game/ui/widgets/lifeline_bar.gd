class_name LifelineBar
extends LifelineTrack
## An object's line of life drawn as an instrument scale: end stops, a tick scale, the
## lived part of the line, event marks with their labels, the current age as a needle and,
## optionally, a ghost needle at a preview age (docs/design/10-time-exchange.md §5). The
## state and the scale are [LifelineTrack]'s; this class only draws.
##
## The needle trembles slightly like a meter needle under load while a transfer runs. The
## part of the line the needle has crossed carries arrow chevrons that point the way it
## moves, so the direction reads without colour: inward ([constant UiStyle.PAST_GLYPH]) for
## the past side, outward ([constant UiStyle.FUTURE_GLYPH]) for the future side.
## [br][br]
## With [member LifelineTrack.barcode] on, the line is drawn as the T-01 draws its levels
## (C21): a strip of thin bars of varying width ([BarcodePattern]) that is filled up to the
## needle, blue for the past side and orange for the future side. Bars a running transfer has
## just filled glow, bars it has just emptied stay faintly lit, and both shimmer the way the
## time flows. Where a window cuts the line, the strip fades out and three dots say that it
## goes on.

## Spacing of the chevrons on the moved part of the line.
const CHEVRON_SPACING: float = 9.0
## Distance over which a strip fades towards an edge where a window cuts the line.
const CUT_FADE_PX: float = 30.0
## Spacing of the hatch strokes over a stretch that was never lived.
const HATCH_SPACING: float = 6.0


func _draw() -> void:
	var track_y: float = float(_label_rows_used) * LABEL_ROW_HEIGHT + _track_height() * 0.5
	var left: float = age_to_x(0.0)
	var right: float = maxf(size.x - PAD_X, left + 1.0)
	var tint: Color = _tint()
	if lifeline == null or lifeline.life_ms <= 0:
		_draw_empty(left, right, track_y)
		return
	var needle_x: float = age_to_x(_shown_age)
	if _active and not _struck:
		needle_x += UiMotion.jitter(_time)
	var first_x: float = _line_start_x()
	var last_x: float = _line_end_x()
	_draw_ticks(left, right, track_y)
	if barcode:
		_draw_barcode(left, right, track_y, needle_x, tint)
	else:
		var rest: Color = _remaining_color()
		draw_line(Vector2(needle_x, track_y), Vector2(last_x, track_y), rest, 1.0, true)
		draw_line(Vector2(_lived_start_x(), track_y), Vector2(needle_x, track_y), tint, 2.0, true)
	_draw_end_stops(first_x, last_x, track_y)
	_draw_floor(first_x, track_y)
	_draw_events(track_y)
	_draw_moved(needle_x, track_y, tint)
	_draw_ghost(needle_x, track_y, tint)
	if barcode:
		_draw_barcode_needle(needle_x, track_y, tint)
	else:
		_draw_needle(needle_x, track_y, tint)
	if show_scale:
		_draw_scale(left, right, track_y)


## A line with nothing to show: a muted rule, or an unlit strip in barcode mode.
func _draw_empty(left: float, right: float, track_y: float) -> void:
	if not barcode:
		draw_line(Vector2(left, track_y), Vector2(right, track_y), UiStyle.MUTED, 1.0, true)
		return
	var bars: PackedFloat32Array = _bar_layout(right - left)
	for index: int in range(0, bars.size(), 2):
		draw_rect(
			Rect2(left + bars[index], track_y - BARCODE_HALF, bars[index + 1], BARCODE_HALF * 2.0),
			Color(UiStyle.ASH, 0.1)
		)


## The level strip: every bar left of the needle is filled. Around the needle the bars show
## what a transfer did or would do: just filled (hot), just emptied (faint), or on offer.
func _draw_barcode(left: float, right: float, track_y: float, needle_x: float, tint: Color) -> void:
	var bars: PackedFloat32Array = _bar_layout(right - left)
	var top: float = track_y - BARCODE_HALF
	var height: float = BARCODE_HALF * 2.0
	var first_x: float = _line_start_x()
	var lived_x: float = _lived_start_x()
	var last_x: float = _line_end_x()
	var cut_left: bool = _is_cut_at_start()
	var cut_right: bool = _is_cut_at_end()
	draw_rect(
		Rect2(first_x - 3.0, top - 3.0, last_x - first_x + 6.0, height + 6.0),
		Color(UiStyle.INK, 0.42)
	)
	var unlit: Color = Color(UiStyle.ASH, 0.12 if _struck else 0.2)
	var lit: Color = Color(tint, 0.82 if role == UiStyle.Role.NEUTRAL else 0.96)
	var origin_x: float = needle_x
	var ghost_x: float = needle_x
	if not _struck:
		if _origin_ms >= 0:
			origin_x = age_to_x(float(_origin_ms))
		if _ghost_ms >= 0:
			ghost_x = age_to_x(float(_ghost_ms))
	for index: int in range(0, bars.size(), 2):
		var x: float = left + bars[index]
		var mid: float = x + bars[index + 1] * 0.5
		if mid < lived_x or mid > last_x:
			continue
		var color: Color = unlit
		if _struck:
			pass
		elif mid <= needle_x:
			color = lit
			if mid > origin_x:
				color = lit.lerp(UiStyle.PAPER, 0.3 + 0.4 * _shimmer(mid, 1.0))
			elif mid > ghost_x:
				color = Color(tint, 0.5)
		elif mid <= origin_x:
			color = Color(tint, 0.2 + 0.22 * _shimmer(mid, -1.0))
		elif mid <= ghost_x:
			color = Color(tint, 0.36)
		if cut_left:
			color.a *= smoothstep(0.0, CUT_FADE_PX, mid - left)
		if cut_right:
			color.a *= smoothstep(0.0, CUT_FADE_PX, right - mid)
		draw_rect(Rect2(x, top, bars[index + 1], height), color)


## 0..1 brightness wave over the bars a transfer has crossed: it travels the way the time
## flows ([param direction] 1 forward, -1 back) while the transfer runs and rests after.
func _shimmer(x: float, direction: float) -> float:
	if not _active:
		return 0.5
	return 0.5 + 0.5 * sin(x * 0.11 - direction * _time * 15.0)


## The needle over a barcode strip: a paper-white hairline through the bars with the role's
## pointer above them (back for the past side, forward for the future side, down otherwise).
func _draw_barcode_needle(needle_x: float, track_y: float, tint: Color) -> void:
	var color: Color = Color(UiStyle.PAPER, 0.98) if not _struck else UiStyle.MUTED
	var top: float = track_y - BARCODE_HALF - 3.0
	var bottom: float = track_y + BARCODE_HALF + 3.0
	draw_line(Vector2(needle_x, top), Vector2(needle_x, bottom), Color(UiStyle.INK, 0.9), 4.0)
	draw_line(Vector2(needle_x, top), Vector2(needle_x, bottom), color, 2.0)
	var head: PackedVector2Array = _pointer_shape(needle_x, _pointer_y(track_y))
	var outline: PackedVector2Array = head.duplicate()
	outline.append(head[0])
	if _struck:
		draw_polyline(outline, color, 1.5, true)
		return
	draw_colored_polygon(head, tint if role != UiStyle.Role.NEUTRAL else color)
	draw_polyline(outline, Color(UiStyle.INK, 0.85), 1.25, true)


func _draw_ticks(left: float, right: float, track_y: float) -> void:
	var steps: PackedInt64Array = UiFormat.tick_steps(roundi(_span_ms()), right - left)
	var minor: int = steps[0]
	var major: int = steps[1]
	if minor <= 0:
		return
	var color_minor: Color = Color(UiStyle.ASH, 0.32 if not _struck else 0.18)
	var color_major: Color = Color(UiStyle.ASH, 0.62 if not _struck else 0.3)
	var view_start: float = _view_start_ms if has_window() else 0.0
	var shown_from: float = maxf(view_start, 0.0)
	var shown_to: float = minf(view_start + _span_ms(), float(lifeline.life_ms))
	var hair: float = UiBuild.hairline(self)
	var at: int = maxi(ceili(shown_from / float(minor)) * minor, minor)
	while float(at) < shown_to:
		var x: float = age_to_x(float(at))
		var is_major: bool = major > 0 and at % major == 0
		var length: float = 6.0 if is_major else 3.5
		var tick_top: float = track_y + _half() + 3.0
		draw_line(
			Vector2(x, tick_top),
			Vector2(x, tick_top + length),
			color_major if is_major else color_minor,
			hair
		)
		at += minor


## A stop at each end of the line; where a window cuts the line, three dots instead.
func _draw_end_stops(first_x: float, last_x: float, track_y: float) -> void:
	var color: Color = Color(UiStyle.PAPER, 0.78) if not _struck else UiStyle.MUTED
	var reach: float = _half() + (3.0 if barcode else 6.0)
	var ends: Array[Vector3] = [
		Vector3(first_x - _half() * 0.5, -1.0, 1.0 if _is_cut_at_start() else 0.0),
		Vector3(last_x + _half() * 0.5, 1.0, 1.0 if _is_cut_at_end() else 0.0),
	]
	for end: Vector3 in ends:
		if end.z > 0.5:
			for dot: int in 3:
				var dot_x: float = end.x + end.y * (1.0 + 3.5 * float(dot))
				draw_circle(Vector2(dot_x, track_y), 1.0, Color(color, 0.7 - 0.2 * float(dot)))
			continue
		var warns: bool = end.y > 0.0 and is_near_end() and not _struck
		draw_line(
			Vector2(end.x, track_y - reach),
			Vector2(end.x, track_y + reach + 1.0),
			UiStyle.WARNING if warns else color,
			3.0 if warns else 1.5,
			true
		)


## The stretch before [member LifelineTrack.floor_ms]: hatched, with no bars, because it was
## printed and not lived, and a mark where living began.
func _draw_floor(first_x: float, track_y: float) -> void:
	if floor_ms <= 0 or lifeline == null or floor_ms > lifeline.life_ms:
		return
	var floor_x: float = age_to_x(float(floor_ms))
	if _raw_x(float(floor_ms)) < first_x:
		return
	var half: float = BARCODE_HALF if barcode else 4.0
	var hatch: Color = Color(UiStyle.ASH, 0.16 if _struck else 0.3)
	var hair: float = UiBuild.hairline(self)
	var x: float = first_x - half * 2.0
	while x < floor_x:
		# One stroke rising to the right, cut where it leaves the stretch.
		var from: Vector2 = Vector2(x, track_y + half)
		var to: Vector2 = Vector2(x + half * 2.0, track_y - half)
		if from.x < first_x:
			from = from.lerp(to, (first_x - from.x) / (to.x - from.x))
		if to.x > floor_x:
			to = from.lerp(to, (floor_x - from.x) / (to.x - from.x))
		if to.x > from.x:
			draw_line(from, to, hatch, hair, true)
		x += HATCH_SPACING
	var mark: Color = Color(UiStyle.PAPER, 0.9) if not _struck else UiStyle.MUTED
	draw_line(
		Vector2(floor_x, track_y - half - 4.0), Vector2(floor_x, track_y + half + 5.0), mark, 1.5
	)


func _draw_events(track_y: float) -> void:
	if lifeline.events.is_empty():
		return
	var marks: Array[LifelineEvent] = _sorted_events()
	var mark_color: Color = Color(UiStyle.BRASS, 0.95) if not _struck else UiStyle.MUTED
	if barcode and not _struck:
		# Lifted so a mark stays apart from the orange bars of a future-side strip.
		mark_color = UiStyle.BRASS.lightened(0.35)
	var reach: float = _half() + (2.0 if barcode else 5.0)
	var gem_y: float = _pointer_y(track_y) if barcode else track_y - 6.0
	for event: LifelineEvent in marks:
		var x: float = age_to_x(float(event.at_ms))
		if barcode:
			draw_line(
				Vector2(x, track_y - reach),
				Vector2(x, track_y + reach),
				Color(UiStyle.INK, 0.8),
				3.5
			)
		draw_line(Vector2(x, track_y - reach), Vector2(x, track_y + reach), mark_color, 1.5, true)
		draw_colored_polygon(
			PackedVector2Array(
				[
					Vector2(x, gem_y - 3.0),
					Vector2(x + 3.0, gem_y),
					Vector2(x, gem_y + 3.0),
					Vector2(x - 3.0, gem_y)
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
		spans.append(LifelineLabels.place(anchor, width, 0.0, size.x))
	var rows: PackedInt32Array = LifelineLabels.assign_rows(spans, anchors, max_label_rows)
	_fit_label_rows(LifelineLabels.rows_needed(rows))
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
		var baseline: float = track_y - _track_height() * 0.5 - float(row) * LABEL_ROW_HEIGHT - 4.0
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
			Vector2(anchors[index], (_pointer_y(track_y) if barcode else track_y - 6.0) - 4.0),
			Color(UiStyle.BRASS, 0.4 if not _struck else 0.15),
			1.0
		)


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
	# Over a barcode strip the chevrons run in the lane under the bars.
	var lane_y: float = track_y + (BARCODE_HALF + 7.5 if barcode else 0.0)
	while x < stop - 3.0:
		var tip: Vector2 = Vector2(x + direction * 2.5, lane_y)
		draw_polyline(
			PackedVector2Array(
				[
					Vector2(x - direction * 2.0, lane_y - 3.5),
					tip,
					Vector2(x - direction * 2.0, lane_y + 3.5)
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
	if barcode:
		var reach: float = BARCODE_HALF + 3.0
		draw_dashed_line(
			Vector2(ghost_x, track_y - reach),
			Vector2(ghost_x, track_y + reach),
			Color(tint, 0.9),
			1.5,
			3.0
		)
		var pointer: PackedVector2Array = _pointer_shape(ghost_x, _pointer_y(track_y))
		pointer.append(pointer[0])
		draw_polyline(pointer, Color(tint, 0.9), 1.25, true)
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


## Pointer above a barcode strip: back for the past side, forward for the future side and
## down for a neutral line.
func _pointer_shape(x: float, y: float) -> PackedVector2Array:
	match role:
		UiStyle.Role.PAST:
			return PackedVector2Array(
				[Vector2(x - 6.5, y), Vector2(x + 3.5, y - 5.0), Vector2(x + 3.5, y + 5.0)]
			)
		UiStyle.Role.FUTURE:
			return PackedVector2Array(
				[Vector2(x + 6.5, y), Vector2(x - 3.5, y + 5.0), Vector2(x - 3.5, y - 5.0)]
			)
	return PackedVector2Array(
		[Vector2(x, y + 4.5), Vector2(x - 5.0, y - 3.5), Vector2(x + 5.0, y - 3.5)]
	)


## Height of the pointer lane above a barcode strip.
func _pointer_y(track_y: float) -> float:
	return track_y - BARCODE_HALF - 8.0


func _draw_scale(left: float, right: float, track_y: float) -> void:
	if has_window():
		return
	var baseline: float = track_y + _track_height() * 0.5 + SCALE_HEIGHT - 3.0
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
		UiStyle.WARNING if is_near_end() and not _struck else color
	)
	if floor_ms <= 0 or floor_ms >= lifeline.life_ms:
		return
	var floor_text: String = UiFormat.amount(floor_ms)
	var floor_width: float = (
		_gauge_font.get_string_size(floor_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	)
	draw_string(
		_gauge_font,
		Vector2(age_to_x(float(floor_ms)) - floor_width * 0.5, baseline),
		floor_text,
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
