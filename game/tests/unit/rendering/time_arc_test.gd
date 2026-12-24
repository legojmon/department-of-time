extends GdUnitTestSuite
## Unit tests for TimeArc: states, signals, the direction of the pulses and the sharing of
## every material between arcs.

const FRAME: float = 1.0 / 60.0
const NEAR: Vector3 = Vector3(1e-4, 1e-4, 1e-4)

var _from: Node3D
var _to: Node3D
var _counts: Dictionary[StringName, int] = {}
var _last_side: int = -1
var _weakest_peak: float = INF


func before_test() -> void:
	_from = auto_free(Node3D.new())
	_to = auto_free(Node3D.new())
	add_child(_from)
	add_child(_to)
	_from.global_position = Vector3(0.3, 1.3, -0.4)
	_to.global_position = Vector3(-2.0, 0.6, -4.0)
	_counts = {&"latched": 0, &"crackle_peak": 0, &"transfer_pulse": 0, &"released": 0}
	_last_side = -1
	_weakest_peak = INF


func _arc(arc_seed: int = 1) -> TimeArc:
	var arc: TimeArc = auto_free(TimeArc.new())
	arc.arc_seed = arc_seed
	add_child(arc)
	arc.latched.connect(_on_side_signal.bind(&"latched"))
	arc.transfer_pulse.connect(_on_side_signal.bind(&"transfer_pulse"))
	arc.released.connect(_on_side_signal.bind(&"released"))
	arc.crackle_peak.connect(_on_crackle_peak)
	return arc


## Attaches and takes the stepping over from the engine: the tests step the arc themselves.
func _attach(arc: TimeArc, side: int) -> void:
	arc.attach(_from, _to, side)
	arc.set_process(false)


func _on_side_signal(side: int, which: StringName) -> void:
	_counts[which] += 1
	_last_side = side


func _on_crackle_peak(side: int, strength: float) -> void:
	_counts[&"crackle_peak"] += 1
	_last_side = side
	_weakest_peak = minf(_weakest_peak, strength)


func _steps(arc: TimeArc, frames: int) -> void:
	for frame: int in frames:
		arc.step(FRAME)


func test_idle_arc_draws_nothing_and_does_not_process() -> void:
	var arc: TimeArc = _arc()
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.IDLE)
	assert_bool(arc.is_live()).is_false()
	assert_bool(arc.is_attached()).is_false()
	assert_bool(arc.ribbon_instance().visible).is_false()
	assert_bool(arc.is_processing()).is_false()
	arc.release()
	arc.set_transferring(true)
	assert_int(_counts[&"released"]).is_equal(0)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.IDLE)


func test_attach_whips_latches_and_holds() -> void:
	var arc: TimeArc = _arc()
	arc.attach(_from, _to, TimeArc.TimeSide.FUTURE)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.LATCHING)
	assert_bool(arc.is_attached()).is_true()
	assert_bool(arc.is_processing()).is_true()
	arc.set_process(false)
	arc.step(FRAME)
	assert_bool(arc.ribbon_instance().visible).is_true()
	assert_int(_counts[&"latched"]).is_equal(0)
	assert_float(arc.contact().light_energy()).is_equal(0.0)
	_steps(arc, 5)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.HELD)
	assert_int(_counts[&"latched"]).is_equal(1)
	assert_int(_last_side).is_equal(TimeArc.TimeSide.FUTURE)
	assert_float(arc.contact().light_energy()).is_greater(0.0)
	_steps(arc, 60)
	assert_int(_counts[&"latched"]).is_equal(1)
	assert_int(arc.current_side()).is_equal(TimeArc.TimeSide.FUTURE)


func test_ribbon_spans_from_the_muzzle_to_the_port() -> void:
	var arc: TimeArc = _arc()
	_attach(arc, TimeArc.TimeSide.PAST)
	_steps(arc, 12)
	var frame: Transform3D = arc.ribbon_instance().global_transform
	assert_vector(frame.origin).is_equal_approx(_from.global_position, NEAR)
	assert_vector(frame * Vector3(1.0, 0.0, 0.0)).is_equal_approx(_to.global_position, NEAR)
	assert_vector(arc.contact().global_position).is_equal_approx(_to.global_position, NEAR)
	# It follows both ends.
	_to.global_position += Vector3(0.5, 0.2, 0.0)
	arc.step(FRAME)
	frame = arc.ribbon_instance().global_transform
	assert_vector(frame * Vector3(1.0, 0.0, 0.0)).is_equal_approx(_to.global_position, NEAR)


