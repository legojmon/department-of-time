class_name PlaytestShaftKit
extends RefCounted
## Builders for the Bureau's central shaft (C28, docs/research/level-architecture.md section
## 6.3): an octagonal concrete well from the ground-floor hall down to the reservoir, a ring
## ledge and a lit lobby window on every floor, vertical time pipes that are grey near the top
## and carry more colour the deeper they go, frosted grey daylight from the frozen city above
## and the reservoir's colour glowing at the bottom. Static helpers that [PlaytestShaft]
## calls once; everything is built in code.

## Inner radius of the shaft (to the face of the walls), in metres.
const RADIUS: float = 10.0
const SIDES: int = 8
## Height between floors.
const FLOOR_STEP: float = 12.0
## Departments from the ground floor down (docs/research/level-architecture.md 6.3).
const FLOORS: PackedStringArray = [
	"G  총무과 출근 홀",
	"B1  신입교육부",
	"B2  시설관리부",
	"B3  운송관리부",
	"B4  자원분배부",
	"B5  안전관리부",
	"B6  시간연구부",
	"B7  폐기물처리부",
	"B8  인적자원부",
	"B9  중앙시간저장소",
	"B10  중앙정산부",
]
## Top of the shaft (the frosted roof light), and the reservoir surface at the bottom.
const TOP_Y: float = 22.0
const BOTTOM_Y: float = -128.0
const PIPES: int = 16
## Hues of the live pipes and the reservoir: lived time in many colours.
const LIVE_HUES: PackedFloat32Array = [0.06, 0.12, 0.55, 0.85, 0.33, 0.95, 0.62, 0.02]
const RESERVOIR_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded;
uniform float energy = 3.0;
vec3 hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = sin(a * 3.0 + r * 9.0 - TIME * 0.35) * 0.5 + 0.5;
	float ripple = sin(r * 26.0 - TIME * 1.1) * 0.5 + 0.5;
	vec3 colour = mix(hue(fract(a / 6.2832 + TIME * 0.02)), hue(fract(r * 0.8 + 0.1)), swirl);
	colour = mix(colour, vec3(1.0, 0.92, 0.8), pow(1.0 - r, 3.0) * 0.6);
	ALBEDO = colour * energy * (0.6 + ripple * 0.4) * smoothstep(1.02, 0.85, r);
}
"""


## Number of live pipes on floor [param floor_index] (0 = G): none at the top, more with depth.
static func live_pipes(floor_index: int) -> int:
	return clampi(roundi(float(floor_index) * 1.4), 0, PIPES)


## Height of the ledge of floor [param floor_index].
static func floor_y(floor_index: int) -> float:
	return -FLOOR_STEP * floor_index


## The eight walls from the top to the bottom, with a ledge, a lobby window, a floor number and
## pipes on every floor.
static func build_shaft(parent: Node3D) -> void:
	var walls: Node3D = _group(parent, "Walls")
	var concrete: ShaderMaterial = PlaytestKit.panel_material(
		Color(0.42, 0.42, 0.41), Vector2(2.4, 1.2), 0.85
	)
	var side_width: float = 2.0 * (RADIUS + 0.6) * tan(PI / SIDES) + 0.05
	var height: float = TOP_Y - BOTTOM_Y + 4.0
	for side: int in SIDES:
		var angle: float = TAU * side / SIDES
		var wall: MeshInstance3D = PlaytestKit.box(
			walls, "Wall%d" % side, Vector3.ZERO, Vector3(side_width, height, 1.2), concrete
		)
		wall.transform = _facing(angle, RADIUS + 0.6, (TOP_Y + BOTTOM_Y) * 0.5)
	for floor_index: int in FLOORS.size():
		_build_floor(parent, floor_index)
	_build_pipes(parent)


## The frosted roof light of grey daylight and the reservoir's colour at the bottom, with the
## two lights that make "grey above, colour below".
static func build_light(parent: Node3D) -> void:
	var lights: Node3D = _group(parent, "ShaftLight")
	var roof: MeshInstance3D = PlaytestKit.cylinder(
		lights,
		"FrostedRoof",
		Vector3(0.0, TOP_Y, 0.0),
		RADIUS + 0.2,
		0.2,
		PlaytestKit.emissive_material(Color(0.82, 0.84, 0.86), 1.6),
		PlaytestKit.NO_COLLISION,
		SIDES
	)
	roof.rotation = Vector3(0.0, PI / SIDES, 0.0)
	var daylight: SpotLight3D = SpotLight3D.new()
	daylight.name = "Daylight"
	daylight.position = Vector3(0.0, TOP_Y - 1.0, 0.0)
	daylight.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	daylight.light_color = Color(0.82, 0.85, 0.9)
	daylight.light_energy = 9.0
	daylight.spot_range = 70.0
	daylight.spot_angle = 62.0
	daylight.spot_attenuation = 1.4
	daylight.light_volumetric_fog_energy = 0.5
	lights.add_child(daylight)
	var pool: MeshInstance3D = PlaytestKit.cylinder(
		lights,
		"Reservoir",
		Vector3(0.0, BOTTOM_Y, 0.0),
		RADIUS + 0.4,
		0.4,
		_reservoir_material(),
		PlaytestKit.LAYER_WORLD,
		48
	)
	pool.set_meta(&"surface", &"glass")
	var glow: OmniLight3D = OmniLight3D.new()
	glow.name = "ReservoirGlow"
	glow.position = Vector3(0.0, BOTTOM_Y + 5.0, 0.0)
	glow.light_color = Color(1.0, 0.62, 0.42)
	glow.light_energy = 16.0
	glow.omni_range = 70.0
	glow.omni_attenuation = 1.6
	glow.light_volumetric_fog_energy = 1.4
	lights.add_child(glow)
	var tint: OmniLight3D = OmniLight3D.new()
	tint.name = "ReservoirTint"
	tint.position = Vector3(4.0, BOTTOM_Y + 3.0, -3.0)
	tint.light_color = Color(0.45, 0.6, 1.0)
	tint.light_energy = 9.0
	tint.omni_range = 40.0
	tint.omni_attenuation = 1.8
	tint.light_volumetric_fog_energy = 1.0
	lights.add_child(tint)


static func _build_floor(parent: Node3D, floor_index: int) -> void:
	var y: float = floor_y(floor_index)
	var level: Node3D = _group(parent, "Floor%d" % floor_index)
	var slab: ShaderMaterial = PlaytestKit.panel_material(Color(0.3, 0.3, 0.3), Vector2(1.2, 1.2))
	var rail: StandardMaterial3D = PlaytestKit.plain_material(Color(0.12, 0.12, 0.12), 0.5, 0.7)
	var ledge_width: float = 2.0 * RADIUS * tan(PI / SIDES)
	for side: int in SIDES:
		var angle: float = TAU * side / SIDES
		var ledge: MeshInstance3D = PlaytestKit.box(
			level, "Ledge%d" % side, Vector3.ZERO, Vector3(ledge_width, 0.35, 1.6), slab
		)
		ledge.transform = _facing(angle, RADIUS - 0.8, y - 0.175)
		var bar: MeshInstance3D = PlaytestKit.box(
			level,
			"Rail%d" % side,
			Vector3.ZERO,
			Vector3(ledge_width * 0.98, 0.06, 0.06),
			rail,
			PlaytestKit.NO_COLLISION
		)
		bar.transform = _facing(angle, RADIUS - 1.55, y + 1.05)
	# The lobby window on the north side: the fixed node of every floor, lit warm.
	var window_light: Color = Color(1.0, 0.86, 0.64)
	var pane: MeshInstance3D = PlaytestKit.box(
		level,
		"LobbyWindow",
		Vector3.ZERO,
		Vector3(5.2, 2.6, 0.05),
		PlaytestKit.emissive_material(window_light, 0.9 if floor_index < 10 else 0.2),
		PlaytestKit.NO_COLLISION
	)
	pane.transform = _facing(0.0, RADIUS - 0.02, y + 1.5)
	var mullion: StandardMaterial3D = PlaytestKit.plain_material(Color(0.08, 0.08, 0.08), 0.5)
	for offset: float in [-1.3, 0.0, 1.3]:
		var post: MeshInstance3D = PlaytestKit.box(
			level,
			"Mullion",
			Vector3.ZERO,
			Vector3(0.08, 2.6, 0.08),
			mullion,
			PlaytestKit.NO_COLLISION
		)
		post.transform = (
			_facing(0.0, RADIUS - 0.06, y + 1.5)
			* Transform3D(Basis.IDENTITY, Vector3(offset, 0.0, 0.0))
		)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "LobbyLight"
	lamp.transform = _facing(0.0, RADIUS - 1.2, y + 2.2)
	lamp.light_color = window_light
	lamp.light_energy = 1.6
	lamp.omni_range = 7.0
	level.add_child(lamp)
	var name_label: Label3D = PlaytestDressing.text_label(
		level, FLOORS[floor_index], PlaytestRoom.BODY_FONT, 150, Color(0.85, 0.84, 0.8)
	)
	name_label.transform = _facing(0.0, RADIUS - 0.06, y + 3.4)
	name_label.shaded = false
	# Huge floor numbers on two other walls, read from the cage.
	for side: int in [3, 5]:
		var number: Label3D = PlaytestDressing.text_label(
			level,
			FLOORS[floor_index].get_slice(" ", 0),
			PlaytestRoom.DISPLAY_FONT,
			1400,
			Color(0.16, 0.16, 0.16)
		)
		number.transform = _facing(TAU * side / SIDES, RADIUS - 0.01, y + 5.0)


static func _build_pipes(parent: Node3D) -> void:
	var pipes: Node3D = _group(parent, "Pipes")
	var dead: StandardMaterial3D = PlaytestKit.plain_material(Color(0.36, 0.36, 0.36), 0.45, 0.7)
	var live: Array[StandardMaterial3D] = []
	for hue: float in LIVE_HUES:
		var material: StandardMaterial3D = PlaytestKit.emissive_material(
			Color.from_hsv(hue, 0.7, 1.0), 1.05
		)
		live.append(material)
	for floor_index: int in FLOORS.size():
		var top: float = floor_y(floor_index) + FLOOR_STEP * 0.5
		var length: float = FLOOR_STEP
		if floor_index == 0:
			top = TOP_Y
			length = TOP_Y - floor_y(0) + FLOOR_STEP * 0.5
		var lit: int = live_pipes(floor_index)
		for pipe: int in PIPES:
			# Pipes sit in pairs either side of each wall's middle, clear of the lobby window.
			var wall: int = floori(pipe * 0.5)
			var angle: float = TAU * wall / SIDES + (0.16 if pipe % 2 == 0 else -0.16)
			if wall == 0:
				angle += 0.18 if pipe % 2 == 0 else -0.18
			var material: Material = live[pipe % live.size()] if pipe < lit else dead
			var at: Vector3 = Vector3(sin(angle), 0.0, -cos(angle)) * (RADIUS - 0.25)
			PlaytestKit.cylinder(
				pipes,
				"Pipe%d_%d" % [floor_index, pipe],
				at + Vector3.UP * (top - length * 0.5),
				0.16,
				length,
				material,
				PlaytestKit.NO_COLLISION,
				12
			)


static func _reservoir_material() -> ShaderMaterial:
	var shader: Shader = Shader.new()
	shader.code = RESERVOIR_SHADER_CODE
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	return material


## A transform that stands a piece [param distance] from the axis at [param angle] (0 = north,
## -Z), at height [param y], with its front (+Z) towards the axis.
static func _facing(angle: float, distance: float, y: float) -> Transform3D:
	var outward: Vector3 = Vector3(sin(angle), 0.0, -cos(angle))
	var basis: Basis = Basis(Vector3.UP, -angle)
	return Transform3D(basis, outward * distance + Vector3.UP * y)


static func _group(parent: Node3D, group_name: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = group_name
	parent.add_child(node)
	return node
