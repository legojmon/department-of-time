class_name ThingKit
extends RefCounted
## Builds the rooms' props that hold no time, from the CC0 scans and our own bureau models:
## loose things ([LooseProp]), usable things ([Fixture]) and plain furniture. All of them are
## shown in grey through scan_grey.gdshader; colour is for registered objects only.

const MODELS: String = "res://assets/models/"
const GREY_SHADER: Shader = preload("res://stages/playtest/materials/scan_grey.gdshader")

## Loose things: model file, the nodes that make it up, mass in kg, what it sounds like, how
## bright its grey is and, for round things, a cylinder collider.
const LOOSE: Dictionary[StringName, Dictionary] = {
	&"cup":
	{
		"model": "tea_cups/tea_cups.gltf",
		"nodes": ["tea_set_01_cup_small_01"],
		"mass": 0.3,
		"surface": &"ceramic",
		"round": true
	},
	&"saucer":
	{
		"model": "tea_cups/tea_cups.gltf",
		"nodes": ["tea_set_01_saucer_circular_03"],
		"mass": 0.2,
		"surface": &"ceramic",
		"round": true
	},
	&"teapot":
	{
		"model": "tea_cups/tea_cups.gltf",
		"nodes": ["tea_set_01_teapot_01", "tea_set_01_teapot_01_lid"],
		"mass": 0.8,
		"surface": &"ceramic"
	},
	&"stool":
	{
		"model": "stool_metal/stool_metal.gltf",
		"nodes": ["metal_stool_02"],
		"mass": 4.0,
		"surface": &"steel",
		"round": true
	},
	&"chair":
	{
		"model": "office_chair/office_chair.gltf",
		"nodes": ["SchoolChair_01"],
		"mass": 5.0,
		"surface": &"plastic"
	},
	&"box":
	{
		"model": "cardboard_box/cardboard_box.gltf",
		"nodes": ["cardboard_box_01"],
		"mass": 2.2,
		"surface": &"cardboard",
		"tone": 0.8
	},
	&"bin":
	{
		"model": "waste_bin/waste_bin.gltf",
		"nodes": ["metal_trash_can", "metal_trash_can_handle_left", "metal_trash_can_handle_right"],
		"mass": 5.0,
		"surface": &"steel",
		"round": true,
		"tone": 0.8
	},
	&"clipboard":
	{"model": "clipboard/clipboard.gltf", "nodes": ["clipboard"], "mass": 0.3, "surface": &"wood"},
	&"pad":
	{
		"model": "notepads/notepads.gltf",
		"nodes": ["office_notepads_yellow_pad"],
		"mass": 0.2,
		"surface": &"paper"
	},
	&"ream":
	{
		"model": "notepads/notepads.gltf",
		"nodes": ["office_notepads_a4_stack"],
		"mass": 0.5,
		"surface": &"paper"
	},
	&"stickies":
	{
		"model": "notepads/notepads.gltf",
		"nodes": ["office_notepads_sticky_stack"],
		"mass": 0.1,
		"surface": &"paper"
	},
	&"stamp":
	{
		"model": "bureau/date_stamp.glb",
		"nodes": ["date_stamp"],
		"mass": 0.25,
		"surface": &"wood",
		"round": true
	},
}
const BOOKS: int = 14
const DESK_TOP: float = 0.79
const CABINET_TOP: float = 1.083
## Tops of the rack's shelves, in metres.
const SHELVES: Array[float] = [0.43, 0.92, 1.41, 1.9]
const STEAM_SECONDS: float = 1.8
const STEAM_PUFFS: int = 30

static var _greys: Dictionary[String, Material] = {}


## Puts a loose thing of [constant LOOSE] under [param parent] with its underside at
## [param at], turned by [param yaw] degrees.
static func loose(parent: Node3D, id: StringName, at: Vector3, yaw: float = 0.0) -> LooseProp:
	var entry: Dictionary = LOOSE[id]
	var tone: float = entry.get("tone", 1.0)
	var model: String = entry["model"]
	var nodes: Array = entry["nodes"]
	var prop: LooseProp = LooseProp.new()
	prop.name = String(id).to_pascal_case()
	var bounds: AABB = _add_parts(prop, model, nodes, tone)
	var is_round: bool = entry.get("round", false)
	var mass: float = entry["mass"]
	var surface: StringName = entry["surface"]
	return _place_loose(parent, prop, bounds, is_round, mass, surface, at, yaw)