func test_colour_follows_the_side() -> void:
	assert_bool(TimeArc.color_of(0) == TimeArc.PAST_COLOR).is_true()
	assert_bool(TimeArc.color_of(1) == TimeArc.FUTURE_COLOR).is_true()
	assert_str(TimeArc.PAST_COLOR.to_html(false)).is_equal("67baff")
	assert_str(TimeArc.FUTURE_COLOR.to_html(false)).is_equal("ffa659")
	var arc: TimeArc = _arc()
	_attach(arc, 1)
	arc.step(FRAME)
	var shown: Color = arc.ribbon_instance().get_instance_shader_parameter(&"arc_color")
	assert_float(shown.r).is_equal_approx(TimeArc.FUTURE_COLOR.r, 1e-4)
	assert_float(shown.b).is_equal_approx(TimeArc.FUTURE_COLOR.b, 1e-4)
	assert_float(shown.a).is_greater(0.5)


func test_pulses_run_the_way_time_flows() -> void:
	for side: int in [TimeArc.TimeSide.PAST, TimeArc.TimeSide.FUTURE]:
		var arc: TimeArc = _arc()
		_attach(arc, side)
		arc.set_transferring(true)
		_steps(arc, 6)
		assert_int(arc.state()).is_equal(TimeArcTimeline.State.TRANSFER)
		_steps(arc, 60)
		var anim: Vector4 = arc.ribbon_instance().get_instance_shader_parameter(&"arc_anim")
		var shape: Vector4 = arc.ribbon_instance().get_instance_shader_parameter(&"arc_shape")
		assert_float(shape.w).is_equal(1.0)
		# The charge does not widen the ribbon from here: the shader widens the halo and
		# keeps the core thin.
		assert_float(shape.z).is_equal(arc.width_scale)
		if side == TimeArc.TimeSide.FUTURE:
			# Rising phase: from the tool into the port.
			assert_float(anim.x).is_greater(1.0)
			assert_float(anim.w).is_equal(1.0)
		else:
			# Falling phase: out of the port into the tool.
			assert_float(anim.x).is_less(-1.0)
			assert_float(anim.w).is_equal(-1.0)
	assert_int(_counts[&"transfer_pulse"]).is_between(6, 10)


func test_crackle_peaks_are_strong_and_frequent() -> void:
	var arc: TimeArc = _arc(5)
	_attach(arc, TimeArc.TimeSide.PAST)
	_steps(arc, 240)
	assert_int(_counts[&"crackle_peak"]).is_between(10, 60)
	assert_float(_weakest_peak).is_greater_equal(TimeArc.PEAK_STRENGTH)


func test_release_emits_once_fades_and_goes_idle() -> void:
	var arc: TimeArc = _arc()
	_attach(arc, TimeArc.TimeSide.PAST)
	_steps(arc, 30)
	arc.release()
	arc.release()
	assert_int(_counts[&"released"]).is_equal(1)
	assert_int(_last_side).is_equal(TimeArc.TimeSide.PAST)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.RELEASE)
	assert_bool(arc.is_attached()).is_false()
	assert_bool(arc.is_live()).is_true()
	assert_float(arc.contact().light_energy()).is_equal(0.0)
	_steps(arc, 4)
	assert_bool(arc.ribbon_instance().visible).is_true()
	_steps(arc, 5)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.IDLE)
	assert_bool(arc.ribbon_instance().visible).is_false()
	assert_bool(arc.is_processing()).is_false()


func test_attach_again_with_the_same_arguments_does_not_restart() -> void:
	var arc: TimeArc = _arc()
	_attach(arc, TimeArc.TimeSide.PAST)
	_steps(arc, 30)
	_attach(arc, TimeArc.TimeSide.PAST)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.HELD)
	_attach(arc, TimeArc.TimeSide.FUTURE)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.LATCHING)
	assert_int(arc.current_side()).is_equal(TimeArc.TimeSide.FUTURE)


