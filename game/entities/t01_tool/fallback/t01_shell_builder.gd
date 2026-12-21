class_name T01ShellBuilder
## The static body of the T-01 for [T01ModelBuilder]: receiver, porcelain sleeve and brass
## bands, the saddle with its two vials, the rotor housing, the rear dial, the emitter rails
## with their claws, the grip and trigger guard, the opening lever and the serial plate. Each
## function adds its parts to a [MeshKit.Batch] in the model space described there.

const Shared := preload("res://entities/t01_tool/fallback/t01_model_builder.gd")


## Adds the receiver core, the ribbed porcelain sleeve, the brass bands and the yoke.
static func add_receiver(batch: MeshKit.Batch, view_model: bool) -> void:
	var core: Mesh = (
		Shared
		. lathe_part(
			&"receiver_core",
			[
				Vector2(0.0, -0.092),
				Vector2(0.024, -0.092),
				Vector2(0.029, -0.089),
				Vector2(0.031, -0.084),
				Vector2(0.031, -0.071),
				Vector2(0.031, -0.071),
				Vector2(0.0283, -0.069),
				Vector2(0.0283, -0.063),
				Vector2(0.031, -0.061),
				Vector2(0.031, -0.061),
				Vector2(0.031, -0.038),
				Vector2(0.0335, -0.035),
				Vector2(0.0335, 0.076),
				Vector2(0.0335, 0.076),
				Vector2(0.0305, 0.079),
				Vector2(0.0305, 0.099),
				Vector2(0.0305, 0.099),
				Vector2(0.0335, 0.102),
				Vector2(0.0335, 0.110),
				Vector2(0.0335, 0.110),
				Vector2(0.027, 0.116),
				Vector2(0.0, 0.117),
			],
			40
		)
	)
	batch.add(
		core,
		Transform3D(Shared.FORWARD, Vector3.ZERO),
		Shared.material(T01Materials.Kind.GUNMETAL, view_model)
	)
	# Porcelain shroud: a smooth barrel with soft shoulders and two cut grooves.
	var sleeve_profile: PackedVector2Array = [
		Vector2(0.0334, -0.031),
		Vector2(0.0356, -0.0302),
		Vector2(0.0369, -0.0272),
		Vector2(0.0373, -0.022),
		Vector2(0.0373, 0.004),
		Vector2(0.0373, 0.004),
		Vector2(0.0361, 0.0052),
		Vector2(0.0361, 0.0088),
		Vector2(0.0373, 0.01),
		Vector2(0.0373, 0.01),
		Vector2(0.0373, 0.036),
		Vector2(0.0373, 0.036),
		Vector2(0.0361, 0.0372),
		Vector2(0.0361, 0.0408),
		Vector2(0.0373, 0.042),
		Vector2(0.0373, 0.042),
		Vector2(0.0373, 0.064),
		Vector2(0.0369, 0.0682),
		Vector2(0.0356, 0.0702),
		Vector2(0.0334, 0.071),
	]
	var sleeve: Mesh = Shared.lathe_part(&"receiver_sleeve", sleeve_profile, 48)
	batch.add(
		sleeve,
		Transform3D(Shared.FORWARD, Vector3.ZERO),
		Shared.material(T01Materials.Kind.PORCELAIN, view_model)
	)
	var band: Mesh = Shared.band(&"band_receiver", 0.0334, 0.0372, 0.009)
	for forward: float in [-0.0345, 0.0745]:
		batch.add(
			band,
			Transform3D(Shared.FORWARD, Vector3(0.0, 0.0, -forward)),
			Shared.material(T01Materials.Kind.BRASS, view_model)
		)
	var rear_ring: Mesh = Shared.band(&"band_rear", 0.0306, 0.0336, 0.006)
	batch.add(
		rear_ring,
		Transform3D(Shared.FORWARD, Vector3(0.0, 0.0, 0.078)),
		Shared.material(T01Materials.Kind.BRASS_WORN, view_model)
	)
	# Yoke: the brass bridge that carries both emitter rails off the receiver's nose.
	var yoke_outline: PackedVector2Array = MeshKit.rounded_rect(Vector2(0.086, 0.034), 0.012)
	var yoke: Mesh = Shared.extrusion_part(&"yoke", yoke_outline, 0.012, 0.0022)
	batch.add(
		yoke,
		Transform3D(Basis.IDENTITY, Vector3(0.0, -0.001, -0.112)),
		Shared.material(T01Materials.Kind.BRASS, view_model)
	)
	var screw: Mesh = Shared.screw_head()
	for y: float in [0.0095, -0.0115]:
		batch.add(
			screw,
			Transform3D(Shared.FORWARD, Vector3(0.0, y, -0.1185)),
			Shared.material(T01Materials.Kind.GUNMETAL_DARK, view_model)
		)
	# Four screws in the rear collar, around the dial.
	for angle: float in [0.785, 2.356, 3.927, 5.498]:
		var outward: Vector3 = Vector3(cos(angle), sin(angle), 0.0)
		var normal: Vector3 = (outward + Vector3.BACK * 1.1).normalized()
		batch.add(
			screw,
			Transform3D(
				MeshKit.along(Vector3.ZERO, normal).basis, outward * 0.0302 + Vector3(0, 0, 0.1131)
			),
			Shared.material(T01Materials.Kind.GUNMETAL_DARK, view_model)
		)


