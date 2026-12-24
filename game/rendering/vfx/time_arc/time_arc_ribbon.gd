class_name TimeArcRibbon
extends RefCounted
## The mesh of one [TimeArc]: every strand of a [TimeArcBolt] as one ribbon in a single
## [ArrayMesh] surface that is created once and then only overwritten.
##
## Each bolt point becomes two vertices at the same place; the shader
## [code]time_arc_ribbon.gdshader[/code] pushes them apart, facing the camera, by the point's
## width. The surface always holds [constant VERTICES] vertices and a fixed index buffer.
## A bolt is shown by uploading two byte buffers with
## [method RenderingServer.mesh_surface_update_vertex_region] and its attribute twin, so
## showing a new bolt allocates nothing on the script side: [method show_encoded] takes
## buffers encoded earlier (see [TimeArcBoltPool]), [method write] encodes into the ribbon's
## own buffers first. Points a bolt does not use have width 0 and draw nothing.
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
## Bytes of the colour and [code]CUSTOM0[/code] of one vertex.
const ATTRIBUTE_BYTES: int = 20
## Offset of the colour inside the attributes of a vertex.
const COLOR_OFFSET: int = 0
## Offset of [code]CUSTOM0[/code] inside the attributes of a vertex.
const CUSTOM_OFFSET: int = 4
## Size of a buffer of vertex positions.
const VERTEX_BUFFER_BYTES: int = VERTICES * POSITION_BYTES
## Size of a buffer of vertex attributes.
const ATTRIBUTE_BUFFER_BYTES: int = VERTICES * ATTRIBUTE_BYTES
## Bolt-frame box that holds every bolt, the whip overshoot, the grips of a short arc and
## the bow.
const BOUNDS: AABB = AABB(Vector3(-0.6, -1.2, -1.2), Vector3(2.2, 2.4, 2.4))

## The mesh. Its only surface has no material: [TimeArc] overrides it with the shared one.
var mesh: ArrayMesh = ArrayMesh.new()
## Positions of all vertices as encoded by the last [method write].
var vertex_bytes: PackedByteArray = PackedByteArray()
## Colour and [code]CUSTOM0[/code] of all vertices as encoded by the last [method write].
var attribute_bytes: PackedByteArray = PackedByteArray()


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


## Shows a bolt encoded earlier with [method encode]. Both buffers must have the sizes
## [constant VERTEX_BUFFER_BYTES] and [constant ATTRIBUTE_BUFFER_BYTES].
func show_encoded(positions: PackedByteArray, attributes: PackedByteArray) -> void:
	var rid: RID = mesh.get_rid()
	RenderingServer.mesh_surface_update_vertex_region(rid, 0, 0, positions)
	RenderingServer.mesh_surface_update_attribute_region(rid, 0, 0, attributes)


## Shows [param bolt]: encodes it into the ribbon's own buffers and uploads them.
func write(bolt: TimeArcBolt) -> void:
	if vertex_bytes.is_empty():
		vertex_bytes.resize(VERTEX_BUFFER_BYTES)
		attribute_bytes.resize(ATTRIBUTE_BUFFER_BYTES)
	encode(bolt, vertex_bytes, attribute_bytes)
	show_encoded(vertex_bytes, attribute_bytes)


## True when the surface of [member mesh] has the vertex layout this class encodes for.
func layout_matches_mesh() -> bool:
	var format: int = mesh.surface_get_format(0)
	return (
		RenderingServer.mesh_surface_get_format_vertex_stride(format, VERTICES) == POSITION_BYTES
		and (
			RenderingServer.mesh_surface_get_format_attribute_stride(format, VERTICES)
			== ATTRIBUTE_BYTES
		)
		and (
			RenderingServer.mesh_surface_get_format_offset(format, VERTICES, Mesh.ARRAY_COLOR)
			== COLOR_OFFSET
		)
		and (
			RenderingServer.mesh_surface_get_format_offset(format, VERTICES, Mesh.ARRAY_CUSTOM0)
			== CUSTOM_OFFSET
		)
	)


## Encodes [param bolt] into [param positions] and [param attributes], which must have the
## sizes [constant VERTEX_BUFFER_BYTES] and [constant ATTRIBUTE_BUFFER_BYTES]. Every vertex
## past the bolt's last point gets width 0.
static func encode(
	bolt: TimeArcBolt, positions: PackedByteArray, attributes: PackedByteArray
) -> void:
	var points: PackedVector3Array = bolt.points
	var widths: PackedFloat32Array = bolt.widths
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
			for twin: int in 2:
				var at: int = (i * 2 + twin) * POSITION_BYTES
				positions.encode_float(at, p.x)
				positions.encode_float(at + 4, p.y)
				positions.encode_float(at + 8, p.z)
				at = (i * 2 + twin) * ATTRIBUTE_BYTES
				attributes.encode_u32(at + COLOR_OFFSET, packed)
				attributes.encode_float(at + CUSTOM_OFFSET, t.x)
				attributes.encode_float(at + CUSTOM_OFFSET + 4, t.y)
				attributes.encode_float(at + CUSTOM_OFFSET + 8, t.z)
				attributes.encode_float(at + CUSTOM_OFFSET + 12, w)
	for vertex: int in range(bolt.point_count * 2, VERTICES):
		attributes.encode_float(vertex * ATTRIBUTE_BYTES + CUSTOM_OFFSET + 12, 0.0)


## Position of vertex [param vertex] in [param positions].
static func decode_position(positions: PackedByteArray, vertex: int) -> Vector3:
	var at: int = vertex * POSITION_BYTES
	return Vector3(
		positions.decode_float(at), positions.decode_float(at + 4), positions.decode_float(at + 8)
	)


## Tangent (xyz) and width (w) of vertex [param vertex] in [param attributes].
static func decode_custom(attributes: PackedByteArray, vertex: int) -> Vector4:
	var at: int = vertex * ATTRIBUTE_BYTES + CUSTOM_OFFSET
	return Vector4(
		attributes.decode_float(at),
		attributes.decode_float(at + 4),
		attributes.decode_float(at + 8),
		attributes.decode_float(at + 12)
	)


## Packed strand values of vertex [param vertex] in [param attributes].
static func decode_strand(attributes: PackedByteArray, vertex: int) -> int:
	return attributes.decode_u32(vertex * ATTRIBUTE_BYTES + COLOR_OFFSET)


## The 8-bit colour of a strand as one little-endian integer: intensity in the red byte, the
## random value in green and the kind in blue (kind 3 = 255).
static func pack_strand(intensity: float, random: float, kind: int) -> int:
	return (
		clampi(roundi(intensity * 255.0), 0, 255)
		| (clampi(roundi(random * 255.0), 0, 255) << 8)
		| (clampi(kind * 85, 0, 255) << 16)
		| (255 << 24)
	)
