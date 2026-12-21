class_name ComponentLookup
## Finds the component node of a prop from any node inside it, such as the collider the aim
## ray hit.
##
## A prop root carries its components as direct children (docs/tech/CONTRACTS.md §5). The
## search walks up from the start node; at each level it accepts the node itself, then a
## direct child of the wanted class. It stops below the [StageRoot], so geometry that
## belongs to no prop finds nothing.


## The first node of class [param type] met walking up from [param from], as described
## above, or null.
static func find_on_prop(from: Node, type: Script) -> Node:
	var node: Node = from
	while node != null and node is not StageRoot:
		if is_instance_of(node, type):
			return node
		for child: Node in node.get_children():
			if is_instance_of(child, type):
				return child
		node = node.get_parent()
	return null
