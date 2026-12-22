class_name ExchangeMeterModel
extends RefCounted
## State of the exchange meter, kept apart from drawing so it can be tested: which two
## objects are coupled, whether a transfer is running, how much it has moved and why it
## stopped (docs/design/20-ui-typography.md §3, docs/design/10-time-exchange.md §3).
##
## The meter shows nothing without a coupling ([constant Status.HIDDEN]). With one side set
## it waits for the other ([constant Status.INCOMPLETE]). With both set it is
## [constant Status.READY] or [constant Status.BLOCKED] by [method ExchangeCheck.evaluate],
## [constant Status.TRANSFERRING] while F is held, and [constant Status.STOPPED] for
## [constant STOP_HOLD_S] seconds after a transfer ends, so the result can be read.
## [br][br]
## The two lines of the meter share one scale (doc 10 §5: the two marks move at the same
## speed in opposite directions). The model picks a window of [member window_span_ms] on each
## lifeline, sized to what the pair can move, so a rusted cabinet of forty years and a cake of
## twelve days move the same number of pixels for the same two days.

enum Status { HIDDEN, INCOMPLETE, READY, BLOCKED, TRANSFERRING, STOPPED }

## How long the stop reason and the final amount stay on screen.
const STOP_HOLD_S: float = 1.8
## Part of the transferable amount kept free at each end of the shared window, so a needle
## that has moved everything still stands clear of the edge.
const WINDOW_MARGIN: float = 0.125

## Side giving time, or null.
var past: VesselReading
## Side receiving time, or null.
var future: VesselReading
## Milliseconds moved by the running (or last) transfer.
var moved_ms: int = 0
## [enum TransferSession.Stop] value of the last transfer, or -1 before any.
var stop_reason: int = -1
## Past age when the running transfer started, or -1.
var past_origin_ms: int = -1
## Future age when the running transfer started, or -1.
var future_origin_ms: int = -1
## Milliseconds each line of the meter shows; 0 before any coupling.
var window_span_ms: int = 0
## Age at the left edge of the past line's window (may lie before 0).
var past_window_start_ms: int = 0
## Age at the left edge of the future line's window (may lie before 0).
var future_window_start_ms: int = 0

var _transferring: bool = false
var _stopped_at_s: float = -INF


## Sets the coupled pair. Ends a shown stop result when the pair changes.
func set_coupling(past_reading: VesselReading, future_reading: VesselReading) -> void:
	var changed: bool = not _same(past, past_reading) or not _same(future, future_reading)
	past = past_reading
	future = future_reading
	if changed and not _transferring:
		_stopped_at_s = -INF
		moved_ms = 0
		_clear_origins()
		refit_windows()


## A transfer started between the coupled pair.
func begin_transfer() -> void:
	_transferring = true
	moved_ms = 0
	stop_reason = TransferSession.Stop.RUNNING
	past_origin_ms = past.age_ms() if _valid(past) else -1
	future_origin_ms = future.age_ms() if _valid(future) else -1


## The running transfer has moved [param total_ms] so far.
func progress(total_ms: int) -> void:
	moved_ms = total_ms


## The transfer ended at [param now_s] (seconds on any monotonic clock).
func stop(total_ms: int, reason: int, now_s: float) -> void:
	moved_ms = total_ms
	stop_reason = reason
	_transferring = false
	_stopped_at_s = now_s


## True while a transfer runs.
func is_transferring() -> bool:
	return _transferring


## What the meter shows at [param now_s].
func status(now_s: float) -> Status:
	var has_past: bool = _valid(past)
	var has_future: bool = _valid(future)
	if not has_past and not has_future:
		return Status.HIDDEN
	if _transferring:
		return Status.TRANSFERRING
	if now_s - _stopped_at_s < STOP_HOLD_S:
		return Status.STOPPED
	if not has_past or not has_future:
		return Status.INCOMPLETE
	return Status.READY if check() == ExchangeCheck.Reason.OK else Status.BLOCKED


## [method ExchangeCheck.evaluate] for the coupled pair.
func check() -> ExchangeCheck.Reason:
	return ExchangeCheck.evaluate(
		past.state if _valid(past) else null, future.state if _valid(future) else null
	)


