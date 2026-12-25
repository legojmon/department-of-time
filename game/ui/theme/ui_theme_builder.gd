class_name UiThemeBuilder
extends RefCounted
## Builds the interface fonts and theme from [UiStyle] and saves them as text resources:
## one FontVariation per [enum UiStyle.Face] in res://ui/fonts/ and
## res://ui/theme/bureau_theme.tres. The saved files are what the game loads; this class is
## their source. Regenerate after changing [UiStyle] or a font file:
## [codeblock]
## godot --headless --path game -s res://ui/theme/build_theme.gd
## [/codeblock]
## Labels pick a role with [member Control.theme_type_variation] (for example
## [code]GaugeLabel[/code]); scenes do not override fonts per node, and colours only for the
## run-time role colours (past, future, warning) set by [method UiBuild.tint]. Variations whose
## name starts with "Print" are for text printed on paper (ink on light ground); the others
## are for the dark glass of the HUD and the title backdrop.

## Font files, by short name.
const FILES: Dictionary[StringName, String] = {
	&"pretendard_medium": "res://ui/fonts/pretendard/Pretendard-Medium.otf",
	&"pretendard_semibold": "res://ui/fonts/pretendard/Pretendard-SemiBold.otf",
	&"pretendard_bold": "res://ui/fonts/pretendard/Pretendard-Bold.otf",
	&"maruburi_regular": "res://ui/fonts/maruburi/MaruBuri-Regular.otf",
	&"maruburi_bold": "res://ui/fonts/maruburi/MaruBuri-Bold.otf",
	&"plex_mono_medium": "res://ui/fonts/ibm_plex_mono/IBMPlexMono-Medium.ttf",
	&"beam_regular": "res://ui/fonts/dot_beam/dot_beam_regular.ttf",
	&"beam_bold": "res://ui/fonts/dot_beam/dot_beam_bold.ttf",
	&"plex_sans_kr_medium": "res://ui/fonts/ibm_plex_sans_kr/IBMPlexSansKR-Medium.otf",
	&"barlow_condensed_semibold": "res://ui/fonts/barlow_condensed/BarlowCondensed-SemiBold.ttf",
	&"nanum_pen": "res://ui/fonts/nanum_pen_script/NanumPenScript-Regular.ttf",
}

## Base file, fallback files, extra glyph spacing and extra weight of each face. Every chain
## ends in a face with Hangul, so any role renders Korean text.
const FACES: Dictionary[UiStyle.Face, Dictionary] = {
	UiStyle.Face.BODY:
	{
		"base": &"pretendard_medium",
		"fallbacks": [&"plex_mono_medium", &"plex_sans_kr_medium"],
	},
	UiStyle.Face.BODY_SEMIBOLD:
	{
		"base": &"pretendard_semibold",
		"fallbacks": [&"plex_mono_medium", &"plex_sans_kr_medium"],
	},
	UiStyle.Face.BODY_BOLD:
	{
		"base": &"pretendard_bold",
		"fallbacks": [&"plex_mono_medium", &"plex_sans_kr_medium"],
	},
	UiStyle.Face.TRACKED:
	{
		"base": &"pretendard_semibold",
		"fallbacks": [&"plex_mono_medium", &"plex_sans_kr_medium"],
		"spacing": 2,
	},
	UiStyle.Face.OFFICIAL:
	{
		"base": &"maruburi_regular",
		"fallbacks": [&"pretendard_medium", &"plex_mono_medium"],
	},
	UiStyle.Face.OFFICIAL_BOLD:
	{
		"base": &"maruburi_bold",
		"fallbacks": [&"pretendard_bold", &"plex_mono_medium"],
	},
	UiStyle.Face.GAUGE:
	{
		"base": &"plex_mono_medium",
		"fallbacks": [&"plex_sans_kr_medium", &"pretendard_medium"],
	},
	UiStyle.Face.DISPLAY:
	{
		"base": &"barlow_condensed_semibold",
		"fallbacks": [&"pretendard_bold", &"plex_mono_medium"],
	},
	UiStyle.Face.HAND:
	{
		"base": &"nanum_pen",
		"fallbacks": [&"pretendard_medium", &"plex_mono_medium"],
	},
	UiStyle.Face.SCREEN:
	{
		"base": &"beam_regular",
		"fallbacks": [&"plex_sans_kr_medium", &"pretendard_medium"],
	},
	UiStyle.Face.SCREEN_BOLD:
	{
		"base": &"beam_bold",
		"fallbacks": [&"plex_sans_kr_medium", &"pretendard_bold"],
	},
}

