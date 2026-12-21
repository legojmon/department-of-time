class_name TimeArcRibbon
extends RefCounted
## The mesh of one [TimeArc]: every strand of a [TimeArcBolt] as one ribbon in a single
## [ArrayMesh] surface that is created once and then only overwritten.
##
## Each bolt point becomes two vertices at the same place; the shader
## [code]time_arc_ribbon.gdshader[/code] pushes them apart, facing the camera, by the point's
## width. The surface always holds [constant VERTICES] vertices and a fixed index buffer.
## [method write] encodes a bolt into two byte buffers that live as long as the ribbon and
## uploads them with [method RenderingServer.mesh_surface_update_vertex_region], so showing a
## new bolt allocates nothing on the script side. Points the bolt does not use keep width 0
## and draw nothing.
##
## Vertex layout. Position: the point (s, a, b) in the bolt frame. [code]CUSTOM0[/code]: the
## unit tangent of the strand at the point (xyz) and the point's width (w). [code]COLOR[/code]:
## the strand's intensity (r), random value (g) and kind / 3 (b).

## Vertices of the surface: two for each point a bolt can hold.
const VERTICES: int = TimeArcBolt.MAX_POINTS * 2
## Indices of the surface: one quad between each pair of consecutive points.
const INDICES: int = (TimeArcBolt.MAX_POINTS - 1) * 6
## Bytes of one vertex position.
const POSITION_BYTES: int = 12
## Bolt-frame box that holds every bolt, the whip overshoot and the bow.
const BOUNDS: AABB = AABB(Vector3(-0.25, -0.9, -0.9), Vector3(1.6, 1.8, 1.8))

## The mesh. Its only surface has no material: [TimeArc] overrides it with the shared one.
var mesh: ArrayMesh = ArrayMesh.new()
## Bytes between two vertices in [member attribute_bytes].
var attribute_stride: int = 0
## Offset of the colour inside a vertex of [member attribute_bytes].
var color_offset: int = 0
## Offset of [code]CUSTOM0[/code] inside a vertex of [member attribute_bytes].
var custom_offset: int = 0
## Positions of all vertices as uploaded last.
var vertex_bytes: PackedByteArray = PackedByteArray()
## Colour and [code]CUSTOM0[/code] of all vertices as uploaded last.
var attribute_bytes: PackedByteArray = PackedByteArray()

## Points written by the last [method write]; points past the new count are zeroed.
var _written_points: int = 0


