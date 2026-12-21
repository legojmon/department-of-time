class_name TransferDriver
extends RefCounted
## Runs one held transfer between two [TimeVessel]s for the T-01: a [TransferSession] on the
## ledger of their shared [StageRoot] at the stage's rate, mirrored onto [code]Events[/code],
## with the colour-flow effect on both props.
##
## Create one when the transfer action is pressed with both targets set, call [method step]
## every physics tick while it is held and [method release] when it is let go. Events:
## [signal EventBus.transfer_started] when the session starts running,
## [signal EventBus.transfer_progress] after every step that moved time and
## [signal EventBus.transfer_stopped] once when it ends, whatever the reason, followed by
## [signal EventBus.notice] with [constant STRUCK_OFF_NOTICE_KEY] when the transfer stopped
## because it turned the future object to ash or dust (docs/DECISIONS.md P30). A pair that
## cannot transfer (different stages, missing, locked, struck off, empty, full) gives a
## driver that is stopped from the start and emits nothing.

## Translation key (game/loc/rules.csv) of the notice shown when a transfer destroyed the
## future object and it was struck off the register.
const STRUCK_OFF_NOTICE_KEY: String = "notice.struck_off"
## Seconds the struck-off notice stays on screen.
const NOTICE_SECONDS: float = 2.5

## The side giving time (rewinding).
var past: TimeVessel
## The side receiving time (advancing).
var future: TimeVessel
## The rules of this transfer. Read [member TransferSession.stop] for why it ended.
var session: TransferSession

var _finished: bool = false


func _init(past_vessel: TimeVessel, future_vessel: TimeVessel) -> void:
	past = past_vessel
	future = future_vessel
	var stage: StageRoot = _shared_stage()
	session = TransferSession.new(
		stage.ledger if stage != null else null,
		_state_id(past),
		_state_id(future),
		stage.rate_ms_per_s() if stage != null else 0
	)
	if not is_running():
		_finished = true
		return
	var flow_color: Color = past.dominant_color()
	_begin_flow(past, true, flow_color)
	_begin_flow(future, false, flow_color)
	Events.transfer_started.emit(past, future)


## Advances the transfer by [param delta_s] seconds and returns the milliseconds moved.
func step(delta_s: float) -> int:
	if _finished:
		return 0
	var moved: int = session.step(delta_s)
	if moved > 0:
		Events.transfer_progress.emit(session.moved_ms)
	if is_running():
		_set_flow_amount(session.rate_factor())
	else:
		_finish()
	return moved


## Stops the transfer where it is: the player let go.
func release() -> void:
	if _finished:
		return
	session.release()
	_finish()


## True while time is still moving.
func is_running() -> bool:
	return session.stop == TransferSession.Stop.RUNNING


func _finish() -> void:
	_finished = true
	for vessel: TimeVessel in _live_vessels():
		var driver: ChromaDriver = vessel.chroma_driver()
		if driver != null:
			driver.end_flow()
	Events.transfer_stopped.emit(session.moved_ms, session.stop)
	if session.stop == TransferSession.Stop.STRUCK_OFF:
		Events.notice.emit(STRUCK_OFF_NOTICE_KEY, NOTICE_SECONDS)


func _shared_stage() -> StageRoot:
	if _live_vessels().size() < 2:
		return null
	var stage: StageRoot = StageRoot.find(past)
	return stage if stage == StageRoot.find(future) else null


func _begin_flow(vessel: TimeVessel, outgoing: bool, color: Color) -> void:
	var driver: ChromaDriver = vessel.chroma_driver()
	if driver != null:
		driver.begin_flow(outgoing, vessel.port_global_position(), color)


func _set_flow_amount(amount: float) -> void:
	for vessel: TimeVessel in _live_vessels():
		var driver: ChromaDriver = vessel.chroma_driver()
		if driver != null:
			driver.set_flow_amount(amount)


## The two vessels, leaving out any that was freed meanwhile.
func _live_vessels() -> Array[TimeVessel]:
	var live: Array[TimeVessel] = []
	for candidate: Variant in [past, future]:
		if is_instance_valid(candidate):
			var vessel: TimeVessel = candidate
			live.append(vessel)
	return live


static func _state_id(vessel: TimeVessel) -> StringName:
	return vessel.state.id if vessel != null and vessel.state != null else &""
