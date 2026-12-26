extends Node
## Builds res://tests/visual/scenes/lookdev_room.tscn, the rendering look-development chamber:
## a tall test chamber in the Portal manner (owner decision C19), 12 x 8 m and 6.4 m high.
## [br][br]
## Precast concrete wall panels with recessed joints over a row of dark gloss enamel, a waxed
## terrazzo floor in 2 m slabs between brass strips, a coffered concrete ceiling with large
## fluorescent light panels (lit over the exhibits, dead over the viewer, so the light leads
## the eye), a frosted observation window, a live time conduit, one corridor key light through
## a tall doorway with dust hanging in its shaft, a planar mirror, and seven chroma objects:
## six on plinths at levels 0, 0.1, 0.3, 0.6, 1.0, 1.4 and a filing cabinet animating a flow.
## [br][br]
## Run it headless, then bake the lightmap with tools/bake/bake.ps1:
## [codeblock]
## godot --headless --path game res://tests/visual/scenes/lookdev_builder.tscn
## [/codeblock]
## With [code]-- --unbaked[/code] the scene is saved without the baked lightmap data (every
## light then renders in real time): a quick preview after moving walls or lights.

const OUT: String = "res://tests/visual/scenes/lookdev_room.tscn"
const MATERIALS: String = "res://rendering/materials/"
## Inner size of the chamber in metres (x, y, z). Whole panels: 6 x 4 along the walls, 4 rows.
const ROOM: Vector3 = Vector3(12.0, 6.4, 8.0)
## Wall panel module in metres (along, up); the materials draw their joints on this grid.
const PANEL: Vector2 = Vector2(2.0, 1.6)
const WALL: float = 0.2
## The doorway in the left wall: z range and height.
const DOOR_Z: Vector2 = Vector2(-1.6, 0.0)
const DOOR_HEIGHT: float = 2.8
const CORRIDOR_END: float = -11.6
const CORRIDOR_HALF_WIDTH: float = 1.1
const CORRIDOR_HEIGHT: float = 3.4
## Depth and width of the ceiling beams.
const BEAM_DEPTH: float = 0.6
const BEAM_WIDTH: float = 0.4
## Row of the exhibits.
const EXHIBIT_Z: float = -2.2
## Levels of the six plinth objects (the brief: 0, 0.1, 0.3, 0.6, 1.0, 1.4).
const LEVELS: Array[float] = [0.0, 0.1, 0.3, 0.6, 1.0, 1.4]
## Colour running in the live conduit (the cabinet's green, drained into the pipes).
const CONDUIT_COLOR: Color = Color(0.243, 0.62, 0.4)

var _root: Node3D
var _mats: Dictionary[String, Material] = {}


func _ready() -> void:
	_root = Node3D.new()
	_root.name = "LookdevRoom"
	_root.set_script(load("res://tests/visual/scenes/lookdev_room.gd"))
	_build_environment()
	_build_shell()
	_build_ceiling()
	_build_doorway()
	_build_corridor()
	_build_gallery()
	_build_conduit()
	_build_lights()
	_build_mirror()
	_build_gi()
	_build_plinths()
	_build_props()
	_build_effects()
	var packed: PackedScene = PackedScene.new()
	var err: Error = packed.pack(_root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT)
	print("lookdev_builder: saved %s (%s)" % [OUT, error_string(err)])
	_root.free()
	get_tree().quit(0 if err == OK else 1)


func _mat(key: String) -> Material:
	if not _mats.has(key):
		_mats[key] = load(MATERIALS + key + ".tres") as Material
	return _mats[key]


func _own(node: Node, parent: Node) -> Node:
	parent.add_child(node)
	node.owner = _root
	for child: Node in node.find_children("*", "", true, false):
		if child.owner == null:
			child.owner = _root
	return node


## A static box with lightmap UVs.
func _box(
	label: String, size: Vector3, centre: Vector3, material: String, parent: Node
) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh.add_uv2 = true
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = _mat(material)
	mi.position = centre
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	mi.layers = RenderLayers.WORLD
	_own(mi, parent)
	return mi