## The most the pair can move now; 0 when it cannot transfer.
func max_transfer_ms() -> int:
	if not _valid(past) or not _valid(future):
		return 0
	return ExchangeCheck.max_transfer_ms(past.state, future.state)


## Age the past side would reach after the largest transfer possible now, or -1.
func past_preview_ms() -> int:
	var amount: int = max_transfer_ms()
	return past.age_ms() - amount if amount > 0 else -1


## Age the future side would reach after the largest transfer possible now, or -1.
func future_preview_ms() -> int:
	var amount: int = max_transfer_ms()
	return future.age_ms() + amount if amount > 0 else -1


## The amount for the signed pair: what the running or just-finished transfer moved;
## 0 otherwise (the largest possible amount is [method max_transfer_ms]).
func shown_amount_ms(now_s: float) -> int:
	match status(now_s):
		Status.TRANSFERRING, Status.STOPPED:
			return moved_ms
	return 0


## Chooses the shared window again from the pair as it stands now. With both sides able to
## transfer, the window holds everything they can move plus a margin: the past needle starts
## near the right end and the future needle near the left, and they travel towards each
## other's side. Otherwise each line shows the stretch around its age, or all of a lone side.
func refit_windows() -> void:
	var has_past: bool = _valid(past)
	var has_future: bool = _valid(future)
	if not has_past and not has_future:
		window_span_ms = 0
		return
	if has_past != has_future:
		var lone: VesselReading = past if has_past else future
		window_span_ms = lone.lifeline().life_ms
		past_window_start_ms = 0
		future_window_start_ms = 0
		return
	var amount: int = max_transfer_ms()
	if amount > 0:
		var margin: int = maxi(roundi(float(amount) * WINDOW_MARGIN), 1)
		window_span_ms = amount + margin * 2
		past_window_start_ms = past.age_ms() - amount - margin
		future_window_start_ms = future.age_ms() - margin
		return
	window_span_ms = mini(past.lifeline().life_ms, future.lifeline().life_ms)
	past_window_start_ms = centred_start(past.age_ms(), past.lifeline().life_ms, window_span_ms)
	future_window_start_ms = centred_start(
		future.age_ms(), future.lifeline().life_ms, window_span_ms
	)


## True while every coupled side's age lies inside its window. False after something other
## than a transfer moved an age out of it (a room reset): [method refit_windows] then.
func windows_hold() -> bool:
	if window_span_ms <= 0:
		return not _valid(past) and not _valid(future)
	if _valid(past) and not _in_window(past.age_ms(), past_window_start_ms):
		return false
	if _valid(future) and not _in_window(future.age_ms(), future_window_start_ms):
		return false
	return true


## How far along its window the needle of [param role] stands, 0 at the left edge and 1 at
## the right; 0 without that side. The past level falls as the future level rises: the same
## two numbers the T-01 shows on its barcode strips.
func level(role: UiStyle.Role) -> float:
	var reading: VesselReading = past if role == UiStyle.Role.PAST else future
	if not _valid(reading) or window_span_ms <= 0:
		return 0.0
	var start: int = past_window_start_ms if role == UiStyle.Role.PAST else future_window_start_ms
	return clampf(float(reading.age_ms() - start) / float(window_span_ms), 0.0, 1.0)


## Start of a window [param span_ms] long centred on [param age_ms] and kept inside a
## lifeline [param life_ms] long (0 when the lifeline is shorter than the window).
static func centred_start(age_ms: int, life_ms: int, span_ms: int) -> int:
	@warning_ignore("integer_division")
	return clampi(age_ms - span_ms / 2, 0, maxi(life_ms - span_ms, 0))


func _in_window(age_ms: int, start_ms: int) -> bool:
	return age_ms >= start_ms and age_ms <= start_ms + window_span_ms


func _clear_origins() -> void:
	past_origin_ms = -1
	future_origin_ms = -1


static func _valid(reading: VesselReading) -> bool:
	return reading != null and reading.is_valid()


static func _same(a: VesselReading, b: VesselReading) -> bool:
	if a == null or b == null:
		return a == b
	return a.state == b.state
