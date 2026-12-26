# gdlint:disable=max-public-methods
class_name T01Tool
extends Node3D
## The T-01 portable transfer unit ("the gun", docs/design/12 section 1): couples a past
## target (gives time, left click) and a future target (receives it, right click) and, while
## the transfer action is held, runs the room's [TransferSession] between them through a
## [TransferDriver] at [method StageRoot.rate_ms_per_s].
##
## Selection rules (CONTRACTS.md section 6): selecting a side's own target again clears it;
## selecting the other side's target moves it to this side; [method swap] exchanges the two;
## [method clear] drops both. Objects that are not on the register, struck off it (their
## lifeline ran out, DECISIONS P30) or behind the safety lock cannot be selected, and a
## target that leaves the register is let go. Why a transfer cannot run is shown with
## [signal EventBus.notice] and a translation key ([method notice_key]).
##
## Timing: commands arrive as input events and act at once. A select command re-casts the
## aim ray first, so it uses the view of this very frame, and a transfer press starts the
## session (and its signals) on the frame of the press; the ledger itself only changes on
## physics ticks. A press and release between two ticks still moves one tick of time.
##
## Every signal is mirrored onto [code]Events[/code]: coupling_changed and beam_fired by this
## node, the transfer_* signals by the [TransferDriver]. Moments worth a sound or a kick are
## announced on [member feedback]. The node holds no art: a [ViewmodelMotion] child draws it.

## The coupling changed. Either side may be null.
signal coupling_changed(past: TimeVessel, future: TimeVessel)
## A select command fired the beam from the past (rewind) or future emitter. [param vessel]
## is the object it hit, or null.
signal beam_fired(rewind: bool, hit_position: Vector3, vessel: TimeVessel)
## A transfer session started moving time.
signal transfer_started(past: TimeVessel, future: TimeVessel)
## Total milliseconds moved so far in the running session.
signal transfer_progress(moved_ms: int)
## The session ended; [param reason] is a [enum TransferSession.Stop].
signal transfer_stopped(moved_ms: int, reason: int)

## The side that gives time: the left emitter, blue.
const SIDE_PAST: int = 0
## The side that receives time: the right emitter, orange.
const SIDE_FUTURE: int = 1
## How long a notice stays up, in seconds.
const NOTICE_SECONDS: float = 2.5
## Notice for each reason a coupling cannot transfer or a vessel cannot be selected.
const NOTICE_KEYS: Dictionary[ExchangeCheck.Reason, String] = {
	ExchangeCheck.Reason.MISSING: "t01.notice.missing",
	ExchangeCheck.Reason.SAME_OBJECT: "t01.notice.same_object",
	ExchangeCheck.Reason.NOT_REGISTERED: "t01.notice.not_registered",
	ExchangeCheck.Reason.LOCKED: "t01.notice.locked",
	ExchangeCheck.Reason.PAST_EMPTY: "t01.notice.past_empty",
	ExchangeCheck.Reason.FUTURE_FULL: "t01.notice.future_full",
}
## Notice when the two targets are in different rooms (different ledgers).
const NOTICE_OTHER_ROOM: String = "t01.notice.other_room"
## Value of ExchangeCheck.Reason.STRUCK_OFF where the rules have it (DECISIONS P30). Written
## as a number so this file also compiles against rules that do not.
const REASON_STRUCK_OFF: int = 7
## Value of TransferSession.Stop.STRUCK_OFF where the rules have it.
const STOP_STRUCK_OFF: int = 5
## Notice when the wearer would pay but is at the print age: a clone's printed years were
## never lived and cannot be given (P33).
const NOTICE_WEARER_PRINTED: String = "t01.notice.wearer_printed_age"
## Notice when the wearer has died of age and cannot take part (P37).
const NOTICE_WEARER_EXPIRED: String = "t01.notice.wearer_expired"
## Notice for a struck-off object when the rules do not name one (ExchangeCheck.STRUCK_OFF_KEY).
const STRUCK_OFF_FALLBACK_KEY: String = "exchange.reason.struck_off"
## Action held to transfer.
const TRANSFER_ACTION: StringName = &"transfer"
## Strength of the latch feedback when a target only changes sides.
const RELATCH_STRENGTH: float = 0.6
## Strength of the stop feedback when the player lets go (a bound stopping it is 1).
const RELEASE_STRENGTH: float = 0.4

