class_name MeshKit
## Procedural mesh helpers for hand-assembled models such as the T-01 and the placeholder
## body: surfaces of revolution, bevelled extrusions, swept tubes, filleted outlines and a
## batcher that merges static parts into one surface per material.
##
## Every builder returns an [ArrayMesh] with normals, UVs and tangents, so standard materials
## (including anisotropy and normal maps) work on it. Units are metres. Triangles are wound
## for Godot's front faces from an outward normal the builder knows, so callers never think
## about winding.

## Points closer than this are the same point (used to mark hard edges in profiles).
const EPSILON: float = 1e-6
## Rings added beyond each end of a swept tube for its rounded cap.
const _CAP_STEPS: int = 3


## Merges static parts into one mesh with one surface per material, so a model of dozens of
## parts costs a handful of draw calls.
class Batch:
	extends RefCounted

	var _tools: Dictionary[Material, SurfaceTool] = {}
	var _order: Array[Material] = []

	## Adds every surface of [param mesh], placed by [param placement], drawn with
	## [param material].
	func add(mesh: Mesh, placement: Transform3D, material: Material) -> void:
		var tool: SurfaceTool = _tools.get(material, null)
		if tool == null:
			tool = SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = tool
			_order.append(material)
		for surface: int in mesh.get_surface_count():
			tool.append_from(mesh, surface, placement)

	## True when nothing was added.
	func is_empty() -> bool:
		return _order.is_empty()

	## The merged mesh, one surface per material in the order the materials were first used.
	func commit() -> ArrayMesh:
		var merged: ArrayMesh = ArrayMesh.new()
		for material: Material in _order:
			var tool: SurfaceTool = _tools[material]
			tool.commit(merged)
			merged.surface_set_material(merged.get_surface_count() - 1, material)
		return merged


## Surface of revolution around +Y. [param profile] lists (radius, height) points from one
## end to the other; start and end at radius 0 to close the ends. Repeating a point makes a
## hard edge there (a machined step); elsewhere the normals are smooth along the profile.
## With [param faceted] every face is flat, for cut crystal.
static func lathe(profile: PackedVector2Array, segments: int, faceted: bool = false) -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	var runs: Array[PackedVector2Array] = _split_runs(profile)
	var total: float = maxf(_length(profile), EPSILON)
	var travelled: float = 0.0
	for run: PackedVector2Array in runs:
		var normals: PackedVector2Array = _profile_normals(run)
		var heights: PackedFloat32Array = _cumulative(run, travelled)
		for j: int in run.size() - 1:
			for k: int in segments:
				var a0: float = TAU * k / segments
				var a1: float = TAU * (k + 1) / segments
				var quad: PackedVector3Array = [
					_ring_point(run[j], a0),
					_ring_point(run[j], a1),
					_ring_point(run[j + 1], a1),
					_ring_point(run[j + 1], a0),
				]
				var uv: PackedVector2Array = [
					Vector2(float(k) / segments, heights[j] / total),
					Vector2(float(k + 1) / segments, heights[j] / total),
					Vector2(float(k + 1) / segments, heights[j + 1] / total),
					Vector2(float(k) / segments, heights[j + 1] / total),
				]
				var face: Vector3 = _ring_normal(
					_segment_normal(run[j], run[j + 1]), (a0 + a1) * 0.5
				)
				var quad_normals: PackedVector3Array = [face, face, face, face]
				if not faceted:
					quad_normals = [
						_ring_normal(normals[j], a0),
						_ring_normal(normals[j], a1),
						_ring_normal(normals[j + 1], a1),
						_ring_normal(normals[j + 1], a0),
					]
				_add_quad(tool, quad, quad_normals, uv, face)
		travelled = heights[heights.size() - 1]
	return _finish(tool)