## A box that takes no part in the bake and casts no shadow (lamps, glass, small trim).
func _trim(
	label: String, size: Vector3, centre: Vector3, material: String, parent: Node
) -> MeshInstance3D:
	var mi: MeshInstance3D = _box(label, size, centre, material, parent)
	(mi.mesh as BoxMesh).add_uv2 = false
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _group(label: String, parent: Node) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = label
	_own(node, parent)
	return node


func _build_environment() -> void:
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = load("res://rendering/environments/living_office.tres") as Environment
	_own(world, _root)
	var applier: QualityApplier = QualityApplier.new()
	applier.name = "QualityApplier"
	applier.tier_override = 1
	_own(applier, _root)
	applier.world_environment = world
	var overlay: PackedScene = load("res://rendering/post/post_overlay.tscn") as PackedScene
	_own(overlay.instantiate(), _root)
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 66.0
	camera.near = 0.05
	camera.far = 80.0
	camera.cull_mask = RenderLayers.MAIN_CAMERA_MASK
	camera.position = Vector3(2.55, 1.62, 3.6)
	_own(camera, _root)
	camera.look_at_from_position(camera.position, Vector3(-0.1, 2.4, -4.0), Vector3.UP)
	camera.current = true
	# A second, closer view of the exhibit row (lookdev_room.gd picks the view).
	var close: Camera3D = Camera3D.new()
	close.name = "CameraExhibits"
	close.fov = 50.0
	close.near = 0.05
	close.far = 80.0
	close.cull_mask = RenderLayers.MAIN_CAMERA_MASK
	close.position = Vector3(-1.75, 1.5, 1.55)
	_own(close, _root)
	close.look_at_from_position(close.position, Vector3(-1.95, 1.1, EXHIBIT_Z), Vector3.UP)


func _build_shell() -> void:
	var shell: Node3D = _group("Room", _root)
	var hx: float = ROOM.x * 0.5
	var hz: float = ROOM.z * 0.5
	var mid: float = ROOM.y * 0.5
	var concrete: String = "panel_concrete"
	var slab: Vector3 = Vector3(ROOM.x + WALL * 2.0, WALL, ROOM.z + WALL * 2.0)
	_box("Floor", slab, Vector3(0, -WALL * 0.5, 0), "terrazzo", shell)
	_box("Ceiling", slab, Vector3(0, ROOM.y + WALL * 0.5, 0), "concrete_board", shell)
	var along_x: Vector3 = Vector3(slab.x, ROOM.y, WALL)
	_box("BackWall", along_x, Vector3(0, mid, -hz - WALL * 0.5), concrete, shell)
	_box("FrontWall", along_x, Vector3(0, mid, hz + WALL * 0.5), concrete, shell)
	_box(
		"RightWall",
		Vector3(WALL, ROOM.y, ROOM.z),
		Vector3(hx + WALL * 0.5, mid, 0),
		concrete,
		shell
	)
	var lx: float = -hx - WALL * 0.5
	var a_len: float = DOOR_Z.x + hz
	var b_len: float = hz - DOOR_Z.y
	var a_z: float = -hz + a_len * 0.5
	var b_z: float = hz - b_len * 0.5
	_box("LeftWallA", Vector3(WALL, ROOM.y, a_len), Vector3(lx, mid, a_z), concrete, shell)
	_box("LeftWallB", Vector3(WALL, ROOM.y, b_len), Vector3(lx, mid, b_z), concrete, shell)
	var lintel_h: float = ROOM.y - DOOR_HEIGHT
	var door_w: float = DOOR_Z.y - DOOR_Z.x
	var door_c: float = (DOOR_Z.x + DOOR_Z.y) * 0.5
	var lintel_y: float = DOOR_HEIGHT + lintel_h * 0.5
	_box("Lintel", Vector3(WALL, lintel_h, door_w), Vector3(lx, lintel_y, door_c), concrete, shell)
	_build_band(shell, "Enamel", PANEL.y, 0.03, PANEL.y * 0.5, "panel_enamel")
	_build_band(shell, "Rail", 0.03, 0.05, PANEL.y + 0.015, "steel")
	_build_band(shell, "Skirt", 0.1, 0.045, 0.05, "dark_enamel")