static var _rule_lookup_done: bool = false
static var _has_evaluate_selection: bool = false
static var _struck_off_key: String = STRUCK_OFF_FALLBACK_KEY

## The aim probe whose focus the select commands use.
@export var probe_path: NodePath = ^"../InteractionProbe"
## The node that draws the tool; it provides the muzzle anchors.
@export var viewmodel_path: NodePath = ^"ViewmodelMotion"

## The side giving time, or null.
var past_target: TimeVessel:
	set(value):
		past_target = value
		_past_id = value.get_instance_id() if value != null else 0
## The side receiving time, or null.
var future_target: TimeVessel:
	set(value):
		future_target = value
		_future_id = value.get_instance_id() if value != null else 0
## The wearer's own port (employee-borne, P33): the other side of a transfer when only one
## side holds a target. Null: the tool needs both targets, as before the wrist port.
var wearer: TimeVessel
## When false the tool ignores commands and the transfer action (menus, cut-scenes).
var input_enabled: bool = true
## Put away: the tool is lowered and ignores commands, for places where nothing can be traded.
var stowed: bool = false
## Hit-feel hooks: latch, transfer start, pulse and stop, each with a strength.
var feedback: T01Feedback = T01Feedback.new()
## Seconds between [signal T01Feedback.transfer_pulse] at the full rate (set from
## [member PlayerFeel.transfer_pulse_interval] by the player).
var pulse_interval: float = 0.12

var _driver: TransferDriver
## Set when a transfer was refused or stopped by a bound: nothing restarts until the action
## is released or the coupling changes, so a held key does not retry every tick.
var _latched: bool = false
## A transfer press arrived as an event and no physics tick has run since: the next tick
## steps once even if the key is already up again.
var _press_pending: bool = false
var _pulse_clock: float = 0.0
var _probe: InteractionProbe
## Instance ids of the targets, to notice a target that was freed (a freed object reads as
## null, so the reference alone cannot tell).
var _past_id: int = 0
var _future_id: int = 0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_probe = get_node_or_null(probe_path) as InteractionProbe


func _physics_process(delta: float) -> void:
	var held: bool = _listens() and (Input.is_action_pressed(TRANSFER_ACTION) or _press_pending)
	_press_pending = false
	update_transfer(delta, held)


func _exit_tree() -> void:
	stop_transfer()


## Selects [param vessel] as the past target (see the class description for the rules).
func select_past(vessel: TimeVessel) -> void:
	_select(vessel, SIDE_PAST)


## Selects [param vessel] as the future target.
func select_future(vessel: TimeVessel) -> void:
	_select(vessel, SIDE_FUTURE)


## Exchanges the past and future targets: what was given is taken back.
func swap() -> void:
	if past_target == null and future_target == null:
		return
	var old_past: TimeVessel = past_target
	past_target = future_target
	future_target = old_past
	_coupling_changed()
	for side: int in [SIDE_PAST, SIDE_FUTURE]:
		if target(side) != null:
			feedback.latch.emit(side, RELATCH_STRENGTH)
		else:
			feedback.unlatch.emit(side)


## Lets go of both targets.
func clear() -> void:
	if past_target == null and future_target == null:
		return
	var had: Array[bool] = [past_target != null, future_target != null]
	past_target = null
	future_target = null
	_coupling_changed()
	for side: int in [SIDE_PAST, SIDE_FUTURE]:
		if had[side]:
			feedback.unlatch.emit(side)


## The target on [param side] ([constant SIDE_PAST] or [constant SIDE_FUTURE]), or null.
func target(side: int) -> TimeVessel:
	return past_target if side == SIDE_PAST else future_target


