class_name Fixture
extends Node3D
## Something fixed in a room that answers the hand (E): a drawer, a lamp, a valve, a
## telephone, a sheet of paper. It carries an [Interactable] whose verb says what E does now.
## Fixtures hold no time and never touch the ledger; R does not need to undo them.

## It moved: what it did and where (for sounds).
signal moved(action: StringName, at: Vector3)

const GROUP: StringName = &"fixtures"

var interactable: Interactable

var _tween: Tween


func _init() -> void:
	add_to_group(GROUP)
	interactable = Interactable.new()
	interactable.name = "Interactable"
	interactable.interacted.connect(_on_used)
	add_child(interactable)


## Override: E was pressed on it.
func _on_used(_actor: Node) -> void:
	pass


func _announce(action: StringName) -> void:
	moved.emit(action, global_position)


## A fresh tween that replaces the running one.
func _motion() -> Tween:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	return _tween


## A box the aim finds and bodies rest on, centred at [param centre].
func _solid(centre: Vector3, size: Vector3) -> StaticBody3D:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var body: StaticBody3D = PlaytestKit.add_collider(self, shape, PlaytestKit.LAYER_INTERACTABLE)
	body.position = centre
	return body
