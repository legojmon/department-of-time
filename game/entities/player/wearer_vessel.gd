class_name WearerVessel
extends TimeVessel
## The wearer as a registered object (docs/DECISIONS.md P33, design 10 section 3): the brass
## port inside the wrist that the T-01's cable plugs into. When only one side of the T-01
## holds a target, this vessel is the other side ("employee-borne"): rewinding an object ages
## the wearer, paying into one makes the wearer younger.
##
## The body is a vessel like any other: the lifeline runs to 90 years, where the wearer dies
## of age and is struck off (P37), and the floor is the print age of 31 years, because a
## clone's printed past was never lived and cannot be rewound (P33). The safety lock that
## keeps the T-01 off people does not apply to the wearer's own port, so the record starts
## unlocked even though it is a person.
##
## Add it as a child of the player inside a [StageRoot]; it registers with the room's ledger
## like a prop and joins the room's baseline, so R gives the wearer's years back too.

## Archetype of the wearer in [code]Database[/code].
const ARCHETYPE: StringName = &"wearer"
## The age every clone is printed at, in years: the floor of the wearer's vessel.
const PRINT_AGE_YEARS: int = 31

## Returns the world position of the wrist port (where the cable's pulse goes in and out).
## Unset: the position of the parent node.
var wrist_provider: Callable = Callable()


func _init() -> void:
	super._init()
	archetype_id = ARCHETYPE


## The age in years, with the fraction (31.0 at the print age).
func age_years() -> float:
	if state == null:
		return float(PRINT_AGE_YEARS)
	return float(state.age_ms) / float(TimeUnits.MS_PER_YEAR)


## The years absorbed since the print age (what the body carries).
func carried_years() -> float:
	return maxf(age_years() - float(PRINT_AGE_YEARS), 0.0)


func port_global_position() -> Vector3:
	if wrist_provider.is_valid():
		var at: Vector3 = wrist_provider.call()
		return at
	return super.port_global_position()


func _configure_state() -> void:
	state.locked = false
	state.rewind_floor_ms = mini(PRINT_AGE_YEARS * TimeUnits.MS_PER_YEAR, state.age_ms)
