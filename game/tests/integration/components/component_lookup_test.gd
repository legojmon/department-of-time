extends GdUnitTestSuite
## Tests for ComponentLookup.find_on_prop: the walk from a hit node up to its prop root.

var _stage: StageRoot
var _prop: Node3D
var _part: Node3D
var _handle: Interactable


func before_test() -> void:
	_stage = auto_free(StageRoot.new())
	_prop = Node3D.new()
	_stage.add_child(_prop)
	_part = Node3D.new()
	_prop.add_child(_part)
	_handle = Interactable.new()
	_prop.add_child(_handle)
	_stage.stage_id = &"edu_01"
	add_child(_stage)


func test_start_node_of_the_class_is_returned() -> void:
	assert_object(ComponentLookup.find_on_prop(_handle, Interactable)).is_same(_handle)


func test_child_of_an_ancestor_is_found() -> void:
	assert_object(ComponentLookup.find_on_prop(_part, Interactable)).is_same(_handle)


func test_nearest_level_wins() -> void:
	var own: Interactable = Interactable.new()
	_part.add_child(own)
	assert_object(ComponentLookup.find_on_prop(_part, Interactable)).is_same(own)


func test_search_stops_below_the_stage_root() -> void:
	var stray: Interactable = Interactable.new()
	_stage.add_child(stray)
	_prop.remove_child(_handle)
	_handle.free()
	assert_object(ComponentLookup.find_on_prop(_part, Interactable)).is_null()
	assert_object(ComponentLookup.find_on_prop(_stage, Interactable)).is_null()


func test_null_start_finds_nothing() -> void:
	assert_object(ComponentLookup.find_on_prop(null, Interactable)).is_null()
