class_name ExchangeMeter
extends Control
## The T-01 meter at the bottom of the screen (doc 20 §3, "아래 계량창"): two lifelines,
## the past target on top and the future target below. During a transfer their needles move
## apart in opposite directions and both sides show the same amount, "−2일" and "+2일".
## Between them the moved amount ([constant UiStyle.EXCHANGE_GLYPH]) or the reason the pair
## cannot transfer; on the title row the state of the F key.
##
## Without a coupling the whole meter goes away. Past and future carry their glyphs
## ([constant UiStyle.PAST_GLYPH], [constant UiStyle.FUTURE_GLYPH]) and arrow patterns as
## well as their colours, so the meter reads without colour vision.
## [br][br]
## Both lines are barcode level strips like the ones on the T-01 itself (C21) and share one
## scale, chosen by [ExchangeMeterModel]: the same amount moves both needles the same
## distance. [method level] gives the two levels as numbers for the tool's own strips.
## [br][br]
## With one target chosen and a wearer known ([method set_wearer]) the empty line is the
## wearer's (P33, doc 20 §3 "착용자 줄"): "직원 000001", the age in years, the whole line from
## 0 to 90 years with the stretch before the printed age hatched, and an end stop that turns
## red as the needle nears it. The player sees who pays before pressing F.

## Width of the meter.
const WIDTH: float = 780.0
## How far the meter sinks when it hides.
const HIDE_DROP_PX: float = 14.0

var _model: ExchangeMeterModel = ExchangeMeterModel.new()
var _shown: bool = false
var _rest_y: float = 0.0
var _motion: Tween
var _clock_s: float = 0.0

var _panel: BureauPanel
var _key: KeyCap
var _key_label: Label
var _sides: Dictionary[UiStyle.Role, Dictionary] = {}
var _middle: Label
var _scale_label: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0


func _ready() -> void:
	_build()
	set_process(false)


func _process(delta: float) -> void:
	_clock_s += delta
	_refresh()


## The panel's size, read when asked: the panel grows a scale row for the wearer's line, and
## its text is measured with the theme the HUD frame carries, not the one at build time.
func _get_minimum_size() -> Vector2:
	return _panel.get_combined_minimum_size() if _panel != null else Vector2.ZERO


## The meter's state.
func model() -> ExchangeMeterModel:
	return _model


## Sets the coupled pair; either may be null. Shows or hides the meter.
func set_coupling(past: VesselReading, future: VesselReading) -> void:
	_model.set_coupling(past, future)
	_place_needles()
	_refresh()


## Sets the wearer's own port (P33): with one target chosen, the wearer takes the empty line.
## Null forgets the wearer.
func set_wearer(reading: VesselReading) -> void:
	_model.set_wearer(reading)
	_place_needles()
	_refresh()


## A transfer started between the coupled pair.
func begin_transfer() -> void:
	_model.begin_transfer()
	_side_bar(UiStyle.Role.PAST).set_origin(_model.past_origin_ms)
	_side_bar(UiStyle.Role.FUTURE).set_origin(_model.future_origin_ms)
	_refresh()


## The running transfer has moved [param moved_ms].
func progress(moved_ms: int) -> void:
	_model.progress(moved_ms)


## The transfer stopped after moving [param moved_ms] for [param reason]
## ([enum TransferSession.Stop]).
func stop(moved_ms: int, reason: int) -> void:
	_model.stop(moved_ms, reason, _clock_s)
	_refresh()


## The lifeline of [param role] (past or future).
func side_bar(role: UiStyle.Role) -> LifelineBar:
	return _side_bar(role)


## Text shown between the two lines.
func middle_text() -> String:
	return _middle.text


## Level of [param role]'s strip, 0..1 (see [method ExchangeMeterModel.level]). The
## integrator can feed it to [code]T01ArtRig.set_level(side, fill)[/code] so the tool and the
## HUD show the same thing.
func level(role: UiStyle.Role) -> float:
	return _model.level(role)


## Signed amount text shown for [param role].
func amount_text(role: UiStyle.Role) -> String:
	var amount: Label = _sides[role]["amount"]
	return amount.text


## True while the meter is shown (or fading in).
func is_shown() -> bool:
	return _shown