## Adds the brass saddle and the two glass vials with their cups, caps and cages.
static func add_saddle_and_vials(batch: MeshKit.Batch, view_model: bool) -> void:
	var saddle_outline: PackedVector2Array = MeshKit.rounded_rect(Vector2(0.084, 0.03), 0.011)
	var saddle: Mesh = Shared.extrusion_part(&"saddle", saddle_outline, 0.0075, 0.0018)
	var saddle_frame: Basis = Basis(Vector3.RIGHT, Vector3(0, 0, -1), Vector3(0, 1, 0))
	batch.add(
		saddle,
		Transform3D(saddle_frame, Vector3(0.0, 0.0425, Shared.VIAL_Z)),
		Shared.material(T01Materials.Kind.BRASS, view_model)
	)
	var cup: Mesh = (
		Shared
		. lathe_part(
			&"vial_cup",
			[
				Vector2(0.0, 0.0),
				Vector2(0.0138, 0.0),
				Vector2(0.0138, 0.0),
				Vector2(0.0138, 0.0062),
				Vector2(0.0128, 0.0078),
				Vector2(0.0118, 0.0078),
				Vector2(0.0118, 0.006),
				Vector2(0.0, 0.006),
			],
			32
		)
	)
	var cap: Mesh = (
		Shared
		. lathe_part(
			&"vial_cap",
			[
				Vector2(0.0, 0.065),
				Vector2(0.0118, 0.065),
				Vector2(0.0118, 0.0665),
				Vector2(0.0128, 0.0665),
				Vector2(0.0138, 0.068),
				Vector2(0.0138, 0.0745),
				Vector2(0.0138, 0.0745),
				Vector2(0.0108, 0.0775),
				Vector2(0.0062, 0.0785),
				Vector2(0.0062, 0.0785),
				Vector2(0.0062, 0.0815),
				Vector2(0.0048, 0.0842),
				Vector2(0.0, 0.0848),
			],
			32
		)
	)
	var tube: Mesh = Shared.lathe_part(
		&"vial_glass",
		[
			Vector2(0.0114, 0.0055),
			Vector2(0.0116, 0.008),
			Vector2(0.0116, 0.064),
			Vector2(0.0114, 0.0665)
		],
		32
	)
	var rod: Mesh = Shared.unit(&"cylinder")
	for side: int in 2:
		var base: Vector3 = Vector3(
			Shared.SIDE_X[side] * Shared.VIAL_X, Shared.VIAL_BASE_Y, Shared.VIAL_Z
		)
		batch.add(
			cup,
			Transform3D(Basis.IDENTITY, base),
			Shared.material(T01Materials.Kind.BRASS, view_model)
		)
		batch.add(
			cap,
			Transform3D(Basis.IDENTITY, base),
			Shared.material(T01Materials.Kind.BRASS, view_model)
		)
		batch.add(
			tube,
			Transform3D(Basis.IDENTITY, base),
			Shared.material(T01Materials.Kind.GLASS, view_model)
		)
		for angle: float in [0.9, 2.95, 5.0]:
			var offset: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * 0.0136
			batch.add(
				rod,
				Shared.sized(
					base + offset + Vector3(0.0, 0.037, 0.0), Vector3(0.0022, 0.06, 0.0022)
				),
				Shared.material(T01Materials.Kind.BRASS_WORN, view_model)
			)
		# Graduation marks on the outer side of the glass, read against the liquid.
		for mark: int in 5:
			var height: float = 0.012 + mark * 0.012
			var outward: Vector3 = Vector3(Shared.SIDE_X[side], 0.0, 0.25).normalized()
			batch.add(
				Shared.unit(&"box"),
				Shared.sized(
					base + outward * 0.0118 + Vector3(0.0, height, 0.0),
					Vector3(0.0045, 0.0007, 0.0008),
					Basis.looking_at(outward)
				),
				Shared.material(T01Materials.Kind.INK, view_model)
			)


