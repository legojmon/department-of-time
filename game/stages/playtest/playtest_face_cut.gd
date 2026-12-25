class_name PlaytestFaceCut
extends CanvasLayer
## The third-person cut to the wearer's face while the T-01 trades with the wearer's own time
## (docs/DECISIONS.md C24, P33, P36). As soon as the body has visibly aged or grown younger
## the whole screen cuts to a portrait against black: the camera creeps in while the face
## greys, creases and takes on colour (or loses it again). The age runs in a status window
## below, the other side of the trade in a second one. Letting go of F cuts back.
##
## The portrait has a world of its own ([PlayerAgingRig] in a [SubViewport]); while it covers
## the screen the room is not drawn. Rooms whose amounts are hours or days never move the
## body enough to show it (design 13 section 3).

## The cut came in or went out.
signal shown_changed(on: bool)

const RIG: PackedScene = preload("res://entities/player/aging/player_aging_rig.tscn")
const PICTURE: Shader = preload("res://stages/playtest/playtest_face_cut.gdshader")
## Years the wearer must have moved since the transfer started before the cut comes in.
const SHOW_AFTER_YEARS: float = 0.4
## Seconds the cut stays after the transfer stops.
const LINGER_S: float = 1.5
## Camera distance and turn at the start and the end of the creep.
const DISTANCE: Vector2 = Vector2(1.22, 0.8)
const YAW: Vector2 = Vector2(20.0, 8.0)
const CREEP_S: float = 7.0
const MARGIN: float = 84.0
const WINDOW: Vector2 = Vector2(640.0, 272.0)

## The figure in the portrait.
var body: PlayerAgingRig

var _wearer: WearerVessel
var _tool: T01Tool
var _viewport: SubViewport
var _camera: Camera3D
var _wrist: OmniLight3D
var _screen: Control
var _picture: ShaderMaterial
var _tube: GlassScreen
var _face: Node2D
var _other: StatusWindow
## The wearer took part in the running transfer; the age when it started.
var _coupled: bool = false
var _start_years: float = 0.0
var _shown: bool = false
var _linger: float = 0.0
var _creep: float = 0.0
var _clock: float = 0.0
var _strain: float = 0.0
var _cut: float = 0.0


## Watches [param tool] trade with [param wearer].
func bind(wearer: WearerVessel, tool: T01Tool) -> void:
	_wearer = wearer
	_tool = tool
	layer = 11
	_build_view()
	_build_screen()


func _exit_tree() -> void:
	if _shown:
		get_viewport().disable_3d = false


## True while the portrait is on screen.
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
	if running and absf(years - _start_years) >= SHOW_AFTER_YEARS:
		_linger = LINGER_S
		if not _shown:
			_show(true)
	elif not running:
		_coupled = false
		_linger = maxf(_linger - delta, 0.0)
		if _shown and _linger <= 0.0:
			_show(false)
	if _shown:
		_update(delta, years, running)


func _update(delta: float, years: float, running: bool) -> void:
	var ageing: bool = years >= _start_years
	var goal: float = _tool.flow_rate() if running else 0.0
	_strain = lerpf(goal, _strain, exp(-delta * 5.0))
	body.set_age_years(years)
	body.set_strain(_strain if ageing else _strain * 0.35, _clock)
	_creep = minf(_creep + delta / CREEP_S, 1.0)
	var along: float = smoothstep(0.0, 1.0, _creep)
	var drift: Vector2 = Vector2(sin(_clock * 0.7), sin(_clock * 0.9 + 1.3)) * 0.5
	_camera.transform = body.get_closeup_transform(
		lerpf(DISTANCE.x, DISTANCE.y, along),
		lerpf(YAW.x, YAW.y, along) + drift.x,
		1.5 + drift.y,
		0.05
	)
	# The arc at the wrist lights the face from below, in the colour of the side it is on.
	var flicker: float = 0.72 + 0.28 * sin(_clock * 31.0) * sin(_clock * 17.3 + 0.8)
	_wrist.light_color = UiStyle.FUTURE if ageing else UiStyle.PAST
	_wrist.light_energy = 0.55 * _strain * flicker
	_cut = move_toward(_cut, 0.0, delta * 4.0)
	_picture.set_shader_parameter(&"cut", _cut)
	_tube.position = Vector2(MARGIN, _screen.size.y - MARGIN - WINDOW.y)
	_tube.lean = Vector2(0.2, 0.05)
	_tube.hue = UiStyle.FUTURE if ageing else UiStyle.PAST
	_tube.power = move_toward(_tube.power, 1.0, delta / 0.24)
	_tube.tear = _cut
	_tube.refresh()
	_update_other(delta, running, ageing)


## The other side of the trade keeps its status in the opposite corner.
func _update_other(delta: float, running: bool, ageing: bool) -> void:
	if running:
		_other.vessel = _tool.coupled(T01Tool.SIDE_PAST if ageing else T01Tool.SIDE_FUTURE)
		_other.role = StatusWindow.Role.GIVES if ageing else StatusWindow.Role.TAKES
		_other.change_ms = -_tool.moved_ms() if ageing else _tool.moved_ms()
		_other.running = _strain > 0.05
	_other.lean = Vector2(-0.2, 0.05)
	_other.advance(delta)
	_other.position = _screen.size - Vector2(MARGIN, MARGIN) - _other.extent