## True while time is moving.
func is_transferring() -> bool:
	return _driver != null and _driver.is_running()


## The vessel that takes part on [param side] when F is held: that side's target, or the
## [member wearer] when only the other side holds one (P33). Null when nothing would move.
func coupled(side: int) -> TimeVessel:
	var chosen: TimeVessel = target(side)
	if chosen != null:
		return chosen
	var other: TimeVessel = target(SIDE_FUTURE if side == SIDE_PAST else SIDE_PAST)
	if other != null and is_instance_valid(wearer) and wearer.state != null:
		return wearer
	return null


## True when F would move time between the one target and the wearer.
func is_self_payment() -> bool:
	return (
		(past_target == null) != (future_target == null)
		and coupled(SIDE_PAST) != null
		and (coupled(SIDE_FUTURE) != null)
	)


## True when at least one side holds a target.
func has_targets() -> bool:
	return past_target != null or future_target != null


## Current transfer rate as a fraction of the room's full rate (0 when idle).
func flow_rate() -> float:
	return _driver.session.rate_factor() if is_transferring() else 0.0


## Lived fraction (0..1) of the past ([param past]) or future target, or -1.0 when that
## side holds nothing. The level strips show it.
func target_level(past: bool) -> float:
	var vessel: TimeVessel = past_target if past else future_target
	if not is_instance_valid(vessel) or vessel.state == null:
		return -1.0
	return vessel.state.level()


## Milliseconds moved by the running session, 0 when idle.
func moved_ms() -> int:
	return _driver.session.moved_ms if _driver != null else 0


## A node at the muzzle of [param side] as it appears on screen, for effects that start
## there (the coupling arc): pass it as the arc's origin. Null when nothing draws the tool.
func muzzle(side: int) -> Node3D:
	var viewmodel: ViewmodelMotion = get_node_or_null(viewmodel_path) as ViewmodelMotion
	return viewmodel.muzzle_anchor(side) if viewmodel != null else null


## Fires the beam from the past ([param rewind]) or future emitter at what the view aims
## at right now, and selects it when it is a registered object.
func fire(rewind: bool) -> void:
	if _probe != null:
		_probe.refresh()
	var vessel: TimeVessel = _probe.focused_vessel if _probe != null else null
	var hit: Vector3 = _probe.hit_position() if _probe != null else global_position
	beam_fired.emit(rewind, hit, vessel)
	Events.beam_fired.emit(rewind, hit, vessel)
	if vessel != null:
		_select(vessel, SIDE_PAST if rewind else SIDE_FUTURE)
	else:
		feedback.refused.emit(1.0)


## Runs a command from [PlayerInput]. Returns true when the tool used it (the caller then
## marks the input handled); [constant PlayerInput.Command.CLEAR] is only used when there
## was something to clear, so Esc falls through to the pause menu otherwise.
func handle_command(command: PlayerInput.Command) -> bool:
	if not _listens():
		return false
	var used: bool = true
	match command:
		PlayerInput.Command.SELECT_PAST:
			fire(true)
		PlayerInput.Command.SELECT_FUTURE:
			fire(false)
		PlayerInput.Command.SWAP:
			swap()
		PlayerInput.Command.CLEAR:
			used = has_targets()
			clear()
		PlayerInput.Command.TRANSFER_PRESS:
			press_transfer()
		PlayerInput.Command.TRANSFER_RELEASE:
			# The physics tick sees the action is up and stops the session there.
			pass
		_:
			used = false
	return used


## The transfer action went down: starts the session now, on the frame of the press, when
## the coupling allows it (or shows why not). The next physics tick moves the first time.
func press_transfer() -> void:
	if not _listens():
		return
	_drop_lost_targets()
	_press_pending = true
	if _driver == null and not _latched:
		_start_transfer()


