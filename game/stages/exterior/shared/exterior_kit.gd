class_name ExteriorKit
extends RefCounted
## Mesh library of an exterior kit.
##
## Loads the GLB files written by [code]tools/blender/exterior/*.py[/code] and hands out their
## meshes by piece name ([code]bld_a[/code], [code]lamppost[/code], [code]fig_runner_lod1[/code]).
## Also builds the small procedural meshes the scenes need in the same vertex-colour encoding
## the kit uses (see [code]shaders/exterior_mono.gdshaderinc[/code]).

const DETAIL_TEXTURE: String = "res://assets/materials/concrete_cast/concrete_cast_albedo.jpg"
const NOISE_TEXTURE: String = "res://stages/exterior/kit/textures/ext_noise.png"
## Eight tiling surfaces as an array, and the sheet of signs, posters and lit rooms. Both are baked
## by tools/blender/exterior/bake_street_textures.py.
const SURFACE_TEXTURE: String = "res://stages/exterior/kit/textures/street_surfaces.webp"
const SIGN_TEXTURE: String = "res://stages/exterior/kit/textures/street_signs.webp"
const MONO_SHADER: String = "res://stages/exterior/shaders/exterior_mono.gdshader"
const MIRROR_SHADER: String = "res://stages/exterior/shaders/exterior_mono_mirror.gdshader"
## Mean of the detail texture's green channel in linear light, measured once.
const DETAIL_MEAN: float = 0.3

var _meshes: Dictionary[StringName, Mesh] = {}
var _shapes: Dictionary[StringName, Shape3D] = {}
var _triangles: Dictionary[StringName, int] = {}


## Adds every mesh of the GLB at [param path]. Returns false when the file cannot be loaded.
func load_file(path: String) -> bool:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		push_error("ExteriorKit: cannot load %s" % path)
		return false
	var top: Node = packed.instantiate()
	_harvest(top)
	top.free()
	return true


## True when the kit has a piece called [param piece].
func has_piece(piece: StringName) -> bool:
	return _meshes.has(piece)


## The mesh of [param piece], or null (with an error) when the kit has none.
func mesh(piece: StringName) -> Mesh:
	if not _meshes.has(piece):
		push_error("ExteriorKit: no piece named %s" % piece)
		return null
	return _meshes[piece]


## The collision shape imported for [param piece] (pieces exported as [code]<piece>_col[/code]).
func shape(piece: StringName) -> Shape3D:
	return _shapes.get(piece)


## Names of every loaded piece, sorted.
func piece_names() -> Array[StringName]:
	var names: Array[StringName] = _meshes.keys()
	names.sort()
	return names


## Triangles of [param piece] at full detail.
func triangle_count(piece: StringName) -> int:
	if _triangles.has(piece):
		return _triangles[piece]
	var found: Mesh = _meshes.get(piece)
	if found == null:
		return 0
	var total: int = 0
	for surface: int in found.get_surface_count():
		var arrays: Array = found.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		total += floori((indices.size() if not indices.is_empty() else vertices.size()) / 3.0)
	_triangles[piece] = total
	return total


## The shared greyscale material. [param mirrored] selects the variant for reflections.
static func mono_material(mirrored: bool = false) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(MIRROR_SHADER if mirrored else MONO_SHADER) as Shader
	material.set_shader_parameter(&"detail_tex", load(DETAIL_TEXTURE))
	material.set_shader_parameter(&"surface_tex", load(SURFACE_TEXTURE))
	material.set_shader_parameter(&"sign_tex", load(SIGN_TEXTURE))
	material.set_shader_parameter(&"detail_mean", DETAIL_MEAN)
	material.set_shader_parameter(&"sun_noise", load(NOISE_TEXTURE))
	return material


## Vertex colour for a face: [param grey] is display-referred, [param metal_or_emit] is
## metallic in 0..0.5 and emission in 0.5..1, [param detail] the detail-texture strength.
static func encode(grey: float, roughness: float, metal_or_emit: float, detail: float) -> Color:
	return Color(grey, roughness, metal_or_emit, detail)


## An axis-aligned box with one encoded colour, centred on the origin.
static func box_mesh(size: Vector3, colour: Color) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_box(tool, Vector3.ZERO, size, colour)
	return tool.commit()


## Appends a box to [param tool] (which must be between begin and commit).
static func add_box(tool: SurfaceTool, centre: Vector3, size: Vector3, colour: Color) -> void:
	var half: Vector3 = size * 0.5
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for axis: int in 3:
		for side: float in [-1.0, 1.0]:
			var normal: Vector3 = axes[axis] * side
			var u: Vector3 = axes[(axis + 1) % 3] * half[(axis + 1) % 3]
			var v: Vector3 = axes[(axis + 2) % 3] * half[(axis + 2) % 3]
			var origin: Vector3 = centre + normal * half[axis]
			var corners: Array[Vector3] = [
				origin - u - v, origin + u - v, origin + u + v, origin - u + v
			]
			if side < 0.0:
				corners.reverse()
			add_quad(tool, corners, normal, colour)


## Appends a quad given its corners in counter-clockwise order seen from the front.
static func add_quad(
	tool: SurfaceTool, corners: Array[Vector3], normal: Vector3, colour: Color
) -> void:
	# Godot's front faces wind clockwise.
	for index: int in [0, 2, 1, 0, 3, 2]:
		tool.set_normal(normal)
		tool.set_color(colour)
		tool.add_vertex(corners[index])


func _harvest(node: Node) -> void:
	var instance: MeshInstance3D = node as MeshInstance3D
	if instance != null and instance.mesh != null:
		_meshes[StringName(instance.name)] = instance.mesh
		for child: Node in instance.get_children():
			_harvest_shape(StringName(instance.name), child)
	for child: Node in node.get_children():
		_harvest(child)


func _harvest_shape(piece: StringName, node: Node) -> void:
	var collider: CollisionShape3D = node as CollisionShape3D
	if collider != null and collider.shape != null:
		_shapes[piece] = collider.shape
	for child: Node in node.get_children():
		_harvest_shape(piece, child)
