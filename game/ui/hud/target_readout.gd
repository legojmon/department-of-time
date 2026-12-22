class_name TargetReadout
extends Control
## The readout over the aimed object (doc 20 §3, "가운데 대상 표시"): its name and class,
## its lifeline with events and the needle at its age, how much can be rewound out and how
## much it can still take, and its tags (irreversible, locked, unregistered).
##
## A struck-off object (P30) shows greyed with a red "말소" stamp across the readout:
## [method set_struck_off]. The readout appears and goes with a short fade and keeps
## following the object's age while it shows.

## Width of the readout.
const WIDTH: float = 440.0

var _reading: VesselReading
var _role: UiStyle.Role = UiStyle.Role.NEUTRAL
var _struck: bool = false
var _shown_age: int = -1
var _fade: Tween
var _anchor_point: Vector2 = Vector2.ZERO

var _panel: BureauPanel
var _role_label: Label
var _name_label: Label
var _kind_label: Label
var _bar: LifelineBar
var _amounts: HBoxContainer
var _rewind_value: Label
var _headroom_value: Label
var _irreversible_tag: Control
var _locked_tag: Control
var _unregistered_tag: Control
var _struck_note: Label
var _stamp: InkStamp


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false


func _ready() -> void:
	_build()
	set_process(false)


func _process(_delta: float) -> void:
	if _reading == null or not _reading.is_valid():
		hide_vessel()
		return
	if _reading.age_ms() != _shown_age:
		_refresh_values()


## Shows [param reading]; null hides the readout.
func show_vessel(reading: VesselReading) -> void:
	if reading == null or not reading.is_valid():
		hide_vessel()
		return
	var same: bool = _reading != null and _reading.is_of(reading)
	_reading = reading
	_name_label.text = reading.name
	_kind_label.text = UiFormat.kind_key(reading.kind())
	if not same:
		_bar.clear_ghost()
		_bar.clear_origin()
	_bar.show_state(reading.lifeline(), reading.age_ms())
	if not same:
		_bar.snap()
	_refresh_values()
	set_process(true)
	_fade_to(1.0)


## Hides the readout.
func hide_vessel() -> void:
	_reading = null
	set_process(false)
	_fade_to(0.0)


## The object shown, or null.
func shown_reading() -> VesselReading:
	return _reading


## Marks the shown object as the past or future target (or neither).
func set_role(role: UiStyle.Role) -> void:
	_role = role
	_bar.role = role
	_role_label.visible = role != UiStyle.Role.NEUTRAL and not _struck
	_role_label.text = "%s %s" % [UiStyle.role_glyph(role), tr(_role_key(role))]
	UiBuild.tint(_role_label, UiStyle.role_color(role, UiStyle.PAPER))


## Shows or clears the struck-off state (P30): greyed line, no amounts, the "말소" stamp.
func set_struck_off(struck: bool) -> void:
	if struck == _struck:
		return
	_struck = struck
	_bar.set_struck(struck)
	_amounts.visible = not struck
	_struck_note.visible = struck
	_role_label.visible = _role != UiStyle.Role.NEUTRAL and not struck
	_name_label.modulate = Color(1, 1, 1, 0.55) if struck else Color.WHITE
	if struck:
		_stamp.strike()
	else:
		_stamp.lift()


## True while the struck-off state shows.
func is_struck_off() -> bool:
	return _struck


## Shows a ghost needle at [param age] (the age after the transfer on offer).
func set_preview(age: int) -> void:
	if age < 0:
		_bar.clear_ghost()
	else:
		_bar.set_ghost(age)


## Keeps the readout's bottom edge centred on [param point] (in the parent's space) however
## tall it grows.
func set_anchor_point(point: Vector2) -> void:
	_anchor_point = point
	_place()


## The lifeline widget, for callers that drive transfer origins.
func bar() -> LifelineBar:
	return _bar


