extends GdUnitTestSuite
## Tests for PortFitting: lens grading, tag numbers and the vessel subscription.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const PORT_SCENE: PackedScene = preload("res://entities/components/port_fitting.tscn")


func test_lens_energy_is_dark_at_zero_and_rises_with_the_level() -> void:
	assert_float(PortFitting.lens_energy_for(0.0)).is_equal(0.0)
	assert_float(PortFitting.lens_energy_for(0.01)).is_greater(0.0)
	assert_float(PortFitting.lens_energy_for(1.0)).is_equal_approx(
		PortFitting.LENS_FULL_ENERGY, 1e-6
	)
	assert_float(PortFitting.lens_energy_for(1.4)).is_greater(PortFitting.LENS_FULL_ENERGY)
	assert_float(PortFitting.lens_energy_for(0.3)).is_less(PortFitting.lens_energy_for(0.6))


func test_lens_colour_is_grey_at_chroma_zero_and_authored_at_one() -> void:
	var red: Color = Color(0.8, 0.1, 0.1)
	var grey: Color = PortFitting.lens_color_for(red, 0.0)
	assert_float(grey.r).is_equal_approx(grey.g, 1e-6)
	assert_float(grey.g).is_equal_approx(grey.b, 1e-6)
	var authored: Color = PortFitting.lens_color_for(red, 1.0)
	assert_bool(authored.is_equal_approx(red)).is_true()
	var boosted: Color = PortFitting.lens_color_for(red, 1.5)
	assert_float(boosted.r).is_greater_equal(red.r)


func test_tag_numbers_are_stable_and_in_range() -> void:
	var number: int = PortFitting.number_for("Stage/Cabinet/PortFitting")
	assert_int(number).is_equal(PortFitting.number_for("Stage/Cabinet/PortFitting"))
	assert_int(number).is_between(1, PortFitting.TAG_RANGE)
	assert_str(PortFitting.tag_text(42)).contains("0042")


func test_fitting_follows_its_vessel() -> void:
	var stage: StageRoot = auto_free(PropFactory.stage())
	var prop: TemporalProp = PropFactory.prop("Cake", &"birthday_cake", "2h")
	var port: PortFitting = PORT_SCENE.instantiate() as PortFitting
	port.tag_number = 7
	prop.add_child(port)
	stage.add_child(prop)
	add_child(stage)
	await await_idle_frame()
	var lens: MeshInstance3D = port.get_node(^"Lens") as MeshInstance3D
	var vessel: TimeVessel = PropFactory.vessel_of(prop)
	var expected: float = PortFitting.lens_energy_for(vessel.state.level())
	assert_float(lens.get_instance_shader_parameter(&"lens_energy")).is_equal_approx(expected, 1e-5)
	assert_str((port.get_node(^"Tag/Number") as Label3D).text).contains("0007")
