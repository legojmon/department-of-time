class_name Hud
extends CanvasLayer
## The play screen (doc 20 §3): the wrist work order, the return time, the readout of the
## aimed object, the reticle, key hints, the T-01 meter, notices, subtitles, the remittance
## display and the clipboard (Tab).
##
## The HUD only listens. It reads [code]Events[/code] signals and read-only getters
## ([member TimeVessel.state], [method TimeVessel.display_name],
## [method TimeVessel.dominant_color], [method StageRoot.definition]) and never changes the
## game. Struck-off objects (P30) are shown through [method set_vessel_struck_off]; when a
## vessel has a [code]struck_off_changed(struck: bool)[/code] signal the HUD connects it
## itself the first time the vessel is aimed at.

## Canvas layer of the HUD: above the world, below menus (App's interface layer is 10).
const LAYER: int = 5
## Distance kept between the reticle and the readout above it.
const READOUT_GAP: float = 60.0

## File that counts key-hint showings; tests and demos use a scratch file.
@export var hint_ledger_path: String = KeyHintLedger.DEFAULT_FILE_PATH

## What the clipboard and the badge show.
var papers: PapersModel = PapersModel.new()

var _focus: VesselReading
var _interactable: Node
var _past: VesselReading
var _future: VesselReading
var _wearer: VesselReading
## Struck-off flags by vessel instance id: an id stays safe to hold after its node is freed.
var _struck: Dictionary[int, bool] = {}

@onready var _frame: Control = $Frame
@onready var _badge: BadgePanel = $Frame/Badge
@onready var _clock: ReturnClock = $Frame/ReturnClock
@onready var _readout: TargetReadout = $Frame/TargetReadout
@onready var _reticle: Reticle = $Frame/Reticle
@onready var _hints: KeyHints = $Frame/KeyHints
@onready var _meter: ExchangeMeter = $Frame/ExchangeMeter
@onready var _notice: NoticeStrip = $Frame/Notice
@onready var _subtitles: SubtitleBand = $Frame/Subtitles
@onready var _remit: RemitDisplay = $Frame/Remit
@onready var _papers: PapersScreen = $Frame/Papers


func _enter_tree() -> void:
	# Before the widgets build themselves: they read translated text when they are made, and
	# the frame's theme (set in hud.tscn) is what they measure themselves with.
	UiText.ensure_translations()


func _ready() -> void:
	layer = LAYER
	_hints.set_ledger(KeyHintLedger.new(hint_ledger_path))
	papers.bind_events(Events)
	papers.changed.connect(_on_papers_changed)
	_papers.set_model(papers)
	_connect_events()
	Settings.changed.connect(_on_setting_changed)
	_subtitles.set_text_scale(Settings.get_float(&"interface", &"subtitle_scale"))
	_frame.resized.connect(_layout)
	_meter.minimum_size_changed.connect(_layout)
	_layout()
	_sync_from_stage()
	_refresh_hints()


func _exit_tree() -> void:
	papers.unbind_events()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"badge") and not _papers.is_open():
		_papers.open()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"hint"):
		_hints.reveal_all()
		_badge.wake()


## Shows [param vessel] as struck off (P30) or restores it. Signature fits
## [code]struck_off_changed.connect(hud.set_vessel_struck_off.bind(vessel))[/code].
func set_vessel_struck_off(struck: bool, vessel: Node) -> void:
	if vessel == null or not is_instance_valid(vessel):
		return
	_prune_struck()
	_struck[vessel.get_instance_id()] = struck
	_refresh_focus()
	_refresh_hints()


## Tells the HUD which vessel is the wearer's own port (P33, "직원 부담"). With one target
## chosen, the meter's empty line then shows the wearer, so the player sees who pays before
## pressing F. Null forgets it. The HUD also learns the wearer by itself from the first
## [code]transfer_started[/code] that carries a person on the side nobody chose.
func set_wearer(vessel: Node) -> void:
	_wearer = VesselReading.from_node(vessel)
	_meter.set_wearer(_wearer)
	_refresh_focus()
	_refresh_hints()


## The readout of the aimed object (for [method TargetReadout.set_struck_off] and tests).
func readout() -> TargetReadout:
	return _readout


## The T-01 meter.
func meter() -> ExchangeMeter:
	return _meter


## The reticle.
func reticle() -> Reticle:
	return _reticle


## The wrist work order.
func badge() -> BadgePanel:
	return _badge


## The key hints.
func hints() -> KeyHints:
	return _hints


## The subtitle band.
func subtitles() -> SubtitleBand:
	return _subtitles


## The clipboard screen.
func papers_screen() -> PapersScreen:
	return _papers


