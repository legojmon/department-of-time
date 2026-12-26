class_name LookdevProps
extends RefCounted
## Stand-in chroma objects for the look-development room, built from primitive meshes with
## the shared chroma-object materials. Each comes with a [ChromaDriver] and a [PortFitting]
## (local +Z of the fitting points out of the surface). Nodes are left without an owner; the
## caller owns them.

const MATERIALS: String = "res://rendering/materials/"
const PORT_SCENE: String = "res://entities/components/port_fitting.tscn"

var _cache: Dictionary[String, Material] = {}


## Two-tier birthday cake on a plate.
func cake() -> Node3D:
	var root: Node3D = _root()
	_cyl(root, 0.2, 0.2, 0.014, Vector3(0, 0.007, 0), "prop_chrome")
	_cyl(root, 0.16, 0.16, 0.11, Vector3(0, 0.069, 0), "prop_cake_pink")
	_cyl(root, 0.165, 0.165, 0.022, Vector3(0, 0.133, 0), "prop_cream")
	_cyl(root, 0.1, 0.1, 0.085, Vector3(0, 0.186, 0), "prop_cake_pink")
	_cyl(root, 0.104, 0.104, 0.018, Vector3(0, 0.237, 0), "prop_cream")
	_cyl(root, 0.007, 0.007, 0.07, Vector3(0, 0.281, 0), "prop_cream")
	_port(root, Vector3(0, 0.07, 0.16), 0.55)
	return root


## Potted plant: terracotta pot and a spray of leaves.
func plant() -> Node3D:
	var root: Node3D = _root()
	_cyl(root, 0.13, 0.095, 0.22, Vector3(0, 0.11, 0), "prop_terracotta")
	_cyl(root, 0.135, 0.135, 0.025, Vector3(0, 0.215, 0), "prop_terracotta")
	_cyl(root, 0.118, 0.118, 0.01, Vector3(0, 0.205, 0), "dark_enamel")
	for i: int in 9:
		var angle: float = float(i) * TAU / 9.0 + 0.3
		var tilt: float = 0.5 + 0.25 * float(i % 3)
		var leaf: MeshInstance3D = _sphere(root, 0.5, "prop_plant_leaf")
		leaf.scale = Vector3(0.11, 0.018, 0.045)
		var basis: Basis = Basis(Vector3.UP, angle) * Basis(Vector3.BACK, tilt)
		leaf.transform = Transform3D(basis.scaled_local(leaf.scale), Vector3.ZERO)
		leaf.position = Vector3(cos(angle) * 0.09, 0.3 + 0.05 * float(i % 3), -sin(angle) * 0.09)
	_cyl(root, 0.008, 0.008, 0.16, Vector3(0, 0.29, 0), "prop_plant_leaf")
	_port(root, Vector3(0, 0.1, 0.118), 0.5).rotation.x = -0.13
	return root


## Vacuum flask with a chrome cup.
func thermos() -> Node3D:
	var root: Node3D = _root()
	_cyl(root, 0.06, 0.062, 0.3, Vector3(0, 0.15, 0), "prop_thermos_blue")
	_cyl(root, 0.057, 0.06, 0.075, Vector3(0, 0.338, 0), "prop_chrome")
	_cyl(root, 0.064, 0.064, 0.012, Vector3(0, 0.006, 0), "prop_chrome")
	_port(root, Vector3(0, 0.16, 0.061), 0.45)
	return root


## Steel toolbox with a lid and a handle.
func toolbox() -> Node3D:
	var root: Node3D = _root()
	_box(root, Vector3(0.44, 0.17, 0.22), Vector3(0, 0.085, 0), "prop_toolbox_orange")
	_box(root, Vector3(0.452, 0.04, 0.232), Vector3(0, 0.19, 0), "prop_toolbox_orange")
	var handle: MeshInstance3D = _torus(root, 0.07, 0.085, "prop_chrome")
	handle.position = Vector3(0, 0.215, 0)
	handle.rotation = Vector3(PI * 0.5, 0, 0)
	handle.scale = Vector3(1.0, 1.0, 0.7)
	for x: float in [-0.15, 0.15]:
		_box(root, Vector3(0.03, 0.05, 0.012), Vector3(x, 0.165, 0.117), "prop_chrome")
	_port(root, Vector3(0, 0.08, 0.11), 0.55)
	return root