## Prism with the outline [param outline] (in the XY plane, either winding) extruded along Z
## over [param depth], centred on z = 0, with a 45 degree chamfer of [param bevel] on both
## cap edges. Outlines with fillets (see [method fillet]) give smooth machined sides.
static func extrude(outline: PackedVector2Array, depth: float, bevel: float = 0.0) -> ArrayMesh:
	var ring: PackedVector2Array = outline if _area(outline) > 0.0 else _reversed(outline)
	var half: float = depth * 0.5
	var chamfer: float = clampf(bevel, 0.0, half * 0.9)
	var inner: PackedVector2Array = _inset(ring, chamfer)
	# A chamfer wider than a corner's radius folds the inset outline over itself, and a
	# folded outline cannot be triangulated: narrow the chamfer until the caps close.
	while chamfer > 0.0 and Geometry2D.triangulate_polygon(inner).is_empty():
		chamfer = chamfer * 0.5 if chamfer > 0.0004 else 0.0
		inner = _inset(ring, chamfer)
	var side_normals: PackedVector2Array = _outline_normals(ring)
	var tool: SurfaceTool = _begin()
	var perimeter: float = maxf(_closed_length(ring), EPSILON)
	var travelled: float = 0.0
	for i: int in ring.size():
		var j: int = (i + 1) % ring.size()
		var u0: float = travelled / perimeter
		travelled += ring[i].distance_to(ring[j])
		var u1: float = travelled / perimeter
		var outward: Vector3 = Vector3(side_normals[i].x, side_normals[i].y, 0.0)
		var outward_next: Vector3 = Vector3(side_normals[j].x, side_normals[j].y, 0.0)
		var face: Vector3 = (outward + outward_next).normalized()
		var wall: PackedVector3Array = [
			Vector3(ring[i].x, ring[i].y, half - chamfer),
			Vector3(ring[j].x, ring[j].y, half - chamfer),
			Vector3(ring[j].x, ring[j].y, -half + chamfer),
			Vector3(ring[i].x, ring[i].y, -half + chamfer),
		]
		var wall_uv: PackedVector2Array = [
			Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)
		]
		_add_quad(tool, wall, [outward, outward_next, outward_next, outward], wall_uv, face)
		if chamfer > 0.0:
			for side: float in [1.0, -1.0]:
				var tilt_i: Vector3 = (outward + Vector3(0.0, 0.0, side)).normalized()
				var tilt_j: Vector3 = (outward_next + Vector3(0.0, 0.0, side)).normalized()
				var bevel_quad: PackedVector3Array = [
					Vector3(ring[i].x, ring[i].y, side * (half - chamfer)),
					Vector3(ring[j].x, ring[j].y, side * (half - chamfer)),
					Vector3(inner[j].x, inner[j].y, side * half),
					Vector3(inner[i].x, inner[i].y, side * half),
				]
				_add_quad(
					tool,
					bevel_quad,
					[tilt_i, tilt_j, tilt_j, tilt_i],
					wall_uv,
					(tilt_i + tilt_j) * 0.5
				)
	_add_cap(tool, inner, half, Vector3.BACK)
	_add_cap(tool, inner, -half, Vector3.FORWARD)
	return _finish(tool)


## Tube of circular cross-section swept along [param path] with a radius per point. Ends
## are closed with rounded caps when [param rounded], so fingers and cables need nothing
## else.
static func sweep(
	path: PackedVector3Array, radii: PackedFloat32Array, sides: int, rounded: bool = true
) -> ArrayMesh:
	var centres: PackedVector3Array = path
	var widths: PackedFloat32Array = radii
	if rounded:
		centres = _rounded_centres(path, radii)
		widths = _rounded_widths(radii)
	var tangents: PackedVector3Array = _path_tangents(centres)
	var normal: Vector3 = _any_perpendicular(tangents[0])
	var frames: Array[Basis] = []
	for i: int in centres.size():
		if i > 0:
			normal = _transport(normal, tangents[i - 1], tangents[i])
		var binormal: Vector3 = tangents[i].cross(normal).normalized()
		frames.append(Basis(normal, binormal, tangents[i]))
	var tool: SurfaceTool = _begin()
	var lengths: PackedFloat32Array = _path_cumulative(centres)
	var total: float = maxf(lengths[lengths.size() - 1], EPSILON)
	for i: int in centres.size() - 1:
		for k: int in sides:
			var a0: float = TAU * k / sides
			var a1: float = TAU * (k + 1) / sides
			var n00: Vector3 = _frame_dir(frames[i], a0)
			var n01: Vector3 = _frame_dir(frames[i], a1)
			var n10: Vector3 = _frame_dir(frames[i + 1], a0)
			var n11: Vector3 = _frame_dir(frames[i + 1], a1)
			var quad: PackedVector3Array = [
				centres[i] + n00 * widths[i],
				centres[i] + n01 * widths[i],
				centres[i + 1] + n11 * widths[i + 1],
				centres[i + 1] + n10 * widths[i + 1],
			]
			var uv: PackedVector2Array = [
				Vector2(float(k) / sides, lengths[i] / total),
				Vector2(float(k + 1) / sides, lengths[i] / total),
				Vector2(float(k + 1) / sides, lengths[i + 1] / total),
				Vector2(float(k) / sides, lengths[i + 1] / total),
			]
			_add_quad(tool, quad, [n00, n01, n11, n10], uv, (n00 + n01 + n10 + n11).normalized())
	return _finish(tool)


