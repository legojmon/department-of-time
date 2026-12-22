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
static var _added: Array[Translation] = []


## Registers the interface translations when the project settings did not. Cheap after the
## first call. Text that was already on screen is translated again: controls translate when
## their text is set, and one built before this call would keep showing its key.
static func ensure_translations() -> void:
	if _checked:
		return
	_checked = true
	if not missing():
		return
	for path: String in TRANSLATION_PATHS:
		if not ResourceLoader.exists(path):
			continue
		var translation: Translation = load(path) as Translation
		if translation != null:
			TranslationServer.add_translation(translation)
			_added.append(translation)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	Log.warn(
		&"ui",
		(
			(
				"interface translations were not registered; added %d at run time. List %s in "
				+ "internationalization/locale/translations."
			)
			% [_added.size(), ", ".join(TRANSLATION_PATHS)]
		)
	)


## Number of translations [method ensure_translations] had to add itself (0 when the
## project settings list them).
static func added_count() -> int:
	return _added.size()


## Takes back what [method ensure_translations] added and lets it run again. For tests.
static func forget() -> void:
	for translation: Translation in _added:
		TranslationServer.remove_translation(translation)
	_added.clear()
	_checked = false


## True when a probe key of the interface CSVs has no translation in the current locale.
static func missing() -> bool:
	for key: String in PROBE_KEYS:
		if String(TranslationServer.translate(StringName(key))) == key:
			return true
	return false
