class_name T01ModelBuilder
## Builds the T-01 portable transfer unit from procedural parts (docs/design/12 section 1):
## a machined gunmetal receiver in a ribbed porcelain sleeve, brass bands and fittings, two
## upright glass vials on a brass saddle (past left, future right), a rotor between them, a
## tilted rear dial with a needle, two emitter rails in porcelain insulators ending in cut
## crystals held by brass claws, a bakelite grip with a trigger and guard, and an opening
## lever.
##
## Model space: metres, the receiver's axis along -Z (forward) at y = 0, +X right, +Y up.
## Static parts are merged into one mesh per material ([class MeshKit.Batch]); moving parts
## stay separate nodes of the returned [T01Model]. Meshes are built once and shared between
## every model of the same variant.

## Lathe axis (+Y) turned to point forward (-Z).
const FORWARD: Basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
## Profiles drawn in the YZ plane (2D x = model z, 2D y = model y) extruded across X.
const SIDE_ON: Basis = Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
## X offsets of the past (left) and future (right) halves: vials and rails.
const SIDE_X: PackedFloat32Array = [-1.0, 1.0]
const VIAL_X: float = 0.026
const VIAL_Z: float = -0.006
const VIAL_BASE_Y: float = 0.046
const RAIL_X: float = 0.0245
const RAIL_Y: float = -0.003
const CRYSTAL_FORWARD: float = 0.318
const ROTOR_CENTRE: Vector3 = Vector3(0.0, 0.066, VIAL_Z)
const DIAL_CENTRE: Vector3 = Vector3(0.0, 0.005, 0.125)
## The dial sits on the receiver's rear face, tilted up towards the eye.
const DIAL_TILT: float = 0.36
const TRIGGER_PIVOT: Vector3 = Vector3(0.0, -0.028, -0.008)
## Needle angle at rest, measured clockwise from twelve o'clock as the player sees the dial.
const NEEDLE_REST: float = -125.0 * PI / 180.0

static var _static_meshes: Dictionary[bool, ArrayMesh] = {}
static var _part_meshes: Dictionary[StringName, Mesh] = {}


## A new T-01 model. [param view_model] selects the first-person materials and adds the
## gloved hand, sleeve and tip lights; otherwise it is the plain world copy.
static func build(view_model: bool) -> T01Model:
	var model: T01Model = T01Model.new()
	model.name = "T01Model"
	var static_part: MeshInstance3D = MeshInstance3D.new()
	static_part.name = "Static"
	static_part.mesh = _static_mesh(view_model)
	model.add_child(static_part)
	for side: int in 2:
		_add_vial_liquid(model, side, view_model)
		_add_crystal(model, side, view_model)
	_add_rotor(model, view_model)
	_add_needle(model, view_model)
	_add_trigger(model, view_model)
	return model


## Every [GeometryInstance3D] under [param root] gets render [param layers] and
## [param shadows].
static func apply_layers(
	root: Node, layers: int, shadows: GeometryInstance3D.ShadowCastingSetting
) -> void:
	var nodes: Array[Node] = root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		nodes.append(root)
	for found: Node in nodes:
		var geometry: GeometryInstance3D = found as GeometryInstance3D
		geometry.layers = layers
		geometry.cast_shadow = shadows


static func _static_mesh(view_model: bool) -> ArrayMesh:
	var cached: ArrayMesh = _static_meshes.get(view_model, null)
	if cached != null:
		return cached
	var batch: MeshKit.Batch = MeshKit.Batch.new()
	T01ShellBuilder.add_receiver(batch, view_model)
	T01ShellBuilder.add_saddle_and_vials(batch, view_model)
	T01ShellBuilder.add_rotor_housing(batch, view_model)
	T01ShellBuilder.add_dial(batch, view_model)
	T01ShellBuilder.add_rails(batch, view_model)
	T01ShellBuilder.add_grip(batch, view_model)
	T01ShellBuilder.add_lever_and_plate(batch, view_model)
	if view_model:
		T01HandsBuilder.add_right_hand(batch)
	var merged: ArrayMesh = batch.commit()
	_static_meshes[view_model] = merged
	return merged


## The shared material of [param kind] for the view model or the world copy.
static func material(kind: T01Materials.Kind, view_model: bool) -> StandardMaterial3D:
	return T01Materials.get_material(kind, view_model)


## A lathe mesh built once per [param key].
static func lathe_part(
	key: StringName, profile: PackedVector2Array, segments: int, faceted: bool = false
) -> Mesh:
	var cached: Mesh = _part_meshes.get(key, null)
	if cached == null:
		cached = MeshKit.lathe(profile, segments, faceted)
		_part_meshes[key] = cached
	return cached


