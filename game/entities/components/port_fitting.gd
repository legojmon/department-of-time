class_name PortFitting
extends Node3D
## The brass port every registered object carries (docs/art/style-bible.md): a flange and
## nozzle where the coupling beam lands, a numbered register tag and a small pilot lens whose
## colour and brightness follow the vessel's time level.
##
## Place it as a child of the prop root with local +Z pointing out of the surface. It finds the
## sibling [TimeVessel] itself and follows [signal TimeVessel.age_applied]; without a vessel
## (look-development scenes) drive it with [method show_level]. The brass uses the shared
## chroma-object material, so the [ChromaDriver] greys it with the rest of the object.

## Lens energy at the lowest non-zero level.
const LENS_MIN_ENERGY: float = 0.5
## Lens energy at the full level (1.0); over-saturated levels go brighter.
const LENS_FULL_ENERGY: float = 2.4
## Seconds the lens takes to go dark or come back when struck off.
const STRUCK_SECONDS: float = 0.8
## Tag numbers run 1..[constant TAG_RANGE] when not set.
const TAG_RANGE: int = 9999

const _LENS_COLOR: StringName = &"lens_color"
const _LENS_ENERGY: StringName = &"lens_energy"

## Register number on the tag; below 0 derives a stable number from the node path.
@export var tag_number: int = -1:
	set(value):
		tag_number = value
		_update_tag()

var _level: float = 0.0
var _lens_color: Color = Color(0.5, 0.5, 0.5)
var _lit: float = 1.0
var _lit_tween: Tween
var _vessel: TimeVessel


func _enter_tree() -> void:
	if is_node_ready():
		_bind()


func _ready() -> void:
	_update_tag()
	_bind()


func _exit_tree() -> void:
	if _vessel != null and _vessel.age_applied.is_connected(_on_age_applied):
		_vessel.age_applied.disconnect(_on_age_applied)
	_vessel = null


## Shows [param level] (0..1.5) with the lens in [param color] graded by [param chroma]
## (0 grey .. 1 authored .. 1.5 over-saturated).
func show_level(level: float, chroma: float, color: Color) -> void:
	_level = maxf(level, 0.0)
	_lens_color = lens_color_for(color, chroma)
	_push_lens()


## Darkens the pilot lens over [constant STRUCK_SECONDS] (true) or relights it (false).
func set_struck_off(struck: bool) -> void:
	var target: float = 0.0 if struck else 1.0
	if _lit_tween != null:
		_lit_tween.kill()
	if not is_inside_tree():
		_lit = target
		return
	_lit_tween = create_tween()
	_lit_tween.tween_method(_set_lit, _lit, target, STRUCK_SECONDS * absf(_lit - target))


## The lens energy for a time [param level]: dark at 0, [constant LENS_MIN_ENERGY] just above
## it, [constant LENS_FULL_ENERGY] at 1 and brighter beyond.
static func lens_energy_for(level: float) -> float:
	if level <= 0.0:
		return 0.0
	return lerpf(LENS_MIN_ENERGY, LENS_FULL_ENERGY, sqrt(clampf(level, 0.0, 1.5)))


## [param color] desaturated to [param chroma] around its Rec.709 luminance, as the shaders
## grade surfaces.
static func lens_color_for(color: Color, chroma: float) -> Color:
	var luma: float = 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
	var grey: Color = Color(luma, luma, luma)
	var graded: Color = grey.lerp(color, clampf(chroma, 0.0, 1.5))
	return Color(clampf(graded.r, 0.0, 1.0), clampf(graded.g, 0.0, 1.0), clampf(graded.b, 0.0, 1.0))


## A stable 1..[constant TAG_RANGE] register number for [param key].
static func number_for(key: String) -> int:
	return posmod(key.hash(), TAG_RANGE) + 1


## The tag text of [param number] in the current language.
static func tag_text(number: int) -> String:
	var pattern: String = TranslationServer.translate(&"rendering.port.tag")
	if not pattern.contains("%"):
		pattern = "%04d"
	return pattern % number


func _bind() -> void:
	_vessel = TimeVessel.find_for(self)
	if _vessel == null:
		_push_lens()
		return
	_vessel.age_applied.connect(_on_age_applied)
	if _vessel.state != null:
		_on_age_applied(_vessel.state.age_ms, _vessel.state.level(), _vessel.state.phase())


func _on_age_applied(_age_ms: int, level: float, _phase: StringName) -> void:
	var chroma: float = _vessel.state.chroma() if _vessel.state != null else level
	show_level(level, chroma, _vessel.dominant_color())


func _set_lit(value: float) -> void:
	_lit = value
	_push_lens()


func _push_lens() -> void:
	var lens: GeometryInstance3D = get_node_or_null(^"Lens") as GeometryInstance3D
	if lens == null:
		return
	lens.set_instance_shader_parameter(_LENS_COLOR, _lens_color)
	lens.set_instance_shader_parameter(_LENS_ENERGY, lens_energy_for(_level) * _lit)


func _update_tag() -> void:
	if not is_node_ready():
		return
	var label: Label3D = get_node_or_null(^"Tag/Number") as Label3D
	if label == null:
		return
	var number: int = tag_number
	if number < 0:
		number = number_for(String(get_path()) if is_inside_tree() else String(name))
	label.text = tag_text(number)
