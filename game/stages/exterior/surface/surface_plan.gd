class_name SurfacePlan
extends RefCounted
## Dimensions of the frozen street, shared by the layout, the collision and the shaders.
##
## Axes: X runs along the avenue (east is +X), Z across it (south is +Z), Y is up and the
## road surface is Y = 0. The Bureau stands on the north side facing south.

## Half width of the avenue carriageway (six lanes).
const AVENUE_HALF_WIDTH: float = 10.0
const LANE_WIDTH: float = 3.3
const SIDEWALK_WIDTH: float = 6.0
const KERB_HEIGHT: float = 0.15
## Z of the building fronts on the south side; the north side is the negative.
const BUILDING_LINE: float = AVENUE_HALF_WIDTH + SIDEWALK_WIDTH
## The side street with the bus, as (west kerb x, east kerb x).
const CROSS_STREET: Vector2 = Vector2(30.0, 44.0)
## The street the tram runs on.
const TRAM_STREET: Vector2 = Vector2(-112.0, -96.0)
## Walkable limits along the avenue (the hoarding in the east, the tram gates in the west).
const WALK_WEST: float = -94.5
const WALK_EAST: float = 86.5
## How far the side street can be walked from the avenue's centre line.
const WALK_SIDE: float = 34.0
## Zebra crossings as (centre x, centre z, half size x, half size z).
const CROSSING_MAIN: Vector4 = Vector4(0.0, 0.0, 5.5, 10.0)
const CROSSING_SIDE_NORTH: Vector4 = Vector4(37.0, -14.0, 7.0, 2.5)
const CROSSING_SIDE_SOUTH: Vector4 = Vector4(37.0, 14.0, 7.0, 2.5)
## Where the Bureau's portal stands (its front faces +Z) and how wide it is.
const BUREAU_ORIGIN: Vector3 = Vector3(0.0, 0.0, -22.0)
const BUREAU_WIDTH: float = 34.0
## Where the station building with the stopped clock closes the avenue in the west.
const STATION_ORIGIN: Vector3 = Vector3(-116.0, 0.0, 0.0)
## Unit vector towards the frozen break in the clouds.
const SUN_DIRECTION: Vector3 = Vector3(-0.9018, 0.4208, 0.1002)
## The lamppost that carries the optional registered port (the colour hint).
const HINT_LAMPPOST: Vector3 = Vector3(9.0, 0.0, -10.9)
## Extent of everything the player can stand on, for the rain shelter map: x, z, size x, size z.
const SHELTER_RECT: Rect2 = Rect2(-128.0, -40.0, 256.0, 80.0)
const SHELTER_HEIGHT: float = 16.0


## The blocks (raised pavement and building plots) as rectangles in X and Z.
static func blocks() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var far: float = 700.0
	var edges: Array[Vector2] = [
		Vector2(-far, TRAM_STREET.x),
		Vector2(TRAM_STREET.y, CROSS_STREET.x),
		Vector2(CROSS_STREET.y, far)
	]
	for edge: Vector2 in edges:
		out.append(Rect2(edge.x, -far, edge.y - edge.x, far - AVENUE_HALF_WIDTH))
		out.append(Rect2(edge.x, AVENUE_HALF_WIDTH, edge.y - edge.x, far - AVENUE_HALF_WIDTH))
	return out


## True when the point is on a carriageway (not on a block).
static func is_road(x: float, z: float) -> bool:
	if absf(z) < AVENUE_HALF_WIDTH:
		return true
	return (x > CROSS_STREET.x and x < CROSS_STREET.y) or (x > TRAM_STREET.x and x < TRAM_STREET.y)
