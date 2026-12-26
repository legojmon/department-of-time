extends GdUnitTestSuite
## Tests for the rendering helpers that need no GPU: RenderGlobals, DustMotes placement, the
## afterimage materials and copy, and the effect nodes' public calls.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const LIVING_OFFICE: String = "res://rendering/environments/living_office.tres"
const DEAD_ZONE: String = "res://rendering/environments/dead_zone.tres"
const RESERVOIR: String = "res://rendering/environments/reservoir.tres"


func test_render_globals_names_and_environment_grade() -> void:
	assert_array(RenderGlobals.NAMES).contains_exactly(
		[&"world_chroma", &"world_tint", &"dead_zone"]
	)
	var env: Environment = Environment.new()
	env.set_meta(RenderGlobals.META_WORLD_TINT, RenderGlobals.TINT_DEAD)
	env.set_meta(RenderGlobals.META_DEAD_ZONE, true)
	RenderGlobals.apply_environment(env)
	RenderGlobals.apply_environment(null)


func test_shipped_environments_carry_their_grade() -> void:
	var dead: Environment = load(DEAD_ZONE) as Environment
	var living: Environment = load(LIVING_OFFICE) as Environment
	assert_bool(dead.get_meta(RenderGlobals.META_DEAD_ZONE, false)).is_true()
	assert_bool(living.get_meta(RenderGlobals.META_DEAD_ZONE, true)).is_false()
	assert_int(living.tonemap_mode).is_equal(Environment.TONE_MAPPER_AGX)
	var mirror: Environment = load("res://rendering/environments/mirror_linear.tres") as Environment
	assert_int(mirror.tonemap_mode).is_equal(Environment.TONE_MAPPER_LINEAR)


func test_every_room_environment_has_the_one_glow() -> void:
	# One glow for every room, so an arc and the T-01 strips bloom alike everywhere
	# (rendering/environments/README.md).
	for path: String in [LIVING_OFFICE, DEAD_ZONE, RESERVOIR]:
		var environment: Environment = load(path) as Environment
		assert_bool(environment.glow_enabled).is_true()
		assert_float(environment.glow_intensity).is_equal_approx(0.5, 0.001)
		assert_float(environment.glow_hdr_threshold).is_equal_approx(1.2, 0.001)
		assert_int(environment.glow_blend_mode).is_equal(Environment.GLOW_BLEND_MODE_SCREEN)
		assert_float(environment.get_glow_level(0)).is_equal(0.0)
		assert_float(environment.get_glow_level(2)).is_equal_approx(0.8, 0.001)


func test_mirror_environment_is_linear_and_stripped() -> void:
	var source: Environment = load(LIVING_OFFICE) as Environment
	var derived: Environment = PlanarMirror.derive_environment(source, Quality.Tier.DEFAULT)
	assert_int(derived.tonemap_mode).is_equal(Environment.TONE_MAPPER_LINEAR)
	assert_float(derived.tonemap_exposure).is_equal(1.0)
	assert_bool(derived.glow_enabled).is_false()
	assert_bool(derived.ssr_enabled).is_false()
	assert_bool(derived.volumetric_fog_enabled).is_false()
	assert_bool(derived.ssao_enabled).is_false()
	assert_bool(PlanarMirror.derive_environment(source, Quality.Tier.HIGH).ssao_enabled).is_true()
	assert_object(derived).is_not_same(source)


func test_dust_scatter_is_deterministic_and_inside_the_box() -> void:
	var half: Vector3 = Vector3(1.0, 0.5, 2.0)
	var a: PackedVector3Array = DustMotes.scatter(200, half, 3)
	assert_that(a).is_equal(DustMotes.scatter(200, half, 3))
	assert_that(a).is_not_equal(DustMotes.scatter(200, half, 4))
	for p: Vector3 in a:
		assert_bool(absf(p.x) <= half.x and absf(p.y) <= half.y and absf(p.z) <= half.z).is_true()