## Label type variations: name -> [face, size, colour].
const LABELS: Dictionary[StringName, Array] = {
	&"CaptionLabel": [UiStyle.Face.BODY_SEMIBOLD, UiStyle.SIZE_CAPTION, UiStyle.ASH],
	&"SmallLabel": [UiStyle.Face.BODY, UiStyle.SIZE_SMALL, UiStyle.PAPER],
	&"BodyLabel": [UiStyle.Face.BODY, UiStyle.SIZE_BODY, UiStyle.PAPER],
	&"LeadLabel": [UiStyle.Face.BODY_SEMIBOLD, UiStyle.SIZE_LEAD, UiStyle.PAPER],
	&"OfficialLabel": [UiStyle.Face.OFFICIAL, UiStyle.SIZE_BODY, UiStyle.PAPER],
	&"OfficialLeadLabel": [UiStyle.Face.OFFICIAL, UiStyle.SIZE_LEAD, UiStyle.PAPER],
	&"HeadingLabel": [UiStyle.Face.OFFICIAL_BOLD, UiStyle.SIZE_HEADING, UiStyle.PAPER],
	&"TitleLabel": [UiStyle.Face.OFFICIAL_BOLD, UiStyle.SIZE_TITLE, UiStyle.PAPER],
	&"DisplayLabel": [UiStyle.Face.OFFICIAL_BOLD, UiStyle.SIZE_DISPLAY, UiStyle.PAPER],
	&"TrackedLabel": [UiStyle.Face.TRACKED, UiStyle.SIZE_CAPTION, UiStyle.ASH],
	&"GaugeSmallLabel": [UiStyle.Face.GAUGE, UiStyle.SIZE_SMALL, UiStyle.PAPER],
	&"GaugeLabel": [UiStyle.Face.GAUGE, UiStyle.SIZE_BODY, UiStyle.PAPER],
	&"GaugeLeadLabel": [UiStyle.Face.GAUGE, UiStyle.SIZE_LEAD, UiStyle.PAPER],
	&"GaugeHeadingLabel": [UiStyle.Face.GAUGE, UiStyle.SIZE_HEADING, UiStyle.PAPER],
	&"GaugeTitleLabel": [UiStyle.Face.GAUGE, UiStyle.SIZE_TITLE, UiStyle.PAPER],
	&"NumeralLabel": [UiStyle.Face.DISPLAY, UiStyle.SIZE_HEADING, UiStyle.PAPER],
	&"NumeralTitleLabel": [UiStyle.Face.DISPLAY, UiStyle.SIZE_TITLE, UiStyle.PAPER],
	&"NumeralDisplayLabel": [UiStyle.Face.DISPLAY, UiStyle.SIZE_DISPLAY, UiStyle.PAPER],
	&"HandLabel": [UiStyle.Face.HAND, UiStyle.SIZE_HEADING, UiStyle.PRINT],
	&"TagLabel": [UiStyle.Face.TRACKED, UiStyle.SIZE_CAPTION, UiStyle.PAPER],
	&"SubtitleLabel": [UiStyle.Face.BODY_SEMIBOLD, UiStyle.SUBTITLE_MIN_SIZE, UiStyle.PAPER],
	&"PrintCaptionLabel": [UiStyle.Face.BODY_SEMIBOLD, UiStyle.SIZE_CAPTION, UiStyle.PRINT_SOFT],
	&"PrintSmallLabel": [UiStyle.Face.BODY, UiStyle.SIZE_SMALL, UiStyle.PRINT_SOFT],
	&"PrintLabel": [UiStyle.Face.BODY, UiStyle.SIZE_BODY, UiStyle.PRINT],
	&"PrintLeadLabel": [UiStyle.Face.BODY_SEMIBOLD, UiStyle.SIZE_LEAD, UiStyle.PRINT],
	&"PrintOfficialLabel": [UiStyle.Face.OFFICIAL, UiStyle.SIZE_BODY, UiStyle.PRINT],
	&"PrintOfficialLeadLabel": [UiStyle.Face.OFFICIAL, UiStyle.SIZE_LEAD, UiStyle.PRINT],
	&"PrintHeadingLabel": [UiStyle.Face.OFFICIAL_BOLD, UiStyle.SIZE_HEADING, UiStyle.PRINT],
	&"PrintTitleLabel": [UiStyle.Face.OFFICIAL_BOLD, UiStyle.SIZE_TITLE, UiStyle.PRINT],
	&"PrintTrackedLabel": [UiStyle.Face.TRACKED, UiStyle.SIZE_CAPTION, UiStyle.PRINT_SOFT],
	&"PrintGaugeSmallLabel": [UiStyle.Face.GAUGE, UiStyle.SIZE_SMALL, UiStyle.PRINT],
	&"PrintGaugeLabel": [UiStyle.Face.GAUGE, UiStyle.SIZE_BODY, UiStyle.PRINT],
	&"PrintNumeralLabel": [UiStyle.Face.DISPLAY, UiStyle.SIZE_HEADING, UiStyle.PRINT],
}

