class_name T01Materials
## Material library of the T-01 and the player's hands and sleeves.
##
## Two variants of every material exist. The view-model variant is projected with its own
## field of view ([constant VIEW_FOV_DEGREES]) and scaled towards the camera in clip space
## ([constant VIEW_Z_CLIP_SCALE]) so the tool keeps its shape whatever the camera FOV and
## never pokes through walls (docs/tech/research/architecture.md section 9.4). The world
## variant is plain, for the copy the mirrors see on the player's body. Standard materials
## for now: the rendering module provides the chroma shaders later.
##
## The world is a silver-gelatin photograph (docs/art/style-bible.md): the metals, porcelain,
## bakelite and leather are separated by value, roughness and reflection, with only a trace
## of warmth left in the brass. Real colour appears only where time is: the past (blue) and
## future (orange) vials and crystals.

enum Kind {
	GUNMETAL,
	GUNMETAL_DARK,
	BRASS,
	BRASS_WORN,
	PORCELAIN,
	BAKELITE,
	GLASS,
	DIAL_FACE,
	INK,
	LEATHER,
	WOOL,
	SHIRT,
	SKIN,
	CLOTH_DARK,
	SHOE,
}

## Vertical field of view the view model is drawn with, in degrees.
const VIEW_FOV_DEGREES: float = 50.0
## Clip-space depth scale of the view model: it stays in front of a wall 0.3 m away.
const VIEW_Z_CLIP_SCALE: float = 0.42

## Colour that means the past (time leaves), docs/design/20-ui-typography.md.
const PAST_COLOR: Color = Color("#67BAFF")
## Colour that means the future (time arrives).
const FUTURE_COLOR: Color = Color("#FFA659")

static var _cache: Dictionary[String, StandardMaterial3D] = {}


## The shared material [param kind] in the view-model or world variant.
static func get_material(kind: Kind, view_model: bool) -> StandardMaterial3D:
	var key: String = "%d:%s" % [kind, view_model]
	var cached: StandardMaterial3D = _cache.get(key, null)
	if cached != null:
		return cached
	var material: StandardMaterial3D = _make(kind)
	if view_model:
		apply_view_model(material)
	_cache[key] = material
	return material


## A new emissive liquid material for the vial of one side (not shared: each model animates
## its own glow).
static func liquid(past: bool, view_model: bool) -> StandardMaterial3D:
	var tint: Color = PAST_COLOR if past else FUTURE_COLOR
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = tint.darkened(0.25)
	material.roughness = 0.08
	material.metallic_specular = 0.7
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 0.6
	material.rim_enabled = true
	material.rim = 0.6
	material.rim_tint = 0.8
	if view_model:
		apply_view_model(material)
	return material


## A new crystal material for the emitter tip of one side (not shared: it glows when its
## side holds a target).
static func crystal(past: bool, view_model: bool) -> StandardMaterial3D:
	var tint: Color = PAST_COLOR if past else FUTURE_COLOR
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.32, 0.33, 0.34)
	material.metallic = 0.0
	material.roughness = 0.08
	material.metallic_specular = 0.6
	material.clearcoat_enabled = true
	material.clearcoat = 0.5
	material.clearcoat_roughness = 0.05
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 0.0
	material.rim_enabled = true
	material.rim = 0.35
	material.rim_tint = 0.2
	if view_model:
		apply_view_model(material)
	return material


## Turns on the view-model projection of [param material].
static func apply_view_model(material: BaseMaterial3D) -> void:
	material.use_fov_override = true
	material.fov_override = VIEW_FOV_DEGREES
	material.use_z_clip_scale = true
	material.z_clip_scale = VIEW_Z_CLIP_SCALE


static func _make(kind: Kind) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	match kind:
		Kind.GUNMETAL:
			_metal(material, Color(0.34, 0.345, 0.355), 0.34, 0.45)
		Kind.GUNMETAL_DARK:
			_metal(material, Color(0.16, 0.162, 0.168), 0.42, 0.0)
		Kind.BRASS:
			_metal(material, Color(0.72, 0.655, 0.53), 0.3, 0.0)
		Kind.BRASS_WORN:
			_metal(material, Color(0.58, 0.535, 0.45), 0.44, 0.3)
		Kind.PORCELAIN:
			_dielectric(material, Color(0.70, 0.69, 0.66), 0.38)
			material.clearcoat_enabled = true
			material.clearcoat = 0.55
			material.clearcoat_roughness = 0.14
		Kind.BAKELITE:
			_dielectric(material, Color(0.055, 0.05, 0.047), 0.34)
			material.clearcoat_enabled = true
			material.clearcoat = 0.6
			material.clearcoat_roughness = 0.2
		Kind.GLASS:
			_glass(material)
		Kind.DIAL_FACE:
			_dielectric(material, Color(0.80, 0.79, 0.75), 0.55)
		Kind.INK:
			_dielectric(material, Color(0.03, 0.03, 0.03), 0.5)
		Kind.LEATHER:
			_dielectric(material, Color(0.105, 0.102, 0.1), 0.6)
			material.clearcoat_enabled = true
			material.clearcoat = 0.12
			material.clearcoat_roughness = 0.55
		Kind.WOOL:
			_fabric(material, Color(0.21, 0.212, 0.215))
		Kind.SHIRT:
			_fabric(material, Color(0.78, 0.78, 0.76))
		Kind.SKIN:
			_dielectric(material, Color(0.58, 0.56, 0.54), 0.6)
		Kind.CLOTH_DARK:
			_fabric(material, Color(0.12, 0.122, 0.125))
		Kind.SHOE:
			_dielectric(material, Color(0.04, 0.04, 0.04), 0.3)
	return material


static func _metal(
	material: StandardMaterial3D, albedo: Color, roughness: float, anisotropy: float
) -> void:
	material.albedo_color = albedo
	material.metallic = 1.0
	material.roughness = roughness
	if anisotropy > 0.0:
		material.anisotropy_enabled = true
		material.anisotropy = anisotropy


static func _dielectric(material: StandardMaterial3D, albedo: Color, roughness: float) -> void:
	material.albedo_color = albedo
	material.metallic = 0.0
	material.roughness = roughness


static func _fabric(material: StandardMaterial3D, albedo: Color) -> void:
	_dielectric(material, albedo, 0.92)
	material.rim_enabled = true
	material.rim = 0.25
	material.rim_tint = 0.4
	material.metallic_specular = 0.25


static func _glass(material: StandardMaterial3D) -> void:
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.92, 0.95, 0.97, 0.14)
	material.metallic = 0.0
	material.roughness = 0.03
	material.metallic_specular = 1.0
	material.rim_enabled = true
	material.rim = 0.5
	material.rim_tint = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