## One volume of the encyclopedia, [param index] of [constant BOOKS], standing on its foot, or
## lying on its cover when [param lying].
static func book(
	parent: Node3D, index: int, at: Vector3, yaw: float = 0.0, lying: bool = false
) -> LooseProp:
	var prop: LooseProp = LooseProp.new()
	prop.name = "Book"
	var node: String = "book_encyclopedia_set_01_book%02d" % (index % BOOKS + 1)
	var bounds: AABB = _add_parts(
		prop, "books_encyclopedia/books_encyclopedia.gltf", [node], 0.75 + (index % 4) * 0.35
	)
	var stand: Vector3 = at
	if lying:
		stand.y += bounds.size.x * 0.5 - bounds.size.y * 0.5
	_place_loose(parent, prop, bounds, false, 0.9, &"paper", stand, yaw)
	if lying:
		prop.rotation = Vector3(0.0, deg_to_rad(yaw), PI * 0.5)
		prop.position = at + Vector3.UP * (bounds.size.x * 0.5 + 0.002)
		# Its origin is the middle of its foot; lying down, that is halfway up the spine side.
		prop.position += prop.basis * Vector3(0.0, -bounds.size.y * 0.5, 0.0)
		prop.mark_home()
	return prop


## Furniture that stays put: [param nodes] of [param model] with one solid box round them.
static func furniture(
	parent: Node3D, model: String, nodes: Array, at: Vector3, yaw: float = 0.0, tone: float = 1.0
) -> Node3D:
	var piece: Node3D = Node3D.new()
	piece.name = model.get_file().get_basename().to_pascal_case()
	piece.position = at
	piece.rotation.y = deg_to_rad(yaw)
	parent.add_child(piece)
	var bounds: AABB = _add_parts(piece, model, nodes, tone, false)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = bounds.size
	var body: StaticBody3D = PlaytestKit.add_collider(piece, shape, PlaytestKit.LAYER_WORLD)
	body.position = bounds.get_center()
	return piece


## The steel desk with six drawers that open; its top is [constant DESK_TOP] high.
static func desk(parent: Node3D, at: Vector3, yaw: float = 0.0) -> Node3D:
	var model: String = "office_desk/office_desk.gltf"
	var piece: Node3D = Node3D.new()
	piece.name = "Desk"
	piece.position = at
	piece.rotation.y = deg_to_rad(yaw)
	parent.add_child(piece)
	_add_parts(piece, model, ["metal_office_desk"], 0.9, false)
	# A top, two pedestals: the knees go between, and the drawers slide out of the front.
	for part: AABB in [
		AABB(Vector3(0.0, 0.755, 0.0), Vector3(2.0, 0.07, 0.93)),
		AABB(Vector3(-0.715, 0.46, -0.03), Vector3(0.5, 0.52, 0.86)),
		AABB(Vector3(0.715, 0.46, -0.03), Vector3(0.5, 0.52, 0.86)),
	]:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = part.size
		var body: StaticBody3D = PlaytestKit.add_collider(piece, shape, PlaytestKit.LAYER_WORLD)
		body.position = part.position
	for index: int in range(1, 7):
		_drawer(piece, model, "metal_office_desk_drawer_%02d" % index, 0.9, 0.3)
	return piece


## The steel rack; things rest on its shelves at [constant SHELVES].
static func rack(parent: Node3D, at: Vector3, yaw: float = 0.0) -> Node3D:
	var piece: Node3D = Node3D.new()
	piece.name = "Rack"
	piece.position = at
	piece.rotation.y = deg_to_rad(yaw)
	parent.add_child(piece)
	_add_parts(piece, "shelving_metal/shelving_metal.gltf", ["worn_metal_rack"], 1.0, false)
	for shelf: float in SHELVES:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = Vector3(0.92, 0.04, 0.6)
		var body: StaticBody3D = PlaytestKit.add_collider(piece, shape, PlaytestKit.LAYER_WORLD)
		body.position = Vector3(0.0, shelf - 0.02, 0.0)
	return piece


## The two-storey steel letter tray.
static func letter_tray(parent: Node3D, at: Vector3, yaw: float) -> Node3D:
	return furniture(parent, "bureau/letter_tray.glb", ["letter_tray"], at, yaw)


