class_name UiText
## Makes sure the interface's translations are loaded.
##
## The HUD and menu strings live in loc/ui_hud.csv and loc/ui_menu.csv. The project setting
## [code]internationalization/locale/translations[/code] must list their generated
## .translation files; until it does, [method ensure_translations] adds them at run time and
## logs a warning naming the missing setting, so the interface never shows raw keys.

## Generated translation files of the interface CSVs.
const TRANSLATION_PATHS: PackedStringArray = [
	"res://loc/ui_hud.ko.translation",
	"res://loc/ui_hud.en.translation",
	"res://loc/ui_menu.ko.translation",
	"res://loc/ui_menu.en.translation",
]
## One key from each CSV, used to tell whether its translations are registered.
const PROBE_KEYS: PackedStringArray = ["hud.time.now", "menu.title.heading"]

static var _checked: bool = false


## Registers the interface translations when the project settings did not. Cheap after the
## first call.
static func ensure_translations() -> void:
	if _checked:
		return
	_checked = true
	if not missing():
		return
	var added: int = 0
	for path: String in TRANSLATION_PATHS:
		if not ResourceLoader.exists(path):
			continue
		var translation: Translation = load(path) as Translation
		if translation != null:
			TranslationServer.add_translation(translation)
			added += 1
	Log.warn(
		&"ui",
		(
			(
				"interface translations were not registered; added %d at run time. List %s in "
				+ "internationalization/locale/translations."
			)
			% [added, ", ".join(TRANSLATION_PATHS)]
		)
	)


## True when a probe key of the interface CSVs has no translation in the current locale.
static func missing() -> bool:
	for key: String in PROBE_KEYS:
		if String(TranslationServer.translate(StringName(key))) == key:
			return true
	return false
