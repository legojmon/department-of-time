class_name ShaftPlan
extends RefCounted
## Dimensions of the shaft, in metres. The void is a rectangle around the origin; height 0 is
## the deck of the walkable bridge, on the boundary between levels B3 and B4.

## Half the void along x (the long side: 60 m across) and along z (the bridge spans this one).
const HALF_X: float = 30.0
const HALF_Z: float = 23.0
const LEVELS: int = 8
const LEVEL_HEIGHT: float = 36.0
const FLOOR_HEIGHT: float = 4.5
## Top of level B1, under the roof.
const TOP: float = 108.0
## Bottom of level B8; below it is the reservoir basin.
const BOTTOM: float = -180.0
const BASIN_FLOOR: float = -214.0
## Height of the reservoir surface at level 0 and at level 1.
const RESERVOIR_LOW: float = -202.0
const RESERVOIR_HIGH: float = -176.0
const BAY: float = 5.0
## The walkable bridge: its length between the two landings and the clear width of its deck.
const BRIDGE_LENGTH: float = 40.0
const BRIDGE_WIDTH: float = 2.6
const RAIL_HEIGHT: float = 1.25
const LANDING_DEPTH: float = 3.0
const LANDING_WIDTH: float = 9.0
## The reservoir's two colours: what has been, and what is to come.
const COLOUR_PAST: Color = Color("#67baff")
const COLOUR_FUTURE: Color = Color("#ffa659")


## World height of the top of level [param level] (1 = B1).
static func level_top(level: int) -> float:
	return TOP - (level - 1) * LEVEL_HEIGHT


## Height of the reservoir surface for a level in 0..1.
static func reservoir_height(level: float) -> float:
	return lerpf(RESERVOIR_LOW, RESERVOIR_HIGH, clampf(level, 0.0, 1.0))