## Outline through [param corners] with every corner rounded by its radius in
## [param radii] (one per corner; 0 keeps it sharp), [param steps] points per arc.
static func fillet(
	corners: PackedVector2Array, radii: PackedFloat32Array, steps: int = 6
) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var count: int = corners.size()
	for i: int in count:
		var corner: Vector2 = corners[i]
		var before: Vector2 = corners[(i - 1 + count) % count]
		var after: Vector2 = corners[(i + 1) % count]
		var radius: float = radii[i] if i < radii.size() else 0.0
		var to_before: Vector2 = (before - corner).normalized()
		var to_after: Vector2 = (after - corner).normalized()
		var angle: float = to_before.angle_to(to_after)
		if radius <= 0.0 or absf(angle) < 0.01 or absf(absf(angle) - PI) < 0.01:
			result.append(corner)
			continue
		var half_angle: float = absf(angle) * 0.5
		var reach: float = minf(
			radius / tan(half_angle),
			minf(corner.distance_to(before), corner.distance_to(after)) * 0.49
		)
		var fitted: float = reach * tan(half_angle)
		var start: Vector2 = corner + to_before * reach
		var finish: Vector2 = corner + to_after * reach
		var centre: Vector2 = (
			corner + (to_before + to_after).normalized() * (fitted / sin(half_angle))
		)
		var a0: float = (start - centre).angle()
		var sweep_angle: float = wrapf((finish - centre).angle() - a0, -PI, PI)
		for s: int in steps + 1:
			result.append(centre + Vector2.from_angle(a0 + sweep_angle * s / steps) * fitted)
	return result


## Rectangle of [param size] centred on the origin with corners rounded by [param radius].
static func rounded_rect(size: Vector2, radius: float, steps: int = 5) -> PackedVector2Array:
	var h: Vector2 = size * 0.5
	return fillet(
		[Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)],
		[radius, radius, radius, radius],
		steps
	)


## Places [param mesh] so its local +Y axis runs from [param from] to [param to] (a lathe
## or cylinder whose axis is Y), scaled along the axis to the distance between them when
## [param stretch] is true.
static func along(from: Vector3, to: Vector3, stretch: bool = false) -> Transform3D:
	var axis: Vector3 = to - from
	var length: float = axis.length()
	var up: Vector3 = axis / length if length > EPSILON else Vector3.UP
	var side: Vector3 = _any_perpendicular(up)
	var frame: Basis = Basis(side, up, side.cross(up)).orthonormalized()
	if stretch:
		frame = frame.scaled_local(Vector3(1.0, length, 1.0))
	return Transform3D(frame, from)


static func _begin() -> SurfaceTool:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _finish(tool: SurfaceTool) -> ArrayMesh:
	tool.index()
	tool.generate_tangents()
	return tool.commit()


## Adds quad a-b-c-d as two triangles that face [param facing].
static func _add_quad(
	tool: SurfaceTool,
	quad: PackedVector3Array,
	normals: PackedVector3Array,
	uv: PackedVector2Array,
	facing: Vector3
) -> void:
	_add_triangle(
		tool,
		[quad[0], quad[1], quad[2]],
		[normals[0], normals[1], normals[2]],
		[uv[0], uv[1], uv[2]],
		facing
	)
	_add_triangle(
		tool,
		[quad[0], quad[2], quad[3]],
		[normals[0], normals[2], normals[3]],
		[uv[0], uv[2], uv[3]],
		facing
	)