func _show(on: bool) -> void:
	_shown = on
	_screen.visible = on
	_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	)
	# One picture at a time: the room behind the portrait costs nothing.
	get_viewport().disable_3d = on
	if on:
		_viewport.size = Vector2i(get_viewport().get_visible_rect().size * _pixel_scale())
		_creep = 0.0
		_tube.power = 0.0
		_cut = 1.0
		_strain = 0.0
	else:
		_other.vessel = null
	shown_changed.emit(on)


## Pixels of the portrait for each pixel of the interface.
func _pixel_scale() -> Vector2:
	var stretch: Vector2 = get_viewport().get_stretch_transform().get_scale()
	return stretch * (0.8 if Settings.get_int(&"video", &"quality_tier") == 0 else 1.0)


## "40세 8개월", what it was before, and the whole life the years are taken from.
func _draw_window() -> void:
	var years: float = _wearer.age_years()
	var change: float = years - _start_years
	var ink: Color = UiStyle.FUTURE if change >= 0.0 else UiStyle.PAST
	var left: float = 40.0
	var right: float = WINDOW.x - 40.0
	ScreenInk.line(_face, ScreenInk.bold, Vector2(left, 62.0), _wearer.display_name(), 32, ink)
	ScreenInk.line(
		_face,
		ScreenInk.bold,
		Vector2(right, 61.0),
		tr("status.takes" if change >= 0.0 else "status.gives"),
		25,
		Color(ink, 0.85),
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	var whole: int = floori(years)
	var x: float = left - 4.0
	x += ScreenInk.line(_face, ScreenInk.plain, Vector2(x, 174.0), str(whole), 128, ink)
	var rest: String = tr("status.age").format({"months": floori((years - whole) * 12.0)})
	ScreenInk.line(_face, ScreenInk.bold, Vector2(x + 4.0, 174.0), rest, 44, Color(ink, 0.9))
	ScreenInk.line(
		_face,
		ScreenInk.bold,
		Vector2(right, 174.0),
		TimeUnits.format_amount(roundi(change * TimeUnits.MS_PER_YEAR), true).get_slice(" ", 0),
		44,
		ink,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	var life: float = AgingShapeCurve.OLDEST_AGE
	var strip: Rect2 = Rect2(left, 200.0, WINDOW.x - left * 2.0, 34.0)
	ScreenInk.bars(_face, strip, years / life, 1848, ink)
	for mark: float in [_start_years, years]:
		var at: float = strip.position.x + strip.size.x * clampf(mark / life, 0.0, 1.0)
		_face.draw_rect(
			Rect2(at - 1.5, strip.position.y - 7.0, 3.0, 48.0),
			Color(ink, 0.8) if mark == _start_years else Color.WHITE
		)


func _build_view() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "Portrait"
	_viewport.own_world_3d = true
	_viewport.size = Vector2i(1280, 720)
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.positional_shadow_atlas_size = 2048
	_viewport.audio_listener_enable_3d = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = _environment()
	_viewport.add_child(world)
	body = RIG.instantiate() as PlayerAgingRig
	body.name = "WearerCloseUp"
	_viewport.add_child(body)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 24.0
	_camera.near = 0.1
	_viewport.add_child(_camera)
	_spot(Vector3(-1.25, 2.6, 0.95), 1.35, 15.0)
	_spot(Vector3(1.05, 2.4, -1.15), 0.9, 20.0)
	_wrist = OmniLight3D.new()
	_wrist.name = "Wrist"
	_wrist.position = Vector3(0.42, 1.08, 0.62)
	_wrist.omni_range = 2.2
	_wrist.light_energy = 0.0
	_viewport.add_child(_wrist)


func _spot(at: Vector3, energy: float, angle: float) -> void:
	var light: SpotLight3D = SpotLight3D.new()
	light.light_energy = energy
	light.light_size = 0.5
	light.shadow_enabled = true
	light.shadow_blur = 2.0
	light.shadow_normal_bias = 3.0
	light.spot_range = 7.0
	light.spot_attenuation = 1.0
	light.spot_angle = angle
	light.spot_angle_attenuation = 0.6
	_viewport.add_child(light)
	light.look_at_from_position(at, Vector3(0.0, 1.6, 0.05), Vector3.UP)


static func _environment() -> Environment:
	var world: Environment = Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = Color(0.004, 0.004, 0.005)
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = Color(0.8, 0.8, 0.8)
	world.ambient_light_energy = 0.03
	world.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.tonemap_white = 3.0
	return world


func _build_screen() -> void:
	_screen = Control.new()
	_screen.name = "CloseUp"
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.visible = false
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture: TextureRect = TextureRect.new()
	picture.texture = _viewport.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture = ShaderMaterial.new()
	_picture.shader = PICTURE
	picture.material = _picture
	_screen.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tube = GlassScreen.new()
	_tube.extent = WINDOW
	_screen.add_child(_tube)
	_face = _tube.page
	_face.draw.connect(_draw_window)
	_other = StatusWindow.new()
	_screen.add_child(_other)
