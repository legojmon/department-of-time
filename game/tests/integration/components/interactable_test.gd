extends GdUnitTestSuite
## Tests for Interactable: the group, enabling, and finding it from a collider.

var _door: StaticBody3D
var _handle: Interactable
var _actor: Node


func before_test() -> void:
	_door = auto_free(StaticBody3D.new())
	_door.name = "Door"
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "Shape"
	_door.add_child(shape)
	_handle = Interactable.new()
	_handle.name = "Interactable"
	_handle.verb_key = "verb.open"
	_door.add_child(_handle)
	_actor = auto_free(Node.new())
	add_child(_door)


func test_defaults() -> void:
	var fresh: Interactable = auto_free(Interactable.new())
	assert_str(fresh.verb_key).is_equal("verb.use")
	assert_bool(fresh.enabled).is_true()
	assert_bool(fresh.is_in_group(Interactable.GROUP)).is_true()
	assert_str(Interactable.GROUP).is_equal("interactables")


func test_verb_key_default_is_translated() -> void:
	assert_str(tr("verb.use")).is_not_equal("verb.use")


func test_interact_emits_with_the_actor() -> void:
	var actors: Array[Node] = []
	_handle.interacted.connect(func(actor: Node) -> void: actors.append(actor))
	_handle.interact(_actor)
	assert_array(actors).has_size(1)
	assert_object(actors[0]).is_same(_actor)


func test_disabled_interactable_ignores_use() -> void:
	var actors: Array[Node] = []
	_handle.interacted.connect(func(actor: Node) -> void: actors.append(actor))
	_handle.enabled = false
	_handle.interact(_actor)
	assert_array(actors).is_empty()


func test_find_for_walks_up_from_the_collider() -> void:
	assert_object(Interactable.find_for(_door.get_node(^"Shape"))).is_same(_handle)
	assert_object(Interactable.find_for(_door)).is_same(_handle)
	assert_object(Interactable.find_for(_handle)).is_same(_handle)


func test_find_for_without_interactable() -> void:
	var wall: Node3D = auto_free(Node3D.new())
	add_child(wall)
	assert_object(Interactable.find_for(wall)).is_null()
	assert_object(Interactable.find_for(null)).is_null()
