class_name Logotype
extends Control
## The bureau's name. A cut runs through the lettering, and with every second the part under
## it slips and settles, like a clock hand. The bar code below is the minute now passing.

const SIZE: int = 124
## Height of the cut, measured from the top of the letters.
const CUT_AT: float = 0.60
const SLIP: float = 13.0
const REST: float = 4.0
const CODE_HEIGHT: float = 22.0

var _upper: Control
var _lower: Control
var _name: String = ""
var _long: float = 0.0
var _tall: float = 0.0
var _slip: float = REST


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_upper = _part()
	_lower = _part()
	_measure()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _upper != null:
		_measure()


func _process(_delta: float) -> void:
	var part: float = _part_of_second()
	var slip: float = REST
	if not Settings.get_bool(&"interface", &"reduced_motion"):
		slip += (SLIP - REST) * exp(-part * 11.0)
	var cut: float = roundf(_tall * CUT_AT)
	_upper.position = Vector2.ZERO
	_upper.size = Vector2(_long + SLIP, cut)
	_lower.position = Vector2(0.0, cut + 3.0)
	_lower.size = Vector2(_long + SLIP + 4.0, _tall - cut)
	_slip = slip
	_upper.queue_redraw()
	_lower.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var now: Dictionary = Time.get_time_dict_from_system()
	var second: int = now["second"]
	var level: float = (second + _part_of_second()) / 60.0
	ScreenInk.bars(
		self, Rect2(2.0, _tall + 16.0, _long, CODE_HEIGHT), level, 1848, ScreenInk.LIGHT, 0.3
	)


func _part() -> Control:
	var part: Control = Control.new()
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	part.clip_contents = true
	part.draw.connect(_draw_letters.bind(part))
	add_child(part)
	return part


func _draw_letters(part: Control) -> void:
	var slip: float = 0.0
	if part == _lower:
		slip = _slip
	var lift: float = roundf(_tall * CUT_AT) if part == _lower else 0.0
	part.draw_string(
		ScreenInk.bold,
		Vector2(slip, _baseline() - lift),
		_name,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		SIZE,
		ScreenInk.LIGHT
	)


func _measure() -> void:
	_name = tr("menu.title.heading")
	_long = ScreenInk.width(ScreenInk.bold, _name, SIZE)
	_tall = SIZE * 0.98
	custom_minimum_size = Vector2(_long + SLIP, _tall + 16.0 + CODE_HEIGHT)
	size = custom_minimum_size


func _baseline() -> float:
	return SIZE * 0.86


static func _part_of_second() -> float:
	return fposmod(Time.get_unix_time_from_system(), 1.0)
