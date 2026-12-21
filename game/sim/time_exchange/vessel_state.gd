class_name VesselState
extends RefCounted
## The ledger's record of one registered object ("vessel"): where it stands on its lifeline
## and what may be done to it.
##
## [TimeLedger] is the only writer of [member age_ms] and [member rewind_floor_ms]; everyone
## else reads them and listens to [signal age_changed] and [signal struck_off_changed]. The
## flags ([member registered], [member locked], [member exempt_from_remit]) are set up by
## gameplay. Whether the object is struck off follows from its age alone
## ([method is_struck_off]), so a restore of an earlier age un-strikes it.

## The age moved from [param old_ms] to [param new_ms]. Emitted by [TimeLedger] after it
## changed the age, once per transfer, remittance or restore, so never from this class.
@warning_ignore("unused_signal")
signal age_changed(old_ms: int, new_ms: int)
## The object crossed its destruction age: [param struck] is true when it was just struck
## off, false when a restore brought it back. Emitted by [TimeLedger] right after the
## [signal age_changed] of the same change.
@warning_ignore("unused_signal")
signal struck_off_changed(struck: bool)

## Unique within a ledger.
var id: StringName = &""
var kind: ObjectClass.Kind = ObjectClass.Kind.BREAKABLE
var lifeline: Lifeline
## Time lived, in milliseconds. Read-only outside [TimeLedger].
var age_ms: int = 0
## The object has a port, so the T-01 can couple it.
var registered: bool = true
## Safety lock: people, and living things before act 2.
var locked: bool = false
## The age cannot be rewound below this. Read-only outside [TimeLedger].
var rewind_floor_ms: int = 0
## Remittance leaves this vessel alone (the unregistered pocket watch).
var exempt_from_remit: bool = false


## Creates the record with [param initial_age_ms] clamped onto the lifeline. A missing
## lifeline is replaced by an empty one, which can neither give nor take time.
## [constant ObjectClass.Kind.PERSON] vessels start locked, and an irreversible vessel starts
## with its floor at its age: time it has already spent is gone (law 5).
func _init(
	vessel_id: StringName,
	vessel_kind: ObjectClass.Kind,
	vessel_lifeline: Lifeline,
	initial_age_ms: int
) -> void:
	id = vessel_id
	kind = vessel_kind
	lifeline = vessel_lifeline if vessel_lifeline != null else Lifeline.new()
	age_ms = clampi(initial_age_ms, 0, maxi(lifeline.life_ms, 0))
	locked = kind == ObjectClass.Kind.PERSON
	if is_irreversible():
		rewind_floor_ms = age_ms


## True when time this vessel receives can never be rewound out: an
## [constant ObjectClass.Kind.IRREVERSIBLE] object, or any object whose lifeline is marked
## irreversible (a candle). The ledger raises the floor with every amount received.
func is_irreversible() -> bool:
	return kind == ObjectClass.Kind.IRREVERSIBLE or lifeline.irreversible


## Milliseconds that can be rewound out: age minus floor.
func rewindable_ms() -> int:
	return age_ms - rewind_floor_ms


## Milliseconds that can still be received: life minus age.
func headroom_ms() -> int:
	return lifeline.life_ms - age_ms


## Fraction of the lifeline lived, 0..1.
func level() -> float:
	return lifeline.level(age_ms)


## Saturation at the current age (see [method Lifeline.chroma]).
func chroma() -> float:
	return lifeline.chroma(age_ms)


## Id of the lifeline event the vessel is in, or [code]&""[/code] before the first.
func phase() -> StringName:
	return lifeline.phase_at(age_ms)


## True when the vessel has reached lifeline event [param event_id]: the state its look
## shows. See [method Lifeline.has_reached].
func has_reached(event_id: StringName) -> bool:
	return lifeline.has_reached(event_id, age_ms)


## True when the object is destroyed and struck off the register (docs/DECISIONS.md P30):
## the T-01 cannot select or couple it, and remittance leaves its time as ash.
func is_struck_off() -> bool:
	return lifeline.is_struck_off_at(age_ms)


## Milliseconds the vessel can still receive before it is struck off: 0 once it is, and
## [constant TimeUnits.MAX_VESSEL_MS] when nothing on its lifeline destroys it.
func until_struck_off_ms() -> int:
	var destroyed_at: int = lifeline.destruction_ms()
	if destroyed_at < 0:
		return TimeUnits.MAX_VESSEL_MS
	return maxi(destroyed_at - age_ms, 0)


## True when remittance takes this vessel's time (docs/DECISIONS.md P29, P30): it is
## registered, not exempt, not a person and not struck off.
func is_remittable() -> bool:
	return (
		registered
		and not exempt_from_remit
		and kind != ObjectClass.Kind.PERSON
		and not is_struck_off()
	)