## Palette, readable from code as theme colours of the type [code]Bureau[/code].
const PALETTE: Dictionary[StringName, Color] = {
	&"ink": UiStyle.INK,
	&"paper": UiStyle.PAPER,
	&"ash": UiStyle.ASH,
	&"teal": UiStyle.TEAL,
	&"brass": UiStyle.BRASS,
	&"past": UiStyle.PAST,
	&"future": UiStyle.FUTURE,
	&"stamp": UiStyle.STAMP_RED,
	&"mint": UiStyle.MINT,
	&"print": UiStyle.PRINT,
}


## Saves every face and the theme. Returns the first error, or OK.
static func build_all() -> Error:
	for face: UiStyle.Face in FACES:
		var err: Error = _save(make_face(face), UiStyle.FACE_PATHS[face])
		if err != OK:
			return err
	# Faces are loaded back from disk, so the theme references the saved files.
	return _save(make_theme(), UiStyle.THEME_PATH)


## A FontVariation for [param face] from [constant FACES].
static func make_face(face: UiStyle.Face) -> FontVariation:
	var spec: Dictionary = FACES[face]
	var variation: FontVariation = FontVariation.new()
	var base_key: StringName = spec["base"]
	var fallback_keys: Array = spec["fallbacks"]
	var spacing: int = spec.get("spacing", 0)
	variation.base_font = load(FILES[base_key]) as Font
	var fallbacks: Array[Font] = []
	for key: StringName in fallback_keys:
		fallbacks.append(load(FILES[key]) as Font)
	variation.fallbacks = fallbacks
	variation.spacing_glyph = spacing
	var embolden: float = spec.get("embolden", 0.0)
	variation.variation_embolden = embolden
	return variation


## The interface theme. Faces must exist on disk ([method build_all] saves them first).
static func make_theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = UiStyle.font(UiStyle.Face.BODY)
	theme.default_font_size = UiStyle.SIZE_BODY
	for color_name: StringName in PALETTE:
		theme.set_color(color_name, &"Bureau", PALETTE[color_name])
	_add_label_base(theme)
	for variation: StringName in LABELS:
		var spec: Array = LABELS[variation]
		var face: UiStyle.Face = spec[0]
		var font_size: int = spec[1]
		var color: Color = spec[2]
		theme.set_type_variation(variation, &"Label")
		theme.set_font(&"font", variation, UiStyle.font(face))
		theme.set_font_size(&"font_size", variation, font_size)
		theme.set_color(&"font_color", variation, color)
		if color.v < 0.5:
			# Dark print on paper: no shadow.
			theme.set_color(&"font_shadow_color", variation, Color(UiStyle.INK, 0.0))
	_add_rich_text(theme)
	_add_buttons(theme)
	_add_containers(theme)
	_add_tooltip(theme)
	return theme


