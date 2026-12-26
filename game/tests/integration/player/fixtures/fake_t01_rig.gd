extends Node3D
## A stand-in T-01 art rig for the player suites: it implements the whole rig API that
## [T01RigLink] drives, records every call, and holds the four markers and one mesh. Load
## with [code]const FakeRig := preload(...)[/code]; [method packed] wraps it in a scene for
## the view model slot.

const MUZZLE_PAST_AT: Vector3 = Vector3(-0.03, -0.1, -0.6)
const MUZZLE_FUTURE_AT: Vector3 = Vector3(0.03, -0.1, -0.6)
const VENT_LEFT_AT: Vector3 = Vector3(-0.04, -0.08, -0.3)
const VENT_RIGHT_AT: Vector3 = Vector3(0.04, -0.08, -0.3)

## Every API call so far, oldest first: [method name, argument, ...].
var calls: Array = []
## The one mesh of the rig.
var mesh: MeshInstance3D
## What the optional projection switch was last set to (as the T01ArtRig has it): 1 first
## person, 0 world, -1 never called.
var first_person_mode: int = -1


func _init() -> void:
	name = "FakeRig"
	var places: Dictionary[String, Vector3] = {
		T01RigLink.MUZZLE_PAST: MUZZLE_PAST_AT,
		T01RigLink.MUZZLE_FUTURE: MUZZLE_FUTURE_AT,
		T01RigLink.VENT_LEFT: VENT_LEFT_AT,
		T01RigLink.VENT_RIGHT: VENT_RIGHT_AT,
	}
	for marker_name: String in places:
		var marker: Marker3D = Marker3D.new()
		marker.name = marker_name
		marker.position = places[marker_name]
		add_child(marker)
	mesh = MeshInstance3D.new()
	mesh.name = "Shell"
	mesh.mesh = BoxMesh.new()
	add_child(mesh)


## A scene whose root is this rig.
static func packed() -> PackedScene:
	var script: GDScript = load("res://tests/integration/player/fixtures/fake_t01_rig.gd")
	var root: Node3D = script.new()
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


func set_level(side: int, fill: float) -> void:
	calls.append([&"set_level", side, fill])


func set_needle(value: float) -> void:
	calls.append([&"set_needle", value])


func set_tip_glow(side: int, amount: float) -> void:
	calls.append([&"set_tip_glow", side, amount])


func set_transfer_active(active: bool) -> void:
	calls.append([&"set_transfer_active", active])


func play_latch(side: int) -> void:
	calls.append([&"play_latch", side])


func play_recoil() -> void:
	calls.append([&"play_recoil"])


func set_first_person(enabled: bool) -> void:
	first_person_mode = 1 if enabled else 0


## How many times [param method] was called.
func count(method: StringName) -> int:
	var total: int = 0
	for entry: Array in calls:
		if entry[0] == method:
			total += 1
	return total


## The arguments of the last call of [param method] whose first argument is
## [param first] (any when null), or an empty array when there was none.
func last(method: StringName, first: Variant = null) -> Array:
	for index: int in range(calls.size() - 1, -1, -1):
		var entry: Array = calls[index]
		if entry[0] != method:
			continue
		if first == null or (entry.size() > 1 and entry[1] == first):
			return entry.slice(1)
	return []