## Remembers where the meter rests; call after placing it.
func set_rest_position(rest: Vector2) -> void:
	var moved: bool = not is_equal_approx(rest.y, _rest_y)
	_rest_y = rest.y
	if moved and _shown and _motion != null and _motion.is_running():
		# The panel changed height while sliding in: finish the slide at the new place.
		position.x = rest.x
		_slide(true)
		return
	position = Vector2(rest.x, rest.y + (0.0 if _shown else HIDE_DROP_PX))


func _refresh() -> void:
	var status: ExchangeMeterModel.Status = _model.status(_clock_s)
	_show(status != ExchangeMeterModel.Status.HIDDEN)
	if status == ExchangeMeterModel.Status.HIDDEN:
		return
	if not _model.is_transferring() and not _model.windows_hold():
		_model.refit_windows()
	_refresh_side(UiStyle.Role.PAST, _model.past_side())
	_refresh_side(UiStyle.Role.FUTURE, _model.future_side())
	_refresh_scale()
	var active: bool = status == ExchangeMeterModel.Status.TRANSFERRING
	var keeps_trail: bool = active or status == ExchangeMeterModel.Status.STOPPED
	for role: UiStyle.Role in _sides:
		_side_bar(role).set_active(active)
		if not keeps_trail and _side_bar(role).has_origin():
			_side_bar(role).clear_origin()
	_refresh_amounts(status)
	_refresh_middle(status)
	_refresh_key(status)


## Puts both needles on their ages at once (a new pair must not sweep in from the old one).
func _place_needles() -> void:
	for role: UiStyle.Role in _sides:
		var reading: VesselReading = (
			_model.past_side() if role == UiStyle.Role.PAST else _model.future_side()
		)
		var bar: LifelineBar = _side_bar(role)
		if reading == null:
			bar.show_state(null, 0)
		else:
			bar.show_state(reading.lifeline(), reading.age_ms())
			bar.snap()
		if not _model.is_transferring():
			bar.clear_origin()


func _refresh_side(role: UiStyle.Role, reading: VesselReading) -> void:
	var side: Dictionary = _sides[role]
	var name_label: Label = side["name"]
	var age_label: Label = side["age"]
	var bar: LifelineBar = side["bar"]
	var is_wearer: bool = reading != null and _model.burden_role() == role
	age_label.visible = is_wearer
	bar.show_scale = is_wearer
	bar.warn_near_end = is_wearer
	bar.floor_ms = reading.floor_ms() if is_wearer else -1
	if reading == null or not reading.is_valid():
		name_label.text = tr("hud.meter.unassigned")
		name_label.modulate.a = 0.5
		bar.show_state(null, 0)
		bar.clear_ghost()
		bar.clear_window()
		bar.set_struck(false)
		return
	name_label.text = reading.name
	name_label.modulate.a = 1.0
	if is_wearer:
		age_label.text = UiFormat.years_old(reading.age_years())
		UiBuild.tint(age_label, UiStyle.WARNING if bar.is_near_end() else UiStyle.PAPER)
	bar.set_struck(reading.is_struck_off())
	bar.show_state(reading.lifeline(), reading.age_ms())
	if _model.burden_role() != UiStyle.Role.NEUTRAL:
		# The wearer's line is always the whole ninety years; the object's line keeps it company.
		bar.clear_window()
		return
	var start: int = (
		_model.past_window_start_ms if role == UiStyle.Role.PAST else _model.future_window_start_ms
	)
	bar.set_window(start, _model.window_span_ms)


## The shared scale in words: how much time lies between two major ticks.
func _refresh_scale() -> void:
	var step: int = 0
	if _model.burden_role() == UiStyle.Role.NEUTRAL:
		# Two whole lines of different lengths have no tick in common.
		for role: UiStyle.Role in _sides:
			step = maxi(step, _side_bar(role).major_tick_ms())
	_scale_label.visible = step > 0
	if step > 0:
		_scale_label.text = tr("hud.meter.scale").format({"amount": UiFormat.amount(step)})