## A band running round the chamber walls (broken at the doorway): [param height] tall,
## [param depth] proud of the wall, centred at height [param y].
func _build_band(
	shell: Node3D, label: String, height: float, depth: float, y: float, material: String
) -> void:
	var hx: float = ROOM.x * 0.5
	var hz: float = ROOM.z * 0.5
	var along_x: Vector3 = Vector3(ROOM.x, height, depth)
	_box(label + "Back", along_x, Vector3(0, y, -hz + depth * 0.5), material, shell)
	_box(label + "Front", along_x, Vector3(0, y, hz - depth * 0.5), material, shell)
	var inner: float = ROOM.z - depth * 2.0
	_box(
		label + "Right",
		Vector3(depth, height, inner),
		Vector3(hx - depth * 0.5, y, 0),
		material,
		shell
	)
	var a_len: float = DOOR_Z.x + hz - depth
	var b_len: float = hz - DOOR_Z.y - depth
	var lx: float = -hx + depth * 0.5
	var a_z: float = -hz + depth + a_len * 0.5
	var b_z: float = hz - depth - b_len * 0.5
	_box(label + "LeftA", Vector3(depth, height, a_len), Vector3(lx, y, a_z), material, shell)
	_box(label + "LeftB", Vector3(depth, height, b_len), Vector3(lx, y, b_z), material, shell)


## Coffered ceiling: beams on a 4 m grid, a 2 x 2 m light panel in each of the six coffers.
## The back row (over the exhibits) is lit; of the front row only the panel facing the mirror
## is, so the viewer's side stays dark and the mirror still has something to show.
func _build_ceiling() -> void:
	var ceiling: Node3D = _group("CeilingGrid", _root)
	var board: String = "concrete_board"
	var y: float = ROOM.y - BEAM_DEPTH * 0.5
	var along_z: Vector3 = Vector3(BEAM_WIDTH, BEAM_DEPTH, ROOM.z)
	_box("BeamWest", along_z, Vector3(-2.0, y, 0), board, ceiling)
	_box("BeamEast", along_z, Vector3(2.0, y, 0), board, ceiling)
	_box("BeamCross", Vector3(ROOM.x, BEAM_DEPTH, BEAM_WIDTH), Vector3(0, y, 0), board, ceiling)
	var edge: float = BEAM_WIDTH * 0.5
	var hx: float = ROOM.x * 0.5 - edge * 0.5
	var hz: float = ROOM.z * 0.5 - edge * 0.5
	_box("EdgeBack", Vector3(ROOM.x, BEAM_DEPTH, edge), Vector3(0, y, -hz), board, ceiling)
	_box("EdgeFront", Vector3(ROOM.x, BEAM_DEPTH, edge), Vector3(0, y, hz), board, ceiling)
	_box("EdgeLeft", Vector3(edge, BEAM_DEPTH, ROOM.z), Vector3(-hx, y, 0), board, ceiling)
	_box("EdgeRight", Vector3(edge, BEAM_DEPTH, ROOM.z), Vector3(hx, y, 0), board, ceiling)
	for ix: int in 3:
		for iz: int in 2:
			var at: Vector3 = Vector3(-4.0 + ix * 4.0, ROOM.y, -2.0 + iz * 4.0)
			_light_panel(ceiling, at, "Panel%d%d" % [ix, iz], iz == 0 or ix == 2)


