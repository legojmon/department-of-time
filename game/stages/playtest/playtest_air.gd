class_name PlaytestAir
extends RefCounted
## What fills a hall between its walls: hanging factory lamps that leave the roof dark and
## pour pools on the floor, the beams and ducts above them, the dust that hangs in their
## light, and the film the whole picture is printed on. Static builders, called once.

## Dust in the lamps' light; [PlaytestThings] holds it still while time moves.
const DUST_GROUP: StringName = &"playtest_dust"
const SHADE_RADIUS: float = 0.42
## Light that reaches a surface by way of others: its mean, how much more of it comes up off
## the floor than down from the roof, and how much more from one end than from the other.
const BOUNCE_MEAN: float = 0.2
const BOUNCE_UP: float = 0.13
const BOUNCE_SIDE: float = 0.12
const BOUNCE_FROM: Vector3 = Vector3(0.78, 0.0, 0.62)
const FILM_SHADER: Shader = preload("res://stages/playtest/materials/film.gdshader")


## Hangs one enamel lamp per entry of [param spots]: x, height, z and energy. Energy 0 is a
## lamp that has gone out and nobody replaced. Every lit one is a spot in
## [constant PlaytestDressing.SPOT_GROUP].
static func lamps(parent: Node3D, ceiling: float, spots: Array[Vector4], angle: float) -> void:
	var shade: ArrayMesh = _shade_mesh()
	var enamel: StandardMaterial3D = PlaytestKit.plain_material(Color(0.045, 0.046, 0.046), 0.32)
	var lining: StandardMaterial3D = PlaytestKit.plain_material(Color(0.8, 0.8, 0.79), 0.5)
	var steel: StandardMaterial3D = PlaytestKit.plain_material(PlaytestTone.DARK_STEEL, 0.5, 0.6)
	for entry: Vector4 in spots:
		var hanger: Node3D = Node3D.new()
		hanger.name = "HangingLamp"
		hanger.position = Vector3(entry.x, entry.y, entry.z)
		parent.add_child(hanger)
		var body: MeshInstance3D = PlaytestKit.mesh_instance(hanger, "Shade", shade, null)
		body.set_surface_override_material(0, enamel)
		body.set_surface_override_material(1, lining)
		# The lamp shines out of its shade; the shade must not black it out.
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		PlaytestKit.cylinder(hanger, "Gear", Vector3(0, 0.4, 0), 0.09, 0.3, steel, 0, 16)
		var drop: float = ceiling - entry.y - 0.5
		PlaytestKit.cylinder(
			hanger, "Rod", Vector3(0, 0.5 + drop * 0.5, 0), 0.014, drop, steel, 0, 8
		)
		var lit: bool = entry.w > 0.0
		var bulb: Material = PlaytestKit.plain_material(Color(0.3, 0.3, 0.3), 0.2)
		if lit:
			bulb = PlaytestKit.emissive_material(PlaytestTone.LAMP, 5.0)
		PlaytestKit.cylinder(hanger, "Bulb", Vector3(0, 0.03, 0), 0.2, 0.02, bulb, 0, 24)
		if not lit:
			continue
		var spot: SpotLight3D = SpotLight3D.new()
		spot.name = "Spot"
		spot.position = Vector3(entry.x, entry.y - 0.02, entry.z)
		spot.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		spot.light_color = PlaytestTone.LAMP
		spot.light_energy = entry.w
		spot.light_size = 0.12
		spot.spot_range = entry.y + 5.0
		spot.spot_angle = angle
		spot.spot_angle_attenuation = 0.55
		spot.spot_attenuation = 0.7
		spot.shadow_enabled = true
		spot.light_volumetric_fog_energy = 1.4
		spot.add_to_group(PlaytestDressing.SPOT_GROUP)
		parent.add_child(spot)
		_dust(parent, spot)


## Steel under the ceiling of a hall [param half] wide and long: beams across, one round duct
## and a cable tray along. Seen only as shapes against the little light that gets up there.
static func roof(parent: Node3D, half: Vector2, ceiling: float, duct_x: float) -> void:
	var steel: StandardMaterial3D = PlaytestKit.plain_material(Color(0.13, 0.13, 0.13), 0.55, 0.3)
	var zinc: StandardMaterial3D = PlaytestKit.plain_material(Color(0.34, 0.34, 0.34), 0.42, 0.7)
	var count: int = maxi(3, roundi(half.y * 2.0 / 3.4))
	for index: int in count:
		var z: float = lerpf(-half.y + 1.2, half.y - 1.2, index / float(count - 1))
		for part: Vector3 in [
			Vector3(0.04, 0.42, 0.0), Vector3(0.24, 0.035, 0.2), Vector3(0.24, 0.035, -0.2)
		]:
			PlaytestKit.box(
				parent,
				"Beam",
				Vector3(0.0, ceiling - 0.24 + part.z, z),
				Vector3(half.x * 2.0, part.y, part.x),
				steel,
				PlaytestKit.NO_COLLISION
			)
	var length: float = half.y * 2.0
	var duct: MeshInstance3D = PlaytestKit.cylinder(
		parent, "Duct", Vector3(duct_x, ceiling - 0.95, 0.0), 0.36, length, zinc, 0, 28
	)
	duct.rotation.x = PI * 0.5
	for index: int in int(length / 1.9):
		var flange: MeshInstance3D = PlaytestKit.cylinder(
			parent,
			"Flange",
			Vector3(duct_x, ceiling - 0.95, -half.y + 0.9 + index * 1.9),
			0.395,
			0.05,
			zinc,
			0,
			28
		)
		flange.rotation.x = PI * 0.5
	PlaytestKit.box(
		parent,
		"CableTray",
		Vector3(-duct_x * 0.72, ceiling - 0.62, 0.0),
		Vector3(0.36, 0.07, length),
		steel,
		PlaytestKit.NO_COLLISION
	)


