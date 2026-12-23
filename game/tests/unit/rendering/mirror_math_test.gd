extends GdUnitTestSuite
## Tests for MirrorMath: reflection across a plane, the reflected camera, the oblique near
## plane and the screen-rectangle crop.

const EPS: float = 1e-4


func test_reflect_point_across_an_axis_plane() -> void:
	var p: Vector3 = MirrorMath.reflect_point(Vector3(1, 2, 3), Vector3(0, 0, 1), Vector3(0, 0, 1))
	assert_vector(p).is_equal_approx(Vector3(1, 2, -1), Vector3.ONE * EPS)


func test_reflect_point_across_a_tilted_plane() -> void:
	# Plane x = y through the origin: reflection swaps x and y.
	var n: Vector3 = Vector3(1, -1, 0)
	var p: Vector3 = MirrorMath.reflect_point(Vector3(3, 1, 5), Vector3.ZERO, n)
	assert_vector(p).is_equal_approx(Vector3(1, 3, 5), Vector3.ONE * EPS)


func test_reflecting_twice_is_identity_and_keeps_plane_points() -> void:
	var centre: Vector3 = Vector3(0.4, 1.5, -2.0)
	var n: Vector3 = Vector3(0.3, 0.1, 1.0)
	var p: Vector3 = Vector3(-1.2, 0.7, 3.3)
	var twice: Vector3 = MirrorMath.reflect_point(MirrorMath.reflect_point(p, centre, n), centre, n)
	assert_vector(twice).is_equal_approx(p, Vector3.ONE * EPS)
	assert_vector(MirrorMath.reflect_point(centre, centre, n)).is_equal_approx(
		centre, Vector3.ONE * EPS
	)


func test_signed_distance_is_positive_on_the_normal_side() -> void:
	(
		assert_float(MirrorMath.signed_distance(Vector3(0, 0, 2), Vector3.ZERO, Vector3.BACK))
		. is_equal_approx(2.0, EPS)
	)
	(
		assert_float(MirrorMath.signed_distance(Vector3(0, 0, -2), Vector3.ZERO, Vector3.BACK))
		. is_equal_approx(-2.0, EPS)
	)


func test_reflected_camera_mirrors_origin_and_keeps_a_proper_basis() -> void:
	var eye: Transform3D = Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.5, 1.6, 3.0))
	var mirrored: Transform3D = MirrorMath.reflected_camera(eye, Vector3.ZERO, Vector3.BACK)
	assert_vector(mirrored.origin).is_equal_approx(Vector3(0.5, 1.6, -3.0), Vector3.ONE * EPS)
	assert_float(mirrored.basis.determinant()).is_equal_approx(1.0, EPS)
	# The view direction (-Z) is the reflected view direction.
	var view: Vector3 = -eye.basis.z
	var expected: Vector3 = MirrorMath.reflect_vector(view, Vector3.BACK)
	assert_vector(-mirrored.basis.z).is_equal_approx(expected, Vector3.ONE * EPS)


func test_a_world_point_appears_mirrored_in_x_through_the_reflected_camera() -> void:
	var eye: Transform3D = Transform3D(Basis(), Vector3(0.0, 1.0, 4.0))
	var mirrored: Transform3D = MirrorMath.reflected_camera(eye, Vector3.ZERO, Vector3.BACK)
	var projection: Projection = Projection.create_perspective(60.0, 1.0, 0.05, 100.0)
	# A point in front of the mirror at x = +1 seen in the mirror lands at x < 0 in the
	# reflected render; the mirror shader flips U back.
	var ndc: Vector3 = MirrorMath.project(projection, mirrored, Vector3(1.0, 1.0, 2.0))
	assert_float(ndc.x).is_less(0.0)


func test_oblique_projection_puts_the_mirror_plane_on_the_near_plane() -> void:
	var eye: Transform3D = Transform3D(Basis(), Vector3(0.0, 1.0, 4.0))
	var centre: Vector3 = Vector3.ZERO
	var mirrored: Transform3D = MirrorMath.reflected_camera(eye, centre, Vector3.BACK)
	var base: Projection = Projection.create_perspective(60.0, 16.0 / 9.0, 0.05, 100.0)
	var plane: Vector4 = MirrorMath.view_space_plane(mirrored, centre, Vector3.BACK)
	var oblique: Projection = MirrorMath.oblique(base, plane)
	var on_plane: float = _ndc_z(oblique, mirrored, Vector3(0.3, 1.2, 0.0))
	# The reflected eye sits behind the wall (z < 0); only the room (z > 0) may render.
	var behind_mirror: float = _ndc_z(oblique, mirrored, Vector3(0.3, 1.2, -1.0))
	var in_front: float = _ndc_z(oblique, mirrored, Vector3(0.3, 1.2, 1.0))
	assert_float(on_plane).is_equal_approx(-1.0, 1e-3)
	assert_float(behind_mirror).is_less(-1.0)
	assert_float(in_front).is_between(-1.0, 1.0)