func _light_panel(parent: Node3D, at: Vector3, label: String, lit: bool) -> void:
	var size: float = 2.0
	var frame: float = 0.07
	var drop: float = 0.1
	var material: String = "light_panel" if lit else "light_panel_dead"
	var face_at: Vector3 = at + Vector3(0, -drop, 0)
	var face: MeshInstance3D = _box(
		label + "Face", Vector3(size, 0.03, size), face_at, material, parent
	)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer: float = size + frame
	var fy: float = -drop * 0.5 - 0.01
	var fh: float = drop + 0.02
	var long: Vector3 = Vector3(outer + frame, fh, frame)
	var short: Vector3 = Vector3(frame, fh, outer - frame)
	_box(label + "FrameN", long, at + Vector3(0, fy, -outer * 0.5), "steel", parent)
	_box(label + "FrameS", long, at + Vector3(0, fy, outer * 0.5), "steel", parent)
	_box(label + "FrameW", short, at + Vector3(-outer * 0.5, fy, 0), "steel", parent)
	_box(label + "FrameE", short, at + Vector3(outer * 0.5, fy, 0), "steel", parent)
	# Mullions: the acrylic sits in four leaves.
	var mullion_at: Vector3 = at + Vector3(0, -drop - 0.02, 0)
	_trim(label + "MullionX", Vector3(size, 0.02, 0.03), mullion_at, "steel", parent)
	_trim(label + "MullionZ", Vector3(0.03, 0.02, size), mullion_at, "steel", parent)


func _build_doorway() -> void:
	var door: Node3D = _group("Doorway", _root)
	var x: float = -ROOM.x * 0.5 - WALL * 0.5
	var depth: float = WALL + 0.1
	var s: float = 0.12
	var door_w: float = DOOR_Z.y - DOOR_Z.x
	var door_c: float = (DOOR_Z.x + DOOR_Z.y) * 0.5
	var jamb: Vector3 = Vector3(depth, DOOR_HEIGHT, s)
	_box("JambNear", jamb, Vector3(x, DOOR_HEIGHT * 0.5, DOOR_Z.x + s * 0.5), "steel", door)
	_box("JambFar", jamb, Vector3(x, DOOR_HEIGHT * 0.5, DOOR_Z.y - s * 0.5), "steel", door)
	_box(
		"DoorHead",
		Vector3(depth, s, door_w),
		Vector3(x, DOOR_HEIGHT - s * 0.5, door_c),
		"steel",
		door
	)
	# The door's number plate above the head: a strip of brass.
	var plate_at: Vector3 = Vector3(-ROOM.x * 0.5 + 0.012, DOOR_HEIGHT + 0.22, door_c)
	_box("NumberPlate", Vector3(0.02, 0.16, 0.5), plate_at, "brass_plate", door)


func _build_corridor() -> void:
	var c: Node3D = _group("Corridor", _root)
	var concrete: String = "panel_concrete"
	var x0: float = -ROOM.x * 0.5 - WALL
	var length: float = x0 - CORRIDOR_END
	var cx: float = (x0 + CORRIDOR_END) * 0.5
	var cz: float = (DOOR_Z.x + DOOR_Z.y) * 0.5
	var outer: float = CORRIDOR_HALF_WIDTH * 2.0 + WALL * 2.0
	var h: float = CORRIDOR_HEIGHT
	var side: float = CORRIDOR_HALF_WIDTH + WALL * 0.5
	var flat: Vector3 = Vector3(length, WALL, outer)
	_box("CorridorFloor", flat, Vector3(cx, -WALL * 0.5, cz), "terrazzo", c)
	_box("CorridorCeiling", flat, Vector3(cx, h + WALL * 0.5, cz), "concrete_board", c)
	_box("CorridorWallNear", Vector3(length, h, WALL), Vector3(cx, h * 0.5, cz - side), concrete, c)
	_box("CorridorWallFar", Vector3(length, h, WALL), Vector3(cx, h * 0.5, cz + side), concrete, c)
	var end_at: Vector3 = Vector3(CORRIDOR_END - WALL * 0.5, h * 0.5, cz)
	_box("CorridorEnd", Vector3(WALL, h, outer), end_at, concrete, c)