func _refresh_amounts(status: ExchangeMeterModel.Status) -> void:
	var amount_ms: int = _model.shown_amount_ms(_clock_s)
	var pair: PackedStringArray = UiFormat.signed_pair(amount_ms)
	var preview: bool = status == ExchangeMeterModel.Status.READY
	var empty: bool = amount_ms <= 0
	var past_amount: Label = _sides[UiStyle.Role.PAST]["amount"]
	var future_amount: Label = _sides[UiStyle.Role.FUTURE]["amount"]
	past_amount.text = "—" if empty else pair[0]
	future_amount.text = "—" if empty else pair[1]
	var alpha: float = 0.45 if empty else 1.0
	past_amount.modulate.a = alpha
	future_amount.modulate.a = alpha
	var past_bar: LifelineBar = _side_bar(UiStyle.Role.PAST)
	var future_bar: LifelineBar = _side_bar(UiStyle.Role.FUTURE)
	if preview:
		past_bar.set_ghost(_model.past_preview_ms())
		future_bar.set_ghost(_model.future_preview_ms())
	else:
		past_bar.clear_ghost()
		future_bar.clear_ghost()


func _refresh_middle(status: ExchangeMeterModel.Status) -> void:
	var color: Color = Color(UiStyle.ASH, 0.95)
	match status:
		ExchangeMeterModel.Status.INCOMPLETE:
			var needs_past: bool = _model.past == null or not _model.past.is_valid()
			_middle.text = tr("hud.meter.need_past" if needs_past else "hud.meter.need_future")
		ExchangeMeterModel.Status.READY:
			_middle.text = (
				"%s  %s %s"
				% [
					UiStyle.EXCHANGE_GLYPH,
					tr("hud.meter.max"),
					UiFormat.amount(_model.max_transfer_ms()),
				]
			)
			if _model.burden_role() != UiStyle.Role.NEUTRAL:
				_middle.text += "  ·  " + tr("hud.meter.burden")
		ExchangeMeterModel.Status.BLOCKED:
			_middle.text = tr(_blocked_key())
			color = UiStyle.WARNING
		ExchangeMeterModel.Status.TRANSFERRING:
			_middle.text = (
				"%s  %s %s"
				% [UiStyle.EXCHANGE_GLYPH, UiFormat.amount(_model.moved_ms), tr("hud.meter.moved")]
			)
			color = UiStyle.PAPER
		ExchangeMeterModel.Status.STOPPED:
			_middle.text = (
				"%s  %s %s  ·  %s"
				% [
					UiStyle.EXCHANGE_GLYPH,
					UiFormat.amount(_model.moved_ms),
					tr("hud.meter.moved"),
					tr(UiFormat.stop_key(_model.stop_reason)),
				]
			)
			color = UiStyle.PAPER
	UiBuild.tint(_middle, color)


## Why the pair cannot transfer. The wearer at the printed age has its own wording: those
## years were printed, not lived, so there is nothing to take.
func _blocked_key() -> String:
	var reason: ExchangeCheck.Reason = _model.check()
	var wearer_pays: bool = _model.burden_role() == UiStyle.Role.PAST
	if wearer_pays and reason == ExchangeCheck.Reason.PAST_EMPTY:
		return UiFormat.CHECK_WEARER_PRINTED_KEY
	return UiFormat.check_key(reason)


func _refresh_key(status: ExchangeMeterModel.Status) -> void:
	var transferring: bool = status == ExchangeMeterModel.Status.TRANSFERRING
	var offering: bool = status == ExchangeMeterModel.Status.READY
	_key.visible = offering or transferring
	_key_label.visible = _key.visible
	_key.tint = UiStyle.BRASS if transferring else Color(UiStyle.PAPER, 0.92)
	_key.pressed = transferring
	_key_label.text = tr("hud.meter.transferring" if transferring else "hud.meter.hold")
	UiBuild.tint(_key_label, UiStyle.BRASS if transferring else UiStyle.ASH)


func _side_bar(role: UiStyle.Role) -> LifelineBar:
	return _sides[role]["bar"]


func _show(on: bool) -> void:
	if on == _shown:
		return
	_shown = on
	if on:
		visible = true
		set_process(true)
		position.y = _rest_y + HIDE_DROP_PX
	_slide(on)


func _slide(on: bool) -> void:
	if _motion != null and _motion.is_valid():
		_motion.kill()
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if on:
		_motion.tween_property(self, ^"position:y", _rest_y, UiStyle.MOTION_BASE)
		_motion.tween_property(self, ^"modulate:a", 1.0, UiStyle.MOTION_BASE)
	else:
		_motion.tween_property(self, ^"position:y", _rest_y + HIDE_DROP_PX, UiStyle.MOTION_BASE)
		_motion.tween_property(self, ^"modulate:a", 0.0, UiStyle.MOTION_BASE)
		_motion.chain().tween_callback(_finish_hide)


