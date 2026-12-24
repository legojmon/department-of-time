class_name TimeArcBolt
extends RefCounted
## One generated lightning bolt of a [TimeArc]: a set of polylines ("strands") held in buffers
## of fixed capacity, so building a new bolt never allocates.
##
## Points live in the arc's [i]bolt frame[/i] as (s, a, b). [code]s[/code] runs along the arc
## from the muzzle (0) to the port (1); [code]a[/code] and [code]b[/code] are sideways offsets
## along the two side axes of [method frame_basis], as a share of the arc's length. [TimeArc]
## gives its ribbon the transform [method frame_transform], so a bolt follows the muzzle and
## the port without being rebuilt. Every point also has a width (a share of the arc's width);
## the first and last point of each strand have width 0, so consecutive strands packed into
## one ribbon never join.
##
## A bolt is generated for one reference length. The ribbon shader fits it to the arc it is
## shown on: sideways offsets shrink on long arcs and grips keep their length in metres.

## What a strand is. Order inside a bolt: main strands, branches with their twigs, grips.
enum Kind {
	MAIN,  ## Runs from the muzzle (s = 0) to the port (s = 1).
	BRANCH,  ## Forks off the first main strand and dies out in the air.
	TWIG,  ## Small fork off a branch.
	GRIP,  ## Short tendril splaying around the port or the muzzle, so the arc reads as latched.
}

## Point capacity of one bolt.
const MAX_POINTS: int = 320
## Strand capacity of one bolt.
const MAX_STRANDS: int = 40
## Below this length the frame falls back to [constant Vector3.FORWARD] as its axis.
const MIN_LENGTH: float = 1e-5

## (s, a, b) of every point; only the first [member point_count] entries are valid.
var points: PackedVector3Array = PackedVector3Array()
## Width of every point as a share of the arc's width.
var widths: PackedFloat32Array = PackedFloat32Array()
## Index in [member points] of each strand's first point.
var strand_first: PackedInt32Array = PackedInt32Array()
## Number of points of each strand (at least 2).
var strand_size: PackedInt32Array = PackedInt32Array()
## [enum Kind] of each strand.
var strand_kind: PackedInt32Array = PackedInt32Array()
## Brightness of each strand, 0..1.
var strand_intensity: PackedFloat32Array = PackedFloat32Array()
## Random value of each strand in [0, 1), the phase of its flicker.
var strand_random: PackedFloat32Array = PackedFloat32Array()
## Valid points.
var point_count: int = 0
## Valid strands.
var strand_count: int = 0


func _init() -> void:
	points.resize(MAX_POINTS)
	widths.resize(MAX_POINTS)
	strand_first.resize(MAX_STRANDS)
	strand_size.resize(MAX_STRANDS)
	strand_kind.resize(MAX_STRANDS)
	strand_intensity.resize(MAX_STRANDS)
	strand_random.resize(MAX_STRANDS)


## Empties the bolt without releasing its buffers.
func clear() -> void:
	point_count = 0
	strand_count = 0


## Reserves a strand of [param count] points and returns the index of its first point in
## [member points], which the caller then fills; the strand's number is [member strand_count]
## minus one. Returns -1, and reserves nothing, when the strand would not fit or has fewer
## than 2 points. Widths start at 0: call [method taper] once the points are in place.
func begin_strand(kind: Kind, intensity: float, random: float, count: int) -> int:
	if count < 2 or strand_count >= MAX_STRANDS or point_count + count > MAX_POINTS:
		return -1
	var first: int = point_count
	strand_first[strand_count] = first
	strand_size[strand_count] = count
	strand_kind[strand_count] = kind
	strand_intensity[strand_count] = clampf(intensity, 0.0, 1.0)
	strand_random[strand_count] = clampf(random, 0.0, 0.999)
	strand_count += 1
	point_count += count
	for i: int in range(first, point_count):
		widths[i] = 0.0
	return first


## Sets the widths of strand [param strand]: linear from [param root_width] at its first point
## to [param tip_width] at its last, with both end points forced to 0.
func taper(strand: int, root_width: float, tip_width: float) -> void:
	var first: int = strand_first[strand]
	var last: int = strand_size[strand] - 1
	widths[first] = 0.0
	widths[first + last] = 0.0
	for i: int in range(1, last):
		widths[first + i] = lerpf(root_width, tip_width, float(i) / float(last))


## Number of strands of [param kind].
func count_kind(kind: Kind) -> int:
	var found: int = 0
	for i: int in strand_count:
		if strand_kind[i] == kind:
			found += 1
	return found


## Point [param index] of strand [param strand], in the bolt frame.
func strand_point(strand: int, index: int) -> Vector3:
	return points[strand_first[strand] + index]


## Largest sideways offset of any point, as a share of the length (for culling boxes).
func lateral_extent() -> float:
	var extent: float = 0.0
	for i: int in point_count:
		var p: Vector3 = points[i]
		extent = maxf(extent, Vector2(p.y, p.z).length())
	return extent


## Axes of the bolt frame from [param from] to [param to]: x along the arc, y and z sideways.
static func frame_basis(from: Vector3, to: Vector3) -> Basis:
	var axis: Vector3 = to - from
	var length: float = axis.length()
	var dir: Vector3 = axis / length if length > MIN_LENGTH else Vector3.FORWARD
	var up_hint: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
	var side_a: Vector3 = dir.cross(up_hint).normalized()
	var side_b: Vector3 = side_a.cross(dir)
	return Basis(dir, side_a, side_b)


## Transform that takes bolt-frame points to the world for an arc from [param from] to
## [param to]: [method frame_basis] scaled by the arc's length, at [param from].
static func frame_transform(from: Vector3, to: Vector3) -> Transform3D:
	var length: float = maxf(from.distance_to(to), MIN_LENGTH)
	return Transform3D(frame_basis(from, to).scaled(Vector3(length, length, length)), from)


## World position of a bolt-frame [param point] on an arc from [param from] to [param to],
## before the bow the ribbon shader adds (which is 0 at both ends).
static func to_world(point: Vector3, from: Vector3, to: Vector3) -> Vector3:
	return frame_transform(from, to) * point