## The observation window high in the back wall: frosted glass lit dimly from behind in a
## deep steel frame. Somebody may be watching the exhibits.
func _build_gallery() -> void:
	var gallery: Node3D = _group("Gallery", _root)
	var z: float = -ROOM.z * 0.5
	var centre: Vector3 = Vector3(-2.0, PANEL.y * 2.5, z + 0.02)
	var w: float = PANEL.x * 2.0 - 0.3
	var h: float = PANEL.y - 0.36
	var glass: MeshInstance3D = _box("Glass", Vector3(w, h, 0.02), centre, "glass_frosted", gallery)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var f: float = 0.09
	var d: float = 0.14
	var fz: float = z + d * 0.5
	var top: float = centre.y + h * 0.5 + f * 0.5
	var bottom: float = centre.y - h * 0.5 - f * 0.5
	var left: float = centre.x - w * 0.5 - f * 0.5
	var right: float = centre.x + w * 0.5 + f * 0.5
	_box("FrameTop", Vector3(w + f * 2.0, f, d), Vector3(centre.x, top, fz), "steel", gallery)
	_box(
		"Sill",
		Vector3(w + f * 2.0, f, d + 0.06),
		Vector3(centre.x, bottom, fz + 0.03),
		"steel",
		gallery
	)
	_box("FrameLeft", Vector3(f, h, d), Vector3(left, centre.y, fz), "steel", gallery)
	_box("FrameRight", Vector3(f, h, d), Vector3(right, centre.y, fz), "steel", gallery)
	for i: int in 3:
		var mx: float = centre.x - w * 0.5 + w * float(i + 1) / 4.0
		var bar: Vector3 = Vector3(0.04, h, 0.05)
		_trim("Mullion%d" % i, bar, Vector3(mx, centre.y, z + 0.045), "steel", gallery)


## A live time conduit along the top of the back wall, dropping to a junction box beside the
## cabinet: the only coloured light source in the room.
func _build_conduit() -> void:
	var group: Node3D = _group("Conduit", _root)
	var z: float = -ROOM.z * 0.5 + 0.16
	var y: float = PANEL.y * 3.0 + 0.55
	var x0: float = -ROOM.x * 0.5
	var x1: float = 5.0
	var radius: float = 0.04
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://rendering/shaders/conduit_flow.gdshader") as Shader
	material.set_shader_parameter(&"pulse_length", 1.6)
	material.set_shader_parameter(&"base_glow", 0.2)
	material.set_shader_parameter(&"energy", 1.2)
	var run: MeshInstance3D = _pipe(group, "Run", x1 - x0, radius, material)
	run.position = Vector3((x0 + x1) * 0.5, y, z)
	run.rotation = Vector3(0, 0, PI * 0.5)
	var drop_len: float = y - 2.1
	var drop: MeshInstance3D = _pipe(group, "Drop", drop_len, radius, material)
	drop.position = Vector3(x1, y - drop_len * 0.5, z)
	var elbow: MeshInstance3D = MeshInstance3D.new()
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = radius * 1.5
	ball.height = radius * 3.0
	elbow.mesh = ball
	elbow.name = "Elbow"
	elbow.material_override = _mat("brass_plate")
	elbow.position = Vector3(x1, y, z)
	elbow.layers = RenderLayers.WORLD
	# No UV2 on the ball, so it stays out of the bake like the pipes it joins.
	elbow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_own(elbow, group)
	var x: float = x0 + 1.0
	var index: int = 0
	while x < x1 - 0.5:
		var bracket_at: Vector3 = Vector3(x, y, z - 0.06)
		_box("Bracket%d" % index, Vector3(0.04, 0.12, 0.2), bracket_at, "steel", group)
		_trim("Collar%d" % index, Vector3(0.05, 0.11, 0.11), Vector3(x, y, z), "brass_plate", group)
		x += PANEL.x
		index += 1
	_box("Junction", Vector3(0.34, 0.44, 0.2), Vector3(x1, 1.9, z - 0.06), "steel", group)
	var plate_at: Vector3 = Vector3(x1, 1.98, z + 0.045)
	_trim("JunctionPlate", Vector3(0.24, 0.1, 0.012), plate_at, "brass_plate", group)