func test_a_freed_target_cuts_the_arc() -> void:
	var arc: TimeArc = _arc()
	var target: Node3D = Node3D.new()
	add_child(target)
	arc.attach(_from, target, TimeArc.TimeSide.PAST)
	arc.set_process(false)
	_steps(arc, 10)
	target.free()
	arc.step(FRAME)
	assert_bool(arc.is_live()).is_false()
	assert_bool(arc.ribbon_instance().visible).is_false()
	assert_int(_counts[&"released"]).is_equal(0)


func test_same_seed_crackles_alike() -> void:
	var first: TimeArc = _arc(42)
	var second: TimeArc = _arc(42)
	_attach(first, TimeArc.TimeSide.PAST)
	_attach(second, TimeArc.TimeSide.PAST)
	for frame: int in 90:
		first.step(FRAME)
		second.step(FRAME)
		assert_int(first.timeline().bolt_seed).is_equal(second.timeline().bolt_seed)
		var first_anim: Vector4 = first.ribbon_instance().get_instance_shader_parameter(&"arc_anim")
		var second_anim: Vector4 = second.ribbon_instance().get_instance_shader_parameter(
			&"arc_anim"
		)
		assert_bool(first_anim == second_anim).is_true()


func test_no_material_is_duplicated_per_arc() -> void:
	var first: TimeArc = _arc(1)
	var second: TimeArc = _arc(2)
	_attach(first, TimeArc.TimeSide.PAST)
	_attach(second, TimeArc.TimeSide.FUTURE)
	_steps(first, 20)
	_steps(second, 20)
	var material: Material = first.ribbon_instance().material_override
	assert_object(material).is_not_null()
	assert_object(material).is_same(TimeArcAssets.ribbon_material())
	assert_object(second.ribbon_instance().material_override).is_same(material)
	# The ribbon's vertex buffer is the one thing an arc owns.
	assert_object(second.ribbon_instance().mesh).is_not_same(first.ribbon_instance().mesh)
	assert_object(first.ribbon_instance().mesh.surface_get_material(0)).is_null()
	var first_nodes: Array[GeometryInstance3D] = first.contact().drawn_nodes()
	var second_nodes: Array[GeometryInstance3D] = second.contact().drawn_nodes()
	assert_int(first_nodes.size()).is_equal(3)
	for index: int in first_nodes.size():
		var a: GeometryInstance3D = first_nodes[index]
		var b: GeometryInstance3D = second_nodes[index]
		assert_object(a.material_override).is_null()
		if a is GPUParticles3D:
			var a_particles: GPUParticles3D = a
			var b_particles: GPUParticles3D = b
			assert_object(a_particles.process_material).is_not_null()
			assert_object(b_particles.process_material).is_same(a_particles.process_material)
			assert_object(b_particles.draw_pass_1).is_same(a_particles.draw_pass_1)
			assert_object(a_particles.draw_pass_1.surface_get_material(0)).is_same(
				TimeArcAssets.spark_material()
			)
		else:
			var a_mesh: MeshInstance3D = a
			var b_mesh: MeshInstance3D = b
			assert_object(b_mesh.mesh).is_same(a_mesh.mesh)
			assert_object(a_mesh.mesh.surface_get_material(0)).is_same(
				TimeArcAssets.flare_material()
			)
	assert_object(TimeArcAssets.ribbon_material()).is_same(TimeArcAssets.ribbon_material())
	assert_object(TimeArcAssets.spark_process()).is_same(TimeArcAssets.spark_process())


func test_floor_reflection_is_off_by_default_and_mirrors_the_bolt_about_the_floor() -> void:
	var plain: TimeArc = _arc(1)
	_attach(plain, TimeArc.TimeSide.PAST)
	_steps(plain, 10)
	assert_bool(plain.mirror_instance().visible).is_false()
	var arc: TimeArc = _arc(2)
	arc.floor_reflection = 0.2
	arc.floor_height = 0.1
	_attach(arc, TimeArc.TimeSide.PAST)
	_steps(arc, 10)
	var mirror: MeshInstance3D = arc.mirror_instance()
	assert_bool(mirror.visible).is_true()
	# The same vertex buffer, drawn again with the one shared mirror material.
	assert_object(mirror.mesh).is_same(arc.ribbon_instance().mesh)
	assert_object(mirror.material_override).is_same(TimeArcAssets.ribbon_mirror_material())
	assert_object(mirror.material_override).is_not_same(TimeArcAssets.ribbon_material())
	var from: Vector3 = _from.global_position
	var to: Vector3 = _to.global_position
	assert_vector(mirror.global_transform.origin).is_equal_approx(
		Vector3(from.x, 0.2 - from.y, from.z), NEAR
	)
	assert_vector(mirror.global_transform * Vector3(1.0, 0.0, 0.0)).is_equal_approx(
		Vector3(to.x, 0.2 - to.y, to.z), NEAR
	)
	var fit: Vector4 = mirror.get_instance_shader_parameter(&"arc_fit")
	assert_float(fit.z).is_equal_approx(0.1, 1e-6)
	assert_float(fit.w).is_equal_approx(0.2, 1e-6)
	arc.release()
	_steps(arc, 10)
	assert_bool(mirror.visible).is_false()