## Advances the transfer by [param delta] seconds while [param held] (the transfer action),
## starting it when the action is held and the coupling allows it, releasing it otherwise.
func update_transfer(delta: float, held: bool) -> void:
	var lost: bool = _drop_lost_targets()
	if not held:
		_latched = false
		stop_transfer()
		return
	if lost:
		# The coupling fell apart under a held key (a target was struck off or freed):
		# nothing restarts, and nothing complains, until the next press.
		_latched = true
	if _driver == null and not _latched:
		_start_transfer()
	if _driver == null:
		return
	var moved: int = _driver.step(delta)
	if moved > 0:
		transfer_progress.emit(_driver.session.moved_ms)
	if not _driver.is_running():
		var reason: int = _driver.session.stop
		_latched = true
		_end_driver()
		# A struck-off stop is announced by the driver itself.
		if reason != TransferSession.Stop.RELEASED and reason != STOP_STRUCK_OFF:
			_notify(refusal_key())
		return
	_pulse(delta)


## Stops a running transfer where it is (the player let go, or the room is being reset).
func stop_transfer() -> void:
	if _driver == null:
		return
	_driver.release()
	_end_driver()


## Translation key of why the current coupling cannot transfer, or "" when it can.
func refusal_key() -> String:
	var past: TimeVessel = coupled(SIDE_PAST)
	var future: TimeVessel = coupled(SIDE_FUTURE)
	var reason: int = ExchangeCheck.Reason.MISSING
	if past != null and future != null:
		reason = ExchangeCheck.evaluate(past.state, future.state)
	if reason != ExchangeCheck.Reason.OK:
		return _wearer_refusal_key(reason, past, future)
	var stage: StageRoot = StageRoot.find(past)
	if stage == null or stage != StageRoot.find(future):
		return NOTICE_OTHER_ROOM
	return ""


## Why [param vessel] cannot be selected, as an [enum ExchangeCheck.Reason] value
## ([constant ExchangeCheck.Reason.OK] when it can). Uses ExchangeCheck.evaluate_selection
## where the rules provide it, so struck-off objects are refused with their own reason.
static func selection_reason(vessel: TimeVessel) -> int:
	if vessel == null or vessel.state == null:
		return ExchangeCheck.Reason.MISSING
	_look_up_rules()
	if _has_evaluate_selection:
		var script: Script = ExchangeCheck
		var reason: int = script.call(&"evaluate_selection", vessel.state)
		return reason
	if not vessel.state.registered:
		return ExchangeCheck.Reason.NOT_REGISTERED
	if is_struck_off(vessel.state):
		return REASON_STRUCK_OFF
	if vessel.state.locked:
		return ExchangeCheck.Reason.LOCKED
	return ExchangeCheck.Reason.OK


## Translation key of the notice for [param reason] (an [enum ExchangeCheck.Reason] value),
## "" for [constant ExchangeCheck.Reason.OK] and unknown values.
static func notice_key(reason: int) -> String:
	if reason == REASON_STRUCK_OFF:
		_look_up_rules()
		return _struck_off_key
	var key: String = NOTICE_KEYS.get(reason, "")
	return key


## True when [param state] was struck off the register (always false where the rules do
## not have destruction yet).
static func is_struck_off(state: VesselState) -> bool:
	if state == null or not state.has_method(&"is_struck_off"):
		return false
	var struck: bool = state.call(&"is_struck_off")
	return struck


func _select(vessel: TimeVessel, side: int) -> void:
	if vessel == null:
		return
	var other: int = SIDE_FUTURE if side == SIDE_PAST else SIDE_PAST
	if vessel == target(side):
		_set_target(side, null)
		_coupling_changed()
		feedback.unlatch.emit(side)
		return
	var refusal: String = notice_key(selection_reason(vessel))
	if not refusal.is_empty():
		_notify(refusal)
		feedback.refused.emit(1.0)
		return
	var moved: bool = vessel == target(other)
	if moved:
		_set_target(other, null)
	_set_target(side, vessel)
	_coupling_changed()
	if moved:
		feedback.unlatch.emit(other)
	feedback.latch.emit(side, RELATCH_STRENGTH if moved else 1.0)


