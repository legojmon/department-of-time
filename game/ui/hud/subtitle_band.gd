class_name SubtitleBand
extends Control
## Spoken lines at the bottom of the screen: the speaker's name in brass over the line, on
## an ink band at least 75 % opaque, text at least 22 px at 1080p and scaled by the
## subtitle size setting up to 1.5x (doc 20 §1). A new line replaces the one on screen.

## Widest a line runs before it wraps, at 1x.
const MAX_WIDTH: float = 1040.0

var _scale: float = 1.0
var _band: PanelContainer
var _speaker: Label
var _line: Label
var _timer: SceneTreeTimer
var _fade: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_band = PanelContainer.new()
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(UiStyle.INK, UiStyle.SUBTITLE_BAND_ALPHA)
	style.set_corner_radius_all(3)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 12.0
	style.shadow_color = Color(UiStyle.INK, 0.35)
	style.shadow_size = 10
	_band.add_theme_stylebox_override(&"panel", style)
	_band.visible = false
	add_child(_band)
	var column: VBoxContainer = UiBuild.vbox(2)
	_band.add_child(column)
	_speaker = UiBuild.label("", &"TrackedLabel")
	UiBuild.tint(_speaker, UiStyle.BRASS)
	_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_speaker)
	_line = UiBuild.label("", &"SubtitleLabel")
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_line)
	set_text_scale(_scale)


## Shows [param text_key] spoken by [param speaker_key] (empty for none) for [param seconds].
func show_line(speaker_key: String, text_key: String, seconds: float) -> void:
	_speaker.text = speaker_key
	_speaker.visible = not speaker_key.is_empty()
	_line.text = text_key
	_layout()
	_layout.call_deferred()
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_band.visible = true
	_fade = UiMotion.fade(_band, 1.0, UiStyle.MOTION_FAST)
	_timer = get_tree().create_timer(maxf(seconds, 0.5), false)
	_timer.timeout.connect(_on_timeout.bind(_timer))


## Removes the line on screen.
func clear_line() -> void:
	_band.visible = false
	_timer = null


## Sets the subtitle size factor (1.0 to 1.5).
func set_text_scale(factor: float) -> void:
	_scale = clampf(factor, 1.0, 1.5)
	var font_size: int = roundi(UiStyle.SUBTITLE_MIN_SIZE * _scale)
	_line.add_theme_font_size_override(&"font_size", font_size)
	_layout()


## Size of the line text in pixels at 1080p.
func text_size() -> int:
	return _line.get_theme_font_size(&"font_size")


## True while a line shows.
func is_showing() -> bool:
	return _band.visible


func _layout() -> void:
	var width: float = MAX_WIDTH * _scale
	var font: Font = _line.get_theme_font(&"font")
	var text_width: float = (
		font.get_string_size(tr(_line.text), HORIZONTAL_ALIGNMENT_LEFT, -1, text_size()).x
	)
	_line.custom_minimum_size = Vector2(minf(text_width + 4.0, width), 0.0)
	_band.reset_size()
	var band_size: Vector2 = _band.get_combined_minimum_size()
	_band.size = band_size
	_band.position = Vector2(-band_size.x * 0.5, -band_size.y)


func _on_timeout(timer: SceneTreeTimer) -> void:
	if timer != _timer:
		return
	_fade = UiMotion.fade(_band, 0.0, UiStyle.MOTION_SLOW)
	_fade.tween_callback(clear_line)