## Adds the housing the rotor turns in, between the vials.
static func add_rotor_housing(batch: MeshKit.Batch, view_model: bool) -> void:
	var ring: Mesh = (
		Shared
		. lathe_part(
			&"rotor_ring",
			[
				Vector2(0.0104, -0.0035),
				Vector2(0.0122, -0.0035),
				Vector2(0.0128, -0.002),
				Vector2(0.0128, 0.002),
				Vector2(0.0122, 0.0035),
				Vector2(0.0104, 0.0035),
				Vector2(0.0104, -0.0035),
			],
			36
		)
	)
	var axis: Basis = Shared.FORWARD
	batch.add(
		ring,
		Transform3D(axis, Shared.ROTOR_CENTRE),
		Shared.material(T01Materials.Kind.BRASS, view_model)
	)
	var post: Mesh = Shared.unit(&"box")
	batch.add(
		post,
		Shared.sized(Vector3(0.0, 0.0505, Shared.VIAL_Z), Vector3(0.0045, 0.0055, 0.006)),
		Shared.material(T01Materials.Kind.GUNMETAL, view_model)
	)
	batch.add(
		post,
		Shared.sized(Vector3(0.0, 0.0535, Shared.VIAL_Z), Vector3(0.012, 0.0014, 0.007)),
		Shared.material(T01Materials.Kind.BRASS_WORN, view_model)
	)


## Adds the rear dial: housing, face, ticks and glass.
static func add_dial(batch: MeshKit.Batch, view_model: bool) -> void:
	var frame: Basis = Shared.dial_frame()
	var housing: Mesh = (
		Shared
		. lathe_part(
			&"dial_housing",
			[
				Vector2(0.0, -0.014),
				Vector2(0.017, -0.014),
				Vector2(0.0215, -0.008),
				Vector2(0.0232, -0.002),
				Vector2(0.0232, 0.0018),
				Vector2(0.0232, 0.0018),
				Vector2(0.0212, 0.0032),
				Vector2(0.0196, 0.0032),
				Vector2(0.0196, 0.0006),
				Vector2(0.0, 0.0006),
			],
			40
		)
	)
	batch.add(
		housing,
		Transform3D(frame, Shared.DIAL_CENTRE),
		Shared.material(T01Materials.Kind.BRASS, view_model)
	)
	var face: Mesh = Shared.lathe_part(
		&"dial_face", [Vector2(0.0, 0.0008), Vector2(0.0196, 0.0008)], 40
	)
	batch.add(
		face,
		Transform3D(frame, Shared.DIAL_CENTRE),
		Shared.material(T01Materials.Kind.DIAL_FACE, view_model)
	)
	var cover: Mesh = Shared.lathe_part(
		&"dial_cover", [Vector2(0.0, 0.0042), Vector2(0.012, 0.0037), Vector2(0.0198, 0.0031)], 40
	)
	batch.add(
		cover,
		Transform3D(frame, Shared.DIAL_CENTRE),
		Shared.material(T01Materials.Kind.GLASS, view_model)
	)
	# Ticks over the needle's 250 degree sweep; the major ones are longer.
	for tick: int in 11:
		var psi: float = Shared.NEEDLE_REST + T01Model.NEEDLE_SWEEP * tick / 10.0
		var direction: Vector3 = frame * Vector3(sin(psi), 0.0, -cos(psi))
		var major: bool = tick % 5 == 0
		var length: float = 0.0045 if major else 0.0028
		var tick_frame: Basis = Basis(frame.y.cross(direction).normalized(), frame.y, direction)
		batch.add(
			Shared.unit(&"box"),
			Shared.sized(
				Shared.DIAL_CENTRE + frame.y * 0.001 + direction * (0.0165 - length * 0.5),
				Vector3(0.0009 if major else 0.0006, 0.0004, length),
				tick_frame
			),
			Shared.material(T01Materials.Kind.INK, view_model)
		)


