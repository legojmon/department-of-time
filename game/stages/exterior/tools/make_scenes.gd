extends SceneTree
## Writes the exterior scene files from the tables below, so camera stations and spawn points
## live in one place.
## Usage: godot --headless --path game -s res://stages/exterior/tools/make_scenes.gd
## Output: res://stages/exterior/surface/exterior_surface.tscn,
## res://stages/exterior/shaft/exterior_shaft.tscn and
## res://tests/visual/scenes/exterior_*.tscn (shots, flythroughs, performance probes, walks).
## Files that already exist keep their UID.

const _SURFACE: String = "res://stages/exterior/surface/exterior_surface.tscn"
const _SHAFT: String = "res://stages/exterior/shaft/exterior_shaft.tscn"
const _VISUAL: String = "res://tests/visual/scenes/"
const _TESTING: String = "res://stages/exterior/testing/"

## Fixed cameras on the street: name, eye, target, field of view, setup.
const _SURFACE_SHOTS: Array[Array] = [
	["01_establishing", Vector3(62.0, 7.5, 5.5), Vector3(-40.0, 5.0, -1.0), 62.0, {}],
	["02_bureau_steps", Vector3(1.5, 2.6, -19.2), Vector3(-9.0, 2.4, 6.0), 74.0, {}],
	["03_in_the_rain", Vector3(6.2, 1.62, 3.4), Vector3(-6.0, 1.5, 1.2), 58.0, {}],
	["04_crossing_east", Vector3(-9.5, 1.65, -3.0), Vector3(14.0, 2.4, 0.5), 68.0, {}],
	["05_looking_up", Vector3(3.0, 1.6, 7.6), Vector3(-9.0, 19.0, 4.0), 80.0, {}],
	["06_bureau_portal", Vector3(3.5, 1.65, 9.5), Vector3(0.0, 9.0, -24.0), 72.0, {}],
	[
		"07_colour_hint",
		Vector3(8.45, 1.55, -9.75),
		Vector3(9.0, 1.45, -10.9),
		50.0,
		{"colour_hint_enabled": true}
	],
	["08_skyline_east", Vector3(14.0, 6.5, -13.0), Vector3(180.0, 14.0, 22.0), 56.0, {}],
]
const _SHAFT_SHOTS: Array[Array] = [
	["01_establishing", Vector3(-26.0, 9.0, -19.0), Vector3(14.0, -30.0, 16.0), 78.0, {}],
	["02_bridge_walk", Vector3(0.0, 1.65, -21.5), Vector3(0.0, 0.6, 20.0), 72.0, {}],
	["03_looking_down", Vector3(1.8, 1.5, -2.0), Vector3(22.0, -150.0, -1.0), 88.0, {}],
	["04_looking_up", Vector3(0.0, 1.6, 6.0), Vector3(-3.0, 100.0, 1.0), 84.0, {}],
	["05_offices", Vector3(-0.8, 1.65, 12.0), Vector3(-22.0, 6.0, 23.0), 46.0, {}],
	[
		"06_reservoir_glow",
		Vector3(-24.0, -148.0, -18.0),
		Vector3(8.0, -186.0, 10.0),
		76.0,
		{"reservoir_level": 1.0}
	],
	["07_level_mark", Vector3(0.5, 1.65, -8.0), Vector3(-30.0, 22.0, 0.0), 60.0, {}],
	[
		"08_through_the_deck",
		Vector3(0.0, 1.7, 5.0),
		Vector3(0.6, -150.0, 9.0),
		80.0,
		{"reservoir_level": 0.0}
	],
]
const _SHAFT_PERF: Array[Array] = [
	[Vector3(0.0, 1.65, -21.5), Vector3(0.0, 0.6, 20.0)],
	[Vector3(0.9, 1.75, -2.0), Vector3(6.0, -160.0, 2.0)],
	[Vector3(0.0, 1.6, 6.0), Vector3(-3.0, 100.0, 1.0)],
	[Vector3(-0.8, 1.65, 12.0), Vector3(-22.0, 6.0, 23.0)],
	[Vector3(0.0, 1.65, 0.0), Vector3(30.0, -40.0, 5.0)],
]
const _SHAFT_PATH: Array[Array] = [
	[Vector3(-24.0, 60.0, -17.0), Vector3(10.0, 10.0, 10.0)],
	[Vector3(-22.0, 28.0, -14.0), Vector3(10.0, -10.0, 8.0)],
	[Vector3(-12.0, 8.0, -12.0), Vector3(4.0, -20.0, 8.0)],
	[Vector3(-0.4, 1.9, -16.0), Vector3(0.0, 0.5, 10.0)],
	[Vector3(0.0, 1.7, -6.0), Vector3(1.0, -8.0, 10.0)],
	[Vector3(0.4, 1.75, 0.0), Vector3(5.0, -80.0, 4.0)],
	[Vector3(0.9, 1.8, 3.0), Vector3(5.0, -160.0, 4.5)],
	[Vector3(0.9, 1.8, 5.0), Vector3(12.0, -60.0, 20.0)],
	[Vector3(0.3, 1.7, 8.0), Vector3(-3.0, 60.0, 12.0)],
]
## Stations of the performance probe on the street: eye, target.
const _SURFACE_PERF: Array[Array] = [
	[Vector3(0.0, 4.5, -18.5), Vector3(0.0, 1.5, 4.0)],
	[Vector3(6.2, 1.62, 3.4), Vector3(-6.0, 1.5, 1.2)],
	[Vector3(62.0, 7.5, 5.5), Vector3(-40.0, 5.0, -1.0)],
	[Vector3(-80.0, 1.65, 12.5), Vector3(40.0, 6.0, 0.0)],
	[Vector3(-9.5, 1.65, -3.0), Vector3(14.0, 2.4, 0.5)],
]
## The flythrough of the street: eye, target.
const _SURFACE_PATH: Array[Array] = [
	[Vector3(78.0, 9.0, 4.0), Vector3(0.0, 5.0, 0.0)],
	[Vector3(46.0, 5.0, 3.0), Vector3(-20.0, 4.0, 0.0)],
	[Vector3(22.0, 2.2, 1.5), Vector3(-30.0, 3.0, 0.5)],
	[Vector3(9.0, 1.7, 2.6), Vector3(-30.0, 2.2, 0.0)],
	[Vector3(2.5, 1.65, 3.2), Vector3(-12.0, 2.0, -6.0)],
	[Vector3(-3.0, 1.65, 0.5), Vector3(-6.0, 6.0, -22.0)],
	[Vector3(-4.5, 1.9, -6.5), Vector3(0.0, 9.0, -24.0)],
	[Vector3(-2.0, 3.2, -13.0), Vector3(0.0, 12.0, -26.0)],
]


