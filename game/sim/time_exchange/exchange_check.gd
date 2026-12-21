class_name ExchangeCheck
## Whether two vessels may be coupled for a transfer, and how much time can move between
## them (docs/design/10-time-exchange.md §3). The past side gives time (rewinds), the future
## side receives it (advances).

## Outcome of [method evaluate] and [method evaluate_selection]. New reasons are appended,
## so the values stay stable; the conditions are checked in this order: MISSING,
## SAME_OBJECT, NOT_REGISTERED, STRUCK_OFF, LOCKED, PAST_EMPTY, FUTURE_FULL.
## [constant Reason.MISSING]: a side is missing. [constant Reason.SAME_OBJECT]: both sides are
## the same vessel. [constant Reason.NOT_REGISTERED]: a side has no port.
## [constant Reason.LOCKED]: a side is behind the safety lock. [constant Reason.PAST_EMPTY]:
## the past side has nothing left to give. [constant Reason.FUTURE_FULL]: the future side is
## at the end of its lifeline. [constant Reason.STRUCK_OFF]: a side is destroyed and struck
## off the register (docs/DECISIONS.md P30).
enum Reason {
	OK,
	MISSING,
	SAME_OBJECT,
	NOT_REGISTERED,
	LOCKED,
	PAST_EMPTY,
	FUTURE_FULL,
	STRUCK_OFF,
}

## Translation key (game/loc/rules.csv) of the readout for [constant Reason.STRUCK_OFF].
const STRUCK_OFF_KEY: String = "exchange.reason.struck_off"


## Returns [constant Reason.OK] when time can move from [param past] to [param future] now,
## otherwise the first condition that fails.
static func evaluate(past: VesselState, future: VesselState) -> Reason:
	var reason: Reason = Reason.OK
	if past == null or future == null:
		reason = Reason.MISSING
	elif past == future or past.id == future.id:
		reason = Reason.SAME_OBJECT
	elif not past.registered or not future.registered:
		reason = Reason.NOT_REGISTERED
	elif past.is_struck_off() or future.is_struck_off():
		reason = Reason.STRUCK_OFF
	elif past.locked or future.locked:
		reason = Reason.LOCKED
	elif past.rewindable_ms() <= 0:
		reason = Reason.PAST_EMPTY
	elif future.headroom_ms() <= 0:
		reason = Reason.FUTURE_FULL
	return reason


## Whether the T-01 may select [param vessel] as either side at all:
## [constant Reason.OK], or [constant Reason.MISSING], [constant Reason.NOT_REGISTERED],
## [constant Reason.STRUCK_OFF] or [constant Reason.LOCKED], checked in that order.
static func evaluate_selection(vessel: VesselState) -> Reason:
	var reason: Reason = Reason.OK
	if vessel == null:
		reason = Reason.MISSING
	elif not vessel.registered:
		reason = Reason.NOT_REGISTERED
	elif vessel.is_struck_off():
		reason = Reason.STRUCK_OFF
	elif vessel.locked:
		reason = Reason.LOCKED
	return reason


## The most that one transfer can move from [param past] to [param future] right now: the
## smallest of what the past side can give, what the future side can take and what takes
## the future side up to its destruction. 0 unless [method evaluate] is
## [constant Reason.OK].
static func max_transfer_ms(past: VesselState, future: VesselState) -> int:
	if evaluate(past, future) != Reason.OK:
		return 0
	return mini(past.rewindable_ms(), mini(future.headroom_ms(), future.until_struck_off_ms()))
