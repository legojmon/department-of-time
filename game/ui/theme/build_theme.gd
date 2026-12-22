extends SceneTree
## Regenerates the interface faces and theme from [UiThemeBuilder] and quits.
## Usage: godot --headless --path game -s res://ui/theme/build_theme.gd
## Exit code 0 when every file was saved, 1 otherwise (including a builder that does not
## compile: it is loaded by path so that this runner still starts and quits).

const BUILDER_PATH: String = "res://ui/theme/ui_theme_builder.gd"


func _initialize() -> void:
	var builder: GDScript = load(BUILDER_PATH) as GDScript
	if builder == null or not builder.can_instantiate():
		printerr("build_theme: %s does not compile" % BUILDER_PATH)
		quit(1)
		return
	var result: Variant = builder.call(&"build_all")
	var err: Error = result if result is int else FAILED
	if err != OK:
		printerr("build_theme: %s" % error_string(err))
		quit(1)
		return
	print("build_theme: saved the faces and the theme")
	quit(0)