## Saves [param resource] to [param path] keeping the UID the file already had (a new
## file gets a new one), so references by UID survive a rebuild.
static func _save(resource: Resource, path: String) -> Error:
	var uid: int = _header_uid(path)
	if uid == ResourceUID.INVALID_ID:
		uid = ResourceUID.create_id()
	var err: Error = ResourceSaver.save(resource, path)
	if err != OK:
		return err
	return ResourceSaver.set_uid(path, uid)


## UID written in the header of the text resource at [param path], or
## [constant ResourceUID.INVALID_ID]. Read from the file because a headless run has no
## filesystem cache to ask.
static func _header_uid(path: String) -> int:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ResourceUID.INVALID_ID
	var header: String = file.get_line()
	var start: int = header.find('uid="')
	if start < 0:
		return ResourceUID.INVALID_ID
	var end: int = header.find('"', start + 5)
	return ResourceUID.text_to_id(header.substr(start + 5, end - start - 5))


static func _add_label_base(theme: Theme) -> void:
	theme.set_color(&"font_color", &"Label", UiStyle.PAPER)
	# Light text floats over the room: a soft ink shadow keeps it legible on bright walls.
	theme.set_color(&"font_shadow_color", &"Label", Color(UiStyle.INK, 0.55))
	theme.set_constant(&"shadow_offset_x", &"Label", 0)
	theme.set_constant(&"shadow_offset_y", &"Label", 1)
	theme.set_constant(&"shadow_outline_size", &"Label", 3)
	theme.set_constant(&"line_spacing", &"Label", 4)


static func _add_rich_text(theme: Theme) -> void:
	theme.set_font(&"normal_font", &"RichTextLabel", UiStyle.font(UiStyle.Face.BODY))
	theme.set_font(&"bold_font", &"RichTextLabel", UiStyle.font(UiStyle.Face.BODY_BOLD))
	theme.set_font(&"mono_font", &"RichTextLabel", UiStyle.font(UiStyle.Face.GAUGE))
	theme.set_font_size(&"normal_font_size", &"RichTextLabel", UiStyle.SIZE_BODY)
	theme.set_font_size(&"mono_font_size", &"RichTextLabel", UiStyle.SIZE_BODY)
	theme.set_font_size(&"bold_font_size", &"RichTextLabel", UiStyle.SIZE_BODY)
	theme.set_color(&"default_color", &"RichTextLabel", UiStyle.PAPER)
	theme.set_constant(&"line_separation", &"RichTextLabel", 4)
	theme.set_stylebox(&"normal", &"RichTextLabel", StyleBoxEmpty.new())
	theme.set_stylebox(&"focus", &"RichTextLabel", StyleBoxEmpty.new())
	theme.set_type_variation(&"PrintRichText", &"RichTextLabel")
	theme.set_color(&"default_color", &"PrintRichText", UiStyle.PRINT)


