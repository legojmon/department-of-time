class_name MirrorMath
extends RefCounted
## Pure geometry of planar mirrors: reflection across a plane, the reflected camera, the
## oblique near plane (Lengyel) and the screen-rectangle crop. No scene access, so every
## function is unit-tested (tests/unit/rendering/mirror_math_test.gd).
##
## Projections follow Godot's [Projection] convention (OpenGL clip space, z in -1..1); the
## renderer converts to the device's depth range itself.

## Smallest eye distance in front of the mirror plane that still renders, in metres.
const MIN_EYE_DISTANCE: float = 0.01


## [param point] mirrored across the plane through [param plane_point] with normal
## [param normal].
static func reflect_point(point: Vector3, plane_point: Vector3, normal: Vector3) -> Vector3:
	var n: Vector3 = normal.normalized()
	return point - 2.0 * (point - plane_point).dot(n) * n


## Direction [param vector] mirrored across a plane with normal [param normal].
static func reflect_vector(vector: Vector3, normal: Vector3) -> Vector3:
	var n: Vector3 = normal.normalized()
	return vector - 2.0 * vector.dot(n) * n


## Signed distance of [param point] in front of the plane (positive on the normal's side).
static func signed_distance(point: Vector3, plane_point: Vector3, normal: Vector3) -> float:
	return (point - plane_point).dot(normal.normalized())


## The camera transform seen through the mirror. A reflection is not a rotation, so the X
## axis is negated to keep a proper basis: the rendered image is mirrored in X, and the mirror
## shader flips it back by sampling [code]1 - u[/code].
static func reflected_camera(
	camera: Transform3D, plane_point: Vector3, normal: Vector3
) -> Transform3D:
	var b: Basis = camera.basis
	var x: Vector3 = reflect_vector(b.x, normal)
	var y: Vector3 = reflect_vector(b.y, normal)
	var z: Vector3 = reflect_vector(b.z, normal)
	return Transform3D(Basis(-x, y, z), reflect_point(camera.origin, plane_point, normal))


## The mirror plane as a [Vector4] (a, b, c, d) in the view space of [param camera]
## (points v on it satisfy a*v.x + b*v.y + c*v.z + d = 0), oriented so the normal points
## along [param normal].
static func view_space_plane(camera: Transform3D, plane_point: Vector3, normal: Vector3) -> Vector4:
	var n: Vector3 = normal.normalized()
	var nv: Vector3 = camera.basis.inverse() * n
	return Vector4(nv.x, nv.y, nv.z, n.dot(camera.origin) - n.dot(plane_point))


## [param projection] with its near plane replaced by [param clip_plane] (view space,
## camera on the negative side): Lengyel's oblique near-plane clipping. Everything behind
## the mirror is clipped by the depth test for free and the far plane stays usable.
static func oblique(projection: Projection, clip_plane: Vector4) -> Projection:
	var m: Projection = projection
	var q: Vector4 = m.inverse() * Vector4(signf(clip_plane.x), signf(clip_plane.y), 1.0, 1.0)
	var s: Vector4 = clip_plane * (2.0 / clip_plane.dot(q))
	m.x.z = s.x - m.x.w
	m.y.z = s.y - m.y.w
	m.z.z = s.z - m.z.w
	m.w.z = s.w - m.w.w
	return m


## [param projection] narrowed to the normalised-device rectangle [param ndc_rect]
## (position = min x, min y; end = max x, max y): the rectangle then fills the whole render
## target, so a mirror renders only the screen area it covers.
static func crop(projection: Projection, ndc_rect: Rect2) -> Projection:
	var m: Projection = projection
	var half: Vector2 = ndc_rect.size * 0.5
	if half.x <= 0.0 or half.y <= 0.0:
		return m
	var centre: Vector2 = ndc_rect.get_center()
	for column: int in 4:
		var c: Vector4 = m[column]
		c.x = (c.x - centre.x * c.w) / half.x
		c.y = (c.y - centre.y * c.w) / half.y
		m[column] = c
	return m


