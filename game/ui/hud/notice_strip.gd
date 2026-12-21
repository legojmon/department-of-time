class_name NoticeStrip
extends Control
## Short notices near the top of the screen: the facility's announcements and the bureau's
## one-line messages ("반출 결재."). A notice slides down into place on a glass strip with a
## brass rule, stays for its time and fades; notices that arrive meanwhile wait their turn.

## Shortest time a notice stays.
const MIN_SECONDS: float = 1.2

var _queue: Array[Dictionary] = []
var _showing: bool = false
var _strip: BureauPanel
var _text: Label
var _rest: Vector2 = Vector2.ZERO
var _timer: SceneTreeTimer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_strip = BureauPanel.new()
	_strip.surface = BureauPanel.Surface.GLASS
	_strip.padding = Vector4(22.0, 10.0, 24.0, 10.0)
	_strip.corner_ticks = false
	_strip.visible = false
	add_child(_strip)
	var row: HBoxContainer = UiBuild.hbox(14)
	_strip.add_child(row)
	var accent: ColorRect = UiBuild.rule(UiStyle.BRASS, 2.0)
	accent.custom_minimum_size = Vector2(3.0, 22.0)
	row.add_child(accent)
	_text = UiBuild.label("", &"LeadLabel")
	row.add_child(_text)


## Shows the notice [param text_key] for [param seconds], after any notice before it.
func push(text_key: String, seconds: float) -> void:
	_queue.append({"key": text_key, "seconds": maxf(seconds, MIN_SECONDS)})
	if not _showing:
		_next()


## Removes every notice at once.
func clear() -> void:
	_queue.clear()
	_showing = false
	_strip.visible = false


## Translation key of the notice on screen, or "".
func current_key() -> String:
	return _text.text if _showing else ""


func _next() -> void:
	if _queue.is_empty():
		_showing = false
		return
	var notice: Dictionary = _queue.pop_front()
	_showing = true
	_text.text = notice["key"]
	_strip.reset_size()
	_rest = Vector2(-_strip.get_combined_minimum_size().x * 0.5, 0.0)
	_strip.position = _rest
	UiMotion.slide_in(_strip, Vector2(0.0, -10.0), UiStyle.MOTION_BASE)
	var seconds: float = notice["seconds"]
	_timer = get_tree().create_timer(seconds, false)
	_timer.timeout.connect(_dismiss)


func _dismiss() -> void:
	if not _showing:
		return
	var tween: Tween = UiMotion.fade(_strip, 0.0, UiStyle.MOTION_SLOW)
	tween.tween_callback(_after_dismiss)


func _after_dismiss() -> void:
	_strip.visible = false
	_next()