static func _add_buttons(theme: Theme) -> void:
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		theme.set_stylebox(state, &"Button", StyleBoxEmpty.new())
	theme.set_color(&"font_color", &"Button", UiStyle.PAPER)
	theme.set_color(&"font_hover_color", &"Button", UiStyle.BRASS)
	theme.set_color(&"font_focus_color", &"Button", UiStyle.BRASS)
	theme.set_color(&"font_pressed_color", &"Button", UiStyle.BRASS)
	theme.set_color(&"font_disabled_color", &"Button", UiStyle.MUTED)
	theme.set_font_size(&"font_size", &"Button", UiStyle.SIZE_BODY)
	# PrintButton: a boxed field on paper, ruled heavier while it has focus.
	theme.set_type_variation(&"PrintButton", &"Button")
	theme.set_font(&"font", &"PrintButton", UiStyle.font(UiStyle.Face.BODY_SEMIBOLD))
	theme.set_color(&"font_color", &"PrintButton", UiStyle.PRINT)
	theme.set_color(&"font_hover_color", &"PrintButton", UiStyle.PRINT)
	theme.set_color(&"font_focus_color", &"PrintButton", UiStyle.PRINT)
	theme.set_color(&"font_pressed_color", &"PrintButton", UiStyle.PRINT)
	theme.set_color(&"font_hover_pressed_color", &"PrintButton", UiStyle.PRINT)
	theme.set_color(&"font_disabled_color", &"PrintButton", UiStyle.PRINT_RULE)
	theme.set_color(&"font_outline_color", &"PrintButton", Color(UiStyle.PRINT, 0.0))
	theme.set_font_size(&"font_size", &"PrintButton", UiStyle.SIZE_SMALL)
	theme.set_stylebox(&"normal", &"PrintButton", _print_box(Color(UiStyle.PRINT, 0.0), 1))
	theme.set_stylebox(&"hover", &"PrintButton", _print_box(Color(UiStyle.PRINT, 0.05), 1))
	theme.set_stylebox(&"pressed", &"PrintButton", _print_box(Color(UiStyle.PRINT, 0.08), 1))
	theme.set_stylebox(&"disabled", &"PrintButton", _print_box(Color(UiStyle.PRINT, 0.0), 1))
	var focus: StyleBoxFlat = _print_box(Color(UiStyle.PRINT, 0.0), 2)
	focus.draw_center = false
	focus.border_color = UiStyle.PRINT
	theme.set_stylebox(&"focus", &"PrintButton", focus)


static func _print_box(fill: Color, border: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = Color(UiStyle.PRINT, 0.55)
	box.set_border_width_all(border)
	# A corner radius turns on edge smoothing, which keeps a 1 px border whole where the
	# window scales the interface down (square boxes lose edges at 1280x720).
	box.set_corner_radius_all(1)
	box.content_margin_left = 20.0
	box.content_margin_right = 20.0
	box.content_margin_top = 7.0
	box.content_margin_bottom = 7.0
	return box


static func _add_containers(theme: Theme) -> void:
	theme.set_stylebox(&"panel", &"PanelContainer", StyleBoxEmpty.new())
	theme.set_stylebox(&"panel", &"Panel", StyleBoxEmpty.new())
	theme.set_constant(&"separation", &"VBoxContainer", 6)
	theme.set_constant(&"separation", &"HBoxContainer", 8)
	var grabber: StyleBoxFlat = StyleBoxFlat.new()
	grabber.bg_color = Color(UiStyle.ASH, 0.5)
	grabber.set_corner_radius_all(2)
	grabber.content_margin_left = 2.0
	grabber.content_margin_right = 2.0
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = Color(UiStyle.INK, 0.25)
	track.set_corner_radius_all(2)
	track.content_margin_left = 2.0
	track.content_margin_right = 2.0
	theme.set_stylebox(&"grabber", &"VScrollBar", grabber)
	theme.set_stylebox(&"grabber_highlight", &"VScrollBar", grabber)
	theme.set_stylebox(&"grabber_pressed", &"VScrollBar", grabber)
	theme.set_stylebox(&"scroll", &"VScrollBar", track)


static func _add_tooltip(theme: Theme) -> void:
	var panel: StyleBoxFlat = StyleBoxFlat.new()
	panel.bg_color = Color(UiStyle.INK, 0.94)
	panel.border_color = Color(UiStyle.BRASS, 0.6)
	panel.set_border_width_all(1)
	panel.set_content_margin_all(8.0)
	theme.set_stylebox(&"panel", &"TooltipPanel", panel)
	theme.set_color(&"font_color", &"TooltipLabel", UiStyle.PAPER)
	theme.set_font_size(&"font_size", &"TooltipLabel", UiStyle.SIZE_SMALL)