func _connect_events() -> void:
	Events.focus_changed.connect(_on_focus_changed)
	Events.coupling_changed.connect(_on_coupling_changed)
	Events.beam_fired.connect(_on_beam_fired)
	Events.transfer_started.connect(_on_transfer_started)
	Events.transfer_progress.connect(_meter.progress)
	Events.transfer_stopped.connect(_on_transfer_stopped)
	Events.stage_reset.connect(_on_stage_reset)
	Events.objective_changed.connect(_on_objective_changed)
	Events.remit_started.connect(_on_remit_started)
	Events.remitted.connect(_on_remitted)
	Events.stage_completed.connect(_on_stage_completed)
	Events.notice.connect(_notice.push)
	Events.subtitle.connect(_subtitles.show_line)


func _on_focus_changed(vessel: Node, interactable: Node) -> void:
	_focus = VesselReading.from_node(vessel)
	_interactable = interactable
	if _focus != null:
		_watch_struck_off(vessel)
	_refresh_focus()
	_refresh_hints()


func _on_coupling_changed(past: Node, future: Node) -> void:
	_past = VesselReading.from_node(past)
	_future = VesselReading.from_node(future)
	_meter.set_coupling(_past, _future)
	_refresh_focus()
	_refresh_hints()


func _on_beam_fired(rewind: bool, _hit_position: Vector3, _vessel: Node) -> void:
	_reticle.pulse(UiStyle.Role.PAST if rewind else UiStyle.Role.FUTURE)


func _on_transfer_started(past: Node, future: Node) -> void:
	var past_reading: VesselReading = VesselReading.from_node(past)
	var future_reading: VesselReading = VesselReading.from_node(future)
	if _past == null and _future != null:
		_learn_wearer(past_reading)
	elif _future == null and _past != null:
		_learn_wearer(future_reading)
	var model: ExchangeMeterModel = _meter.model()
	if not _same(past_reading, model.past_side()) or not _same(future_reading, model.future_side()):
		_on_coupling_changed(past, future)
	_meter.begin_transfer()
	_refresh_focus()
	_refresh_hints()


## Takes [param reading] as the wearer when it is a person and no wearer is known yet: the
## tool filled the side nobody chose with the wearer's own port.
func _learn_wearer(reading: VesselReading) -> void:
	if reading == null or not reading.is_person() or _same(reading, _wearer):
		return
	_wearer = reading
	_meter.set_wearer(reading)


func _on_transfer_stopped(moved_ms: int, reason: int) -> void:
	_meter.stop(moved_ms, reason)
	_refresh_focus()
	_refresh_hints()


func _on_stage_reset(_stage_id: StringName) -> void:
	_sync_from_stage()


func _on_objective_changed(stage_id: StringName, objective_id: StringName, done: bool) -> void:
	if stage_id == papers.order()["stage_id"]:
		_badge.set_objective_done(objective_id, done)


func _on_remit_started(_stage_id: StringName) -> void:
	_remit.begin_remit()


func _on_remitted(_stage_id: StringName, amount_ms: int) -> void:
	_remit.show_remit(amount_ms)


func _on_stage_completed(_stage_id: StringName) -> void:
	_remit.show_clear()


func _on_papers_changed(tab: PapersModel.Tab) -> void:
	if tab == PapersModel.Tab.ORDERS:
		_show_order()
	elif tab == PapersModel.Tab.MEMORIES:
		_clock.set_time(papers.return_ms_of_day())


func _on_setting_changed(section: StringName, key: StringName) -> void:
	if section == &"interface" and key == &"subtitle_scale":
		_subtitles.set_text_scale(Settings.get_float(section, key))


func _show_order() -> void:
	var order: Dictionary = papers.order()
	var floor_label: String = order["floor_label"]
	var department_key: String = order["department_key"]
	var title_key: String = order["title_key"]
	_badge.show_order(floor_label, department_key, title_key, papers.objectives())


## Fills the work order from the mounted stage, for a HUD made after the stage loaded.
func _sync_from_stage() -> void:
	var stage: StageRoot = Stages.current()
	if stage == null or stage.definition() == null:
		return
	papers.load_stage(stage.definition())
	for objective: Dictionary in papers.objectives():
		var id: StringName = objective["id"]
		if stage.is_objective_done(id):
			papers.set_objective(stage.stage_id, id, true)
	_show_order()


