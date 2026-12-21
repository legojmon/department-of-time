class_name TransferSession
extends RefCounted
## One held T-01 transfer: while the player holds the transfer action, time flows from the
## past vessel to the future vessel of a [TimeLedger].
##
## The rate ramps up linearly over [constant RAMP_UP_S], then stays at the full rate. Each
## [method step] moves the whole milliseconds of the rate's integral gained since the last
## step. The integral is always taken over the total elapsed time (rounded to whole
## microseconds), so fractions of a millisecond carry over to the next step and nothing
## drifts: after any sequence of steps the moved total is the floored integral of the total
## elapsed time, until a bound stops the session. The ledger keeps both ages within bounds;
## the session stops on the step that reaches one, with the reason in [member stop].
## A future vessel pushed across a destroying lifeline event stops exactly at that event:
## the time moved stays moved and the object is struck off ([constant Stop.STRUCK_OFF]).
## Release is immediate: the pair stops on the same tick.

## Why the session is no longer moving time. [constant Stop.RUNNING] while it still is.
## [constant Stop.RELEASED]: [method release] was called. [constant Stop.PAST_EMPTY]: the past
## vessel has nothing left to give. [constant Stop.FUTURE_FULL]: the future vessel reached the
## end of its lifeline. [constant Stop.INVALID]: the pair cannot be coupled (missing,
## same object, unregistered, locked) or the ledger or rate is unusable.
## [constant Stop.STRUCK_OFF]: a side is struck off, typically the future vessel that this
## session just pushed to its destruction (docs/DECISIONS.md P30). Appended last, so the
## values of the others stay stable.
enum Stop { RUNNING, RELEASED, PAST_EMPTY, FUTURE_FULL, INVALID, STRUCK_OFF }

## Seconds the rate takes to rise from zero to full.
const RAMP_UP_S: float = 0.4

const _US_PER_S: int = 1_000_000
const _RAMP_UP_US: int = 400_000
## After the ramp the integral trails a full-rate start by half the ramp time.
const _HALF_RAMP_US: int = 200_000
## 2 x ramp time x microseconds per second: the ramp integral is R t^2 / this, t in us.
const _RAMP_DENOMINATOR: int = 800_000_000_000
## Elapsed time is capped at 30 days so the integral stays inside an [int].
const _MAX_ELAPSED_S: float = 2_592_000.0
## Cap of the integral, far beyond any lifeline.
const _MAX_INTEGRAL_MS: int = 1 << 62

## Milliseconds moved so far. Read-only outside this class.
var moved_ms: int = 0
## Read-only outside this class.
var stop: Stop = Stop.RUNNING

var _ledger: TimeLedger
var _past_id: StringName
var _future_id: StringName
var _rate_ms_per_s: int = 0
var _elapsed_s: float = 0.0
var _requested_ms: int = 0


## Couples [param past_id] (rewinds) and [param future_id] (advances) of [param ledger] at
## [param rate_ms_per_s] at full speed. When the pair cannot transfer right now, the session
## starts already stopped with the reason in [member stop].
func _init(
	ledger: TimeLedger, past_id: StringName, future_id: StringName, rate_ms_per_s: int
) -> void:
	_ledger = ledger
	_past_id = past_id
	_future_id = future_id
	_rate_ms_per_s = rate_ms_per_s
	if ledger == null or rate_ms_per_s <= 0:
		stop = Stop.INVALID
	else:
		stop = _stop_for(_evaluate())


## Advances the session by [param delta_s] real seconds and returns the milliseconds moved
## in this step. Returns 0 once stopped and for steps that are not positive. Stops when the
## pair is no longer valid or a bound was reached.
func step(delta_s: float) -> int:
	if stop != Stop.RUNNING:
		return 0
	stop = _stop_for(_evaluate())
	if stop != Stop.RUNNING or not (delta_s > 0.0 and is_finite(delta_s)):
		return 0
	_elapsed_s = minf(_elapsed_s + delta_s, _MAX_ELAPSED_S)
	var target: int = _integral_ms(roundi(_elapsed_s * _US_PER_S))
	var request: int = maxi(target - _requested_ms, 0)
	_requested_ms = maxi(target, _requested_ms)
	var moved: int = _ledger.transfer(_past_id, _future_id, request)
	moved_ms += moved
	stop = _stop_for(_evaluate())
	return moved


## Stops a running session where it is: the player let go.
func release() -> void:
	if stop == Stop.RUNNING:
		stop = Stop.RELEASED


## Current rate as a fraction of the full rate, 0..1: rises over the ramp, 0 once stopped.
func rate_factor() -> float:
	if stop != Stop.RUNNING:
		return 0.0
	return clampf(_elapsed_s / RAMP_UP_S, 0.0, 1.0)


## Milliseconds the rate moves in [param elapsed_us] microseconds from the start.
func _integral_ms(elapsed_us: int) -> int:
	if elapsed_us <= _RAMP_UP_US:
		return _ramp_integral_ms(elapsed_us)
	# Full rate: R (t - T/2), in exact integers with the rate split into whole milliseconds
	# per microsecond and the rest.
	var steady_us: int = elapsed_us - _HALF_RAMP_US
	@warning_ignore("integer_division")
	var whole_rate: int = _rate_ms_per_s / _US_PER_S
	var part_rate: int = _rate_ms_per_s % _US_PER_S
	@warning_ignore("integer_division")
	var whole_limit: int = _MAX_INTEGRAL_MS / maxi(whole_rate, 1)
	if steady_us > whole_limit:
		return _MAX_INTEGRAL_MS
	@warning_ignore("integer_division")
	var integral: int = whole_rate * steady_us + part_rate * steady_us / _US_PER_S
	return mini(integral, _MAX_INTEGRAL_MS)


## Milliseconds moved during the ramp, rate(t) = R t / T: floor(R t^2 / D) with
## D = [constant _RAMP_DENOMINATOR], exact in integers for every positive rate. Splitting R
## by D keeps every product inside an [int] (t^2 and the remainder are below D, t is at
## most T). A float evaluation misses by a millisecond at the year and century rates.
func _ramp_integral_ms(elapsed_us: int) -> int:
	@warning_ignore("integer_division")
	var whole: int = _rate_ms_per_s / _RAMP_DENOMINATOR
	var rest_scaled: int = (_rate_ms_per_s % _RAMP_DENOMINATOR) * elapsed_us
	@warning_ignore("integer_division")
	var carried: int = rest_scaled / _RAMP_DENOMINATOR * elapsed_us
	@warning_ignore("integer_division")
	var tail: int = (rest_scaled % _RAMP_DENOMINATOR) * elapsed_us / _RAMP_DENOMINATOR
	return whole * elapsed_us * elapsed_us + carried + tail


func _evaluate() -> ExchangeCheck.Reason:
	return ExchangeCheck.evaluate(_ledger.get_state(_past_id), _ledger.get_state(_future_id))


static func _stop_for(reason: ExchangeCheck.Reason) -> Stop:
	match reason:
		ExchangeCheck.Reason.OK:
			return Stop.RUNNING
		ExchangeCheck.Reason.PAST_EMPTY:
			return Stop.PAST_EMPTY
		ExchangeCheck.Reason.FUTURE_FULL:
			return Stop.FUTURE_FULL
		ExchangeCheck.Reason.STRUCK_OFF:
			return Stop.STRUCK_OFF
	return Stop.INVALID