## The wooden index cabinet with six drawers.
static func index_cabinet(parent: Node3D, at: Vector3, yaw: float = 0.0) -> Node3D:
	var model: String = "drawer_cabinet/drawer_cabinet.gltf"
	var piece: Node3D = Node3D.new()
	piece.name = "IndexCabinet"
	piece.position = at
	piece.rotation.y = deg_to_rad(yaw)
	parent.add_child(piece)
	_add_parts(piece, model, ["vintage_wooden_drawer_01_body"], 1.5, false)
	# Solid up to its top board.
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(1.72, CABINET_TOP, 0.86)
	var body: StaticBody3D = PlaytestKit.add_collider(piece, shape, PlaytestKit.LAYER_WORLD)
	body.position = Vector3(0.0, CABINET_TOP * 0.5, 0.0)
	for index: int in range(1, 7):
		_drawer(piece, model, "vintage_wooden_drawer_01_drawer%02d" % index, 1.5, 0.34)
	return piece


## The drawer [param index] (from 0) of a desk or cabinet made here.
static func drawer_of(piece: Node3D, index: int) -> FixtureDrawer:
	var drawers: Array[FixtureDrawer] = []
	for child: Node in piece.get_children():
		if child is FixtureDrawer:
			drawers.append(child as FixtureDrawer)
	return drawers[index]


## The jointed desk lamp; E switches it.
static func desk_lamp(parent: Node3D, at: Vector3, yaw: float, on: bool = true) -> FixtureSwitch:
	var lamp: FixtureSwitch = FixtureSwitch.new()
	lamp.name = "DeskLamp"
	lamp.position = at + Vector3.UP * 0.085
	lamp.rotation.y = deg_to_rad(yaw)
	lamp.is_on = on
	var bounds: AABB = _add_parts(
		lamp, "desk_lamp/desk_lamp.gltf", ["desk_lamp_arm_01"], 0.9, false
	)
	lamp._solid(bounds.get_center(), bounds.size)
	var bulb: StandardMaterial3D = _bulb_material()
	for child: Node in lamp.get_children():
		var visual: MeshInstance3D = child as MeshInstance3D
		if visual != null and visual.mesh.get_surface_count() > 1:
			visual.set_surface_override_material(1, bulb)
	lamp.glows.append(bulb)
	var light: SpotLight3D = SpotLight3D.new()
	light.position = Vector3(0.0, 0.62, -0.17)
	light.rotation_degrees = Vector3(-86.0, 0.0, 0.0)
	light.light_color = PlaytestTone.WAY_OUT
	light.light_energy = 2.6
	light.spot_range = 2.4
	light.spot_angle = 52.0
	lamp.add_child(light)
	lamp.lamps[light] = light.light_energy
	parent.add_child(lamp)
	return lamp


## A caged tube lamp on chains; [param at] is where the chains meet the two cables that come
## down from the ceiling at [param ceiling]. Returns its light for [method wall_switch].
static func caged_lamp(
	parent: Node3D, at: Vector3, ceiling: float, yaw: float = 0.0
) -> OmniLight3D:
	var hanger: Node3D = Node3D.new()
	hanger.name = "CagedLamp"
	hanger.position = at
	hanger.rotation.y = deg_to_rad(yaw)
	parent.add_child(hanger)
	_add_parts(
		hanger, "ceiling_caged_light/ceiling_caged_light.gltf", ["caged_hanging_light"], 1.0, false
	)
	var drop: float = ceiling - at.y
	for side: float in [-0.29, 0.29]:
		PlaytestKit.cylinder(
			hanger,
			"Cable",
			Vector3(side, drop * 0.5, 0.0),
			0.006,
			drop,
			PlaytestKit.plain_material(Color(0.04, 0.04, 0.04), 0.6),
			PlaytestKit.NO_COLLISION,
			6
		)
	var tube: StandardMaterial3D = _bulb_material()
	PlaytestKit.box(hanger, "Tube", Vector3(0.0, -0.69, 0.0), Vector3(0.94, 0.035, 0.06), tube, 0)
	var light: OmniLight3D = OmniLight3D.new()
	light.position = Vector3(0.0, -0.85, 0.0)
	light.light_color = PlaytestTone.LAMP
	light.light_energy = 1.6
	light.omni_range = 5.0
	light.set_meta(&"glow", tube)
	hanger.add_child(light)
	return light