func _initialize() -> void:
	var failed: int = 0
	failed += _environment(
		_SURFACE,
		"res://stages/exterior/surface/exterior_surface.gd",
		"ExteriorSurface",
		{
			&"BureauSteps": Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.9, -20.2)),
			&"Crossing": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(4.0, 0.0, 2.0)),
			&"EastEnd": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(80.0, 0.0, -1.5)),
			&"WestEnd": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-88.0, 0.15, 12.5)),
		}
	)
	failed += _environment(
		_SHAFT,
		"res://stages/exterior/shaft/exterior_shaft.gd",
		"ExteriorShaft",
		{
			&"BridgeNorth": Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.05, -21.4)),
			&"BridgeMiddle": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, 0.05, 0.0)),
			&"BridgeSouth": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 21.4)),
		}
	)
	failed += _walk("exterior_shaft_walk", _SHAFT, &"BridgeNorth")
	failed += _stations("exterior_shaft_perf", "exterior_perf_probe.gd", _SHAFT, _SHAFT_PERF)
	failed += _stations("exterior_shaft_flythrough", "exterior_flythrough.gd", _SHAFT, _SHAFT_PATH)
	for shot: Array in _SURFACE_SHOTS:
		failed += _shot("exterior_surface_" + str(shot[0]), _SURFACE, shot)
	for shot: Array in _SHAFT_SHOTS:
		failed += _shot("exterior_shaft_" + str(shot[0]), _SHAFT, shot)
	failed += _walk("exterior_surface_walk", _SURFACE, &"BureauSteps")
	failed += _stations("exterior_surface_perf", "exterior_perf_probe.gd", _SURFACE, _SURFACE_PERF)
	failed += _stations(
		"exterior_surface_flythrough", "exterior_flythrough.gd", _SURFACE, _SURFACE_PATH
	)
	print("make_scenes: %d failed" % failed)
	quit(1 if failed > 0 else 0)


func _environment(
	path: String,
	script_path: String,
	node_name: String,
	spawns: Dictionary[StringName, Transform3D]
) -> int:
	var top: Node3D = Node3D.new()
	top.name = node_name
	top.set_script(load(script_path))
	var holder: Node3D = Node3D.new()
	holder.name = "Spawns"
	top.add_child(holder)
	holder.owner = top
	for marker_name: StringName in spawns:
		var marker: Marker3D = Marker3D.new()
		marker.name = marker_name
		marker.transform = spawns[marker_name]
		marker.gizmo_extents = 0.6
		holder.add_child(marker)
		marker.owner = top
	return _save(top, path)


func _shot(scene_name: String, environment_path: String, shot: Array) -> int:
	var top: Node3D = Node3D.new()
	top.name = scene_name.to_pascal_case()
	top.set_script(load(_TESTING + "exterior_shot.gd"))
	top.set(&"environment_scene", load(environment_path))
	top.set(&"eye", shot[1])
	top.set(&"target", shot[2])
	top.set(&"fov", shot[3])
	top.set(&"setup", shot[4])
	return _save(top, _VISUAL + scene_name + ".tscn")


func _stations(
	scene_name: String, script_name: String, environment_path: String, stations: Array[Array]
) -> int:
	var eyes: PackedVector3Array = PackedVector3Array()
	var targets: PackedVector3Array = PackedVector3Array()
	for station: Array in stations:
		var eye: Vector3 = station[0]
		var target: Vector3 = station[1]
		eyes.append(eye)
		targets.append(target)
	var top: Node3D = Node3D.new()
	top.name = scene_name.to_pascal_case()
	top.set_script(load(_TESTING + script_name))
	top.set(&"environment_scene", load(environment_path))
	top.set(&"eyes", eyes)
	top.set(&"targets", targets)
	return _save(top, _VISUAL + scene_name + ".tscn")


func _walk(scene_name: String, environment_path: String, spawn: StringName) -> int:
	var top: Node3D = Node3D.new()
	top.name = scene_name.to_pascal_case()
	top.set_script(load(_TESTING + "exterior_walk.gd"))
	top.set(&"environment_scene", load(environment_path))
	top.set(&"spawn", spawn)
	return _save(top, _VISUAL + scene_name + ".tscn")


func _save(top: Node, path: String) -> int:
	var uid: int = ResourceLoader.get_resource_uid(path) if ResourceLoader.exists(path) else -1
	var packed: PackedScene = PackedScene.new()
	var err: Error = packed.pack(top)
	top.free()
	if err == OK:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		err = ResourceSaver.save(packed, path)
	if err == OK and uid != -1:
		err = ResourceSaver.set_uid(path, uid)
	if err != OK:
		printerr("make_scenes: cannot write %s: %s" % [path, error_string(err)])
		return 1
	print("wrote ", path)
	return 0
