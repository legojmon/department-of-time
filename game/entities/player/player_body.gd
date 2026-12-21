class_name PlayerBody
extends Node3D
## The player's own body, for mirrors and shadows (docs/design/12, architecture.md section 9):
## one copy on render layer 4 (body), which the eye camera leaves out and mirror cameras
## draw, and one on render layer 5 (body shadow proxy) that only casts shadows, so the player
## has a shadow in the world without seeing the inside of their own head.
##
## Both copies come from [member PlayerController.body_scene], or from [BodyPlaceholder] when
## it is empty, and each holds a world copy of the T-01 at its [constant
## BodyPlaceholder.TOOL_SOCKET], a world rig (no view model projection) driven through
## [T01RigLink] like the first-person one, so mirrors show the same levels and glow.
## The right arm (the [constant BodyPlaceholder.AIM_PIVOT] node) follows the view's pitch.

## Render layer bit of the body (layer 4).
const LAYER_BODY: int = 1 << 3
## Render layer bit of the shadow-only proxy (layer 5).
const LAYER_SHADOW_PROXY: int = 1 << 4
## How far behind the eye the body stands, so the eyes of the head are where the camera is.
const EYE_SETBACK: float = 0.07
## World rig scene used when no tool scene is given (the primitive fallback).
const FALLBACK_DIR: String = "res://entities/t01_tool/fallback/"
const FALLBACK_TOOL_SCENE_PATH: String = FALLBACK_DIR + "t01_fallback_rig_world.tscn"

var _visible_body: Node3D
var _shadow_body: Node3D
var _links: Array[T01RigLink] = []
var _pivots: Array[Node3D] = []
var _tool: T01Tool
var _aim_pitch: float = 0.0


func _process(delta: float) -> void:
	var step: float = clampf(delta, 0.0, 0.1)
	for pivot: Node3D in _pivots:
		pivot.rotation = Vector3(_aim_pitch * 0.85, 0.0, 0.0)
	if _tool == null or step <= 0.0:
		return
	for link: T01RigLink in _links:
		link.sync(_tool)


## Builds the two copies from [param scene] (or the placeholder when null), each holding an
## instance of [param tool_scene] (or the fallback world rig) that mirrors [param t01]. The
## node's origin is the eye; the bodies stand on the floor [param eye_height] metres below.
func build(
	scene: PackedScene, tool_scene: PackedScene, t01: T01Tool, eye_height: float = 1.62
) -> void:
	for child: Node in get_children():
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
	T01ModelBuilder.apply_layers(
		_visible_body, LAYER_BODY, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	T01ModelBuilder.apply_layers(
		_shadow_body, LAYER_SHADOW_PROXY, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	)
	if _tool != null:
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


## The links driving the world T-01 copies held by the two bodies.
func tool_links() -> Array[T01RigLink]:
	return _links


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
	var rig: Node3D = scene.instantiate() as Node3D
	if rig == null:
		Log.warn(&"player", "body_tool_scene root is not a Node3D; no world T-01")
		return
	socket.add_child(rig)
	_links.append(T01RigLink.new(rig))


func _on_latch(side: int, _strength: float) -> void:
	for link: T01RigLink in _links:
		link.latch(side)


func _on_transfer_started(_strength: float) -> void:
	for link: T01RigLink in _links:
		link.recoil()