func _init() -> void:
	var positions: PackedVector3Array = PackedVector3Array()
	positions.resize(VERTICES)
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(VERTICES)
	var custom: PackedFloat32Array = PackedFloat32Array()
	custom.resize(VERTICES * 4)
	var indices: PackedInt32Array = PackedInt32Array()
	indices.resize(INDICES)
	for quad: int in TimeArcBolt.MAX_POINTS - 1:
		var v: int = quad * 2
		var i: int = quad * 6
		indices[i] = v
		indices[i + 1] = v + 1
		indices[i + 2] = v + 2
		indices[i + 3] = v + 1
		indices[i + 4] = v + 3
		indices[i + 5] = v + 2
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_INDEX] = indices
	var flags: int = (
		Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.custom_aabb = BOUNDS
	var format: int = mesh.surface_get_format(0)
	attribute_stride = RenderingServer.mesh_surface_get_format_attribute_stride(format, VERTICES)
	color_offset = RenderingServer.mesh_surface_get_format_offset(
		format, VERTICES, Mesh.ARRAY_COLOR
	)
	custom_offset = RenderingServer.mesh_surface_get_format_offset(
		format, VERTICES, Mesh.ARRAY_CUSTOM0
	)
	vertex_bytes.resize(VERTICES * POSITION_BYTES)
	attribute_bytes.resize(VERTICES * attribute_stride)


## Shows [param bolt]: encodes its strands and uploads both buffers.
func write(bolt: TimeArcBolt) -> void:
	var positions: PackedByteArray = vertex_bytes
	var attributes: PackedByteArray = attribute_bytes
	var points: PackedVector3Array = bolt.points
	var widths: PackedFloat32Array = bolt.widths
	var stride: int = attribute_stride
	var to_color: int = color_offset
	var to_custom: int = custom_offset
	for strand: int in bolt.strand_count:
		var first: int = bolt.strand_first[strand]
		var last: int = first + bolt.strand_size[strand] - 1
		var packed: int = pack_strand(
			bolt.strand_intensity[strand], bolt.strand_random[strand], bolt.strand_kind[strand]
		)
		for i: int in range(first, last + 1):
			var p: Vector3 = points[i]
			var t: Vector3 = (points[mini(i + 1, last)] - points[maxi(i - 1, first)]).normalized()
			var w: float = widths[i]
			var at: int = i * POSITION_BYTES * 2
			positions.encode_float(at, p.x)
			positions.encode_float(at + 4, p.y)
			positions.encode_float(at + 8, p.z)
			positions.encode_float(at + 12, p.x)
			positions.encode_float(at + 16, p.y)
			positions.encode_float(at + 20, p.z)
			at = i * stride * 2
			attributes.encode_u32(at + to_color, packed)
			attributes.encode_float(at + to_custom, t.x)
			attributes.encode_float(at + to_custom + 4, t.y)
			attributes.encode_float(at + to_custom + 8, t.z)
			attributes.encode_float(at + to_custom + 12, w)
			at += stride
			attributes.encode_u32(at + to_color, packed)
			attributes.encode_float(at + to_custom, t.x)
			attributes.encode_float(at + to_custom + 4, t.y)
			attributes.encode_float(at + to_custom + 8, t.z)
			attributes.encode_float(at + to_custom + 12, w)
	for i: int in range(bolt.point_count, _written_points):
		var at: int = i * stride * 2 + to_custom + 12
		attributes.encode_float(at, 0.0)
		attributes.encode_float(at + stride, 0.0)
	_written_points = bolt.point_count
	var rid: RID = mesh.get_rid()
	RenderingServer.mesh_surface_update_vertex_region(rid, 0, 0, positions)
	RenderingServer.mesh_surface_update_attribute_region(rid, 0, 0, attributes)


## Hides the ribbon: every point gets width 0.
func clear() -> void:
	for i: int in _written_points:
		var at: int = i * attribute_stride * 2 + custom_offset + 12
		attribute_bytes.encode_float(at, 0.0)
		attribute_bytes.encode_float(at + attribute_stride, 0.0)
	_written_points = 0
	RenderingServer.mesh_surface_update_attribute_region(mesh.get_rid(), 0, 0, attribute_bytes)


## Position of vertex [param vertex] as written last (for tests).
func vertex_position(vertex: int) -> Vector3:
	var at: int = vertex * POSITION_BYTES
	return Vector3(
		vertex_bytes.decode_float(at),
		vertex_bytes.decode_float(at + 4),
		vertex_bytes.decode_float(at + 8)
	)


## Tangent (xyz) and width (w) of vertex [param vertex] as written last (for tests).
func vertex_custom(vertex: int) -> Vector4:
	var at: int = vertex * attribute_stride + custom_offset
	return Vector4(
		attribute_bytes.decode_float(at),
		attribute_bytes.decode_float(at + 4),
		attribute_bytes.decode_float(at + 8),
		attribute_bytes.decode_float(at + 12)
	)


## Packed strand values of vertex [param vertex] as written last (for tests).
func vertex_strand(vertex: int) -> int:
	return attribute_bytes.decode_u32(vertex * attribute_stride + color_offset)


## The 8-bit colour of a strand as one little-endian integer: intensity in the red byte, the
## random value in green and the kind in blue (kind 3 = 255).
static func pack_strand(intensity: float, random: float, kind: int) -> int:
	return (
		clampi(roundi(intensity * 255.0), 0, 255)
		| (clampi(roundi(random * 255.0), 0, 255) << 8)
		| (clampi(kind * 85, 0, 255) << 16)
		| (255 << 24)
	)
