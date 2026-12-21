class_name SurfaceSkyline
extends RefCounted
## The city beyond the walkable street: silhouettes of blocks, apartment slabs and towers out
## to a few kilometres, and the ridges around the basin. One [MultiMesh] of unit boxes and one
## strip mesh, both unshaded with their own haze (see [code]exterior_skyline.gdshader[/code]).

const SHADER: String = "res://stages/exterior/shaders/exterior_skyline.gdshader"
## Upper bound on the number of boxes, checked by the tests.
const MAX_BOXES: int = 1800


## Transforms of the unit boxes (scaled to each building's size, standing on Y = 0).
static func boxes(seed_value: int = 1647) -> Array[Transform3D]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[Transform3D] = []
	var line: float = SurfacePlan.BUILDING_LINE
	# The avenue's fronts east of the detailed kit, all the way into the haze.
	for side_sign: float in [-1.0, 1.0]:
		var x: float = 194.0 if side_sign < 0.0 else 174.0
		while x < 1900.0:
			var width: float = rng.randf_range(10.0, 26.0)
			var height: float = rng.randf_range(9.0, 30.0) + (36.0 if rng.randf() < 0.08 else 0.0)
			_box(
				out,
				Vector3(x + width * 0.5, 0.0, side_sign * (line + 7.0)),
				Vector3(width, height, 14.0)
			)
			x += width + (0.0 if rng.randf() < 0.85 else rng.randf_range(8.0, 16.0))
	# Blocks behind the fronts on both sides.
	for side_sign: float in [-1.0, 1.0]:
		var z: float = line + 20.0
		while z < 420.0:
			var x: float = -520.0
			while x < 620.0:
				var width: float = rng.randf_range(12.0, 30.0)
				var keep: bool = rng.randf() < 0.82 and not _reserved(x, x + width, z)
				if keep:
					var height: float = rng.randf_range(7.0, 21.0)
					if rng.randf() < 0.07:
						height += rng.randf_range(18.0, 44.0)
					_box(
						out,
						Vector3(x + width * 0.5, 0.0, side_sign * (z + 8.0)),
						Vector3(width, height, 16.0)
					)
				x += width + (2.0 if rng.randf() < 0.8 else 12.0)
			z += 26.0 if rng.randf() < 0.7 else 38.0
	# Estates of identical apartment slabs, far out in every direction.
	for _cluster: int in 46:
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(430.0, 2400.0)
		var centre: Vector3 = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		if absf(centre.z) < 60.0:
			continue
		var turn: float = (0.0 if rng.randf() < 0.7 else PI * 0.5) + rng.randf_range(-0.12, 0.12)
		var size: Vector3 = Vector3(rng.randf_range(52.0, 84.0), rng.randf_range(34.0, 52.0), 13.0)
		var rows: int = rng.randi_range(3, 7)
		for row: int in rows:
			for column: int in rng.randi_range(1, 2):
				var local: Vector3 = Vector3(
					column * (size.x + 18.0), 0.0, (row - rows * 0.5) * 46.0
				)
				_box(out, centre + Basis(Vector3.UP, turn) * local, size, turn)
	# A few tall towers.
	for _tower: int in 9:
		var angle: float = rng.randf_range(-0.9, 0.9) + (0.0 if rng.randf() < 0.7 else PI)
		var radius: float = rng.randf_range(600.0, 1900.0)
		var size: Vector3 = Vector3(rng.randf_range(24.0, 36.0), rng.randf_range(80.0, 150.0), 26.0)
		_box(out, Vector3(cos(angle) * radius, 0.0, sin(angle) * radius + 140.0), size)
	return out


## The multimesh node for [param xforms].
static func node(xforms: Array[Transform3D], material: Material) -> MultiMeshInstance3D:
	var unit: BoxMesh = BoxMesh.new()
	unit.size = Vector3.ONE
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = unit
	multimesh.instance_count = xforms.size()
	for index: int in xforms.size():
		multimesh.set_instance_transform(index, xforms[index])
	var out: MultiMeshInstance3D = MultiMeshInstance3D.new()
	out.name = "Skyline"
	out.multimesh = multimesh
	out.material_override = material
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Two rings of hills around the basin.
static func ridges(material: Material, seed_value: int = 1647) -> MeshInstance3D:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Vector3 in [Vector3(2600.0, 150.0, 330.0), Vector3(4200.0, 260.0, 620.0)]:
		var steps: int = 160
		for step: int in steps:
			var a0: float = TAU * step / steps
			var a1: float = TAU * (step + 1) / steps
			var h0: float = _ridge_height(noise, a0, ring)
			var h1: float = _ridge_height(noise, a1, ring)
			var p0: Vector3 = Vector3(cos(a0), 0.0, sin(a0)) * ring.x
			var p1: Vector3 = Vector3(cos(a1), 0.0, sin(a1)) * ring.x
			var inward: Vector3 = -(p0 + p1).normalized()
			var corners: Array[Vector3] = [
				p0 + Vector3(0.0, -30.0, 0.0),
				p1 + Vector3(0.0, -30.0, 0.0),
				p1 + Vector3(0.0, h1, 0.0),
				p0 + Vector3(0.0, h0, 0.0)
			]
			# Seen from inside the ring: wind so the inner side is the front.
			corners.reverse()
			ExteriorKit.add_quad(tool, corners, inward, Color.WHITE)
	var out: MeshInstance3D = MeshInstance3D.new()
	out.name = "Ridges"
	out.mesh = tool.commit()
	out.material_override = material
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


static func _ridge_height(noise: FastNoiseLite, angle: float, ring: Vector3) -> float:
	var n: float = noise.get_noise_2d(cos(angle) * 1.7 + ring.x * 0.01, sin(angle) * 1.7)
	return lerpf(ring.y, ring.z, clampf(n * 0.9 + 0.5, 0.0, 1.0))


static func _box(out: Array[Transform3D], foot: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var basis: Basis = Basis(Vector3.UP, yaw).scaled_local(size)
	out.append(Transform3D(basis, foot + Vector3(0.0, size.y * 0.5, 0.0)))


## True where the detailed kit or a carriageway already occupies the strip.
static func _reserved(x0: float, x1: float, z: float) -> bool:
	var side: Vector2 = SurfacePlan.CROSS_STREET
	var tram: Vector2 = SurfacePlan.TRAM_STREET
	if x1 > side.x - 18.0 and x0 < side.y + 18.0 and z < 92.0:
		return true
	if x1 > side.x and x0 < side.y:
		return true
	if x1 > tram.x - 44.0 and x0 < tram.y + 2.0 and z < 120.0:
		return true
	return x1 > tram.x and x0 < tram.y
