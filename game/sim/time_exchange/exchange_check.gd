class_name ExchangeCheck
## Whether two vessels may be coupled for a transfer, and how much time can move between
## them (docs/design/10-time-exchange.md §3). The past side gives time (rewinds), the future
## side receives it (advances).

## Outcome of [method evaluate], in the order the conditions are checked.
## [constant Reason.MISSING]: a side is missing. [constant Reason.SAME_OBJECT]: both sides are
## the same vessel. [constant Reason.NOT_REGISTERED]: a side has no port.
## [constant Reason.LOCKED]: a side is behind the safety lock. [constant Reason.PAST_EMPTY]:
## the past side has nothing left to give. [constant Reason.FUTURE_FULL]: the future side is
## at the end of its lifeline.
enum Reason { OK, MISSING, SAME_OBJECT, NOT_REGISTERED, LOCKED, PAST_EMPTY, FUTURE_FULL }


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
	elif past.locked or future.locked:
		reason = Reason.LOCKED
	elif past.rewindable_ms() <= 0:
		reason = Reason.PAST_EMPTY
	elif future.headroom_ms() <= 0:
		reason = Reason.FUTURE_FULL
	return reason


## The most that one transfer can move from [param past] to [param future] right now: the
## smaller of what the past side can give and what the future side can take. 0 unless
## [method evaluate] is [constant Reason.OK].
static func max_transfer_ms(past: VesselState, future: VesselState) -> int:
	if evaluate(past, future) != Reason.OK:
		return 0
	return mini(past.rewindable_ms(), future.headroom_ms())