## Adds one triangle wound as a front face when seen from the side [param facing] points to.
## Degenerate triangles are skipped.
static func _add_triangle(
	tool: SurfaceTool,
	points: PackedVector3Array,
	normals: PackedVector3Array,
	uv: PackedVector2Array,
	facing: Vector3
) -> void:
	var cross: Vector3 = (points[1] - points[0]).cross(points[2] - points[0])
	if cross.length_squared() < EPSILON * EPSILON * EPSILON:
		return
	var order: PackedInt32Array = [0, 1, 2] if cross.dot(facing) < 0.0 else [0, 2, 1]
	for index: int in order:
		tool.set_normal(normals[index])
		tool.set_uv(uv[index])
		tool.add_vertex(points[index])


static func _add_cap(
	tool: SurfaceTool, ring: PackedVector2Array, z: float, facing: Vector3
) -> void:
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
	var bounds: Rect2 = Rect2(ring[0], Vector2.ZERO)
	for point: Vector2 in ring:
		bounds = bounds.expand(point)
	var extent: Vector2 = bounds.size.max(Vector2(EPSILON, EPSILON))
	for t: int in range(0, triangles.size(), 3):
		var points: PackedVector3Array = []
		var uv: PackedVector2Array = []
		for corner: int in 3:
			var p: Vector2 = ring[triangles[t + corner]]
			points.append(Vector3(p.x, p.y, z))
			uv.append((p - bounds.position) / extent)
		_add_triangle(tool, points, [facing, facing, facing], uv, facing)


static func _ring_point(profile_point: Vector2, angle: float) -> Vector3:
	return Vector3(profile_point.x * cos(angle), profile_point.y, profile_point.x * sin(angle))


static func _ring_normal(profile_normal: Vector2, angle: float) -> Vector3:
	return (
		Vector3(profile_normal.x * cos(angle), profile_normal.y, profile_normal.x * sin(angle))
		. normalized()
	)


## Outward normal of the profile segment from [param a] to [param b] in (radius, height).
static func _segment_normal(a: Vector2, b: Vector2) -> Vector2:
	var direction: Vector2 = b - a
	return Vector2(direction.y, -direction.x).normalized()


static func _profile_normals(run: PackedVector2Array) -> PackedVector2Array:
	var normals: PackedVector2Array = []
	for i: int in run.size():
		var total: Vector2 = Vector2.ZERO
		if i > 0:
			total += _segment_normal(run[i - 1], run[i])
		if i < run.size() - 1:
			total += _segment_normal(run[i], run[i + 1])
		normals.append(total.normalized() if not total.is_zero_approx() else Vector2.RIGHT)
	return normals


## Splits a profile at repeated points into runs that share the repeated point.
static func _split_runs(profile: PackedVector2Array) -> Array[PackedVector2Array]:
	var runs: Array[PackedVector2Array] = []
	var current: PackedVector2Array = []
	for point: Vector2 in profile:
		if not current.is_empty() and current[current.size() - 1].distance_to(point) < EPSILON:
			if current.size() > 1:
				runs.append(current)
			current = [point]
			continue
		current.append(point)
	if current.size() > 1:
		runs.append(current)
	return runs


static func _cumulative(run: PackedVector2Array, start: float) -> PackedFloat32Array:
	var lengths: PackedFloat32Array = [start]
	for i: int in range(1, run.size()):
		lengths.append(lengths[i - 1] + run[i - 1].distance_to(run[i]))
	return lengths