func test_freezing_one_dust_cloud_leaves_the_others_drifting() -> void:
	var still: DustMotes = auto_free(DustMotes.new())
	var drifting: DustMotes = auto_free(DustMotes.new())
	still.count = 8
	drifting.count = 8
	still.freeze = true
	add_child(still)
	add_child(drifting)
	assert_object(still.material_override).is_same(drifting.material_override)
	assert_float(still.get_instance_shader_parameter(&"freeze")).is_equal(1.0)
	assert_float(drifting.get_instance_shader_parameter(&"freeze")).is_equal(0.0)


func test_ghost_materials_copy_the_surface_and_are_cached() -> void:
	var source: ShaderMaterial = (
		load("res://rendering/materials/prop_thermos_blue.tres") as ShaderMaterial
	)
	var ghost: ShaderMaterial = TimeAfterimage.ghost_material(source)
	assert_object(ghost).is_same(TimeAfterimage.ghost_material(source))
	assert_that(ghost.get_shader_parameter(&"albedo_tint")).is_equal(
		source.get_shader_parameter(&"albedo_tint")
	)
	assert_bool(ghost.get_shader_parameter(&"triplanar")).is_true()
	var standard: StandardMaterial3D = StandardMaterial3D.new()
	standard.albedo_color = Color.RED
	(
		assert_that(TimeAfterimage.ghost_material(standard).get_shader_parameter(&"albedo_tint"))
		. is_equal(Color.RED)
	)


func test_afterimage_copy_is_inert_and_unregistered() -> void:
	var stage: StageRoot = auto_free(PropFactory.stage())
	var prop: TemporalProp = PropFactory.prop("Cake", &"birthday_cake", "2h")
	stage.add_child(prop)
	var afterimage: TimeAfterimage = TimeAfterimage.new()
	stage.add_child(afterimage)
	add_child(stage)
	await await_idle_frame()
	var vessels_before: int = get_tree().get_nodes_in_group(TimeVessel.GROUP).size()
	var registered_before: int = stage.ledger.states().size()
	afterimage.show_for(prop, prop.vessel.state.age_ms + 3600000)
	await await_idle_frame()
	var copy: Node3D = afterimage.ghost_node()
	assert_object(copy).is_not_null()
	assert_int(get_tree().get_nodes_in_group(TimeVessel.GROUP).size()).is_equal(vessels_before)
	assert_int(stage.ledger.states().size()).is_equal(registered_before)
	var body: StaticBody3D = copy.get_node(^"Body") as StaticBody3D
	assert_int(body.collision_layer).is_equal(0)
	var vessel: TimeVessel = copy.get_node(^"TimeVessel") as TimeVessel
	assert_bool(vessel is AfterimageVessel).is_true()
	assert_int(vessel.state.age_ms).is_greater(prop.vessel.state.age_ms)
	var mesh: MeshInstance3D = copy.get_node(^"Mesh") as MeshInstance3D
	assert_object(mesh.get_surface_override_material(0)).is_not_null()
	assert_that(mesh.get_instance_shader_parameter(&"ghost_color")).is_equal(
		RenderGlobals.FUTURE_COLOR
	)
	afterimage.hide()
	await await_idle_frame()
	assert_object(afterimage.ghost_node()).is_null()


func test_effect_nodes_accept_their_calls() -> void:
	var beam: CouplingBeam = auto_free(CouplingBeam.new())
	add_child(beam)
	beam.set_endpoints(Vector3.ZERO, Vector3(0, 0, -3))
	beam.set_side(true)
	beam.set_active(true)
	assert_that(beam.get_instance_shader_parameter(&"beam_color")).is_equal(
		RenderGlobals.PAST_COLOR
	)
	var stream: TransferStream = auto_free(TransferStream.new())
	add_child(stream)
	stream.begin(Vector3.ZERO, Vector3(2, 0, 0), Color.GREEN)
	stream.set_amount(0.5)
	assert_float(stream.get_instance_shader_parameter(&"stream_amount")).is_equal_approx(0.5, 1e-6)
	stream.end()
	var flash: ImpactFlash = auto_free(ImpactFlash.new())
	add_child(flash)
	flash.flash(Vector3(1, 1, 1), false)
	assert_vector(flash.global_position).is_equal(Vector3(1, 1, 1))
