class_name TitleSplash
## The shape of a splash caught in mid-air: a thin flared crown with uneven points and a few
## droplets thrown clear of it. About 5 cm across.

const POINTS: int = 11
const AROUND: int = 44
## Radius and height of the wall, foot to lip.
const WALL: Array[Vector2] = [
	Vector2(0.011, 0.0), Vector2(0.0125, 0.004), Vector2(0.0145, 0.010), Vector2(0.018, 0.017)
]


## Builds the mesh; [param random] decides how uneven it is.
static func crown(random: RandomNumberGenerator) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	var tips: PackedFloat32Array = []
	for index: int in POINTS:
		tips.append(random.randf_range(0.35, 1.0))
	var rings: Array[PackedVector3Array] = []
	for level: int in WALL.size():
		var ring: PackedVector3Array = []
		for step: int in AROUND:
			var turn: float = TAU * step / AROUND
			var place: float = float(step) / AROUND * POINTS
			var tip: float = tips[int(place) % POINTS]
			var rise: float = pow(absf(sin(PI * place)), 3.0) * tip * float(level) / 3.0
			var out: float = WALL[level].x + rise * 0.007
			ring.append(Vector3(cos(turn) * out, WALL[level].y + rise * 0.013, sin(turn) * out))
		rings.append(ring)
	for level: int in WALL.size() - 1:
		for step: int in AROUND:
			var after: int = (step + 1) % AROUND
			for corner: Vector3 in [
				rings[level][step],
				rings[level + 1][step],
				rings[level + 1][after],
				rings[level][step],
				rings[level + 1][after],
				rings[level][after]
			]:
				tool.add_vertex(corner)
	for index: int in 7:
		var turn: float = random.randf() * TAU
		var out: float = random.randf_range(0.016, 0.034)
		var at: Vector3 = Vector3(
			cos(turn) * out, random.randf_range(0.022, 0.046), sin(turn) * out
		)
		_bead(tool, at, random.randf_range(0.0010, 0.0024))
	tool.index()
	tool.generate_normals()
	return tool.commit()


static func _bead(tool: SurfaceTool, at: Vector3, radius: float) -> void:
	var rows: int = 4
	var columns: int = 6
	for row: int in rows:
		for column: int in columns:
			var a: Vector3 = _on_ball(row, column, rows, columns) * radius + at
			var b: Vector3 = _on_ball(row + 1, column, rows, columns) * radius + at
			var c: Vector3 = _on_ball(row + 1, column + 1, rows, columns) * radius + at
			var d: Vector3 = _on_ball(row, column + 1, rows, columns) * radius + at
			for corner: Vector3 in [a, b, c, a, c, d]:
				tool.add_vertex(corner)


static func _on_ball(row: int, column: int, rows: int, columns: int) -> Vector3:
	var down: float = PI * row / rows
	var turn: float = TAU * (column % columns) / columns
	return Vector3(sin(down) * cos(turn), cos(down), sin(down) * sin(turn))