## Shared unit primitives: a sphere of diameter 1, a box of side 1, a cylinder of
## diameter 1 and height 1 centred on the origin.
static func unit(shape: StringName) -> Mesh:
	var cached: Mesh = _part_meshes.get(shape, null)
	if cached != null:
		return cached
	match shape:
		&"sphere":
			var sphere: SphereMesh = SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 24
			sphere.rings = 12
			cached = sphere
		&"cylinder":
			var cylinder: CylinderMesh = CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 16
			cylinder.rings = 1
			cached = cylinder
		_:
			var box: BoxMesh = BoxMesh.new()
			box.size = Vector3.ONE
			cached = box
	_part_meshes[shape] = cached
	return cached


## Transform that places a unit primitive at [param centre] with [param size] along the
## axes of [param frame].
static func sized(centre: Vector3, size: Vector3, frame: Basis = Basis.IDENTITY) -> Transform3D:
	return Transform3D(frame.orthonormalized() * Basis.from_scale(size), centre)


static func _add_vial_liquid(model: T01Model, side: int, view_model: bool) -> void:
	var column: Node3D = Node3D.new()
	column.name = "LiquidPast" if side == 0 else "LiquidFuture"
	column.position = Vector3(SIDE_X[side] * VIAL_X, VIAL_BASE_Y + 0.0065, VIAL_Z)
	var liquid: MeshInstance3D = MeshInstance3D.new()
	liquid.name = "Liquid"
	liquid.mesh = lathe_part(
		&"liquid",
		[
			Vector2(0.0, 0.0),
			Vector2(0.0101, 0.0),
			Vector2(0.0101, 0.0),
			Vector2(0.0101, 0.97),
			Vector2(0.0101, 0.97),
			Vector2(0.0094, 1.0),
			Vector2(0.0, 1.0),
		],
		24
	)
	var liquid_material: StandardMaterial3D = T01Materials.liquid(side == 0, view_model)
	liquid.material_override = liquid_material
	column.add_child(liquid)
	model.add_child(column)
	model.liquid_columns.append(column)
	model.liquid_materials.append(liquid_material)


static func _add_crystal(model: T01Model, side: int, view_model: bool) -> void:
	var crystal: MeshInstance3D = MeshInstance3D.new()
	crystal.name = "CrystalPast" if side == 0 else "CrystalFuture"
	crystal.mesh = lathe_part(
		&"crystal",
		[
			Vector2(0.0, -0.022),
			Vector2(0.0084, -0.011),
			Vector2(0.0088, 0.006),
			Vector2(0.0, 0.03),
		],
		6,
		true
	)
	var crystal_material: StandardMaterial3D = T01Materials.crystal(side == 0, view_model)
	crystal.material_override = crystal_material
	var tip: Vector3 = Vector3(SIDE_X[side] * RAIL_X, RAIL_Y, -CRYSTAL_FORWARD)
	crystal.transform = Transform3D(FORWARD.rotated(Vector3(0, 0, 1), side * 0.4), tip)
	model.add_child(crystal)
	model.crystal_materials.append(crystal_material)
	if view_model:
		var light: OmniLight3D = OmniLight3D.new()
		light.name = "TipLightPast" if side == 0 else "TipLightFuture"
		light.light_color = T01Materials.PAST_COLOR if side == 0 else T01Materials.FUTURE_COLOR
		light.omni_range = 0.7
		light.omni_attenuation = 1.8
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.light_bake_mode = Light3D.BAKE_DISABLED
		# Well ahead of the crystal, so it washes the emitters in colour without hot spots.
		light.position = tip + Vector3(0.0, 0.02, -0.1)
		light.light_specular = 0.25
		light.visible = false
		model.add_child(light)
		model.tip_lights.append(light)


static func _add_rotor(model: T01Model, view_model: bool) -> void:
	var pivot: Node3D = Node3D.new()
	pivot.name = "Rotor"
	pivot.position = ROTOR_CENTRE
	var cached: Mesh = _part_meshes.get(&"rotor_%s" % view_model, null)
	if cached == null:
		var batch: MeshKit.Batch = MeshKit.Batch.new()
		var hub: Mesh = lathe_part(
			&"rotor_hub",
			[
				Vector2(0.0, -0.004),
				Vector2(0.0026, -0.004),
				Vector2(0.0034, -0.0025),
				Vector2(0.0034, 0.0025),
				Vector2(0.0026, 0.004),
				Vector2(0.0, 0.004),
			],
			16
		)
		batch.add(
			hub,
			Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO),
			material(T01Materials.Kind.BRASS, view_model)
		)
		for vane: int in 6:
			var angle: float = TAU * vane / 6.0
			var radial: Vector3 = Vector3(cos(angle), sin(angle), 0.0)
			var frame: Basis = Basis(radial.cross(Vector3.BACK), radial, Vector3.BACK)
			frame = frame.rotated(radial, 0.45)
			batch.add(
				unit(&"box"),
				sized(radial * 0.0068, Vector3(0.0034, 0.0068, 0.0007), frame),
				material(T01Materials.Kind.BRASS_WORN, view_model)
			)
		cached = batch.commit()
		_part_meshes[&"rotor_%s" % view_model] = cached
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "Vanes"
	mesh_instance.mesh = cached
	pivot.add_child(mesh_instance)
	model.add_child(pivot)
	model.rotor = pivot