## Adds the two emitter rails with insulators, bands and crystal claws.
static func add_rails(batch: MeshKit.Batch, view_model: bool) -> void:
	var rod: Mesh = Shared.lathe_part(
		&"rail_rod",
		[Vector2(0.0, 0.10), Vector2(0.0066, 0.10), Vector2(0.0066, 0.296), Vector2(0.0, 0.296)],
		20
	)
	# One porcelain insulator per rail: three thin sheds, like a high-tension insulator.
	var insulator_profile: PackedVector2Array = [Vector2(0.0066, 0.131), Vector2(0.0084, 0.133)]
	for shed: int in 3:
		var start: float = 0.135 + shed * 0.0125
		(
			insulator_profile
			. append_array(
				[
					Vector2(0.0086, start),
					Vector2(0.0118, start + 0.0025),
					Vector2(0.012, start + 0.005),
					Vector2(0.009, start + 0.0105),
				]
			)
		)
	insulator_profile.append_array([Vector2(0.0084, 0.176), Vector2(0.0066, 0.178)])
	var insulator: Mesh = Shared.lathe_part(&"rail_insulator", insulator_profile, 28)
	# Machined cooling fins behind the claw.
	var fins_profile: PackedVector2Array = [Vector2(0.0066, 0.229)]
	for fin: int in 6:
		var start: float = 0.231 + fin * 0.0052
		(
			fins_profile
			. append_array(
				[
					Vector2(0.0072, start),
					Vector2(0.0072, start),
					Vector2(0.0101, start + 0.0004),
					Vector2(0.0101, start + 0.0018),
					Vector2(0.0072, start + 0.0022),
					Vector2(0.0072, start + 0.0022),
				]
			)
		)
	fins_profile.append(Vector2(0.0066, 0.264))
	var fins: Mesh = Shared.lathe_part(&"rail_fins", fins_profile, 28)
	var band: Mesh = Shared.band(&"band_rail", 0.0066, 0.0098, 0.007)
	var claw_cup: Mesh = (
		Shared
		. lathe_part(
			&"claw_cup",
			[
				Vector2(0.0066, 0.268),
				Vector2(0.0098, 0.27),
				Vector2(0.0118, 0.284),
				Vector2(0.0118, 0.292),
				Vector2(0.0118, 0.292),
				Vector2(0.0092, 0.294),
				Vector2(0.0, 0.294),
			],
			24
		)
	)
	for side: int in 2:
		var root: Vector3 = Vector3(Shared.SIDE_X[side] * Shared.RAIL_X, Shared.RAIL_Y, 0.0)
		var place: Transform3D = Transform3D(Shared.FORWARD, root)
		batch.add(rod, place, Shared.material(T01Materials.Kind.GUNMETAL, view_model))
		batch.add(insulator, place, Shared.material(T01Materials.Kind.PORCELAIN, view_model))
		batch.add(fins, place, Shared.material(T01Materials.Kind.GUNMETAL_DARK, view_model))
		for forward: float in [0.126, 0.185]:
			batch.add(
				band,
				Transform3D(Shared.FORWARD, root + Vector3(0.0, 0.0, -forward)),
				Shared.material(T01Materials.Kind.BRASS, view_model)
			)
		batch.add(claw_cup, place, Shared.material(T01Materials.Kind.BRASS, view_model))
		for prong: int in 3:
			var angle: float = TAU * prong / 3.0 + PI * 0.5
			var start: Vector3 = root + Vector3(cos(angle) * 0.0108, sin(angle) * 0.0108, -0.29)
			var tip: Vector3 = root + Vector3(cos(angle) * 0.0074, sin(angle) * 0.0074, -0.322)
			var prong_mesh: Mesh = MeshKit.sweep(
				[start, start.lerp(tip, 0.6) + Vector3(cos(angle), sin(angle), 0.0) * 0.0012, tip],
				[0.0017, 0.0015, 0.0011],
				8
			)
			batch.add(
				prong_mesh,
				Transform3D.IDENTITY,
				Shared.material(T01Materials.Kind.BRASS, view_model)
			)