func _pipe(
	parent: Node3D, label: String, length: float, radius: float, material: Material
) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 20
	mesh.rings = 1
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = material
	mi.layers = RenderLayers.WORLD
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter(&"conduit_length", length)
	mi.set_instance_shader_parameter(&"conduit_color", CONDUIT_COLOR)
	mi.set_instance_shader_parameter(&"conduit_flow", 1.0)
	mi.set_instance_shader_parameter(&"conduit_speed", -0.45)
	_own(mi, parent)
	return mi


func _build_lights() -> void:
	var door_c: float = (DOOR_Z.x + DOOR_Z.y) * 0.5
	var key_from: Vector3 = Vector3(CORRIDOR_END + 0.5, 3.05, door_c)
	var wash_from: Vector3 = Vector3(-1.9, ROOM.y - 0.25, -1.5)
	var wash_at: Vector3 = Vector3(-1.9, 0.9, EXHIBIT_Z + 0.2)
	var lights: Node3D = LookdevLights.build(key_from, wash_from, wash_at)
	_own(lights, _root)
	var lamp_at: Vector3 = Vector3(CORRIDOR_END + 0.06, 3.02, door_c)
	_trim("CorridorLamp", Vector3(0.1, 0.36, 0.9), lamp_at, "fluorescent_diffuser", lights)


func _build_mirror() -> void:
	var group: Node3D = _group("Mirror", _root)
	var size: Vector2 = Vector2(1.84, 3.0)
	var centre: Vector3 = Vector3(3.0, 0.1 + size.y * 0.5, -ROOM.z * 0.5 + 0.05)
	var mirror: PlanarMirror = PlanarMirror.new()
	mirror.name = "PlanarMirror"
	mirror.size = size
	mirror.position = centre
	_own(mirror, group)
	var z: float = centre.z - 0.01
	var w: float = 0.06
	var hw: float = size.x * 0.5 + w * 0.5
	var hh: float = size.y * 0.5 + w * 0.5
	var long: Vector3 = Vector3(size.x + w * 2.0, w, 0.1)
	var tall: Vector3 = Vector3(w, size.y, 0.1)
	_box("FrameTop", long, Vector3(centre.x, centre.y + hh, z), "steel", group)
	_box("FrameBottom", long, Vector3(centre.x, centre.y - hh, z), "steel", group)
	_box("FrameLeft", tall, Vector3(centre.x - hw, centre.y, z), "steel", group)
	_box("FrameRight", tall, Vector3(centre.x + hw, centre.y, z), "steel", group)
	# A fluorescent batten on either side, as at a washroom mirror: they light whoever stands
	# in front of it and lie long on the waxed floor.
	for side: float in [-1.0, 1.0]:
		var x: float = centre.x + side * (hw + 0.3)
		var label: String = "BattenL" if side < 0.0 else "BattenR"
		_box(label + "Body", Vector3(0.1, 1.36, 0.06), Vector3(x, 1.75, z), "steel", group)
		var tube_at: Vector3 = Vector3(x, 1.75, z + 0.045)
		_trim(label + "Tube", Vector3(0.045, 1.22, 0.04), tube_at, "fluorescent_diffuser", group)
		var glow: OmniLight3D = OmniLight3D.new()
		glow.name = label + "Light"
		glow.light_energy = 0.9
		glow.omni_range = 4.5
		glow.shadow_enabled = false
		glow.light_bake_mode = Light3D.BAKE_STATIC
		glow.light_volumetric_fog_energy = 0.0
		glow.position = Vector3(x, 1.75, z + 0.35)
		_own(glow, group)