## A single tube in a tin tray, screwed flat under a low ceiling at [param at]. Returns its
## light for [method wall_switch].
static func tray_lamp(parent: Node3D, at: Vector3, yaw: float = 0.0) -> OmniLight3D:
	var tray: Node3D = Node3D.new()
	tray.name = "TrayLamp"
	tray.position = at
	tray.rotation.y = deg_to_rad(yaw)
	parent.add_child(tray)
	var tin: StandardMaterial3D = PlaytestKit.plain_material(Color(0.42, 0.42, 0.42), 0.5, 0.2)
	var tube: StandardMaterial3D = _bulb_material()
	PlaytestKit.box(tray, "Tin", Vector3(0.0, -0.025, 0.0), Vector3(1.24, 0.05, 0.14), tin, 0)
	for side: float in [-0.6, 0.6]:
		PlaytestKit.box(tray, "End", Vector3(side, -0.06, 0.0), Vector3(0.03, 0.07, 0.05), tin, 0)
	var glass: MeshInstance3D = PlaytestKit.cylinder(
		tray, "Tube", Vector3(0.0, -0.075, 0.0), 0.015, 1.18, tube, 0, 12
	)
	glass.rotation.z = PI * 0.5
	var light: OmniLight3D = OmniLight3D.new()
	light.position = Vector3(0.0, -0.22, 0.0)
	light.light_color = PlaytestTone.WAY_OUT
	light.light_energy = 0.9
	light.light_size = 0.3
	light.light_specular = 0.35
	light.omni_range = 4.2
	light.set_meta(&"glow", tube)
	tray.add_child(light)
	return light


## A lever switch on a wall that feeds [param lights]. It faces its +Z.
static func wall_switch(
	parent: Node3D, at: Vector3, yaw: float, lights: Array[OmniLight3D], on: bool = true
) -> FixtureSwitch:
	var plate: FixtureSwitch = FixtureSwitch.new()
	plate.name = "WallSwitch"
	plate.position = at
	plate.rotation.y = deg_to_rad(yaw)
	plate.is_on = on
	_add_parts(plate, "bureau/wall_switch.glb", ["switch_plate"], 1.0, false)
	plate.lever = _moving_part(plate, "bureau/wall_switch.glb", "switch_lever")
	plate._solid(Vector3(0.0, 0.0, 0.02), Vector3(0.16, 0.2, 0.05))
	for light: OmniLight3D in lights:
		plate.lamps[light] = light.light_energy
		var tube: StandardMaterial3D = light.get_meta(&"glow")
		plate.glows.append(tube)
	parent.add_child(plate)
	return plate


## A handwheel valve on a wall with its gauge above it, facing its +Z.
static func valve(parent: Node3D, at: Vector3, yaw: float) -> FixtureValve:
	var set_piece: FixtureValve = FixtureValve.new()
	set_piece.name = "Valve"
	set_piece.position = at
	set_piece.rotation.y = deg_to_rad(yaw)
	_add_parts(set_piece, "bureau/handwheel.glb", ["handwheel_base"], 1.0, false)
	set_piece.wheel = _moving_part(set_piece, "bureau/handwheel.glb", "handwheel_rim")
	var dial: Node3D = Node3D.new()
	dial.name = "Gauge"
	dial.position = Vector3(0.0, 0.3, 0.05)
	set_piece.add_child(dial)
	_add_parts(dial, "bureau/gauge.glb", ["gauge_case"], 1.0, false)
	set_piece.needle = _moving_part(dial, "bureau/gauge.glb", "gauge_needle")
	set_piece._solid(Vector3(0.0, 0.12, 0.08), Vector3(0.3, 0.52, 0.14))
	set_piece.steam = _steam(set_piece, Vector3(0.0, 0.16, 0.06))
	parent.add_child(set_piece)
	return set_piece


## The desk telephone, facing its +Z.
static func telephone(parent: Node3D, at: Vector3, yaw: float) -> FixturePhone:
	var phone: FixturePhone = FixturePhone.new()
	phone.name = "Telephone"
	phone.position = at
	phone.rotation.y = deg_to_rad(yaw)
	_add_parts(phone, "bureau/telephone.glb", ["telephone_body", "telephone_plate"], 1.0, false)
	phone.dial = _moving_part(phone, "bureau/telephone.glb", "telephone_dial")
	phone.handset = _moving_part(phone, "bureau/telephone.glb", "telephone_handset")
	phone._solid(Vector3(0.0, 0.085, 0.0), Vector3(0.25, 0.17, 0.21))
	parent.add_child(phone)
	return phone