## Adds the bakelite grip, its brass butt cap and the trigger guard.
static func add_grip(batch: MeshKit.Batch, view_model: bool) -> void:
	# Side profile of the grip (2D x = model z, 2D y = model y), raked back like a pistol's.
	var outline: PackedVector2Array = (
		MeshKit
		. fillet(
			[
				Vector2(-0.006, -0.022),
				Vector2(0.052, -0.022),
				Vector2(0.086, -0.128),
				Vector2(0.042, -0.136),
				Vector2(0.016, -0.072),
			],
			[0.006, 0.014, 0.012, 0.01, 0.03],
			6
		)
	)
	var grip: Mesh = Shared.extrusion_part(&"grip", outline, 0.031, 0.004)
	batch.add(
		grip,
		Transform3D(Shared.SIDE_ON, Vector3.ZERO),
		Shared.material(T01Materials.Kind.BAKELITE, view_model)
	)
	var cap_outline: PackedVector2Array = MeshKit.rounded_rect(Vector2(0.05, 0.008), 0.003)
	var butt: Mesh = Shared.extrusion_part(&"grip_butt", cap_outline, 0.033, 0.002)
	var butt_frame: Basis = Shared.SIDE_ON * Basis(Vector3(0, 0, 1), 0.18)
	batch.add(
		butt,
		Transform3D(butt_frame, Vector3(0.0, -0.134, 0.064)),
		Shared.material(T01Materials.Kind.BRASS_WORN, view_model)
	)
	var guard: Mesh = (
		MeshKit
		. sweep(
			[
				Vector3(0.0, -0.026, -0.036),
				Vector3(0.0, -0.046, -0.046),
				Vector3(0.0, -0.064, -0.038),
				Vector3(0.0, -0.071, -0.016),
				Vector3(0.0, -0.068, 0.006),
				Vector3(0.0, -0.06, 0.02),
			],
			[0.0032, 0.0032, 0.0032, 0.0032, 0.0032, 0.0034],
			10,
			false
		)
	)
	batch.add(guard, Transform3D.IDENTITY, Shared.material(T01Materials.Kind.GUNMETAL, view_model))


## Adds the opening lever and the serial plate.
static func add_lever_and_plate(batch: MeshKit.Batch, view_model: bool) -> void:
	var hub: Mesh = Shared.lathe_part(
		&"lever_hub",
		[
			Vector2(0.0, 0.0),
			Vector2(0.0072, 0.0),
			Vector2(0.0072, 0.004),
			Vector2(0.005, 0.0055),
			Vector2(0.0, 0.0055)
		],
		20
	)
	var hub_frame: Basis = Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))
	batch.add(
		hub,
		Transform3D(hub_frame, Vector3(-0.0305, 0.004, 0.048)),
		Shared.material(T01Materials.Kind.BRASS, view_model)
	)
	var arm: Mesh = MeshKit.sweep(
		[
			Vector3(-0.0355, 0.004, 0.048),
			Vector3(-0.0385, 0.014, 0.06),
			Vector3(-0.0405, 0.024, 0.072)
		],
		[0.0024, 0.0021, 0.0019],
		8
	)
	batch.add(arm, Transform3D.IDENTITY, Shared.material(T01Materials.Kind.BRASS, view_model))
	batch.add(
		Shared.unit(&"sphere"),
		Shared.sized(Vector3(-0.041, 0.0262, 0.0745), Vector3.ONE * 0.0105),
		Shared.material(T01Materials.Kind.BAKELITE, view_model)
	)
	# Serial plate on the right flank, with engraved lines standing in for the number.
	var plate_outline: PackedVector2Array = MeshKit.rounded_rect(Vector2(0.022, 0.011), 0.002)
	var plate: Mesh = Shared.extrusion_part(&"serial_plate", plate_outline, 0.0012, 0.0004)
	var plate_frame: Basis = Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
	batch.add(
		plate,
		Transform3D(plate_frame, Vector3(0.0312, -0.002, 0.049)),
		Shared.material(T01Materials.Kind.BRASS_WORN, view_model)
	)
	var widths: PackedFloat32Array = [0.016, 0.011, 0.013]
	for line: int in 3:
		var width: float = widths[line]
		var centre: Vector3 = Vector3(0.0319, 0.0013 - line * 0.0032, 0.0555 - width * 0.5)
		batch.add(
			Shared.unit(&"box"),
			Shared.sized(centre, Vector3(0.0004, 0.001, width)),
			Shared.material(T01Materials.Kind.INK, view_model)
		)