static func _length(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


static func _closed_length(points: PackedVector2Array) -> float:
	return _length(points) + points[points.size() - 1].distance_to(points[0])


## Signed area, positive for counter-clockwise outlines.
static func _area(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in points.size():
		var j: int = (i + 1) % points.size()
		total += points[i].x * points[j].y - points[j].x * points[i].y
	return total * 0.5


static func _reversed(points: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = points.duplicate()
	result.reverse()
	return result


## Outward normal per vertex of a counter-clockwise outline (average of its two edges).
static func _outline_normals(ring: PackedVector2Array) -> PackedVector2Array:
	var normals: PackedVector2Array = []
	var count: int = ring.size()
	for i: int in count:
		var before: Vector2 = ring[(i - 1 + count) % count]
		var after: Vector2 = ring[(i + 1) % count]
		var edge_in: Vector2 = (ring[i] - before).normalized()
		var edge_out: Vector2 = (after - ring[i]).normalized()
		var normal: Vector2 = Vector2(edge_in.y, -edge_in.x) + Vector2(edge_out.y, -edge_out.x)
		normals.append(
			normal.normalized() if not normal.is_zero_approx() else Vector2(edge_out.y, -edge_out.x)
		)
	return normals


## Moves every vertex of a counter-clockwise outline inwards by [param distance] along its
## mitre, so the inset keeps the vertex count and can be bridged to the original.
static func _inset(ring: PackedVector2Array, distance: float) -> PackedVector2Array:
	if distance <= 0.0:
		return ring
	var normals: PackedVector2Array = _outline_normals(ring)
	var result: PackedVector2Array = []
	var count: int = ring.size()
	for i: int in count:
		var edge_out: Vector2 = (ring[(i + 1) % count] - ring[i]).normalized()
		var edge_normal: Vector2 = Vector2(edge_out.y, -edge_out.x)
		var mitre: float = clampf(normals[i].dot(edge_normal), 0.5, 1.0)
		result.append(ring[i] - normals[i] * (distance / mitre))
	return result


static func _path_tangents(path: PackedVector3Array) -> PackedVector3Array:
	var tangents: PackedVector3Array = []
	var last: int = path.size() - 1
	for i: int in path.size():
		var ahead: Vector3 = path[mini(i + 1, last)]
		var behind: Vector3 = path[maxi(i - 1, 0)]
		var direction: Vector3 = ahead - behind
		tangents.append(direction.normalized() if direction.length() > EPSILON else Vector3.UP)
	return tangents


static func _path_cumulative(path: PackedVector3Array) -> PackedFloat32Array:
	var lengths: PackedFloat32Array = [0.0]
	for i: int in range(1, path.size()):
		lengths.append(lengths[i - 1] + path[i - 1].distance_to(path[i]))
	return lengths


## Rotates [param normal] by the rotation that takes [param from] to [param to]
## (parallel transport), so the tube does not twist.
static func _transport(normal: Vector3, from: Vector3, to: Vector3) -> Vector3:
	var axis: Vector3 = from.cross(to)
	if axis.length() < EPSILON:
		return normal
	var angle: float = from.angle_to(to)
	var moved: Vector3 = normal.rotated(axis.normalized(), angle)
	return (moved - to * moved.dot(to)).normalized()


static func _any_perpendicular(direction: Vector3) -> Vector3:
	var helper: Vector3 = Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	return direction.cross(helper).normalized()


static func _frame_dir(frame: Basis, angle: float) -> Vector3:
	return (frame.x * cos(angle) + frame.y * sin(angle)).normalized()


## [param path] with three rings added beyond each end, closing in like a hemisphere.
static func _rounded_centres(
	path: PackedVector3Array, radii: PackedFloat32Array
) -> PackedVector3Array:
	var last: int = path.size() - 1
	var end_direction: Vector3 = (path[last] - path[last - 1]).normalized()
	var start_direction: Vector3 = (path[0] - path[1]).normalized()
	var head: PackedVector3Array = []
	var tail: PackedVector3Array = []
	for step: int in _CAP_STEPS:
		var angle: float = PI * 0.5 * (step + 1) / _CAP_STEPS
		head.insert(0, path[0] + start_direction * radii[0] * sin(angle))
		tail.append(path[last] + end_direction * radii[last] * sin(angle))
	return head + path + tail


## Radii matching [method _rounded_centres].
static func _rounded_widths(radii: PackedFloat32Array) -> PackedFloat32Array:
	var last: int = radii.size() - 1
	var head: PackedFloat32Array = []
	var tail: PackedFloat32Array = []
	for step: int in _CAP_STEPS:
		var angle: float = PI * 0.5 * (step + 1) / _CAP_STEPS
		head.insert(0, maxf(radii[0] * cos(angle), radii[0] * 0.05))
		tail.append(maxf(radii[last] * cos(angle), radii[last] * 0.05))
	return head + radii + tail