func _refresh_values() -> void:
	_shown_age = _reading.age_ms()
	_bar.show_state(_reading.lifeline(), _shown_age)
	_rewind_value.text = UiFormat.amount(_reading.rewindable_ms())
	_headroom_value.text = UiFormat.amount(_reading.headroom_ms())
	_irreversible_tag.visible = _reading.is_irreversible()
	_locked_tag.visible = _reading.is_locked()
	_unregistered_tag.visible = not _reading.is_registered()


func _place() -> void:
	position = (_anchor_point - Vector2(_panel.size.x * 0.5, _panel.size.y)).round()


func _fade_to(alpha: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	if alpha > 0.0:
		visible = true
	_fade = UiMotion.fade(self, alpha, UiStyle.MOTION_FAST)
	if alpha <= 0.0:
		_fade.tween_callback(hide)


func _build() -> void:
	_panel = BureauPanel.new()
	_panel.surface = BureauPanel.Surface.GLASS
	_panel.padding = Vector4(18.0, 12.0, 18.0, 12.0)
	_panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(_panel)
	var column: VBoxContainer = UiBuild.vbox(4)
	_panel.add_child(column)
	var header: HBoxContainer = UiBuild.hbox(10)
	column.add_child(header)
	_role_label = UiBuild.label("", &"TrackedLabel")
	_role_label.visible = false
	header.add_child(_role_label)
	_name_label = UiBuild.value_label("", &"LeadLabel")
	header.add_child(_name_label)
	header.add_child(UiBuild.spacer())
	_kind_label = UiBuild.label("", &"TrackedLabel")
	header.add_child(_kind_label)
	column.add_child(UiBuild.rule(Color(UiStyle.BRASS, 0.35)))
	_bar = LifelineBar.new()
	_bar.barcode = true
	_bar.barcode_seed = 5
	_bar.show_scale = true
	_bar.max_label_rows = 2
	column.add_child(_bar)
	column.add_child(_build_footer())
	_stamp = InkStamp.new()
	_stamp.text = "hud.readout.struck_off"
	_stamp.shape = InkStamp.Shape.DOUBLE_BOX
	_stamp.stamp_size = Vector2(112.0, 52.0)
	_stamp.font_size = UiStyle.SIZE_HEADING
	_stamp.tilt_degrees = -9.0
	_stamp.ink_color = UiStyle.WARNING
	_stamp.visible = false
	_stamp.position = Vector2(WIDTH - 172.0, 44.0)
	add_child(_stamp)
	_panel.resized.connect(_place)


func _build_footer() -> Control:
	var footer: HBoxContainer = UiBuild.hbox(8)
	_amounts = UiBuild.hbox(8)
	footer.add_child(_amounts)
	_amounts.add_child(UiBuild.label("hud.readout.rewindable", &"CaptionLabel"))
	_rewind_value = UiBuild.value_label("", &"GaugeLabel")
	_amounts.add_child(_rewind_value)
	_amounts.add_child(UiBuild.label("·", &"CaptionLabel"))
	_amounts.add_child(UiBuild.label("hud.readout.headroom", &"CaptionLabel"))
	_headroom_value = UiBuild.value_label("", &"GaugeLabel")
	_amounts.add_child(_headroom_value)
	_struck_note = UiBuild.label("hud.readout.struck_note", &"CaptionLabel")
	_struck_note.visible = false
	footer.add_child(_struck_note)
	footer.add_child(UiBuild.spacer())
	_irreversible_tag = UiBuild.tag("hud.readout.irreversible", UiStyle.STAMP_RED)
	footer.add_child(_irreversible_tag)
	_locked_tag = UiBuild.tag("hud.readout.locked", Color(UiStyle.TEAL, 0.95))
	footer.add_child(_locked_tag)
	_unregistered_tag = UiBuild.tag("hud.readout.unregistered", Color(UiStyle.ASH, 0.35))
	footer.add_child(_unregistered_tag)
	return footer


static func _role_key(role: UiStyle.Role) -> String:
	match role:
		UiStyle.Role.PAST:
			return "hud.role.past"
		UiStyle.Role.FUTURE:
			return "hud.role.future"
	return ""