func test_bolt_light_rides_on_the_bolt_and_no_light_leaves_a_mirror_blob() -> void:
	var arc: TimeArc = _arc()
	_attach(arc, TimeArc.TimeSide.PAST)
	_steps(arc, 30)
	var light: OmniLight3D = arc.bolt_light()
	assert_bool(light.visible).is_true()
	assert_float(light.light_energy).is_greater(0.0)
	var from: Vector3 = _from.global_position
	var to: Vector3 = _to.global_position
	var axis: Vector3 = (to - from).normalized()
	var along: float = (light.global_position - from).dot(axis) / from.distance_to(to)
	assert_float(along).is_equal_approx(TimeArc.BOLT_LIGHT_ALONG, 0.02)
	# Off the straight line by no more than the bow.
	var off_axis: float = (
		(light.global_position - from - axis * along * from.distance_to(to)).length()
	)
	assert_float(off_axis).is_less_equal(arc.bow_max_metres + 1e-4)
	for child: Node in arc.contact().get_children() + arc.get_children():
		if child is OmniLight3D:
			var lamp: OmniLight3D = child
			assert_float(lamp.light_specular).is_equal(0.0)
	arc.muzzle_light = false
	arc.step(FRAME)
	assert_bool(light.visible).is_false()


func test_contact_flare_has_a_real_size_and_dims_after_the_flash() -> void:
	var arc: TimeArc = _arc()
	_attach(arc, TimeArc.TimeSide.FUTURE)
	_steps(arc, 6)
	assert_int(arc.state()).is_equal(TimeArcTimeline.State.HELD)
	var flare: MeshInstance3D = arc.contact().drawn_nodes()[0]
	var flash_size: float = flare.scale.x
	var flash_glare: Color = flare.get_instance_shader_parameter(&"flare_color")
	_steps(arc, 60)
	var held_size: float = flare.scale.x
	var held_glare: Color = flare.get_instance_shader_parameter(&"flare_color")
	# Diameters in metres: small enough to leave the object on the port in view.
	assert_float(held_size).is_between(0.2, TimeArcContact.FLARE_METRES)
	assert_float(flash_size).is_greater(held_size)
	assert_float(flash_size).is_less_equal(
		TimeArcContact.FLARE_METRES + TimeArcContact.FLARE_FLASH_METRES
	)
	assert_float(held_glare.a).is_less(flash_glare.a * 0.6)
	# In front of the port, back along the arc.
	assert_float(flare.position.z).is_equal_approx(-TimeArcContact.FLARE_STANDOFF, 1e-6)


func test_contact_budget_is_a_few_hundred_particles_and_no_shadows() -> void:
	var arc: TimeArc = _arc()
	var instances: int = 0
	for node: GeometryInstance3D in arc.contact().drawn_nodes():
		if node is GPUParticles3D:
			var particles: GPUParticles3D = node
			assert_bool(particles.trail_enabled).is_true()
			var trail: RibbonTrailMesh = particles.draw_pass_1
			instances += particles.amount * trail.sections
	var budget: int = (
		TimeArcAssets.SPARK_AMOUNT * TimeArcAssets.SPARK_SECTIONS
		+ TimeArcAssets.BURST_AMOUNT * TimeArcAssets.BURST_SECTIONS
	)
	assert_int(instances).is_equal(budget)
	assert_int(instances).is_less_equal(300)
	for child: Node in arc.contact().get_children() + arc.get_children():
		if child is OmniLight3D:
			var light: OmniLight3D = child
			assert_bool(light.shadow_enabled).is_false()
			assert_float(light.omni_range).is_less_equal(4.0)
