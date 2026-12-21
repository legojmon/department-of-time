class_name PlaytestFaceCut
extends CanvasLayer
## The third-person close-up of the wearer's face while the T-01 trades with the wearer's
## own time (docs/DECISIONS.md C24, P33; design 10 section 5): the room's relay camera cuts
## in as soon as the body has visibly aged or grown younger, and shows the face going grey,
## wrinkled and coloured (or back) as the years run through the wrist. It stays a moment
## after F is let go, then cuts out.
##
## The face belongs to a [WearerBody] standing where the player stands, on its own render
## layer: the first-person camera leaves that layer out and the close-up camera, in a
## [SubViewport] of the same world, draws it with its own key light. Scale rooms whose
## amounts are hours or days never move the body enough to show it (design 13 section 3).

## Render layer of the close-up body (layer 6).
const LAYER_CLOSE_UP: int = 1 << 5
## Layers the close-up camera leaves out: the first-person tool (3), the mirror body (4)
## and its shadow proxy (5).
const HIDDEN_FROM_CLOSE_UP: int = (1 << 2) | (1 << 3) | (1 << 4)
## Years the wearer must have moved since the transfer started before the cut comes in.
const SHOW_AFTER_YEARS: float = 0.4
## Seconds the cut stays after the transfer stops.
const LINGER_S: float = 2.4
const FADE_S: float = 0.18
const PANEL_SIZE: Vector2 = Vector2(600, 450)
const VIEW_SIZE: Vector2i = Vector2i(800, 600)
## Distance of the camera from the face at the start and at the end of the push-in.
const DISTANCE_FAR: float = 1.1
const DISTANCE_NEAR: float = 0.78
const PAST_COLOR: Color = Color("67BAFF")
const FUTURE_COLOR: Color = Color("FFA659")
const PAPER: Color = Color(0.93, 0.91, 0.86)

## The body the close-up shows.
var body: WearerBody

var _player: PlayerController
var _wearer: WearerVessel
var _tool: T01Tool
var _viewport: SubViewport
var _camera: Camera3D
var _key: OmniLight3D
var _rim: OmniLight3D
var _panel: Control
var _age_label: Label
var _amount_label: Label
var _rec_label: Label
## The wearer took part in the running transfer; the age when it started.
var _coupled: bool = false
var _start_years: float = 0.0
var _shown: bool = false
var _linger: float = 0.0
var _push: float = 0.0
var _clock: float = 0.0
var _room_label: String = ""


## Watches [param tool] of [param player] trade with [param wearer]; [param room_label] names
## the relay ("B1-09").
func bind(
	player: PlayerController, wearer: WearerVessel, tool: T01Tool, room_label: String
) -> void:
	_player = player
	_wearer = wearer
	_tool = tool
	_room_label = room_label
	player.camera().cull_mask &= ~LAYER_CLOSE_UP
	body = WearerBody.new()
	body.name = "WearerCloseUp"
	body.visible = false
	player.get_parent().add_child(body)
	body.render_layers = LAYER_CLOSE_UP
	_build_view()
	_build_panel()


## True while the close-up is on screen.
func is_showing() -> bool:
	return _shown


func _process(delta: float) -> void:
	if _tool == null or not is_instance_valid(_wearer):
		return
	_clock += delta
	var years: float = _wearer.age_years()
	var running: bool = (
		_tool.is_transferring()
		and (
			_tool.coupled(T01Tool.SIDE_PAST) == _wearer
			or _tool.coupled(T01Tool.SIDE_FUTURE) == _wearer
		)
	)
	if running and not _coupled:
		_coupled = true
		_start_years = years
		_push = 0.0
	if running and absf(years - _start_years) >= SHOW_AFTER_YEARS:
		_linger = LINGER_S
		if not _shown:
			_show(true)
	elif not running:
		_coupled = false
		_linger = maxf(_linger - delta, 0.0)
		if _shown and _linger <= 0.0:
			_show(false)
	if not _shown:
		return
	var ageing: bool = _tool.coupled(T01Tool.SIDE_FUTURE) == _wearer
	body.years = years
	body.tremble = _tool.flow_rate() if running and ageing else 0.0
	body.flow_glow = _tool.flow_rate() if running else 0.0
	body.flow_color = FUTURE_COLOR if ageing else PAST_COLOR
	_push = minf(_push + delta / 5.0, 1.0)
	_place_body()
	_place_camera()
	_update_text(years, running)


func _show(on: bool) -> void:
	_shown = on
	body.visible = on
	_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	)
	if on:
		body.years = _wearer.age_years()
		_place_body()
		_place_camera()
	var tween: Tween = create_tween()
	tween.tween_property(_panel, ^"modulate:a", 1.0 if on else 0.0, FADE_S)


## Stands the body where the player stands, facing where the player looks.
func _place_body() -> void:
	var yaw: float = _player.camera().global_basis.get_euler().y
	var feet: Vector3 = _player.global_position
	var stature: float = BodyMetrics.DEFAULT_STATURE_M
	var aging: PlaytestAging = _player.get_parent().get_node_or_null(^"Aging") as PlaytestAging
	if aging != null:
		stature = aging.senescence.stature_m
	var size: float = stature / WearerBody.MODEL_STATURE_M
	body.global_transform = Transform3D(
		Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * size), feet
	)


