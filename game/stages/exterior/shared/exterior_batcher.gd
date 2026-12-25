class_name ExteriorBatcher
extends RefCounted
## Collects placements of kit pieces and turns them into as few draws as possible.
##
## Pieces added with [method add] are grouped by piece name and by a square chunk of the
## ground, and each group becomes one [MultiMeshInstance3D] (so a chunk outside the view is
## culled as a whole). Pieces added with [method add_single] become one [MeshInstance3D]
## each, which keeps Godot's automatic mesh LOD and allows a visibility range per piece.

## Side of a chunk in metres.
var chunk_size: float = 64.0

var _groups: Dictionary[String, Array] = {}
var _singles: Array[ExteriorRecords.Placement] = []
var _instances: int = 0


## Queues one instance of [param piece] for instanced drawing.
func add(piece: StringName, xform: Transform3D) -> void:
	var cell: Vector2i = Vector2i(
		floori(xform.origin.x / chunk_size), floori(xform.origin.z / chunk_size)
	)
	var key: String = "%s|%d|%d" % [piece, cell.x, cell.y]
	if not _groups.has(key):
		var empty: Array[Transform3D] = []
		_groups[key] = empty
	_groups[key].append(xform)
	_instances += 1


## Queues one piece drawn on its own. It is shown between [param near] and [param far]
## metres from the camera (0 = no limit); [param mirrored] asks for a reflection twin.
func add_single(
	piece: StringName,
	xform: Transform3D,
	near: float = 0.0,
	far: float = 0.0,
	mirrored: bool = true
) -> ExteriorRecords.Placement:
	var single: ExteriorRecords.Placement = ExteriorRecords.Placement.new(piece, xform)
	single.near = near
	single.far = far
	single.mirrored = mirrored
	_singles.append(single)
	return single


## Transforms queued with [method add] for [param piece], in every chunk.
func transforms_of(piece: StringName) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for key: String in _groups:
		if key.get_slice("|", 0) == String(piece):
			out.append_array(_groups[key])
	return out


## Instances queued with [method add].
func instance_count() -> int:
	return _instances


## Pieces queued with [method add_single].
func single_count() -> int:
	return _singles.size()


## Number of nodes [method build] creates under [code]parent[/code] (one draw each at most).
func draw_count() -> int:
	return _groups.size() + _singles.size()


## Triangles queued that are shown to a camera at [param eye]: of a piece with a near and a far
## copy only the one in range counts. Nothing is taken off for what lies outside the view.
func triangle_count_from(kit: ExteriorKit, eye: Vector3) -> int:
	var total: int = 0
	for key: String in _groups:
		total += kit.triangle_count(StringName(key.get_slice("|", 0))) * _groups[key].size()
	for single: ExteriorRecords.Placement in _singles:
		var away: float = single.xform.origin.distance_to(eye)
		if away >= single.near and (single.far <= 0.0 or away < single.far):
			total += kit.triangle_count(single.piece)
	return total


## Triangles of everything queued, near and far copies alike.
func triangle_count(kit: ExteriorKit) -> int:
	var total: int = 0
	for key: String in _groups:
		total += kit.triangle_count(StringName(key.get_slice("|", 0))) * _groups[key].size()
	for single: ExteriorRecords.Placement in _singles:
		total += kit.triangle_count(single.piece)
	return total


## Creates the nodes under [param parent]. When [param mirror_parent] is given, a twin of
## every instanced group and of every single piece that asked for one is added under it with
## [param mirror_material] (the parent is expected to flip the Y axis).
func build(
	parent: Node3D,
	kit: ExteriorKit,
	material: Material,
	mirror_parent: Node3D = null,
	mirror_material: Material = null
) -> void:
	for key: String in _groups:
		var piece: StringName = StringName(key.get_slice("|", 0))
		var source: Mesh = kit.mesh(piece)
		if source == null:
			continue
		var xforms: Array[Transform3D] = _groups[key]
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = source
		multimesh.instance_count = xforms.size()
		for index: int in xforms.size():
			multimesh.set_instance_transform(index, xforms[index])
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.name = key.replace("|", "_")
		node.multimesh = multimesh
		node.material_override = material
		parent.add_child(node)
		if mirror_parent != null:
			var twin: MultiMeshInstance3D = MultiMeshInstance3D.new()
			twin.name = node.name
			twin.multimesh = multimesh
			twin.material_override = mirror_material
			twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mirror_parent.add_child(twin)
	for index: int in _singles.size():
		var single: ExteriorRecords.Placement = _singles[index]
		var source: Mesh = kit.mesh(single.piece)
		if source == null:
			continue
		var node: MeshInstance3D = _single_node(single, source, material)
		node.name = "%s_%d" % [single.piece, index]
		if not single.casts_shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
		if mirror_parent != null and single.mirrored:
			# A reflection is wanted at every distance, so the twin ignores the near limit.
			var twin: MeshInstance3D = _single_node(single, source, mirror_material)
			twin.name = node.name
			twin.visibility_range_begin = 0.0
			twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mirror_parent.add_child(twin)


func _single_node(
	single: ExteriorRecords.Placement, source: Mesh, material: Material
) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = source
	node.transform = single.xform
	node.material_override = material
	node.visibility_range_begin = single.near
	node.visibility_range_end = single.far
	if node.visibility_range_begin > 0.0:
		node.visibility_range_begin_margin = 1.0
	if node.visibility_range_end > 0.0:
		node.visibility_range_end_margin = 1.0
	return node
