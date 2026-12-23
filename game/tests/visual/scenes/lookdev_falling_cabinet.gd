extends TemporalProp
## The filing cabinet of the first training room for the afterimage view: it lies on its side
## once its lifeline reaches the "fallen" event and stands before that.

## Where the cabinet touches the floor while it falls, from its middle (half its width).
const EDGE: float = 0.235


## Builds the cabinet's geometry under a pivot node.
func build() -> void:
	var pivot: Node3D = LookdevProps.new().cabinet()
	pivot.name = "Pivot"
	# The prop has its own driver; the exhibit's would be a second one.
	var spare: Node = pivot.get_node(^"ChromaDriver")
	pivot.remove_child(spare)
	spare.free()
	add_child(pivot)


func _apply_age(_age_ms: int, _level: float, phase: StringName) -> void:
	var fallen: bool = phase == &"fallen"
	var pivot: Node3D = get_node(^"Pivot") as Node3D
	pivot.rotation = Vector3(0.0, 0.0, -PI * 0.5 if fallen else 0.0)
	pivot.position = Vector3(EDGE, EDGE, 0.0) if fallen else Vector3.ZERO
