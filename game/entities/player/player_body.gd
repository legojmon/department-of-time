class_name PlayerBody
extends Node3D
## The player's own body, for mirrors and shadows (docs/design/12, architecture.md section 9):
## one copy on render layer 4 (body), which the eye camera leaves out and mirror cameras
## draw, and one on render layer 5 (body shadow proxy) that only casts shadows, so the player
## has a shadow in the world without seeing the inside of their own head.
##
## Both copies come from [member PlayerController.body_scene], or from [BodyPlaceholder] when
## it is empty. A replacement scene keeps the placeholder's layout: origin at the feet,
## facing -Z, a node named [constant BodyPlaceholder.AIM_PIVOT] that pitches the right arm and
## a node named [constant BodyPlaceholder.TOOL_SOCKET] where the hand holds the T-01.
##
## Each copy holds a world T-01 at its tool socket: an instance of
## [member PlayerController.body_tool_scene] (a rig without the view model projection, which
## would be wrong in a mirror camera), or the primitive fallback. A rig that can switch
## ([constant WORLD_MODE_METHOD], as the T01ArtRig does) is switched to its world projection
## here, so the same scene serves the hand and the mirror. It is driven through
## [T01RigLink] exactly like the first-person rig, so the mirror shows the same levels, glow
## and latch as the hand.

## Render layer bit of the body (layer 4).
const LAYER_BODY: int = 1 << 3
## Render layer bit of the shadow-only proxy (layer 5).
const LAYER_SHADOW_PROXY: int = 1 << 4
## How far behind the eye the body stands, so the eyes of the head are where the camera is.
const EYE_SETBACK: float = 0.07
## Share of the view's pitch the right arm follows.
const ARM_PITCH_SHARE: float = 0.85
## Folder of the primitive T-01 rigs.
const FALLBACK_DIR: String = "res://entities/t01_tool/fallback/"
## World rig used when no tool scene is given.
const FALLBACK_TOOL_SCENE_PATH: String = FALLBACK_DIR + "t01_fallback_rig_world.tscn"

## Optional rig method taking a bool: false asks for the plain world projection.
const WORLD_MODE_METHOD: StringName = &"set_first_person"

var _visible_body: Node3D
var _shadow_body: Node3D
var _links: Array[T01RigLink] = []
var _pivots: Array[Node3D] = []
var _tool: T01Tool
var _aim_pitch: float = 0.0


func _process(_delta: float) -> void:
	for pivot: Node3D in _pivots:
		pivot.rotation = Vector3(_aim_pitch * ARM_PITCH_SHARE, 0.0, 0.0)
	if _tool == null:
		return
	for link: T01RigLink in _links:
		link.sync(_tool)


## Builds the two copies from [param scene] (or the placeholder when null), each holding an
## instance of [param tool_scene] (or the fallback world rig) that shows [param t01]'s
## state. The node's origin is the eye; the bodies stand on the floor [param eye_height]
## metres below it.
func build(
	scene: PackedScene, tool_scene: PackedScene, t01: T01Tool, eye_height: float = 1.62
) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_links.clear()
	_pivots.clear()
	_tool = t01
	_visible_body = _instance(scene, "Body")
	_shadow_body = _instance(scene, "ShadowProxy")
	for body: Node3D in [_visible_body, _shadow_body]:
		body.position = Vector3(0.0, -eye_height, EYE_SETBACK)
		add_child(body)
		_attach_tool(body, tool_scene)
	apply_layers(_visible_body, LAYER_BODY, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	apply_layers(
		_shadow_body, LAYER_SHADOW_PROXY, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	)
	if _tool == null:
		return
	if not _tool.feedback.latch.is_connected(_on_latch):
		_tool.feedback.latch.connect(_on_latch)
	if not _tool.feedback.transfer_started.is_connected(_on_transfer_started):
		_tool.feedback.transfer_started.connect(_on_transfer_started)


## Turns the right arm to the view's [param pitch] (radians, positive looks up).
func set_aim_pitch(pitch: float) -> void:
	_aim_pitch = pitch


## The copy mirrors draw (render layer 4).
func visible_body() -> Node3D:
	return _visible_body


## The shadow-only copy (render layer 5).
func shadow_body() -> Node3D:
	return _shadow_body


## The links that drive the world T-01 held by each of the two copies.
func tool_links() -> Array[T01RigLink]:
	return _links


## Every [GeometryInstance3D] under [param root] gets render [param layers] and
## [param shadows].
static func apply_layers(
	root: Node, layers: int, shadows: GeometryInstance3D.ShadowCastingSetting
) -> void:
	var nodes: Array[Node] = root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		nodes.append(root)
	for found: Node in nodes:
		var geometry: GeometryInstance3D = found as GeometryInstance3D
		geometry.layers = layers
		geometry.cast_shadow = shadows


func _instance(scene: PackedScene, label: String) -> Node3D:
	var body: Node3D = null
	if scene != null:
		body = scene.instantiate() as Node3D
		if body == null:
			Log.warn(&"player", "body_scene root is not a Node3D; using the placeholder")
	if body == null:
		body = BodyPlaceholder.build()
	body.name = label
	return body


func _attach_tool(body: Node3D, tool_scene: PackedScene) -> void:
	var pivot: Node3D = body.find_child(BodyPlaceholder.AIM_PIVOT, true, false) as Node3D
	if pivot != null:
		_pivots.append(pivot)
	var socket: Node3D = body.find_child(BodyPlaceholder.TOOL_SOCKET, true, false) as Node3D
	if socket == null:
		return
	var scene: PackedScene = tool_scene
	if scene == null:
		scene = load(FALLBACK_TOOL_SCENE_PATH) as PackedScene
	var world_rig: Node3D = scene.instantiate() as Node3D
	if world_rig == null:
		Log.warn(&"player", "body_tool_scene root is not a Node3D; the body holds no T-01")
		return
	socket.add_child(world_rig)
	if world_rig.has_method(WORLD_MODE_METHOD):
		world_rig.call(WORLD_MODE_METHOD, false)
	_links.append(T01RigLink.new(world_rig))


func _on_latch(side: int, _strength: float) -> void:
	for link: T01RigLink in _links:
		link.latch(side)


func _on_transfer_started(_strength: float) -> void:
	for link: T01RigLink in _links:
		link.recoil()
