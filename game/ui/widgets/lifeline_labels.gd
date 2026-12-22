class_name LifelineLabels
## Where the event labels of a lifeline go: each label starts just left of its mark and takes
## the lowest row where it is clear of the other labels and of their leaders (the thin lines
## that run from a label down to its mark). Pure functions, used by [LifelineBar].

## Smallest gap between two event labels on the same row.
const GAP: float = 10.0
## How far a label starts left of its mark.
const LEAD: float = 3.0


## The span of a label [param width] wide that starts just left of its mark at
## [param anchor], moved left when it would run past [param right] but never past
## [param left].
static func place(anchor: float, width: float, left: float, right: float) -> Vector2:
	var start: float = clampf(anchor - LEAD, left, maxf(right - width, left))
	return Vector2(start, start + width)


## Rows for labels spanning [param spans] (x = left, y = right) whose marks are at
## [param anchors], in the order of their marks. Each label takes the lowest of
## [param max_rows] rows where it keeps [param gap] from every label already on that row,
## where no label on a lower row covers its mark (its leader runs down through those rows)
## and where it covers no mark of a label on a higher row. -1 when no row has room.
static func assign_rows(
	spans: Array[Vector2], anchors: PackedFloat32Array, max_rows: int, gap: float = GAP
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


## Number of rows [param rows] (from [method assign_rows]) occupy.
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
	var own: Vector2 = spans[index]
	for other: int in rows.size():
		var other_row: int = rows[other]
		if other_row < 0:
			continue
		var other_span: Vector2 = spans[other]
		if other_row == row and own.x < other_span.y + gap and other_span.x < own.y + gap:
			return false
		if other_row < row and _covers(other_span, anchors[index]):
			return false
		if other_row > row and _covers(own, anchors[other]):
			return false
	return true


static func _covers(span: Vector2, x: float) -> bool:
	return x >= span.x - 3.0 and x <= span.y + 3.0