func _set_target(side: int, vessel: TimeVessel) -> void:
	if side == SIDE_PAST:
		past_target = vessel
	else:
		future_target = vessel


func _start_transfer() -> void:
	var refusal: String = refusal_key()
	if not refusal.is_empty():
		_latched = true
		_notify(refusal)
		feedback.refused.emit(1.0)
		return
	var past: TimeVessel = coupled(SIDE_PAST)
	var future: TimeVessel = coupled(SIDE_FUTURE)
	var driver: TransferDriver = TransferDriver.new(past, future)
	if not driver.is_running():
		_latched = true
		Log.warn(&"exchange", "T-01: the room has no transfer rate; nothing moves")
		feedback.refused.emit(1.0)
		return
	_driver = driver
	_pulse_clock = 0.0
	transfer_started.emit(past, future)
	feedback.transfer_started.emit(1.0)


## The notice for [param reason] when the [member wearer] is one side: the print age and
## death have their own words; everything else reads as for any object.
func _wearer_refusal_key(reason: int, past: TimeVessel, future: TimeVessel) -> String:
	var involved: bool = wearer != null and (past == wearer or future == wearer)
	if involved and wearer.is_struck_off():
		return NOTICE_WEARER_EXPIRED
	if involved and past == wearer and reason == ExchangeCheck.Reason.PAST_EMPTY:
		return NOTICE_WEARER_PRINTED
	return notice_key(reason)


func _end_driver() -> void:
	var driver: TransferDriver = _driver
	_driver = null
	var reason: int = driver.session.stop
	transfer_stopped.emit(driver.session.moved_ms, reason)
	var released: bool = reason == TransferSession.Stop.RELEASED
	feedback.transfer_stopped.emit(reason, RELEASE_STRENGTH if released else 1.0)


## Emits a pulse every [member pulse_interval] seconds of full-rate flow.
func _pulse(delta: float) -> void:
	var rate: float = _driver.session.rate_factor()
	_pulse_clock += delta * rate
	if _pulse_clock >= pulse_interval and pulse_interval > 0.0:
		_pulse_clock = fmod(_pulse_clock, pulse_interval)
		feedback.transfer_pulse.emit(rate)


func _coupling_changed() -> void:
	stop_transfer()
	_latched = false
	coupling_changed.emit(past_target, future_target)
	Events.coupling_changed.emit(past_target, future_target)


## Lets go of targets that were freed, left the register or were struck off it. Returns
## true when one was let go.
func _drop_lost_targets() -> bool:
	var lost: Array[int] = []
	if _past_id != 0 and not _still_selectable(_past_id):
		past_target = null
		lost.append(SIDE_PAST)
	if _future_id != 0 and not _still_selectable(_future_id):
		future_target = null
		lost.append(SIDE_FUTURE)
	if lost.is_empty():
		return false
	_coupling_changed()
	for side: int in lost:
		feedback.unlatch.emit(side)
	return true


func _notify(key: String) -> void:
	if not key.is_empty():
		Events.notice.emit(key, NOTICE_SECONDS)


static func _still_selectable(instance_id: int) -> bool:
	var vessel: TimeVessel = instance_from_id(instance_id) as TimeVessel
	return (
		vessel != null
		and vessel.state != null
		and vessel.state.registered
		and not is_struck_off(vessel.state)
	)


## Finds out once what the rules offer: ExchangeCheck.evaluate_selection and
## ExchangeCheck.STRUCK_OFF_KEY arrive with DECISIONS P30.
static func _look_up_rules() -> void:
	if _rule_lookup_done:
		return
	_rule_lookup_done = true
	var script: Script = ExchangeCheck
	for method: Dictionary in script.get_script_method_list():
		if method.get("name", "") == "evaluate_selection":
			_has_evaluate_selection = true
	var constants: Dictionary = script.get_script_constant_map()
	if constants.has("STRUCK_OFF_KEY"):
		_struck_off_key = str(constants["STRUCK_OFF_KEY"])


func _listens() -> bool:
	return input_enabled and not stowed