static func _add_needle(model: T01Model, view_model: bool) -> void:
	var pivot: Node3D = Node3D.new()
	pivot.name = "Needle"
	pivot.transform = Transform3D(dial_frame(), DIAL_CENTRE)
	var cached: Mesh = _part_meshes.get(&"needle_%s" % view_model, null)
	if cached == null:
		var batch: MeshKit.Batch = MeshKit.Batch.new()
		var rest: Basis = Basis(Vector3.UP, PI - NEEDLE_REST)
		batch.add(
			unit(&"box"),
			sized(rest * Vector3(0.0, 0.0022, 0.0065), Vector3(0.0011, 0.0005, 0.0165), rest),
			material(T01Materials.Kind.INK, view_model)
		)
		batch.add(
			unit(&"box"),
			sized(rest * Vector3(0.0, 0.0022, -0.0035), Vector3(0.0024, 0.0005, 0.005), rest),
			material(T01Materials.Kind.INK, view_model)
		)
		batch.add(
			unit(&"cylinder"),
			sized(Vector3(0.0, 0.0026, 0.0), Vector3(0.0042, 0.0012, 0.0042)),
			material(T01Materials.Kind.BRASS, view_model)
		)
		cached = batch.commit()
		_part_meshes[&"needle_%s" % view_model] = cached
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "Pointer"
	mesh_instance.mesh = cached
	pivot.add_child(mesh_instance)
	model.add_child(pivot)
	model.needle = pivot


static func _add_trigger(model: T01Model, view_model: bool) -> void:
	var pivot: Node3D = Node3D.new()
	pivot.name = "Trigger"
	pivot.position = TRIGGER_PIVOT
	var cached: Mesh = _part_meshes.get(&"trigger_%s" % view_model, null)
	if cached == null:
		var batch: MeshKit.Batch = MeshKit.Batch.new()
		for offset: float in [0.0, 0.011]:
			var blade: Mesh = (
				MeshKit
				. sweep(
					[
						Vector3(0.0, 0.0, offset),
						Vector3(0.0, -0.012, offset - 0.006),
						Vector3(0.0, -0.024, offset - 0.006),
						Vector3(0.0, -0.032, offset - 0.001),
					],
					[0.0034, 0.0031, 0.0029, 0.0026],
					10
				)
			)
			var blade_scale: Transform3D = Transform3D(
				Basis.from_scale(Vector3(0.75, 1.0, 1.0)), Vector3.ZERO
			)
			batch.add(blade, blade_scale, material(T01Materials.Kind.BRASS_WORN, view_model))
		cached = batch.commit()
		_part_meshes[&"trigger_%s" % view_model] = cached
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "Blades"
	mesh_instance.mesh = cached
	pivot.add_child(mesh_instance)
	model.add_child(pivot)
	model.trigger = pivot


## Basis of the rear dial: its Y axis is the dial's normal, tilted back and up.
static func dial_frame() -> Basis:
	var normal: Vector3 = Vector3(0.0, sin(DIAL_TILT), cos(DIAL_TILT))
	var right: Vector3 = Vector3.RIGHT
	return Basis(right, normal, right.cross(normal)).orthonormalized()


## A machined band (ring) between [param inner] and [param outer] radius, [param width]
## wide, centred on y = 0 of its lathe axis.
static func band(key: StringName, inner: float, outer: float, width: float) -> Mesh:
	var h: float = width * 0.5
	var chamfer: float = minf((outer - inner) * 0.4, h * 0.4)
	return lathe_part(
		key,
		[
			Vector2(inner, -h),
			Vector2(outer - chamfer, -h),
			Vector2(outer, -h + chamfer),
			Vector2(outer, h - chamfer),
			Vector2(outer - chamfer, h),
			Vector2(inner, h),
		],
		40
	)


## A small hexagonal screw head, about 5 mm across, rising along +Y.
static func screw_head() -> Mesh:
	return lathe_part(
		&"screw",
		[
			Vector2(0.0, 0.0),
			Vector2(0.0024, 0.0),
			Vector2(0.0024, 0.0006),
			Vector2(0.0019, 0.0012),
			Vector2(0.0, 0.0013),
		],
		6,
		true
	)


## An extrusion ([method MeshKit.extrude]) built once per key.
static func extrusion_part(
	key: StringName, outline: PackedVector2Array, depth: float, bevel: float
) -> Mesh:
	var cached: Mesh = _part_meshes.get(key, null)
	if cached == null:
		cached = MeshKit.extrude(outline, depth, bevel)
		_part_meshes[key] = cached
	return cached