## A sheet with writing on it, flat on whatever is at [param at].
static func note(parent: Node3D, text_key: String, at: Vector3, yaw: float) -> FixtureNote:
	var sheet: FixtureNote = FixtureNote.new()
	sheet.name = "Note"
	sheet.text_key = text_key
	sheet.position = at + Vector3.UP * 0.003
	sheet.rotation.y = deg_to_rad(yaw)
	_add_parts(sheet, "notepads/notepads.gltf", ["office_notepads_a4_c"], 1.15)
	# A few pen strokes, so a written sheet can be told from a blank one across the desk.
	var ink: StandardMaterial3D = PlaytestKit.plain_material(Color(0.05, 0.05, 0.05), 0.8)
	for line: int in 6:
		var width: float = 0.15 - 0.017 * float((line * 5) % 4)
		var stroke: MeshInstance3D = PlaytestKit.box(
			sheet,
			"Ink",
			Vector3(-0.078 + width * 0.5, 0.0035, -0.085 + line * 0.026),
			Vector3(width, 0.0004, 0.0035),
			ink,
			PlaytestKit.NO_COLLISION
		)
		stroke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet._solid(Vector3(0.0, 0.01, 0.0), Vector3(0.23, 0.03, 0.31))
	parent.add_child(sheet)
	return sheet


## A run of wall pipe: [param pieces] are [node, offset, roll in degrees], facing +Z.
static func pipes(parent: Node3D, at: Vector3, yaw: float, pieces: Array) -> Node3D:
	var run: Node3D = Node3D.new()
	run.name = "Pipes"
	run.position = at
	run.rotation.y = deg_to_rad(yaw)
	parent.add_child(run)
	for piece: Array in pieces:
		var holder: Node3D = Node3D.new()
		holder.position = piece[1]
		var roll: float = piece[2]
		holder.rotation.z = deg_to_rad(roll)
		run.add_child(holder)
		var number: int = piece[0]
		var node: String = "modular_industrial_pipes_01_pipe%02d" % number
		_add_parts(holder, "pipes_valves/pipes_valves.gltf", [node], 1.1, false, true)
	return run


static func _drawer(piece: Node3D, model: String, node: String, tone: float, travel: float) -> void:
	var drawer: FixtureDrawer = FixtureDrawer.new()
	drawer.name = node.to_pascal_case()
	drawer.travel = travel
	var bounds: AABB = _add_parts(drawer, model, [node], tone, false)
	# Only its front answers the hand, so what lies inside an open drawer can be reached.
	var front: float = bounds.end.z
	drawer._solid(
		Vector3(bounds.get_center().x, bounds.get_center().y, front - 0.03),
		Vector3(bounds.size.x, bounds.size.y, 0.06)
	)
	var tray: Marker3D = Marker3D.new()
	tray.name = "Tray"
	tray.position = Vector3(bounds.get_center().x, bounds.position.y + 0.02, front - 0.2)
	drawer.add_child(tray)
	piece.add_child(drawer)


static func _moving_part(parent: Node3D, model: String, node: String) -> Node3D:
	var source: Node = (load(MODELS + model) as PackedScene).instantiate()
	var found: MeshInstance3D = source.find_child(node, true, false) as MeshInstance3D
	found.owner = null
	found.get_parent().remove_child(found)
	parent.add_child(found)
	source.free()
	return found


## Copies [param nodes] of [param model] under [param parent] in grey and returns their
## bounds. With [param centred] the parts are moved so the middle of their underside is the
## parent's origin; with [param at_origin] each part's own origin is.
static func _add_parts(
	parent: Node3D,
	model: String,
	nodes: Array,
	tone: float,
	centred: bool = true,
	at_origin: bool = false
) -> AABB:
	var source: Node3D = (load(MODELS + model) as PackedScene).instantiate() as Node3D
	var bounds: AABB = AABB()
	var parts: Array[MeshInstance3D] = []
	for wanted: String in nodes:
		var origin: MeshInstance3D = source.find_child(wanted, true, false) as MeshInstance3D
		var part: MeshInstance3D = MeshInstance3D.new()
		part.name = wanted
		part.mesh = origin.mesh
		part.transform = Transform3D(origin.basis) if at_origin else origin.transform
		for surface: int in origin.mesh.get_surface_count():
			var scanned: Material = origin.get_active_material(surface)
			part.set_surface_override_material(surface, grey(scanned, tone))
		parent.add_child(part)
		var box: AABB = part.transform * part.mesh.get_aabb()
		bounds = box if parts.is_empty() else bounds.merge(box)
		parts.append(part)
	source.free()
	if centred:
		var foot: Vector3 = bounds.get_center() - Vector3(0.0, bounds.size.y * 0.5, 0.0)
		for part: MeshInstance3D in parts:
			part.position -= foot
		bounds.position -= foot
	return bounds