## The relay's view: in front of the face, a little to one side and below, pushing in over the
## cut; pulled in front of any wall between it and the face.
func _place_camera() -> void:
	var head: Vector3 = body.head_position()
	var facing: Vector3 = body.face_direction()
	var side: Vector3 = facing.cross(Vector3.UP).normalized()
	var distance: float = lerpf(DISTANCE_FAR, DISTANCE_NEAR, smoothstep(0.0, 1.0, _push))
	var reach: Vector3 = facing * distance + side * 0.1 + Vector3.DOWN * 0.03
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		head + facing * 0.12, head + reach, PlayerController.LAYER_WORLD
	)
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		var at: Vector3 = hit["position"]
		reach = reach.normalized() * maxf((at - head).length() - 0.08, 0.3)
	# A slow handheld drift so the frame is not dead still.
	var drift: Vector3 = Vector3(sin(_clock * 0.7), sin(_clock * 0.9 + 1.3), 0.0) * 0.006
	_camera.global_position = head + reach + drift
	_camera.look_at(head + facing * 0.05 + Vector3.DOWN * 0.03, Vector3.UP)
	_key.global_position = head + facing * 0.7 + side * -0.5 + Vector3.UP * 0.45
	_rim.global_position = head - facing * 0.5 + side * 0.45 + Vector3.UP * 0.25


func _update_text(years: float, running: bool) -> void:
	var whole: int = floori(years)
	var months: int = floori((years - whole) * 12.0)
	_age_label.text = "%d세 %d개월" % [whole, months]
	var change: float = years - _start_years
	var sign_text: String = "+" if change >= 0.0 else "\u2212"
	_amount_label.text = (
		"직원 부담  %s%s"
		% [sign_text, TimeUnits.format_amount(roundi(absf(change) * 31_536_000_000.0))]
	)
	_amount_label.modulate = FUTURE_COLOR if change >= 0.0 else PAST_COLOR
	var blink: bool = fmod(_clock, 1.0) < 0.6
	_rec_label.text = (
		"%s  중계기 %s · 근접   %s" % ["●" if blink else "○", _room_label, "이체 중" if running else "정지"]
	)


func _build_view() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "CloseUpView"
	_viewport.size = VIEW_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.name = "RelayCamera"
	_camera.fov = 30.0
	_camera.near = 0.03
	_camera.cull_mask = 0xFFFFF & ~HIDDEN_FROM_CLOSE_UP
	_viewport.add_child(_camera)
	_key = _face_light("Key", Color(0.92, 0.95, 1.0), 2.2)
	_rim = _face_light("Rim", Color(1.0, 0.78, 0.55), 1.6)


func _face_light(light_name: String, color: Color, energy: float) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.name = light_name
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 2.5
	light.light_cull_mask = LAYER_CLOSE_UP
	light.shadow_enabled = false
	_viewport.add_child(light)
	return light


func _build_panel() -> void:
	layer = 9
	_panel = Control.new()
	_panel.name = "CloseUp"
	_panel.modulate.a = 0.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_left = -PANEL_SIZE.x - 36.0
	_panel.offset_right = -36.0
	_panel.offset_top = 120.0
	_panel.offset_bottom = 120.0 + PANEL_SIZE.y + 64.0
	add_child(_panel)
	var frame: Panel = Panel.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.02, 0.025, 0.92)
	style.border_color = Color(0.75, 0.74, 0.7, 0.85)
	style.set_border_width_all(2)
	frame.add_theme_stylebox_override(&"panel", style)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(frame)
	var picture: TextureRect = TextureRect.new()
	picture.texture = _viewport.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.position = Vector2(8, 32)
	picture.size = PANEL_SIZE - Vector2(16, 8)
	picture.material = _relay_material()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(picture)
	_rec_label = _text(PlaytestRoom.GAUGE_FONT, 18, PAPER, Vector2(12, 4), Vector2(560, 26))
	_age_label = _text(
		PlaytestRoom.DISPLAY_FONT, 44, PAPER, Vector2(16, PANEL_SIZE.y - 40), Vector2(300, 56)
	)
	_amount_label = _text(
		PlaytestRoom.GAUGE_FONT, 22, FUTURE_COLOR, Vector2(300, PANEL_SIZE.y - 24), Vector2(290, 36)
	)
	_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _text(font: Font, size: int, color: Color, at: Vector2, extent: Vector2) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override(&"shadow_offset_y", 2)
	label.position = at
	label.size = extent
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(label)
	return label


## Scan lines, grain and a vignette: the look of the bureau's relay feed.
static func _relay_material() -> ShaderMaterial:
	var shader: Shader = Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec4 picture = texture(TEXTURE, UV);
	float line = 0.93 + 0.07 * sin(UV.y * 900.0);
	float grain = fract(sin(dot(UV * 917.0 + TIME, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 centre = UV - 0.5;
	float vignette = 1.0 - dot(centre, centre) * 1.1;
	COLOR = vec4(picture.rgb * line * vignette + (grain - 0.5) * 0.035, 1.0);
}
"""
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	return material