func _finish_hide() -> void:
	visible = false
	set_process(false)
	position.y = _rest_y


func _build() -> void:
	_panel = BureauPanel.new()
	_panel.surface = BureauPanel.Surface.GLASS
	_panel.padding = Vector4(22.0, 12.0, 22.0, 14.0)
	_panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(_panel)
	var column: VBoxContainer = UiBuild.vbox(2)
	_panel.add_child(column)
	var title: HBoxContainer = UiBuild.hbox(8)
	title.custom_minimum_size = Vector2(0.0, 26.0)
	column.add_child(title)
	title.add_child(UiBuild.label("hud.meter.title", &"TrackedLabel"))
	_scale_label = UiBuild.value_label("", &"CaptionLabel")
	_scale_label.modulate.a = 0.75
	title.add_child(_scale_label)
	title.add_child(UiBuild.spacer())
	_key = KeyCap.new()
	_key.label = "F"
	_key.hold = true
	title.add_child(_key)
	_key_label = UiBuild.value_label("", &"CaptionLabel")
	title.add_child(_key_label)
	column.add_child(_build_side_row(UiStyle.Role.PAST))
	column.add_child(_build_bar(UiStyle.Role.PAST))
	column.add_child(_build_middle())
	column.add_child(_build_bar(UiStyle.Role.FUTURE))
	column.add_child(_build_side_row(UiStyle.Role.FUTURE))
	_panel.minimum_size_changed.connect(_on_panel_minimum_size_changed)
	update_minimum_size()


func _build_side_row(role: UiStyle.Role) -> Control:
	var row: HBoxContainer = UiBuild.hbox(12)
	var color: Color = UiStyle.role_color(role, UiStyle.PAPER)
	var tag: Label = UiBuild.value_label(
		"%s %s" % [UiStyle.role_glyph(role), tr(_role_key(role))], &"TrackedLabel"
	)
	tag.custom_minimum_size = Vector2(64.0, 0.0)
	UiBuild.tint(tag, color)
	row.add_child(tag)
	var name_label: Label = UiBuild.value_label("", &"BodyLabel")
	row.add_child(name_label)
	var age_label: Label = UiBuild.value_label("", &"GaugeLabel")
	age_label.visible = false
	row.add_child(age_label)
	row.add_child(UiBuild.spacer())
	var amount: Label = UiBuild.value_label("—", &"GaugeHeadingLabel")
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiBuild.tint(amount, color)
	row.add_child(amount)
	if not _sides.has(role):
		_sides[role] = {}
	_sides[role]["tag"] = tag
	_sides[role]["name"] = name_label
	_sides[role]["age"] = age_label
	_sides[role]["amount"] = amount
	return row


func _build_bar(role: UiStyle.Role) -> LifelineBar:
	var bar: LifelineBar = LifelineBar.new()
	bar.role = role
	bar.barcode = true
	bar.barcode_seed = 11 if role == UiStyle.Role.PAST else 29
	bar.show_event_labels = false
	if not _sides.has(role):
		_sides[role] = {}
	_sides[role]["bar"] = bar
	return bar


func _build_middle() -> Control:
	var row: HBoxContainer = UiBuild.hbox(12)
	var left: HairRule = UiBuild.rule(Color(UiStyle.ASH, 0.22))
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(left)
	_middle = UiBuild.value_label("", &"GaugeLabel")
	row.add_child(_middle)
	var right: HairRule = UiBuild.rule(Color(UiStyle.ASH, 0.22))
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(right)
	return row


func _on_panel_minimum_size_changed() -> void:
	# A control outside a container keeps its size when its minimum shrinks.
	_panel.reset_size()
	update_minimum_size()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _sides.is_empty():
		for role: UiStyle.Role in _sides:
			var tag: Label = _sides[role]["tag"]
			tag.text = "%s %s" % [UiStyle.role_glyph(role), tr(_role_key(role))]


static func _role_key(role: UiStyle.Role) -> String:
	return "hud.role.past" if role == UiStyle.Role.PAST else "hud.role.future"