## Fire extinguisher with a valve and a hose.
func extinguisher() -> Node3D:
	var root: Node3D = _root()
	_cyl(root, 0.08, 0.08, 0.44, Vector3(0, 0.22, 0), "prop_extinguisher_red")
	var dome: MeshInstance3D = _sphere(root, 0.08, "prop_extinguisher_red")
	dome.position = Vector3(0, 0.44, 0)
	dome.scale = Vector3(1.0, 0.55, 1.0)
	_cyl(root, 0.022, 0.026, 0.07, Vector3(0, 0.5, 0), "prop_chrome")
	_box(root, Vector3(0.12, 0.012, 0.03), Vector3(0.04, 0.54, 0), "prop_chrome")
	var hose: MeshInstance3D = _cyl(root, 0.011, 0.011, 0.3, Vector3(0.095, 0.36, 0), "dark_enamel")
	hose.rotation = Vector3(0, 0, 0.12)
	_port(root, Vector3(0, 0.2, 0.08), 0.6)
	return root


## Safety helmet.
func hardhat() -> Node3D:
	var root: Node3D = _root()
	var crown: MeshInstance3D = _sphere(root, 0.14, "prop_hardhat_yellow", true)
	crown.position = Vector3(0, 0.012, 0)
	crown.scale = Vector3(1.0, 0.85, 1.12)
	_cyl(root, 0.17, 0.175, 0.012, Vector3(0, 0.006, 0.02), "prop_hardhat_yellow")
	_box(root, Vector3(0.025, 0.02, 0.3), Vector3(0, 0.125, 0), "prop_hardhat_yellow")
	_port(root, Vector3(0, 0.07, 0.135), 0.45).rotation.x = -0.45
	return root


## Four-drawer filing cabinet standing on the floor (the object that animates a flow).
func cabinet() -> Node3D:
	var root: Node3D = _root()
	_box(root, Vector3(0.47, 1.32, 0.62), Vector3(0, 0.67, 0), "prop_cabinet_green")
	_box(root, Vector3(0.45, 0.02, 0.6), Vector3(0, 0.005, 0), "dark_enamel")
	for i: int in 4:
		var y: float = 0.2 + float(i) * 0.31
		_box(root, Vector3(0.43, 0.285, 0.02), Vector3(0, y, 0.318), "prop_cabinet_green")
		_box(root, Vector3(0.14, 0.022, 0.03), Vector3(0, y + 0.06, 0.34), "prop_chrome")
		_box(root, Vector3(0.08, 0.04, 0.006), Vector3(0, y + 0.1, 0.33), "prop_cream")
	_port(root, Vector3(-0.236, 0.95, 0.05), 0.9).rotation.y = -PI * 0.5
	return root


func _root() -> Node3D:
	var root: Node3D = Node3D.new()
	var driver: ChromaDriver = ChromaDriver.new()
	driver.name = "ChromaDriver"
	root.add_child(driver)
	return root


func _material(key: String) -> Material:
	if not _cache.has(key):
		_cache[key] = load(MATERIALS + key + ".tres") as Material
	return _cache[key]


func _mesh(parent: Node3D, mesh: Mesh, material: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Mesh%d" % parent.get_child_count()
	mi.mesh = mesh
	mi.material_override = _material(material)
	mi.layers = RenderLayers.PROPS
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	parent.add_child(mi)
	return mi


func _cyl(
	parent: Node3D, top: float, bottom: float, height: float, at: Vector3, material: String
) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 40
	mesh.rings = 1
	var mi: MeshInstance3D = _mesh(parent, mesh, material)
	mi.position = at
	return mi


func _box(parent: Node3D, size: Vector3, at: Vector3, material: String) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var mi: MeshInstance3D = _mesh(parent, mesh, material)
	mi.position = at
	return mi


func _sphere(
	parent: Node3D, radius: float, material: String, hemisphere: bool = false
) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius if hemisphere else radius * 2.0
	mesh.is_hemisphere = hemisphere
	mesh.radial_segments = 40
	mesh.rings = 20
	return _mesh(parent, mesh, material)


func _torus(parent: Node3D, inner: float, outer: float, material: String) -> MeshInstance3D:
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 32
	mesh.ring_segments = 10
	return _mesh(parent, mesh, material)


func _port(parent: Node3D, at: Vector3, port_scale: float) -> Node3D:
	var port: Node3D = (load(PORT_SCENE) as PackedScene).instantiate() as Node3D
	port.name = "PortFitting"
	port.position = at
	port.scale = Vector3.ONE * port_scale
	parent.add_child(port)
	return port