func _build_gi() -> void:
	var probe: ReflectionProbe = ReflectionProbe.new()
	probe.name = "RoomProbe"
	# A little larger than the room with a short blend: the probe's influence fades out over
	# blend_distance inside its box, so a box exactly the room's size gives the floor and walls
	# (which lie on its faces) no reflection at all.
	probe.size = ROOM + Vector3.ONE * 0.2
	probe.blend_distance = 0.05
	probe.position = Vector3(0, ROOM.y * 0.5, 0)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.cull_mask = RenderLayers.REFLECTION_PROBE_MASK
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.max_distance = 30.0
	_own(probe, _root)
	var lightmap: LightmapGI = LightmapGI.new()
	lightmap.name = "LightmapGI"
	lightmap.quality = LightmapGI.BAKE_QUALITY_HIGH
	lightmap.bounces = 3
	lightmap.directional = true
	lightmap.interior = true
	lightmap.use_denoiser = true
	lightmap.texel_scale = 4.0
	lightmap.max_texture_size = 2048
	lightmap.environment_mode = LightmapGI.ENVIRONMENT_MODE_DISABLED
	lightmap.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_SUBDIV_8
	var baked: String = OUT.get_basename() + ".lmbake"
	if ResourceLoader.exists(baked) and not OS.get_cmdline_user_args().has("--unbaked"):
		lightmap.light_data = load(baked) as LightmapGIData
	_own(lightmap, _root)


func _build_plinths() -> void:
	var group: Node3D = _group("Plinths", _root)
	for i: int in LEVELS.size():
		var x: float = _plinth_x(i)
		var body: Vector3 = Vector3(0.56, 0.9, 0.56)
		_box("Plinth%d" % i, body, Vector3(x, 0.45, EXHIBIT_Z), "concrete_smooth", group)
		_box(
			"PlinthTop%d" % i, Vector3(0.6, 0.04, 0.6), Vector3(x, 0.92, EXHIBIT_Z), "steel", group
		)
		var foot: Vector3 = Vector3(0.62, 0.06, 0.62)
		_box("PlinthFoot%d" % i, foot, Vector3(x, 0.03, EXHIBIT_Z), "dark_enamel", group)


func _plinth_x(i: int) -> float:
	return -4.3 + float(i) * 0.95


func _build_props() -> void:
	var group: Node3D = _group("Props", _root)
	var builder: LookdevProps = LookdevProps.new()
	var makers: Array[Callable] = [
		builder.cake,
		builder.plant,
		builder.thermos,
		builder.toolbox,
		builder.extinguisher,
		builder.hardhat,
	]
	for i: int in makers.size():
		var made: Variant = makers[i].call()
		var prop: Node3D = made
		prop.name = "Level%d" % i
		prop.position = Vector3(_plinth_x(i), 0.94, EXHIBIT_Z)
		prop.set_meta(&"lookdev_level", LEVELS[i])
		_own(prop, group)
	var cabinet: Node3D = builder.cabinet()
	cabinet.name = "FlowCabinet"
	cabinet.position = Vector3(4.75, 0.0, -2.9)
	cabinet.rotation = Vector3(0, deg_to_rad(-18.0), 0)
	_own(cabinet, group)


func _build_effects() -> void:
	var group: Node3D = _group("Effects", _root)
	var key: SpotLight3D = _root.get_node(^"Lights/CorridorKey") as SpotLight3D
	# Haze and dust hanging in the corridor light's shaft, where it crosses the chamber.
	var haze: FogVolume = FogVolume.new()
	haze.name = "ShaftHaze"
	haze.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	haze.size = Vector3(8.0, 3.0, 3.2)
	haze.position = Vector3(-2.6, 1.5, -0.5)
	var haze_material: FogMaterial = FogMaterial.new()
	haze_material.density = 0.009
	haze_material.edge_fade = 0.5
	haze.material = haze_material
	_own(haze, group)
	var dust: DustMotes = DustMotes.new()
	dust.name = "Dust"
	dust.count = 2600
	dust.extents = Vector3(3.4, 1.25, 1.3)
	dust.freeze = true
	dust.position = Vector3(-3.0, 1.3, -0.55)
	_own(dust, group)
	dust.light = key
