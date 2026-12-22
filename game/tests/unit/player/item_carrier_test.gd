extends GdUnitTestSuite
## Tests for ItemCarrier's static rules: what counts as carriable and which node is picked
## up when the aim hits a collider inside a prop.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")


class FlaggedProp:
	extends Node3D
	var carriable: bool = true


func test_nothing_is_carriable_unless_marked() -> void:
	assert_bool(ItemCarrier.is_carriable(null)).is_false()
	var plain: Node3D = auto_free(Node3D.new())
	assert_bool(ItemCarrier.is_carriable(plain)).is_false()


func test_metadata_marks_a_node_carriable() -> void:
	var node: Node3D = auto_free(Node3D.new())
	node.set_meta(ItemCarrier.CARRIABLE, true)
	assert_bool(ItemCarrier.is_carriable(node)).is_true()
	node.set_meta(ItemCarrier.CARRIABLE, false)
	assert_bool(ItemCarrier.is_carriable(node)).is_false()
	node.set_meta(ItemCarrier.CARRIABLE, "yes")
	assert_bool(ItemCarrier.is_carriable(node)).is_false()


func test_a_property_marks_a_node_carriable() -> void:
	var node: FlaggedProp = auto_free(FlaggedProp.new())
	assert_bool(ItemCarrier.is_carriable(node)).is_true()
	node.carriable = false
	assert_bool(ItemCarrier.is_carriable(node)).is_false()


func test_carriable_root_walks_up_from_the_collider() -> void:
	var stage: StageRoot = auto_free(PropFactory.stage())
	var cup: TemporalProp = PropFactory.prop("Cup", &"wall_clock")
	stage.add_child(cup)
	var collider: Node = PropFactory.collider_of(cup)
	assert_object(ItemCarrier.carriable_root(collider)).is_null()
	cup.set_meta(ItemCarrier.CARRIABLE, true)
	assert_object(ItemCarrier.carriable_root(collider)).is_same(cup)
	assert_object(ItemCarrier.carriable_root(cup)).is_same(cup)


func test_carriable_root_stops_at_the_stage() -> void:
	var stage: StageRoot = auto_free(PropFactory.stage())
	stage.set_meta(ItemCarrier.CARRIABLE, true)
	var cup: TemporalProp = PropFactory.prop("Cup", &"wall_clock")
	stage.add_child(cup)
	assert_object(ItemCarrier.carriable_root(PropFactory.collider_of(cup))).is_null()
	assert_object(ItemCarrier.carriable_root(null)).is_null()
