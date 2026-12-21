extends SceneTree
## Writes the tiling noise texture the exterior shaders share.
## Usage: godot --headless --path game -s res://stages/exterior/tools/bake_textures.gd
## Output: res://stages/exterior/kit/textures/ext_noise.png (512 x 512, tiles in both axes).
## Channels: R soft billows (clouds, light pools), G fine grain (streaks, wear), B cells
## (puddles). The file is committed; rerun only to change the look. Deterministic.

const _SIZE: int = 512
const _OUT: String = "res://stages/exterior/kit/textures/ext_noise.png"


func _initialize() -> void:
	var billow: Image = _layer(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.006, 5, 11)
	var grain: Image = _layer(FastNoiseLite.TYPE_SIMPLEX, 0.03, 4, 23)
	var cells: Image = _layer(FastNoiseLite.TYPE_CELLULAR, 0.022, 3, 37)
	var out: Image = Image.create_empty(_SIZE, _SIZE, false, Image.FORMAT_RGB8)
	for y: int in _SIZE:
		for x: int in _SIZE:
			out.set_pixel(
				x,
				y,
				Color(billow.get_pixel(x, y).r, grain.get_pixel(x, y).r, cells.get_pixel(x, y).r)
			)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_OUT.get_base_dir()))
	var err: Error = out.save_png(ProjectSettings.globalize_path(_OUT))
	print("bake_textures: %s -> %s" % [_OUT, error_string(err)])
	quit(0 if err == OK else 1)


func _layer(
	type: FastNoiseLite.NoiseType, frequency: float, octaves: int, seed_value: int
) -> Image:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = type
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.seed = seed_value
	var image: Image = noise.get_seamless_image(_SIZE, _SIZE, false, false, 0.25)
	image.convert(Image.FORMAT_RF)
	# Stretch to the full range so the shaders can rely on a mean near 0.5.
	var low: float = 1.0
	var high: float = 0.0
	for y: int in _SIZE:
		for x: int in _SIZE:
			var value: float = image.get_pixel(x, y).r
			low = minf(low, value)
			high = maxf(high, value)
	for y: int in _SIZE:
		for x: int in _SIZE:
			var value: float = (image.get_pixel(x, y).r - low) / maxf(high - low, 0.0001)
			image.set_pixel(x, y, Color(value, value, value))
	return image