## The bounced light of a hall as a sky nobody sees. The lit floor sends it up and the dark
## roof sends none down, and it is stronger from one side, so that two walls that meet in a
## corner never have the same grey.
static func bounce() -> Sky:
	var picture: Image = Image.create_empty(64, 32, false, Image.FORMAT_RGBF)
	for y: int in 32:
		var polar: float = PI * (y + 0.5) / 32.0
		for x: int in 64:
			var turn: float = TAU * (x + 0.5) / 64.0 - PI
			var way: Vector3 = Vector3(sin(turn) * sin(polar), cos(polar), -cos(turn) * sin(polar))
			var light: float = BOUNCE_MEAN - way.y * BOUNCE_UP + way.dot(BOUNCE_FROM) * BOUNCE_SIDE
			picture.set_pixel(x, y, Color(light, light, light) * PlaytestTone.LAMP)
	var material: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
	material.panorama = ImageTexture.create_from_image(picture)
	var sky: Sky = Sky.new()
	sky.sky_material = material
	# No smaller: the engine reads eight steps of roughness, and a smaller picture has fewer.
	# The missing ones, which light every wall, would be whatever was left in memory.
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	return sky


## Prints the picture on film, under the display.
static func film(room: Node3D) -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Film"
	layer.layer = 1
	var sheet: ColorRect = ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = FILM_SHADER
	sheet.material = material
	layer.add_child(sheet)
	room.add_child(layer)


static func _dust(parent: Node3D, spot: SpotLight3D) -> void:
	var dust: GPUParticles3D = GPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 90
	dust.lifetime = 16.0
	dust.preprocess = 16.0
	dust.fixed_fps = 30
	dust.position = spot.position - Vector3.UP * spot.position.y * 0.55
	var reach: float = spot.position.y * tan(deg_to_rad(spot.spot_angle)) * 0.42
	var half_height: float = spot.position.y * 0.45
	dust.visibility_aabb = AABB(
		Vector3(-reach, -half_height, -reach), Vector3(reach, half_height, reach) * 2.0
	)
	var process: ParticleProcessMaterial = ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(reach, half_height, reach)
	process.gravity = Vector3(0.0, -0.004, 0.0)
	process.initial_velocity_min = 0.01
	process.initial_velocity_max = 0.05
	process.spread = 180.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.12
	process.turbulence_noise_scale = 2.2
	process.turbulence_influence_min = 0.02
	process.turbulence_influence_max = 0.06
	process.scale_min = 0.5
	process.scale_max = 1.6
	var life: Gradient = Gradient.new()
	life.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	life.colors = PackedColorArray(
		[Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)]
	)
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = life
	process.color_ramp = ramp
	dust.process_material = process
	var speck: QuadMesh = QuadMesh.new()
	speck.size = Vector2(0.011, 0.011)
	speck.material = _speck_material()
	dust.draw_pass_1 = speck
	dust.add_to_group(DUST_GROUP)
	parent.add_child(dust)


static func _speck_material() -> StandardMaterial3D:
	var round_dot: GradientTexture2D = GradientTexture2D.new()
	round_dot.width = 32
	round_dot.height = 32
	round_dot.fill = GradientTexture2D.FILL_RADIAL
	round_dot.fill_from = Vector2(0.5, 0.5)
	round_dot.fill_to = Vector2(1.0, 0.5)
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	round_dot.gradient = fade
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.34)
	material.albedo_texture = round_dot
	# Specks right in front of the eye would be blurs the size of coins.
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 0.35
	material.distance_fade_max_distance = 1.3
	return material


## A spun enamel shade: surface 0 is the outside, surface 1 the white lining.
static func _shade_mesh() -> ArrayMesh:
	var profile: PackedVector2Array = [
		Vector2(0.07, 0.3),
		Vector2(0.1, 0.25),
		Vector2(0.16, 0.22),
		Vector2(0.27, 0.16),
		Vector2(0.36, 0.07),
		Vector2(SHADE_RADIUS, 0.0),
		Vector2(SHADE_RADIUS, -0.03),
	]
	var mesh: ArrayMesh = ArrayMesh.new()
	const SIDES: int = 32
	for inside: bool in [false, true]:
		var tool: SurfaceTool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ring: int in profile.size() - 1:
			for side: int in SIDES:
				var a: Vector3 = _spun(profile[ring], side, SIDES, inside)
				var b: Vector3 = _spun(profile[ring], side + 1, SIDES, inside)
				var c: Vector3 = _spun(profile[ring + 1], side, SIDES, inside)
				var d: Vector3 = _spun(profile[ring + 1], side + 1, SIDES, inside)
				for corner: Vector3 in [a, c, b, b, c, d] if inside else [a, b, c, b, d, c]:
					tool.add_vertex(corner)
		tool.index()
		tool.generate_normals()
		tool.commit(mesh)
	return mesh


static func _spun(point: Vector2, side: int, sides: int, inside: bool) -> Vector3:
	var angle: float = TAU * (side % sides) / sides
	var radius: float = point.x - (0.006 if inside else 0.0)
	return Vector3(cos(angle) * radius, point.y, sin(angle) * radius)
