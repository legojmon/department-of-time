class_name RainShelterMap
extends RefCounted
## Top-down height map of everything that keeps rain off: roofs, awnings, vehicles, umbrellas.
##
## The rain shader removes every drop that hangs below the height stored for its position, so
## the air is dry under each umbrella, inside the bus shelter and in the Bureau's doorway.
## Roofs are [ExteriorRecords.Roof]: boxes or discs with a height.

## Texels per metre.
const RESOLUTION: float = 4.0


## Rasterises [param roofs] over [param rect] (x, z in metres). Heights are stored as a
## fraction of [param max_height] in the red channel.
static func build(roofs: Array[ExteriorRecords.Roof], rect: Rect2, max_height: float) -> Image:
	var width: int = ceili(rect.size.x * RESOLUTION)
	var height: int = ceili(rect.size.y * RESOLUTION)
	var image: Image = Image.create_empty(width, height, false, Image.FORMAT_R8)
	var sorted: Array[ExteriorRecords.Roof] = roofs.duplicate()
	sorted.sort_custom(_lower_first)
	for roof: ExteriorRecords.Roof in sorted:
		var colour: Color = Color(clampf(roof.height / max_height, 0.0, 1.0), 0.0, 0.0)
		if roof.radius > 0.0:
			_disc(image, rect, roof.centre, roof.radius, colour)
		else:
			_box(image, rect, roof, colour)
	# A dry border would switch the rain off outside the map: keep the edge texels open.
	image.fill_rect(Rect2i(0, 0, width, 1), Color.BLACK)
	image.fill_rect(Rect2i(0, height - 1, width, 1), Color.BLACK)
	image.fill_rect(Rect2i(0, 0, 1, height), Color.BLACK)
	image.fill_rect(Rect2i(width - 1, 0, 1, height), Color.BLACK)
	return image


## Height stored in [param image] at a world position, in metres.
static func height_at(image: Image, rect: Rect2, max_height: float, at: Vector2) -> float:
	var texel: Vector2i = Vector2i(((at - rect.position) * RESOLUTION).floor())
	if texel.x < 0 or texel.y < 0 or texel.x >= image.get_width() or texel.y >= image.get_height():
		return 0.0
	return image.get_pixelv(texel).r * max_height


static func _lower_first(a: ExteriorRecords.Roof, b: ExteriorRecords.Roof) -> bool:
	return a.height < b.height


static func _disc(image: Image, rect: Rect2, centre: Vector2, radius: float, colour: Color) -> void:
	var low: Vector2i = Vector2i(
		((centre - Vector2(radius, radius) - rect.position) * RESOLUTION).floor()
	)
	var high: Vector2i = Vector2i(
		((centre + Vector2(radius, radius) - rect.position) * RESOLUTION).ceil()
	)
	for y: int in range(maxi(low.y, 0), mini(high.y, image.get_height())):
		for x: int in range(maxi(low.x, 0), mini(high.x, image.get_width())):
			var at: Vector2 = rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) / RESOLUTION
			if at.distance_to(centre) <= radius and image.get_pixel(x, y).r < colour.r:
				image.set_pixel(x, y, colour)


static func _box(image: Image, rect: Rect2, roof: ExteriorRecords.Roof, colour: Color) -> void:
	var centre: Vector2 = roof.centre
	var half: Vector2 = roof.half
	var turns: float = roof.yaw / (PI * 0.5)
	if is_equal_approx(turns, roundf(turns)):
		# Axis-aligned: one fill.
		var size: Vector2 = half if roundi(turns) % 2 == 0 else Vector2(half.y, half.x)
		var from: Vector2i = Vector2i(((centre - size - rect.position) * RESOLUTION).round())
		var to: Vector2i = Vector2i(((centre + size - rect.position) * RESOLUTION).round())
		var area: Rect2i = Rect2i(from, to - from).intersection(
			Rect2i(Vector2i.ZERO, image.get_size())
		)
		if area.has_area():
			image.fill_rect(area, colour)
		return
	var reach: float = half.length()
	var low: Vector2i = Vector2i(
		((centre - Vector2(reach, reach) - rect.position) * RESOLUTION).floor()
	)
	var high: Vector2i = Vector2i(
		((centre + Vector2(reach, reach) - rect.position) * RESOLUTION).ceil()
	)
	# A yaw about +Y turns local +Z towards +X: local = rotate(world - centre, yaw).
	for y: int in range(maxi(low.y, 0), mini(high.y, image.get_height())):
		for x: int in range(maxi(low.x, 0), mini(high.x, image.get_width())):
			var at: Vector2 = rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) / RESOLUTION
			var local: Vector2 = (at - centre).rotated(roof.yaw)
			if absf(local.x) <= half.x and absf(local.y) <= half.y:
				if image.get_pixel(x, y).r < colour.r:
					image.set_pixel(x, y, colour)