## Normalised device coordinates of [param point] seen by a camera at [param camera] with
## [param projection], as (x, y, w). w <= 0 means the point is behind the eye.
static func project(projection: Projection, camera: Transform3D, point: Vector3) -> Vector3:
	var v: Vector3 = camera.affine_inverse() * point
	var clip: Vector4 = projection * Vector4(v.x, v.y, v.z, 1.0)
	if clip.w <= 0.000001:
		return Vector3(0.0, 0.0, clip.w)
	return Vector3(clip.x / clip.w, clip.y / clip.w, clip.w)


## The normalised-device rectangle covered by [param corners], clamped to the screen and
## grown by [param margin]. The whole screen when any corner is behind the eye; an empty
## rectangle when the corners are all off one side of the screen.
static func screen_rect(
	projection: Projection, camera: Transform3D, corners: Array[Vector3], margin: float = 0.0
) -> Rect2:
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for corner: Vector3 in corners:
		var p: Vector3 = project(projection, camera, corner)
		if p.z <= 0.000001:
			return Rect2(-1.0, -1.0, 2.0, 2.0)
		lo = lo.min(Vector2(p.x, p.y))
		hi = hi.max(Vector2(p.x, p.y))
	lo = (lo - Vector2(margin, margin)).max(Vector2(-1.0, -1.0))
	hi = (hi + Vector2(margin, margin)).min(Vector2(1.0, 1.0))
	if hi.x <= lo.x or hi.y <= lo.y:
		return Rect2()
	return Rect2(lo, hi - lo)


## The crop rectangle of the mirror camera for a screen rectangle of the main camera: the
## reflected camera's X is negated (see [method reflected_camera]), so the rectangle flips.
static func mirrored_rect(ndc_rect: Rect2) -> Rect2:
	return Rect2(-ndc_rect.end.x, ndc_rect.position.y, ndc_rect.size.x, ndc_rect.size.y)


## Screen-UV rectangle (u0, v0, u1, v1; v down) of a normalised-device rectangle (y up), the
## form the mirror shader takes.
static func ndc_to_uv_rect(ndc_rect: Rect2) -> Vector4:
	return Vector4(
		(ndc_rect.position.x + 1.0) * 0.5,
		(1.0 - ndc_rect.end.y) * 0.5,
		(ndc_rect.end.x + 1.0) * 0.5,
		(1.0 - ndc_rect.position.y) * 0.5
	)


## Render-target size for a mirror covering [param ndc_rect] of a [param screen] sized view:
## the covered pixels times [param density], with the height capped at [param max_height]
## and both sides at least 2 px. The aspect of the covered area is kept.
static func target_size(
	ndc_rect: Rect2, screen: Vector2, density: float, max_height: int
) -> Vector2i:
	var px: Vector2 = ndc_rect.size * 0.5 * screen * maxf(density, 0.0)
	if px.y > float(max_height) and px.y > 0.0:
		px *= float(max_height) / px.y
	return Vector2i(maxi(2, ceili(px.x)), maxi(2, ceili(px.y)))


## [param wanted] grown to [param step] multiples, but [param current] kept while it is at
## least [param wanted] and not more than [param shrink_ratio] times larger: resizing a
## render target reallocates its buffers, so it should happen rarely.
static func settle_size(
	current: Vector2i, wanted: Vector2i, step: int, shrink_ratio: float
) -> Vector2i:
	var fits: bool = current.x >= wanted.x and current.y >= wanted.y
	var oversized: bool = (
		float(current.x) > float(wanted.x) * shrink_ratio
		or float(current.y) > float(wanted.y) * shrink_ratio
	)
	if fits and not oversized:
		return current
	var s: int = maxi(step, 1)
	return Vector2i(ceili(float(wanted.x) / s) * s, ceili(float(wanted.y) / s) * s)
