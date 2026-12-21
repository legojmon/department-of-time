class_name TimeVessel
extends Node
## Makes its parent prop a registered object: builds the prop's [VesselState] from an
## [ObjectArchetype], registers it with the ledger of the enclosing [StageRoot] and applies
## every age change to the prop's look.
##
## Lives as a direct child of the prop root, next to a [ChromaDriver] and the port
## [Marker3D] (docs/tech/CONTRACTS.md §5). The state is built once, in [method _ready], which
## runs before the stage root's, so the stage's entry snapshot includes it. The vessel
## registers whenever it enters a stage's tree and unregisters when it leaves, so a carried
## prop takes its age from one room's ledger to the next. Its ledger id is the prop root's
## path relative to the stage root, for example [code]&"Props/FallenCabinet"[/code], made
## unique when another vessel already holds that path (see [method _free_id]).

## The prop now shows [param age_ms]: emitted from [method _ready] and after every change.
signal age_applied(age_ms: int, level: float, phase: StringName)
## The object was struck off the register ([param struck] true: it crossed a destroying
## lifeline event) or brought back by a reset (false), docs/DECISIONS.md P30. Emitted
## after the [signal age_applied] of the same change, and from [method _ready] when the
## prop enters already destroyed.
signal struck_off_changed(struck: bool)

## Group every vessel is in.
const GROUP: StringName = &"time_vessels"

## Id of the [ObjectArchetype] in [code]Database[/code].
@export var archetype_id: StringName = &""
## Starting age in [method TimeUnits.parse] format; empty uses the archetype's default.
@export var initial_age: String = ""
## Marker3D at the port fitting: the aim point and the end of the flow beam.
@export var port: NodePath

## The ledger record; null when the archetype is unknown.
var state: VesselState
## The definition the state was built from; null when unknown.
var archetype: ObjectArchetype

var _ledger: TimeLedger


func _init() -> void:
	add_to_group(GROUP)


func _enter_tree() -> void:
	if state != null:
		_attach()


func _ready() -> void:
	archetype = Database.archetype(archetype_id)
	if archetype == null:
		Log.error(&"exchange", "%s: unknown archetype '%s'" % [_where(), archetype_id])
		return
	state = VesselState.new(&"", archetype.kind, archetype.lifeline, _starting_age_ms())
	state.locked = state.locked or archetype.locked_by_default
	_configure_state()
	state.age_changed.connect(_on_age_changed)
	state.struck_off_changed.connect(_on_struck_off_changed)
	_attach()
	_apply()
	if state.is_struck_off():
		struck_off_changed.emit(true)


func _exit_tree() -> void:
	_detach()


## World position of the port, or of the prop root when the port is not set.
func port_global_position() -> Vector3:
	var marker: Node3D = get_node_or_null(port) as Node3D if not port.is_empty() else null
	if marker != null and marker.is_inside_tree():
		return marker.global_position
	var prop_root: Node3D = get_parent() as Node3D
	if prop_root != null and prop_root.is_inside_tree():
		return prop_root.global_position
	return Vector3.ZERO


## The object's name in the current locale.
func display_name() -> String:
	return tr(archetype.display_name_key) if archetype != null else String(archetype_id)


## True when the object is destroyed and struck off: the T-01 cannot select it and its
## colour drains to grey. False without a state.
func is_struck_off() -> bool:
	return state != null and state.is_struck_off()


## Colour of the flow particles when time leaves this object.
func dominant_color() -> Color:
	return archetype.dominant_color if archetype != null else Color.WHITE


## The prop's [ChromaDriver] (a sibling of this node), or null.
func chroma_driver() -> ChromaDriver:
	var prop_root: Node = get_parent()
	if prop_root == null:
		return null
	for child: Node in prop_root.get_children():
		if child is ChromaDriver:
			return child as ChromaDriver
	return null


## Walks up from [param node] (typically a collider the aim ray hit) to the prop root and
## returns its vessel, or null. See [method ComponentLookup.find_on_prop].
static func find_for(node: Node) -> TimeVessel:
	return ComponentLookup.find_on_prop(node, TimeVessel) as TimeVessel


## Override to adjust the new [member state] before it is registered (and so before the
## room's baseline records it): the wearer's floor and lock, for example.
func _configure_state() -> void:
	pass


func _starting_age_ms() -> int:
	if initial_age.is_empty():
		return archetype.default_age_ms()
	var age: int = TimeUnits.parse(initial_age)
	if age < 0:
		Log.error(
			&"exchange",
			"%s: initial_age '%s' is not a time amount; using the default" % [_where(), initial_age]
		)
		return archetype.default_age_ms()
	if archetype.lifeline != null and age > archetype.lifeline.life_ms:
		Log.warn(
			&"exchange", "%s: initial_age '%s' is cut to the lifeline" % [_where(), initial_age]
		)
	return age


func _attach() -> void:
	var stage: StageRoot = StageRoot.find(self)
	if stage == null:
		Log.warn(&"exchange", "%s is outside any stage and has no ledger" % _where())
		return
	state.id = _free_id(stage)
	stage.ledger.register(state)
	if stage.ledger.get_state(state.id) == state:
		_ledger = stage.ledger


## The prop root's path from [param stage], with ":2", ":3", ... appended while another
## vessel of the stage's ledger holds it: a prop renamed in place keeps the id of its old
## path. Node names cannot contain ":", so a suffixed id never equals a real path.
func _free_id(stage: StageRoot) -> StringName:
	var path: String = String(stage.get_path_to(get_parent()))
	var id: StringName = StringName(path)
	var copy: int = 2
	while stage.ledger.has_state(id):
		id = StringName("%s:%d" % [path, copy])
		copy += 1
	return id


func _detach() -> void:
	if _ledger != null and _ledger.get_state(state.id) == state:
		_ledger.unregister(state.id)
	_ledger = null


func _on_age_changed(_old_ms: int, _new_ms: int) -> void:
	_apply()


func _on_struck_off_changed(struck: bool) -> void:
	struck_off_changed.emit(struck)


func _apply() -> void:
	var driver: ChromaDriver = chroma_driver()
	if driver != null:
		driver.set_chroma(state.chroma())
	age_applied.emit(state.age_ms, state.level(), state.phase())


func _where() -> String:
	return String(get_path()) if is_inside_tree() else String(name)