func test_crop_maps_the_rectangle_onto_the_whole_target() -> void:
	var base: Projection = Projection.create_perspective(60.0, 1.5, 0.1, 50.0)
	var eye: Transform3D = Transform3D()
	var rect: Rect2 = Rect2(Vector2(-0.2, -0.5), Vector2(0.6, 0.8))
	var cropped: Projection = MirrorMath.crop(base, rect)
	for corner: Vector2 in [rect.position, rect.end]:
		# Find a world point that projects onto the corner with the uncropped projection.
		var depth: float = -5.0
		var inv: Projection = base.inverse()
		var clip: Vector4 = inv * Vector4(corner.x, corner.y, 0.5, 1.0)
		var view: Vector3 = Vector3(clip.x, clip.y, clip.z) / clip.w
		view *= depth / view.z
		var ndc: Vector3 = MirrorMath.project(cropped, eye, view)
		var expected: Vector2 = Vector2(-1, -1) if corner == rect.position else Vector2(1, 1)
		assert_vector(Vector2(ndc.x, ndc.y)).is_equal_approx(expected, Vector2.ONE * 1e-3)


func test_screen_rect_covers_the_quad_and_falls_back_when_behind() -> void:
	var projection: Projection = Projection.create_perspective(60.0, 1.0, 0.1, 50.0)
	var eye: Transform3D = Transform3D()
	var quad: Array[Vector3] = [
		Vector3(-1, -1, -5), Vector3(1, -1, -5), Vector3(1, 1, -5), Vector3(-1, 1, -5)
	]
	var rect: Rect2 = MirrorMath.screen_rect(projection, eye, quad)
	assert_float(rect.get_center().x).is_equal_approx(0.0, EPS)
	assert_float(rect.size.x).is_greater(0.0)
	assert_float(rect.size.x).is_less(2.0)
	var behind: Array[Vector3] = [
		Vector3(-1, -1, -5), Vector3(1, -1, 5), Vector3(1, 1, -5), Vector3(-1, 1, -5)
	]
	assert_that(MirrorMath.screen_rect(projection, eye, behind)).is_equal(Rect2(-1, -1, 2, 2))
	var off_screen: Array[Vector3] = [
		Vector3(40, 0, -5), Vector3(41, 0, -5), Vector3(41, 1, -5), Vector3(40, 1, -5)
	]
	assert_bool(MirrorMath.screen_rect(projection, eye, off_screen).has_area()).is_false()


func test_mirrored_rect_and_uv_rect() -> void:
	var rect: Rect2 = Rect2(Vector2(0.2, -0.4), Vector2(0.5, 0.6))
	assert_that(MirrorMath.mirrored_rect(rect)).is_equal(
		Rect2(Vector2(-0.7, -0.4), Vector2(0.5, 0.6))
	)
	var uv: Vector4 = MirrorMath.ndc_to_uv_rect(Rect2(-1, -1, 2, 2))
	assert_that(uv).is_equal(Vector4(0, 0, 1, 1))


func test_target_size_caps_height_and_keeps_aspect() -> void:
	var full: Rect2 = Rect2(-1, -1, 2, 2)
	assert_that(MirrorMath.target_size(full, Vector2(1920, 1080), 1.0, 540)).is_equal(
		Vector2i(960, 540)
	)
	# Normalised device coordinates span 2 units, so a 1 x 1 rectangle is half the screen
	# each way.
	var half: Rect2 = Rect2(-0.5, -0.5, 1.0, 1.0)
	var size: Vector2i = MirrorMath.target_size(half, Vector2(1280, 720), 1.0, 1080)
	assert_that(size).is_equal(Vector2i(640, 360))
	var quarter: Vector2i = MirrorMath.target_size(half, Vector2(1280, 720), 0.5, 1080)
	assert_that(quarter).is_equal(Vector2i(320, 180))


func test_settle_size_keeps_a_target_until_it_is_too_small_or_too_large() -> void:
	assert_that(MirrorMath.settle_size(Vector2i(640, 384), Vector2i(600, 350), 32, 1.75)).is_equal(
		Vector2i(640, 384)
	)
	assert_that(MirrorMath.settle_size(Vector2i(640, 384), Vector2i(700, 350), 32, 1.75)).is_equal(
		Vector2i(704, 352)
	)
	assert_that(MirrorMath.settle_size(Vector2i(1280, 768), Vector2i(300, 200), 32, 1.75)).is_equal(
		Vector2i(320, 224)
	)


func _ndc_z(projection: Projection, camera: Transform3D, point: Vector3) -> float:
	var v: Vector3 = camera.affine_inverse() * point
	var clip: Vector4 = projection * Vector4(v.x, v.y, v.z, 1.0)
	return clip.z / clip.w