func _refresh_focus() -> void:
	if _focus != null and not _focus.is_valid():
		_focus = null
	var verb: String = _verb()
	var key_label: String = UiInput.binding(&"interact")["key"]
	if _focus == null:
		_readout.hide_vessel()
		_reticle.set_role(UiStyle.Role.NEUTRAL)
		_reticle.set_struck(false)
		var mode: Reticle.Mode = (
			Reticle.Mode.INTERACT if not verb.is_empty() else Reticle.Mode.CROSS
		)
		_reticle.set_mode(mode, verb, key_label)
		return
	var role: UiStyle.Role = _role_of(_focus)
	var struck: bool = _is_struck(_focus.node)
	_readout.show_vessel(_focus)
	_readout.set_role(role)
	_readout.set_struck_off(struck)
	_readout.set_preview(_preview_age(role))
	_reticle.set_mode(Reticle.Mode.PORT, verb, key_label)
	_reticle.set_role(role)
	_reticle.set_struck(struck)


func _refresh_hints() -> void:
	var list: Array[Dictionary] = []
	if _focus != null and _focus.is_registered() and not _is_struck(_focus.node):
		list.append(
			UiInput.hint(&"select_past", &"select_past", "hud.hint.select_past", UiStyle.Role.PAST)
		)
		list.append(
			UiInput.hint(
				&"select_future", &"select_future", "hud.hint.select_future", UiStyle.Role.FUTURE
			)
		)
	var model: ExchangeMeterModel = _meter.model()
	if not model.is_transferring() and model.max_transfer_ms() > 0:
		list.append(
			UiInput.hint(&"transfer", &"transfer", "hud.hint.transfer", UiStyle.Role.NEUTRAL, true)
		)
		list.append(UiInput.hint(&"swap", &"swap_targets", "hud.hint.swap"))
	if list.is_empty() and _focus == null and _interactable == null:
		list.append(UiInput.hint(&"papers", &"badge", "hud.hint.papers"))
	_hints.set_context(list)


func _role_of(reading: VesselReading) -> UiStyle.Role:
	if reading.is_of(_past):
		return UiStyle.Role.PAST
	if reading.is_of(_future):
		return UiStyle.Role.FUTURE
	return UiStyle.Role.NEUTRAL


func _preview_age(role: UiStyle.Role) -> int:
	var model: ExchangeMeterModel = _meter.model()
	if model.is_transferring() or model.max_transfer_ms() <= 0:
		return -1
	match role:
		UiStyle.Role.PAST:
			return model.past_preview_ms()
		UiStyle.Role.FUTURE:
			return model.future_preview_ms()
	return -1


func _verb() -> String:
	if _interactable == null or not is_instance_valid(_interactable):
		return ""
	if _interactable is Interactable:
		var typed: Interactable = _interactable as Interactable
		return tr(typed.verb_key) if typed.enabled else ""
	return ""


func _is_struck(vessel: Node) -> bool:
	if vessel == null or not is_instance_valid(vessel):
		return false
	var id: int = vessel.get_instance_id()
	if _struck.has(id):
		return _struck[id]
	var value: Variant = null
	if vessel.has_method(&"is_struck_off"):
		value = vessel.call(&"is_struck_off")
	elif &"struck_off" in vessel:
		value = vessel.get(&"struck_off")
	return value is bool and value


func _watch_struck_off(vessel: Node) -> void:
	if not vessel.has_signal(&"struck_off_changed"):
		return
	var handler: Callable = set_vessel_struck_off.bind(vessel)
	if not vessel.is_connected(&"struck_off_changed", handler):
		vessel.connect(&"struck_off_changed", handler)


func _prune_struck() -> void:
	for id: int in _struck.keys():
		if not is_instance_id_valid(id):
			_struck.erase(id)


func _layout() -> void:
	var view: Vector2 = _frame.size
	var margin: float = UiStyle.SCREEN_MARGIN
	var center: Vector2 = (view * 0.5).round()
	_badge.position = Vector2(margin, margin)
	_clock.position = Vector2(view.x - margin, margin)
	_reticle.size = _reticle.custom_minimum_size
	_reticle.position = center - _reticle.size * 0.5
	_readout.set_anchor_point(center - Vector2(0.0, READOUT_GAP))
	_hints.position = center + Vector2(0.0, 58.0)
	var meter_size: Vector2 = _meter.get_combined_minimum_size()
	_meter.set_rest_position(Vector2(center.x - meter_size.x * 0.5, view.y - margin - meter_size.y))
	_notice.position = Vector2(center.x, margin + 12.0)
	_subtitles.position = Vector2(center.x, view.y - margin - meter_size.y - 28.0)
	_remit.position = center + Vector2(0.0, -40.0)


static func _same(a: VesselReading, b: VesselReading) -> bool:
	if a == null or b == null:
		return a == b
	return a.state == b.state