## The grey version of [param scanned] (shared between props), or itself when it has no
## colour texture to take out.
static func grey(scanned: Material, tone: float) -> Material:
	var base: BaseMaterial3D = scanned as BaseMaterial3D
	if base == null or base.albedo_texture == null:
		return scanned
	var key: String = "%s|%.2f" % [base.albedo_texture.resource_path, tone]
	if _greys.has(key):
		return _greys[key]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = GREY_SHADER
	material.set_shader_parameter(&"albedo_map", base.albedo_texture)
	material.set_shader_parameter(&"normal_map", base.normal_texture)
	var arm: Texture2D = base.roughness_texture
	if base is ORMMaterial3D:
		arm = base.orm_texture
	material.set_shader_parameter(&"arm_map", arm)
	material.set_shader_parameter(&"tone", tone)
	material.set_shader_parameter(&"metallic_scale", 1.0 if base.metallic_texture != null else 0.0)
	_greys[key] = material
	return material


# gdlint:ignore=function-arguments-number
static func _place_loose(
	parent: Node3D,
	prop: LooseProp,
	bounds: AABB,
	is_round: bool,
	mass: float,
	surface: StringName,
	at: Vector3,
	yaw: float
) -> LooseProp:
	var collision: CollisionShape3D = CollisionShape3D.new()
	if is_round:
		var tube: CylinderShape3D = CylinderShape3D.new()
		tube.radius = minf(bounds.size.x, bounds.size.z) * 0.5
		tube.height = bounds.size.y
		collision.shape = tube
	else:
		var box: BoxShape3D = BoxShape3D.new()
		box.size = bounds.size.max(Vector3.ONE * 0.012)
		collision.shape = box
	collision.position = bounds.get_center()
	prop.add_child(collision)
	prop.mass = mass
	prop.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	prop.center_of_mass = bounds.get_center() - Vector3(0.0, bounds.size.y * 0.12, 0.0)
	prop.reach = maxf(bounds.size.x, bounds.size.z) * 0.5
	prop.height = bounds.size.y
	prop.set_meta(&"surface", surface)
	prop.position = at + Vector3.UP * 0.002
	prop.rotation.y = deg_to_rad(yaw)
	parent.add_child(prop)
	return prop


## A lamp's glass: glows while its switch is on.
static func _bulb_material() -> StandardMaterial3D:
	var glass: StandardMaterial3D = PlaytestKit.plain_material(Color(0.7, 0.7, 0.7), 0.3)
	glass.emission = Color(1.0, 1.0, 1.0)
	glass.emission_energy_multiplier = 3.0
	glass.emission_enabled = true
	return glass


static func _steam(parent: Node3D, at: Vector3) -> GPUParticles3D:
	var steam: GPUParticles3D = GPUParticles3D.new()
	steam.name = "Steam"
	steam.position = at
	# Out of the relief valve: towards the room, upwards and a little to one side.
	steam.basis = Basis.looking_at(Vector3(0.35, 0.6, 1.0))
	steam.emitting = false
	steam.one_shot = true
	steam.amount = STEAM_PUFFS
	steam.lifetime = STEAM_SECONDS
	steam.explosiveness = 0.25
	var jet: ParticleProcessMaterial = (
		TimeArcAssets.steam_process().duplicate() as ParticleProcessMaterial
	)
	jet.initial_velocity_min = 1.1
	jet.initial_velocity_max = 2.4
	jet.scale_min *= 3.0
	jet.scale_max *= 4.0
	steam.process_material = jet
	steam.draw_pass_1 = TimeArcAssets.steam_mesh()
	steam.visibility_aabb = AABB(Vector3(-2.0, -2.0, -3.0), Vector3(4.0, 4.0, 4.0))
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(steam)
	return steam
