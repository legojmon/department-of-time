class_name SurfaceGround
extends RefCounted
## Builds what is underfoot on the frozen street: the wet road, the raised pavements, the
## tram track and the collision for all of it.

const ROAD_SHADER: String = "res://stages/exterior/shaders/exterior_road.gdshader"
const _EXTENT: float = 1400.0
const _PAVING: Color = Color(0.5, 0.72, 0.0, 0.5)
const _KERB: Color = Color(0.62, 0.6, 0.0, 0.6)
const _RAIL: Color = Color(0.6, 0.25, 0.45, 0.2)
const _WIRE: Color = Color(0.06, 0.6, 0.2, 0.0)


## The see-through wet road (one large quad at Y = 0).
static func road(shared: Dictionary) -> MeshInstance3D:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(_EXTENT, _EXTENT)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(ROAD_SHADER) as Shader
	material.render_priority = -20
	material.set_shader_parameter(&"noise_tex", load(ExteriorKit.NOISE_TEXTURE))
	material.set_shader_parameter(&"detail_tex", load(ExteriorKit.DETAIL_TEXTURE))
	material.set_shader_parameter(&"detail_mean", ExteriorKit.DETAIL_MEAN)
	material.set_shader_parameter(&"sun_noise", load(ExteriorKit.NOISE_TEXTURE))
	material.set_shader_parameter(&"avenue_half_width", SurfacePlan.AVENUE_HALF_WIDTH)
	material.set_shader_parameter(&"lane_width", SurfacePlan.LANE_WIDTH)
	material.set_shader_parameter(
		&"crossings",
		[
			SurfacePlan.CROSSING_MAIN,
			SurfacePlan.CROSSING_SIDE_NORTH,
			SurfacePlan.CROSSING_SIDE_SOUTH,
			Vector4.ZERO
		]
	)
	var main: Vector4 = SurfacePlan.CROSSING_MAIN
	var side: Vector2 = SurfacePlan.CROSS_STREET
	var tram: Vector2 = SurfacePlan.TRAM_STREET
	material.set_shader_parameter(
		&"line_gaps",
		[
			Vector2(main.x - main.z - 2.0, main.x + main.z + 2.0),
			Vector2(side.x - 3.4, side.y + 3.4),
			Vector2(tram.x - 400.0, tram.y + 1.5),
			Vector2(SurfacePlan.WALK_EAST + 1.0, SurfacePlan.WALK_EAST + 26.0)
		]
	)
	material.set_shader_parameter(
		&"side_streets",
		[Vector2((side.x + side.y) * 0.5, 7.0), Vector2((tram.x + tram.y) * 0.5, 8.0)]
	)
	for key: StringName in shared:
		material.set_shader_parameter(key, shared[key])
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Road"
	node.mesh = plane
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Pavements, kerbstones, the tram rails and the overhead wire as one mesh.
static func pavements(material: Material) -> MeshInstance3D:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kerb: float = SurfacePlan.KERB_HEIGHT
	for block: Rect2 in SurfacePlan.blocks():
		var centre: Vector2 = block.get_center()
		ExteriorKit.add_box(
			tool,
			Vector3(centre.x, kerb * 0.5, centre.y),
			Vector3(block.size.x, kerb, block.size.y),
			_PAVING
		)
		# Kerbstones: a lighter band, a few millimetres proud so it never z-fights.
		var inset: Rect2 = block.grow(-0.14)
		for edge: Rect2 in [
			Rect2(block.position.x, block.position.y, block.size.x, 0.28),
			Rect2(block.position.x, block.end.y - 0.28, block.size.x, 0.28),
			Rect2(block.position.x, block.position.y, 0.28, block.size.y),
			Rect2(block.end.x - 0.28, block.position.y, 0.28, block.size.y)
		]:
			var mid: Vector2 = edge.get_center().clamp(inset.position, inset.end)
			ExteriorKit.add_box(
				tool,
				Vector3(mid.x, kerb * 0.5 + 0.003, mid.y),
				Vector3(edge.size.x + 0.005, kerb + 0.006, edge.size.y + 0.005),
				_KERB
			)
	var tram_x: float = (SurfacePlan.TRAM_STREET.x + SurfacePlan.TRAM_STREET.y) * 0.5
	for offset: float in [-0.72, 0.72]:
		ExteriorKit.add_box(
			tool, Vector3(tram_x + offset, 0.008, 0.0), Vector3(0.07, 0.016, _EXTENT), _RAIL
		)
	ExteriorKit.add_box(tool, Vector3(tram_x, 5.0, 0.0), Vector3(0.03, 0.03, _EXTENT), _WIRE)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Pavements"
	node.mesh = tool.commit()
	node.material_override = material
	return node


## Static collision for the ground and every solid in [param solids] (centre, size, yaw).
static func collision(solids: Array[Dictionary]) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	var floor_shape: BoxShape3D = BoxShape3D.new()
	floor_shape.size = Vector3(_EXTENT, 2.0, _EXTENT)
	_add_shape(body, floor_shape, Transform3D(Basis.IDENTITY, Vector3(0.0, -1.0, 0.0)))
	var kerb: float = SurfacePlan.KERB_HEIGHT
	for block: Rect2 in SurfacePlan.blocks():
		# A slab with sloped sides, so the kerb can be walked up without a step.
		var wide: Rect2 = block.grow(0.4)
		var points: PackedVector3Array = PackedVector3Array()
		for corner: Vector2 in [
			wide.position,
			Vector2(wide.end.x, wide.position.y),
			wide.end,
			Vector2(wide.position.x, wide.end.y)
		]:
			points.append(Vector3(corner.x, 0.0, corner.y))
		for corner: Vector2 in [
			block.position,
			Vector2(block.end.x, block.position.y),
			block.end,
			Vector2(block.position.x, block.end.y)
		]:
			points.append(Vector3(corner.x, kerb, corner.y))
		var slab: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		slab.points = points
		_add_shape(body, slab, Transform3D.IDENTITY)
	for solid: Dictionary in solids:
		var centre: Vector3 = solid[&"centre"]
		var yaw: float = solid.get(&"yaw", 0.0)
		var where: Transform3D = Transform3D(Basis(Vector3.UP, yaw), centre)
		if solid.has(&"radius"):
			var post: CylinderShape3D = CylinderShape3D.new()
			post.radius = solid[&"radius"]
			post.height = solid[&"height"]
			_add_shape(body, post, where)
		else:
			var box: BoxShape3D = BoxShape3D.new()
			box.size = solid[&"size"]
			_add_shape(body, box, where)
	return body


static func _add_shape(body: StaticBody3D, shape: Shape3D, where: Transform3D) -> void:
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = shape
	node.transform = where
	body.add_child(node)
