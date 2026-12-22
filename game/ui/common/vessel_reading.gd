class_name VesselReading
extends RefCounted
## A read-only view of one registered object for the HUD: its name, colour and ledger
## record. Built from the [TimeVessel] that an [code]Events[/code] signal carries, or straight
## from a [VesselState] (tests, previews). The HUD never writes through it.
##
## The record is live: [method age_ms] and the other getters read the state each time, so a
## reading kept across frames follows transfers. [method is_valid] turns false when the
## vessel node is freed.

## The vessel node this reading was made from; null for a reading made from a state.
var node: Node:
	set(value):
		node = value
		_node_id = value.get_instance_id() if value != null else 0
## The ledger record.
var state: VesselState
## Display name in the locale current when the reading was made or last refreshed.
var name: String = ""
## Colour of the object's flow particles.
var color: Color = Color.WHITE

var _node_id: int = 0


## A reading of [param vessel] (a TimeVessel), or null when it is not a vessel with a state.
static func from_node(vessel: Node) -> VesselReading:
	if vessel == null or not is_instance_valid(vessel) or vessel is not TimeVessel:
		return null
	var typed: TimeVessel = vessel as TimeVessel
	if typed.state == null:
		return null
	var reading: VesselReading = VesselReading.new()
	reading.node = vessel
	reading.state = typed.state
	reading.name = typed.display_name()
	reading.color = typed.dominant_color()
	return reading


## A reading of [param vessel_state] with the given name and colour.
static func from_state(
	vessel_state: VesselState, display_name: String, flow_color: Color = Color.WHITE
) -> VesselReading:
	var reading: VesselReading = VesselReading.new()
	reading.state = vessel_state
	reading.name = display_name
	reading.color = flow_color
	return reading


## True while the state exists and the vessel node (if any) has not been freed.
func is_valid() -> bool:
	# A freed node can compare equal to null, so the id taken when it was set decides.
	return state != null and (_node_id == 0 or is_instance_id_valid(_node_id))


## True when this reading is of [param other] (a vessel node, a reading, or null).
func is_of(other: Variant) -> bool:
	if other == null:
		return false
	if other is VesselReading:
		var reading: VesselReading = other
		return reading.state == state
	if other is Node:
		return node != null and other == node
	return false


## Re-reads the display name (after a locale change).
func refresh_name() -> void:
	if node != null and is_instance_valid(node) and node is TimeVessel:
		name = (node as TimeVessel).display_name()


## The object's lifeline.
func lifeline() -> Lifeline:
	return state.lifeline


## Current age in milliseconds.
func age_ms() -> int:
	return state.age_ms


## Milliseconds that can be rewound out now.
func rewindable_ms() -> int:
	return state.rewindable_ms()


## Milliseconds that can still be received.
func headroom_ms() -> int:
	return state.headroom_ms()


## True when received time can never be taken out again (law 5).
func is_irreversible() -> bool:
	return state.is_irreversible()


## Age below which nothing can be rewound out. For a person this is the age the body was
## printed at: the years before it were never lived (P33).
func floor_ms() -> int:
	return state.rewind_floor_ms


## True for a person: the wearer's own port, when the T-01 trades with the wearer (P33).
func is_person() -> bool:
	return state.kind == ObjectClass.Kind.PERSON


## Whole years lived (a person's age is written in years).
func age_years() -> int:
	@warning_ignore("integer_division")
	return state.age_ms / TimeUnits.MS_PER_YEAR


## True once the record is struck off the register (P30, P37). Records that cannot be
## struck off answer false.
func is_struck_off() -> bool:
	if not state.has_method(&"is_struck_off"):
		return false
	var struck: Variant = state.call(&"is_struck_off")
	return struck is bool and struck


## True behind the safety lock.
func is_locked() -> bool:
	return state.locked


## True when the object has a port.
func is_registered() -> bool:
	return state.registered


## Object class (an [enum ObjectClass.Kind] value).
func kind() -> ObjectClass.Kind:
	return state.kind


## Translation key of the label of the lifeline event the object is in, or "" before the
## first event.
func phase_label_key() -> String:
	var phase: StringName = state.phase()
	if phase == &"":
		return ""
	for event: LifelineEvent in state.lifeline.events:
		if event != null and event.id == phase:
			return event.label_key
	return ""
